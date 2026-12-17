package com.readingsanctuary.api.text.service;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

import org.apache.pdfbox.Loader;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.text.PDFTextStripper;
import org.apache.tika.Tika;
import org.apache.tika.exception.TikaException;
import org.springframework.core.io.Resource;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;
import com.readingsanctuary.api.text.dto.ExtractedTextResponse;
import com.readingsanctuary.api.text.dto.TextChunkResponse;

@Service
public class DocumentTextExtractionService {

    private static final Set<String> SUPPORTED_FORMATS = Set.of("pdf", "epub", "docx", "txt");
    private static final int MAX_STRING_LENGTH = 5 * 1024 * 1024; // 5 MB max extracted text
    private static final int TARGET_CHUNK_LENGTH = 2000;
    private static final int CHUNKS_PER_CHAPTER = 10;
    private static final int CACHE_LIMIT = 50;

    private final BookRepository bookRepository;
    private final BookFileRepository fileRepository;
    private final LocalFileStorageService storageService;
    private final Tika tika;

    // Cache of extracted and chunked document text: fileId -> List of all chunks
    private final Map<UUID, List<String>> documentChunksCache = new ConcurrentHashMap<>();

    public DocumentTextExtractionService(
            BookRepository bookRepository,
            BookFileRepository fileRepository,
            LocalFileStorageService storageService) {

        this.bookRepository = bookRepository;
        this.fileRepository = fileRepository;
        this.storageService = storageService;

        this.tika = new Tika();
        this.tika.setMaxStringLength(MAX_STRING_LENGTH);
    }

