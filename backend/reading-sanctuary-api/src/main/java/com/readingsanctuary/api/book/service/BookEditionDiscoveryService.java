package com.readingsanctuary.api.book.service;

import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.text.Normalizer;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

@Service
public class BookEditionDiscoveryService {
    private static final String VOLUMES = "https://www.googleapis.com/books/v1/volumes";
    private static final int MAX_CACHE_ENTRIES = 256;
    private static final Duration REQUEST_INTERVAL = Duration.ofSeconds(1);
    private static final Duration FAILURE_BACKOFF = Duration.ofSeconds(10);
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();
    private final ObjectMapper mapper = new ObjectMapper();
    private final LinkedHashMap<Query, Cached> cache = new LinkedHashMap<>(16, 0.75f, true);
    private final Map<Query, CompletableFuture<List<Edition>>> inFlight = new LinkedHashMap<>();
    private final String apiKey;
    private Instant nextRequest = Instant.EPOCH;

    public BookEditionDiscoveryService(@Value("${app.book-discovery.google-books-key:}") String apiKey) {
        this.apiKey = apiKey.strip();
    }

    public List<Edition> find(String title, String author) {
        String cleanTitle = title.strip().replaceAll("\\s+", " ");
        String cleanAuthor = author.strip().replaceAll("\\s+", " ");
        Query query = new Query(normalize(cleanTitle), normalize(cleanAuthor));
        if (query.title().isEmpty() || query.author().isEmpty() || cleanTitle.length() > 250 || cleanAuthor.length() > 160) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Enter a title and author within the displayed limits.");
        }

