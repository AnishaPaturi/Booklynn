package com.readingsanctuary.api;

import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1/catalogue")
public class CatalogueController {
    private final ObjectMapper json;
    private final HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(4)).build();
    private long lastQuery;
    public CatalogueController(ObjectMapper json) { this.json = json; }

    public record Edition(String title, String author, String key, String isbn, int cover) {}

    @GetMapping
    public List<Edition> search(@RequestParam String q) {
        if (q.isBlank() || q.length()>100) throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        synchronized (this) {
            long now=System.currentTimeMillis();
            if (now-lastQuery<1000) throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS);
            lastQuery=now;
        }
        String query=URLEncoder.encode(q.trim(), StandardCharsets.UTF_8);
        var uri=URI.create("https://openlibrary.org/search.json?limit=5&fields=key,title,author_name,editions,editions.key,editions.title,editions.isbn,editions.cover_i&q="+query);
        var request=HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(8))
            .header("User-Agent","Booklynn/1.0 (reader catalogue)").GET().build();
        try {
            var response=client.send(request,HttpResponse.BodyHandlers.ofString());
            if(response.statusCode()!=200) throw new ResponseStatusException(HttpStatus.BAD_GATEWAY);
            var docs=json.readTree(response.body()).path("docs");
            if (!docs.isArray()) throw new ResponseStatusException(HttpStatus.BAD_GATEWAY);
            List<Edition> results=new ArrayList<>();
            for(var work:docs) {
                var edition=work.path("editions").path("docs").path(0);
                String key=edition.path("key").asString("");
                if (key.isEmpty()) continue;
                results.add(new Edition(edition.path("title").asString(work.path("title").asString("")),
                    work.path("author_name").path(0).asString(""),key,
                    edition.path("isbn").path(0).asString(""),edition.path("cover_i").asInt(0)));
            }
            return results;
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE);
        } catch (IOException | tools.jackson.core.JacksonException ex) {
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY);
        }
    }
}