    @Transactional(readOnly = true)
    public ExtractedTextResponse extractText(UUID userId, UUID bookId, UUID fileId, int chapter) {
        Book book = bookRepository.findByIdAndCreatedBy_Id(bookId, userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found"));

        BookFile file = fileRepository.findByIdAndBook_Id(fileId, bookId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Book file not found"));

        String format = file.getFileFormat() != null ? file.getFileFormat().toLowerCase(Locale.ROOT) : "";
        if (!SUPPORTED_FORMATS.contains(format)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Text extraction is only supported for PDF, EPUB, DOCX, and TXT files. Got: " + file.getFileFormat()
            );
        }

        List<String> allChunks = documentChunksCache.computeIfAbsent(fileId, k -> {
            if (documentChunksCache.size() > CACHE_LIMIT) {
                documentChunksCache.clear();
            }
            return extractAndChunkDocument(file, format);
        });

        int requestedChapter = Math.max(1, chapter);
        int totalChunks = allChunks.size();
        int totalChapters = Math.max(1, (int) Math.ceil((double) totalChunks / CHUNKS_PER_CHAPTER));

        if (totalChunks == 0) {
            return new ExtractedTextResponse(
                    bookId,
                    fileId,
                    format.toUpperCase(Locale.ROOT),
                    1,
                    book.getTitle() + " - Chapter 1",
                    Collections.emptyList(),
                    false
            );
        }

        int startIndex = (requestedChapter - 1) * CHUNKS_PER_CHAPTER;
        if (startIndex >= totalChunks) {
            // Requested beyond available chapters
            return new ExtractedTextResponse(
                    bookId,
                    fileId,
                    format.toUpperCase(Locale.ROOT),
                    requestedChapter,
                    book.getTitle() + " - Chapter " + requestedChapter,
                    Collections.emptyList(),
                    false
            );
        }

        int endIndex = Math.min(totalChunks, startIndex + CHUNKS_PER_CHAPTER);
        List<TextChunkResponse> chapterChunks = new ArrayList<>();
        int chunkIdxInChapter = 0;
        for (int i = startIndex; i < endIndex; i++) {
            chapterChunks.add(new TextChunkResponse(chunkIdxInChapter++, allChunks.get(i)));
        }

        boolean hasNextChapter = endIndex < totalChunks;

        return new ExtractedTextResponse(
                bookId,
                fileId,
                format.toUpperCase(Locale.ROOT),
                requestedChapter,
                book.getTitle() + " - Chapter " + requestedChapter,
                chapterChunks,
                hasNextChapter
        );
    }

    public void invalidateCache(UUID fileId) {
        documentChunksCache.remove(fileId);
    }

    private List<String> extractAndChunkDocument(BookFile file, String format) {
        Resource resource;
        try {
            resource = storageService.load(file.getStorageKey());
        } catch (IOException e) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Stored file not found");
        }

        String rawText;
        try {
            if ("pdf".equals(format)) {
                Path temporary = null;
                try {
                    if (!resource.isFile()) {
                        temporary = Files.createTempFile("booklynn-text-", ".pdf");
                        try (InputStream stream = resource.getInputStream()) {
                            Files.copy(stream, temporary, StandardCopyOption.REPLACE_EXISTING);
                        }
                    }
                    try (PDDocument document = Loader.loadPDF(
                            temporary == null ? resource.getFile() : temporary.toFile())) {
                        rawText = new PDFTextStripper().getText(document);
                    }
                } finally {
                    if (temporary != null) Files.deleteIfExists(temporary);
                }
            } else if ("epub".equals(format)) {
                rawText = extractEpubPlainText(resource);
            } else if ("txt".equals(format)) {
                try (InputStream stream = resource.getInputStream()) {
                    rawText = new String(stream.readAllBytes(), StandardCharsets.UTF_8);
                }
            } else {
                try (InputStream stream = resource.getInputStream()) {
                    rawText = tika.parseToString(stream);
                } catch (LinkageError le) {
                    if ("docx".equals(format)) {
                        rawText = extractDocxFallbackText(resource);
                    } else {
                        throw new ResponseStatusException(
                                HttpStatus.UNPROCESSABLE_ENTITY,
                                "Unsupported parser dependency while extracting text: " + le.getMessage()
                        );
                    }
                }
            }
        } catch (TikaException | IOException e) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "Failed to extract text from document: " + e.getMessage()
            );
        }

        if (rawText == null || rawText.isBlank()) {
            return Collections.emptyList();
        }

        if (rawText.length() > MAX_STRING_LENGTH) {
            rawText = rawText.substring(0, MAX_STRING_LENGTH);
        }

        // Normalize carriage returns and strip control characters.
        String sanitized = rawText.replace("\r\n", "\n")
                .replace("\r", "\n")
                .replaceAll("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F]", "");

        return splitIntoChunks(sanitized, TARGET_CHUNK_LENGTH);
    }

    public List<String> splitIntoChunks(String text, int maxChunkLength) {
        String[] paragraphs = text.split("\n\\s*\n");
        List<String> chunks = new ArrayList<>();
        StringBuilder current = new StringBuilder();

        for (String paragraph : paragraphs) {
            String trimmed = paragraph.trim();
            if (trimmed.isEmpty()) {
                continue;
            }

            if (trimmed.length() > maxChunkLength) {
                if (current.length() > 0) {
                    chunks.add(current.toString());
                    current = new StringBuilder();
                }

                for (int i = 0; i < trimmed.length(); i += maxChunkLength) {
                    int end = Math.min(i + maxChunkLength, trimmed.length());
                    chunks.add(trimmed.substring(i, end));
                }
                continue;
            }

            if (current.length() + trimmed.length() > maxChunkLength) {
                chunks.add(current.toString());
                current = new StringBuilder();
            }

            if (current.length() > 0) {
                current.append("\n\n");
            }
            current.append(trimmed);
        }

        if (current.length() > 0) {
            chunks.add(current.toString());
        }

        return chunks;
    }

    /**
     * Direct OPF/spine XHTML text extractor for EPUB archives.
     * Avoids Apache Tika's EpubParser/TrueTypeParser path, which throws
     * NoSuchMethodError against PDFBox FontBox 3.x when EPUBs embed TTF fonts.
     */
    public String extractEpubPlainTextFromFile(Path epubPath) throws IOException {
        StringBuilder out = new StringBuilder();
        try (ZipFile zip = new ZipFile(epubPath.toFile(), StandardCharsets.UTF_8)) {
            List<String> spinePaths = resolveEpubSpinePaths(zip);
            if (spinePaths.isEmpty()) {
                var entries = Collections.list(zip.entries());
                entries.stream()
                        .map(ZipEntry::getName)
                        .filter(name -> {
                            String lower = name.toLowerCase(Locale.ROOT);
                            return lower.endsWith(".xhtml") || lower.endsWith(".html") || lower.endsWith(".htm");
                        })
                        .sorted()
                        .forEach(spinePaths::add);
            }
            int remaining = MAX_STRING_LENGTH;
            for (String entryPath : spinePaths) {
                if (remaining <= 0) break;
                ZipEntry entry = zip.getEntry(entryPath);
                if (entry == null) {
                    String normalized = entryPath.startsWith("/") ? entryPath.substring(1) : entryPath;
                    entry = zip.getEntry(normalized);
                }
                if (entry == null) continue;
                try (InputStream in = zip.getInputStream(entry)) {
                    String html = new String(in.readAllBytes(), StandardCharsets.UTF_8);
                    String plain = htmlToPlainText(html);
                    if (!plain.isBlank()) {
                        if (out.length() > 0) out.append("\n\n");
                        if (plain.length() > remaining) {
                            out.append(plain, 0, remaining);
                            remaining = 0;
                        } else {
                            out.append(plain);
                            remaining -= plain.length();
                        }
                    }
                }
            }
        }
        return out.toString();
    }

    private String extractEpubPlainText(Resource resource) throws IOException {
        Path temporary = null;
        try {
            if (!resource.isFile()) {
                temporary = Files.createTempFile("booklynn-epub-", ".epub");
                try (InputStream stream = resource.getInputStream()) {
                    Files.copy(stream, temporary, StandardCopyOption.REPLACE_EXISTING);
                }
            }
            Path path = temporary == null ? resource.getFile().toPath() : temporary;
            return extractEpubPlainTextFromFile(path);
        } finally {
            if (temporary != null) Files.deleteIfExists(temporary);
        }
    }

    private String extractDocxFallbackText(Resource resource) throws IOException {
        Path temporary = null;
        try {
            if (!resource.isFile()) {
                temporary = Files.createTempFile("booklynn-docx-", ".docx");
                try (InputStream stream = resource.getInputStream()) {
                    Files.copy(stream, temporary, StandardCopyOption.REPLACE_EXISTING);
                }
            }
            Path path = temporary == null ? resource.getFile().toPath() : temporary;
            try (ZipFile zip = new ZipFile(path.toFile(), StandardCharsets.UTF_8)) {
                ZipEntry doc = zip.getEntry("word/document.xml");
                if (doc == null) return "";
                try (InputStream in = zip.getInputStream(doc)) {
                    String xml = new String(in.readAllBytes(), StandardCharsets.UTF_8);
                    return htmlToPlainText(xml.replaceAll("</w:p>", "\n\n"));
                }
            }
        } finally {
            if (temporary != null) Files.deleteIfExists(temporary);
        }
    }

    private List<String> resolveEpubSpinePaths(ZipFile zip) {
        List<String> ordered = new ArrayList<>();
        try {
            ZipEntry container = zip.getEntry("META-INF/container.xml");
            if (container == null) return ordered;
            String containerXml;
            try (InputStream in = zip.getInputStream(container)) {
                containerXml = new String(in.readAllBytes(), StandardCharsets.UTF_8);
            }
            Matcher m = Pattern.compile("<rootfile[^>]*full-path=[\"']([^\"']+)[\"']", Pattern.CASE_INSENSITIVE).matcher(containerXml);
            if (!m.find()) return ordered;
            String opfPath = m.group(1);
            ZipEntry opfEntry = zip.getEntry(opfPath);
            if (opfEntry == null) return ordered;

            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            DocumentBuilder builder = factory.newDocumentBuilder();
            Document doc;
            try (InputStream opfStream = zip.getInputStream(opfEntry)) {
                doc = builder.parse(opfStream);
            }
            String baseDir = "";
            int slash = opfPath.lastIndexOf('/');
            if (slash >= 0) {
                baseDir = opfPath.substring(0, slash + 1);
            }

            Map<String, String> manifestById = new LinkedHashMap<>();
            NodeList items = doc.getElementsByTagName("item");
            for (int i = 0; i < items.getLength(); i++) {
                Element el = (Element) items.item(i);
                String id = el.getAttribute("id");
                String href = el.getAttribute("href");
                String mediaType = el.getAttribute("media-type");
                if (!id.isBlank() && !href.isBlank() && (mediaType.isBlank() || mediaType.contains("html") || mediaType.contains("xml"))) {
                    String resolved = java.net.URLDecoder.decode(baseDir + href, StandardCharsets.UTF_8);
                    manifestById.put(id, normalizeZipPath(resolved));
                }
            }

            NodeList itemrefs = doc.getElementsByTagName("itemref");
            for (int i = 0; i < itemrefs.getLength(); i++) {
                Element el = (Element) itemrefs.item(i);
                String idref = el.getAttribute("idref");
                String resolved = manifestById.get(idref);
                if (resolved != null) {
                    ordered.add(resolved);
                }
            }
        } catch (Exception ignored) {
            return Collections.emptyList();
        }
        return ordered;
    }

    private static String normalizeZipPath(String raw) {
        String[] parts = raw.replace('\\', '/').split("/");
        List<String> stack = new ArrayList<>();
        for (String p : parts) {
            if (p.isEmpty() || ".".equals(p)) continue;
            if ("..".equals(p)) {
                if (!stack.isEmpty()) stack.remove(stack.size() - 1);
            } else {
                stack.add(p);
            }
        }
        return String.join("/", stack);
    }

    private static String htmlToPlainText(String html) {
        if (html == null || html.isBlank()) return "";
        String cleaned = html
                .replaceAll("(?is)<(script|style|head)[^>]*>.*?</\\1>", " ")
                .replaceAll("(?i)<br\\s*/?>", "\n")
                .replaceAll("(?i)</(p|div|section|article|blockquote|h[1-6]|li|tr)>", "\n\n")
                .replaceAll("<[^>]+>", " ");
        cleaned = cleaned
                .replace("&nbsp;", " ")
                .replace("&#160;", " ")
                .replace("&amp;", "&")
                .replace("&lt;", "<")
                .replace("&gt;", ">")
                .replace("&quot;", "\"")
                .replace("&#39;", "'")
                .replace("&apos;", "'")
                .replace("&mdash;", "—")
                .replace("&ndash;", "–")
                .replace("&rsquo;", "’")
                .replace("&lsquo;", "‘")
                .replace("&rdquo;", "”")
                .replace("&ldquo;", "“")
                .replace("&hellip;", "…");
        return cleaned.replaceAll("[ \\t\\x0B\\f]+", " ").replaceAll(" *\\n *", "\n").replaceAll("\\n{3,}", "\n\n").trim();
    }
}