        CompletableFuture<List<Edition>> request;
        boolean createRequest;
        synchronized (cache) {
            Instant now = Instant.now();
            Cached previous = cache.get(query);
            if (previous != null && now.isBefore(previous.expiresAt())) {
                return previous.editions();
            }
            request = inFlight.get(query);
            createRequest = request == null;
            if (createRequest) {
                if (now.isBefore(nextRequest) || inFlight.size() >= 2) {
                    throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS, "Book lookup is busy. Try again shortly.");
                }
                request = new CompletableFuture<>();
                inFlight.put(query, request);
                nextRequest = now.plus(REQUEST_INTERVAL);
            }
        }
        if (!createRequest) {
            try {
                return request.join();
            } catch (CompletionException failure) {
                if (failure.getCause() instanceof ResponseStatusException status) {
                    throw status;
                }
                throw failure;
            }
        }

        try {
            String terms = "intitle:" + quoted(cleanTitle) + " inauthor:" + quoted(cleanAuthor);
            URI uri = URI.create(VOLUMES + "?maxResults=12&printType=books&q=" + encode(terms)
                    + (apiKey.isEmpty() ? "" : "&key=" + encode(apiKey)));
            HttpRequest upstream = HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(7)).GET().build();
            HttpResponse<java.io.InputStream> response = http.send(upstream, HttpResponse.BodyHandlers.ofInputStream());
            List<Edition> results;
            try (var body = response.body()) {
                if (response.statusCode() != 200) {
                    throw new IOException("Catalogue returned an unsuccessful response");
                }
                byte[] bytes = body.readNBytes(512 * 1024 + 1);
                if (bytes.length > 512 * 1024) {
                    throw new IOException("Catalogue response exceeded the size limit");
                }
                results = parseEditions(mapper.readTree(bytes), query);
            }
            synchronized (cache) {
                Duration lifetime = results.isEmpty() ? Duration.ofMinutes(3) : Duration.ofHours(3);
                cache.put(query, new Cached(results, Instant.now().plus(lifetime)));
                if (cache.size() > MAX_CACHE_ENTRIES) {
                    cache.pollFirstEntry();
                }
            }
            request.complete(results);
            return results;
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            throw unavailable(request);
        } catch (IOException | RuntimeException failure) {
            throw unavailable(request);
        } finally {
            synchronized (cache) {
                inFlight.remove(query);
            }
        }
    }

    private ResponseStatusException unavailable(CompletableFuture<List<Edition>> request) {
        synchronized (cache) {
            nextRequest = Instant.now().plus(FAILURE_BACKOFF);
        }
        var problem = new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "Book lookup is temporarily unavailable.");
        request.completeExceptionally(problem);
        return problem;
    }

    static List<Edition> parseEditions(JsonNode response, Query query) {
        Map<String, Ranked> byEdition = new LinkedHashMap<>();
        for (JsonNode item : response.path("items")) {
            JsonNode info = item.path("volumeInfo");
            String editionId = item.path("id").asText("");
            String title = info.path("title").asText("");
            List<String> authors = new ArrayList<>();
            info.path("authors").forEach(node -> authors.add(node.asText()));
            if (editionId.isBlank() || title.isBlank()) {
                continue;
            }
            int titleScore = score(normalize(title), query.title());
            int authorScore = authors.stream().mapToInt(value -> score(normalize(value), query.author())).max().orElse(0);
            if (titleScore == 0 || authorScore == 0) {
                continue;
            }

            String isbn10 = isbn(info, "ISBN_10", "[0-9]{9}[0-9X]");
            String isbn13 = isbn(info, "ISBN_13", "[0-9]{13}");
            int pages = info.path("pageCount").asInt(0);
            Edition edition = new Edition(editionId, title, List.copyOf(authors),
                    info.path("publisher").asText(null), info.path("publishedDate").asText(null),
                    info.path("language").asText(null), pages > 0 ? pages : null,
                    isbn10, isbn13, info.path("categories").path(0).asText(null),
                    info.path("description").asText(null), googleCover(info.path("imageLinks")));
            String key = isbn13 != null ? isbn13 : isbn10 != null ? isbn10 : editionId;
            Ranked candidate = new Ranked(edition, titleScore * 3 + authorScore * 2
                    + (isbn10 != null || isbn13 != null ? 1 : 0));
            byEdition.merge(key, candidate, (first, second) -> first.points() >= second.points() ? first : second);
        }
        return byEdition.values().stream()
                .sorted(Comparator.comparingInt(Ranked::points).reversed())
                .map(Ranked::edition)
                .toList();
    }

    private static String googleCover(JsonNode images) {
        for (String size : List.of("extraLarge", "large", "medium", "small", "thumbnail")) {
            String allowed = allowedCover(images.path(size).asText(null));
            if (allowed != null) return allowed;
        }
        return null;
    }

    static String allowedCover(String value) {
        if (value == null) return null;
        String url = value.replaceFirst("^http:", "https:");
        try {
            URI uri = URI.create(url);
            if ("https".equals(uri.getScheme()) && "books.google.com".equals(uri.getHost())
                    && uri.getRawUserInfo() == null && uri.getPort() == -1
                    && "/books/content".equals(uri.getRawPath())) {
                return url;
            }
        } catch (IllegalArgumentException ignored) {
            // Catalogue artwork is optional.
        }
        return null;
    }

    private static String isbn(JsonNode info, String type, String pattern) {
        for (JsonNode identifier : info.path("industryIdentifiers")) {
            String value = identifier.path("identifier").asText("");
            if (type.equals(identifier.path("type").asText()) && value.matches(pattern)) {
                return value;
            }
        }
        return null;
    }

    private static int score(String candidate, String requested) {
        if (candidate.equals(requested)) return 3;
        if (candidate.isBlank()) return 0;
        return (" " + candidate + " ").contains(" " + requested + " ") ? 1 : 0;
    }

    private static String normalize(String value) {
        return Normalizer.normalize(value, Normalizer.Form.NFKD).toLowerCase(Locale.ROOT)
                .replaceAll("\\p{M}", "").replaceAll("[^\\p{L}\\p{N}]+", " ").strip();
    }

    private static String quoted(String value) {
        return "\"" + value.replace("\"", " ").replace("\\", " ") + "\"";
    }

    private static String encode(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }

    record Query(String title, String author) {}
    private record Cached(List<Edition> editions, Instant expiresAt) {}
    private record Ranked(Edition edition, int points) {}

    public record Edition(String editionId, String title, List<String> authors,
                          String publisher, String publicationDate, String language, Integer pages,
                          String isbn10, String isbn13, String genre, String description, String coverUrl) {}
}
