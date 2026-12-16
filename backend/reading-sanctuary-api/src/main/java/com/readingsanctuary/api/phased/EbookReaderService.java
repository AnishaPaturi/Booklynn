package com.readingsanctuary.api.phased;

import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.*;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

import javax.imageio.ImageIO;
import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;

import org.apache.pdfbox.Loader;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.encryption.InvalidPasswordException;
import org.apache.pdfbox.pdmodel.interactive.documentnavigation.outline.PDDocumentOutline;
import org.apache.pdfbox.pdmodel.interactive.documentnavigation.outline.PDOutlineItem;
import org.apache.pdfbox.rendering.ImageType;
import org.apache.pdfbox.rendering.PDFRenderer;
import org.apache.pdfbox.text.PDFTextStripper;
import org.springframework.core.io.Resource;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.extractor.BookMetadataExtractor;
import com.readingsanctuary.api.book.extractor.ExtractedBookMetadata;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;

@Service
@Transactional(readOnly = true)
public class EbookReaderService {

    private static final Pattern ROOTFILE_PATTERN = Pattern.compile(
            "<rootfile[^>]*full-path=[\"']([^\"']+)[\"'][^>]*>",
            Pattern.CASE_INSENSITIVE
    );
    private static final Pattern IMG_SRC_PATTERN = Pattern.compile(
            "<(?:img|image)([^>]+?)(?:src|href|xlink:href)=[\"']([^\"']+)[\"']([^>]*)>",
            Pattern.CASE_INSENSITIVE
    );
    private static final Pattern BODY_PATTERN = Pattern.compile(
            "<body[^>]*>([\\s\\S]*?)</body>",
            Pattern.CASE_INSENSITIVE
    );
    private static final Pattern TITLE_TAG_PATTERN = Pattern.compile(
            "<title[^>]*>([\\s\\S]*?)</title>",
            Pattern.CASE_INSENSITIVE
    );
    private static final Pattern HEADING_PATTERN = Pattern.compile(
            "<h[1-3][^>]*>([\\s\\S]*?)</h[1-3]>",
            Pattern.CASE_INSENSITIVE
    );

    private final BookRepository bookRepository;
    private final BookFileRepository fileRepository;
    private final LocalFileStorageService storageService;
    private final List<BookMetadataExtractor> extractors;

    public EbookReaderService(
            BookRepository bookRepository,
            BookFileRepository fileRepository,
            LocalFileStorageService storageService,
            List<BookMetadataExtractor> extractors) {
        this.bookRepository = bookRepository;
        this.fileRepository = fileRepository;
        this.storageService = storageService;
        this.extractors = extractors;
    }

    public record InspectResult(
            String format,
            String fileName,
            long fileSizeBytes,
            String title,
            String author,
            String publisher,
            String publicationDate,
            String isbn,
            String language,
            String genre,
            String description,
            String series,
            Integer pages,
            Integer tocCount,
            String coverBase64,
            boolean supported,
            boolean drmProtected,
            boolean passwordRequired,
            boolean fixedLayout,
            boolean rtl,
            boolean hasTextLayer,
            String message
    ) {}

    public record TocItem(String title, String href, int chapterIndex, int pageNumber, int level) {}

    public record ChapterContent(
            int index,
            String id,
            String title,
            String href,
            String htmlContent,
            String plainText,
            int wordCount,
            boolean rtl
    ) {}

    public record DocumentManifest(
            UUID bookId,
            UUID fileId,
            String format,
            String title,
            String author,
            String language,
            boolean rtl,
            boolean fixedLayout,
            boolean drmProtected,
            boolean passwordRequired,
            boolean hasTextLayer,
            int totalChapters,
            int totalPages,
            int totalWords,
            List<TocItem> toc,
            List<ChapterContent> chapters,
            String notice
    ) {}

    public record SearchMatch(
            int chapterIndex,
            String chapterTitle,
            int pageNumber,
            String locationValue,
            String snippet,
            int matchCount
    ) {}

    public record SearchResponse(
            String query,
            boolean searchable,
            String reason,
            int totalMatches,
            List<SearchMatch> matches
    ) {}

    public record PdfPageText(
            int pageNumber,
            int totalPages,
            double widthPoints,
            double heightPoints,
            boolean hasTextLayer,
            String text
    ) {}

    public InspectResult inspectUpload(MultipartFile file, String password) throws IOException {
        if (file == null || file.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Please select a file.");
        }
        String name = Objects.requireNonNullElse(file.getOriginalFilename(), "ebook");
        int dot = name.lastIndexOf('.');
        String ext = dot > 0 ? name.substring(dot + 1).toLowerCase(Locale.ROOT) : "";
        if (!Set.of("epub", "pdf", "txt").contains(ext)) {
            return new InspectResult(
                    ext.toUpperCase(Locale.ROOT), name, file.getSize(),
                    stripExt(name), null, null, null, null, "en", null, null, null,
                    null, 0, null, false, false, false, false, false, false,
                    "Unsupported file format '" + ext + "'. Booklynn Phase D supports DRM-free EPUB, PDF, and TXT ebooks."
            );
        }
        if (file.getSize() > 536870912L) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Ebook files must be 512 MB or smaller.");
        }
        Path temp = Files.createTempFile("booklynn-d-inspect-", "." + ext);
        try {
            file.transferTo(temp);
            if ("epub".equals(ext)) {
                return inspectEpub(temp, name, file.getSize());
            }
            if ("pdf".equals(ext)) {
                return inspectPdf(temp, name, file.getSize(), password);
            }
            String txt = Files.readString(temp, StandardCharsets.UTF_8);
            int words = countWords(txt);
            int pages = Math.max(1, (int) Math.ceil(words / 275.0));
            return new InspectResult(
                    "TXT", name, file.getSize(),
                    stripExt(name), null, null, null, null, "en", null, null, null,
                    pages, 1, null, true, false, false, false, false, !txt.isBlank(),
                    "Plain-text ebook validated."
            );
        } finally {
            Files.deleteIfExists(temp);
        }
    }

    private InspectResult inspectEpub(Path temp, String name, long size) {
        try (ZipFile zip = new ZipFile(temp.toFile())) {
            if (zip.getEntry("META-INF/container.xml") == null && findAnyOpfEntry(zip) == null) {
                return new InspectResult(
                        "EPUB", name, size, stripExt(name), null, null, null, null, "en", null, null, null,
                        null, 0, null, false, false, false, false, false, false,
                        "Invalid EPUB archive: missing META-INF/container.xml and package manifest."
                );
            }
            if (hasContentDrm(zip)) {
                return new InspectResult(
                        "EPUB", name, size, stripExt(name), null, null, null, null, "en", null, null, null,
                        null, 0, null, false, true, false, false, false, false,
                        "This EPUB is protected by DRM encryption. Booklynn supports DRM-free EPUB files only and does not bypass DRM."
                );
            }
            ExtractedBookMetadata meta = extractors.stream()
                    .filter(e -> e.supports("epub"))
                    .findFirst()
                    .map(e -> {
                        try {
                            return e.extract(temp.toFile(), name);
                        } catch (IOException ex) {
                            return null;
                        }
                    })
                    .orElse(null);
            EpubParsed parsed = parseEpub(zip, temp.toFile().getName(), false);
            return new InspectResult(
                    "EPUB", name, size,
                    firstNonBlank(meta != null ? meta.title() : null, parsed.title, stripExt(name)),
                    firstNonBlank(meta != null ? meta.author() : null, parsed.author, null),
                    parsed.publisher,
                    parsed.publicationDate,
                    meta != null ? meta.isbn() : parsed.isbn,
                    firstNonBlank(meta != null ? meta.language() : null, parsed.language, "en"),
                    meta != null ? meta.genre() : null,
                    meta != null ? meta.description() : null,
                    meta != null ? meta.series() : null,
                    meta != null && meta.pages() != null ? meta.pages() : Math.max(1, parsed.totalWords / 275),
                    parsed.toc.size(),
                    meta != null ? meta.coverBase64() : null,
                    true, false, false, parsed.fixedLayout, parsed.rtl, true,
                    parsed.fixedLayout ? "Fixed-layout EPUB validated." : "Reflowable EPUB validated."
            );
        } catch (Exception e) {
            return new InspectResult(
                    "EPUB", name, size, stripExt(name), null, null, null, null, "en", null, null, null,
                    null, 0, null, false, false, false, false, false, false,
                    "This EPUB file appears damaged or unreadable: " + e.getMessage()
            );
        }
    }

    private InspectResult inspectPdf(Path temp, String name, long size, String password) {
        try {
            byte[] header = new byte[5];
            try (InputStream in = Files.newInputStream(temp)) {
                if (in.read(header) < 5 || !Arrays.equals(header, new byte[]{37, 80, 68, 70, 45})) {
                    return new InspectResult(
                            "PDF", name, size, stripExt(name), null, null, null, null, "en", null, null, null,
                            null, 0, null, false, false, false, true, false, false,
                            "Invalid PDF header. Check that the file is a valid PDF."
                    );
                }
            }
            try (PDDocument doc = password != null && !password.isEmpty()
                    ? Loader.loadPDF(temp.toFile(), password)
                    : Loader.loadPDF(temp.toFile())) {
                int pages = doc.getNumberOfPages();
                var info = doc.getDocumentInformation();
                String title = info != null ? trimToNull(info.getTitle()) : null;
                String author = info != null ? trimToNull(info.getAuthor()) : null;
                String subject = info != null ? trimToNull(info.getSubject()) : null;
                List<TocItem> outline = extractPdfOutline(doc);
                boolean hasText = checkPdfHasText(doc);
                ExtractedBookMetadata meta = !doc.isEncrypted() ? extractors.stream()
                        .filter(e -> e.supports("pdf"))
                        .findFirst()
                        .map(e -> {
                            try {
                                return e.extract(temp.toFile(), name);
                            } catch (IOException ex) {
                                return null;
                            }
                        }).orElse(null) : null;
                return new InspectResult(
                        "PDF", name, size,
                        firstNonBlank(title, meta != null ? meta.title() : null, stripExt(name)),
                        firstNonBlank(author, meta != null ? meta.author() : null, null),
                        null, null, null, "en", "Non-Fiction", subject, null,
                        pages, outline.size(),
                        meta != null ? meta.coverBase64() : null,
                        true, false, false, true, false, hasText,
                        hasText ? "Searchable PDF validated." : "Scanned/image-only PDF validated (no embedded text layer)."
                );
            } catch (InvalidPasswordException ipex) {
                return new InspectResult(
                        "PDF", name, size, stripExt(name), null, null, null, null, "en", null, null, null,
                        null, 0, null, true, false, true, true, false, false,
                        "This PDF is password-protected. You can import it now and unlock it with its password when reading."
                );
            }
        } catch (Exception e) {
            return new InspectResult(
                    "PDF", name, size, stripExt(name), null, null, null, null, "en", null, null, null,
                    null, 0, null, false, false, false, true, false, false,
                    "This PDF could not be opened: " + e.getMessage()
            );
        }
    }

    public DocumentManifest loadDocument(UUID userId, UUID bookId, UUID fileId, String password, boolean includeContent) {
        Book book = getOwnedBook(bookId, userId);
        BookFile file = getOwnedFile(fileId, bookId);
        String format = Objects.requireNonNullElse(file.getFileFormat(), "").toUpperCase(Locale.ROOT);
        Path temp = copyToTemp(file, format.toLowerCase(Locale.ROOT));
        try {
            if ("EPUB".equals(format)) {
                try (ZipFile zip = new ZipFile(temp.toFile())) {
                    if (hasContentDrm(zip)) {
                        return new DocumentManifest(
                                bookId, fileId, format, book.getTitle(), book.getEditionAuthor(),
                                book.getLanguage(), false, false, true, false, false,
                                0, 0, 0, List.of(), List.of(),
                                "This EPUB uses DRM encryption. Booklynn only opens DRM-free EPUB books."
                        );
                    }
                    EpubParsed parsed = parseEpub(zip, book.getTitle(), includeContent);
                    int approxPages = Math.max(1, (int) Math.ceil(parsed.totalWords / 275.0));
                    return new DocumentManifest(
                            bookId, fileId, format,
                            firstNonBlank(parsed.title, book.getTitle(), file.getFileName()),
                            firstNonBlank(parsed.author, book.getEditionAuthor(), "Unknown Author"),
                            firstNonBlank(parsed.language, book.getLanguage(), "en"),
                            parsed.rtl, parsed.fixedLayout, false, false, true,
                            parsed.chapters.size(),
                            book.getTotalPages() != null && book.getTotalPages() > 0 ? book.getTotalPages() : approxPages,
                            parsed.totalWords,
                            parsed.toc,
                            parsed.chapters,
                            parsed.fixedLayout ? "Fixed-layout EPUB loaded." : null
                    );
                }
            }
            if ("PDF".equals(format)) {
                try (PDDocument doc = password != null && !password.isEmpty()
                        ? Loader.loadPDF(temp.toFile(), password)
                        : Loader.loadPDF(temp.toFile())) {
                    int pages = doc.getNumberOfPages();
                    List<TocItem> outline = extractPdfOutline(doc);
                    boolean hasText = checkPdfHasText(doc);
                    return new DocumentManifest(
                            bookId, fileId, format,
                            book.getTitle(),
                            book.getEditionAuthor(),
                            firstNonBlank(book.getLanguage(), null, "en"),
                            false, true, false, false, hasText,
                            Math.max(1, outline.size()),
                            pages,
                            0,
                            outline,
                            List.of(),
                            hasText ? null : "This PDF appears to be image-only without an embedded text layer."
                    );
                } catch (InvalidPasswordException ipex) {
                    return new DocumentManifest(
                            bookId, fileId, format,
                            book.getTitle(),
                            book.getEditionAuthor(),
                            firstNonBlank(book.getLanguage(), null, "en"),
                            false, true, false, true, false,
                            0, 0, 0, List.of(), List.of(),
                            "Password required to unlock this PDF."
                    );
                }
            }
            if ("TXT".equals(format)) {
                String raw = Files.readString(temp, StandardCharsets.UTF_8)
                        .replace("\r\n", "\n")
                        .replace("\r", "\n");
                List<ChapterContent> chapters = splitPlainTextChapters(raw, book.getTitle());
                int words = chapters.stream().mapToInt(ChapterContent::wordCount).sum();
                List<TocItem> toc = chapters.stream()
                        .map(ch -> new TocItem(ch.title(), ch.href(), ch.index(), 0, 1))
                        .toList();
                return new DocumentManifest(
                        bookId, fileId, format,
                        book.getTitle(), book.getEditionAuthor(),
                        firstNonBlank(book.getLanguage(), null, "en"),
                        false, false, false, false, !raw.isBlank(),
                        chapters.size(),
                        Math.max(1, (int) Math.ceil(words / 275.0)),
                        words, toc, chapters, null
                );
            }
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unsupported reading format: " + format);
        } catch (ResponseStatusException rse) {
            throw rse;
        } catch (Exception e) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Could not parse ebook: " + e.getMessage());
        } finally {
            deleteQuietly(temp);
        }
    }

    public byte[] renderPdfPagePng(UUID userId, UUID bookId, UUID fileId, int pageNumber, int dpi, String password) {
        getOwnedBook(bookId, userId);
        BookFile file = getOwnedFile(fileId, bookId);
        if (!"PDF".equalsIgnoreCase(file.getFileFormat())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File is not a PDF");
        }
        int clampedDpi = Math.max(72, Math.min(220, dpi));
        Path temp = copyToTemp(file, "pdf");
        try (PDDocument doc = password != null && !password.isEmpty()
                ? Loader.loadPDF(temp.toFile(), password)
                : Loader.loadPDF(temp.toFile())) {
            int pages = doc.getNumberOfPages();
            if (pageNumber < 1 || pageNumber > pages) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Page out of bounds");
            }
            PDFRenderer renderer = new PDFRenderer(doc);
            renderer.setSubsamplingAllowed(true);
            BufferedImage img = renderer.renderImageWithDPI(pageNumber - 1, clampedDpi, ImageType.RGB);
            ByteArrayOutputStream baos = new ByteArrayOutputStream();
            ImageIO.write(img, "png", baos);
            return baos.toByteArray();
        } catch (InvalidPasswordException ipex) {
            throw new ResponseStatusException(HttpStatus.LOCKED, "Password required or incorrect for this PDF.");
        } catch (ResponseStatusException rse) {
            throw rse;
        } catch (Exception e) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Could not render PDF page: " + e.getMessage());
        } finally {
            deleteQuietly(temp);
        }
    }

    public PdfPageText readPdfPageText(UUID userId, UUID bookId, UUID fileId, int pageNumber, String password) {
        getOwnedBook(bookId, userId);
        BookFile file = getOwnedFile(fileId, bookId);
        if (!"PDF".equalsIgnoreCase(file.getFileFormat())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "File is not a PDF");
        }
        Path temp = copyToTemp(file, "pdf");
        try (PDDocument doc = password != null && !password.isEmpty()
                ? Loader.loadPDF(temp.toFile(), password)
                : Loader.loadPDF(temp.toFile())) {
            int pages = doc.getNumberOfPages();
            if (pageNumber < 1 || pageNumber > pages) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Page out of bounds");
            }
            PDPage page = doc.getPage(pageNumber - 1);
            var box = page.getCropBox();
            boolean rotated = page.getRotation() % 180 != 0;
            double w = rotated ? box.getHeight() : box.getWidth();
            double h = rotated ? box.getWidth() : box.getHeight();
            PDFTextStripper stripper = new PDFTextStripper();
            stripper.setStartPage(pageNumber);
            stripper.setEndPage(pageNumber);
            String txt = Objects.requireNonNullElse(stripper.getText(doc), "").trim();
            return new PdfPageText(pageNumber, pages, w, h, !txt.isBlank(), txt);
        } catch (InvalidPasswordException ipex) {
            throw new ResponseStatusException(HttpStatus.LOCKED, "Password required or incorrect for this PDF.");
        } catch (ResponseStatusException rse) {
            throw rse;
        } catch (Exception e) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Could not read PDF page: " + e.getMessage());
        } finally {
            deleteQuietly(temp);
        }
    }

    public SearchResponse search(
            UUID userId,
            UUID bookId,
            UUID fileId,
            String query,
            Integer maxChapter,
            Integer maxPage,
            String password) {
        if (query == null || query.trim().length() < 2) {
            return new SearchResponse(Objects.requireNonNullElse(query, ""), true, null, 0, List.of());
        }
        String needle = query.trim().toLowerCase(Locale.ROOT);
        Book book = getOwnedBook(bookId, userId);
        BookFile file = getOwnedFile(fileId, bookId);
        String format = Objects.requireNonNullElse(file.getFileFormat(), "").toUpperCase(Locale.ROOT);
        List<SearchMatch> matches = new ArrayList<>();
        int totalMatches = 0;

        if ("PDF".equals(format)) {
            Path temp = copyToTemp(file, "pdf");
            try (PDDocument doc = password != null && !password.isEmpty()
                    ? Loader.loadPDF(temp.toFile(), password)
                    : Loader.loadPDF(temp.toFile())) {
                if (!checkPdfHasText(doc)) {
                    return new SearchResponse(
                            query, false,
                            "This PDF appears to be an image-only scan without an embedded text layer. Searchable text requires a text layer or approved OCR.",
                            0, List.of()
                    );
                }
                int limit = doc.getNumberOfPages();
                if (maxPage != null && maxPage > 0) limit = Math.min(limit, maxPage);
                PDFTextStripper stripper = new PDFTextStripper();
                for (int p = 1; p <= limit; p++) {
                    stripper.setStartPage(p);
                    stripper.setEndPage(p);
                    String text = Objects.requireNonNullElse(stripper.getText(doc), "");
                    String lower = text.toLowerCase(Locale.ROOT);
                    int idx = lower.indexOf(needle);
                    if (idx >= 0) {
                        int count = countOccurrences(lower, needle);
                        totalMatches += count;
                        matches.add(new SearchMatch(
                                0, "Page " + p, p, "page=" + p,
                                buildSnippet(text, idx, needle.length()), count
                        ));
                        if (matches.size() >= 80) break;
                    }
                }
                return new SearchResponse(query, true, null, totalMatches, matches);
            } catch (InvalidPasswordException ipex) {
                throw new ResponseStatusException(HttpStatus.LOCKED, "Password required or incorrect for this PDF.");
            } catch (Exception e) {
                throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Search failed: " + e.getMessage());
            } finally {
                deleteQuietly(temp);
            }
        }

        DocumentManifest manifest = loadDocument(userId, bookId, fileId, password, true);
        if (manifest.drmProtected()) {
            return new SearchResponse(query, false, manifest.notice(), 0, List.of());
        }
        int maxCh = maxChapter != null && maxChapter >= 0 ? Math.min(maxChapter, manifest.chapters().size() - 1) : manifest.chapters().size() - 1;
        for (int i = 0; i <= maxCh && i < manifest.chapters().size(); i++) {
            ChapterContent ch = manifest.chapters().get(i);
            String lower = ch.plainText().toLowerCase(Locale.ROOT);
            int idx = lower.indexOf(needle);
            if (idx >= 0) {
                int count = countOccurrences(lower, needle);
                totalMatches += count;
                matches.add(new SearchMatch(
                        ch.index(),
                        ch.title(),
                        ch.index() + 1,
                        "epubcfi(/6/" + ((ch.index() + 1) * 2) + "!/4/1:" + idx + ")",
                        buildSnippet(ch.plainText(), idx, needle.length()),
                        count
                ));
                if (matches.size() >= 80) break;
            }
        }
        return new SearchResponse(query, true, null, totalMatches, matches);
    }

    /**
     * Returns bounded plain text up to the user's current chapter or page for spoiler-safe AI assistance.
     */
    public String extractSpoilerSafeContext(
            UUID userId, UUID bookId, UUID fileId,
            Integer boundaryChapter, Integer boundaryPage, boolean allowSpoilers, String password) {
        if (fileId == null) return "";
        DocumentManifest manifest = loadDocument(userId, bookId, fileId, password, true);
        if (manifest.drmProtected() || manifest.passwordRequired()) return "";
        StringBuilder sb = new StringBuilder();
        if ("PDF".equals(manifest.format())) {
            BookFile file = getOwnedFile(fileId, bookId);
            Path temp = copyToTemp(file, "pdf");
            try (PDDocument doc = password != null && !password.isEmpty()
                    ? Loader.loadPDF(temp.toFile(), password)
                    : Loader.loadPDF(temp.toFile())) {
                int limit = allowSpoilers ? doc.getNumberOfPages() : Math.min(doc.getNumberOfPages(), Math.max(1, boundaryPage != null ? boundaryPage : 1));
                int start = Math.max(1, limit - 12);
                PDFTextStripper stripper = new PDFTextStripper();
                stripper.setStartPage(start);
                stripper.setEndPage(limit);
                sb.append(Objects.requireNonNullElse(stripper.getText(doc), ""));
            } catch (Exception ignored) {
            } finally {
                deleteQuietly(temp);
            }
        } else {
            int maxCh = allowSpoilers
                    ? manifest.chapters().size() - 1
                    : Math.min(manifest.chapters().size() - 1, Math.max(0, boundaryChapter != null ? boundaryChapter : 0));
            int start = Math.max(0, maxCh - 3);
            for (int i = start; i <= maxCh && i < manifest.chapters().size(); i++) {
                ChapterContent ch = manifest.chapters().get(i);
                sb.append("### ").append(ch.title()).append("\n");
                String txt = ch.plainText();
                sb.append(txt.length() > 6000 ? txt.substring(0, 6000) : txt).append("\n\n");
            }
        }
        String res = sb.toString().trim();
        return res.length() > 14000 ? res.substring(res.length() - 14000) : res;
    }

    private static class EpubParsed {
        String title;
        String author;
        String publisher;
        String publicationDate;
        String isbn;
        String language;
        boolean rtl;
        boolean fixedLayout;
        int totalWords;
        List<TocItem> toc = new ArrayList<>();
        List<ChapterContent> chapters = new ArrayList<>();
    }

    private EpubParsed parseEpub(ZipFile zip, String fallbackTitle, boolean includeContent) throws Exception {
        EpubParsed out = new EpubParsed();
        String opfPath = findOpfPath(zip);
        if (opfPath == null) opfPath = findAnyOpfEntry(zip);
        if (opfPath == null) {
            out.title = fallbackTitle;
            return out;
        }
        ZipEntry opfEntry = zip.getEntry(opfPath);
        if (opfEntry == null) opfEntry = findZipEntryIgnoreCase(zip, opfPath);
        if (opfEntry == null) {
            out.title = fallbackTitle;
            return out;
        }
        Document opf;
        try (InputStream in = zip.getInputStream(opfEntry)) {
            opf = parseXml(in);
        }
        out.title = getTagValue(opf, "dc:title", "title");
        out.author = getTagValue(opf, "dc:creator", "creator");
        out.publisher = getTagValue(opf, "dc:publisher", "publisher");
        out.publicationDate = getTagValue(opf, "dc:date", "date");
        out.language = getTagValue(opf, "dc:language", "language");
        String identifier = getTagValue(opf, "dc:identifier", "identifier");
        if (identifier != null && (identifier.toLowerCase(Locale.ROOT).contains("isbn") || identifier.replaceAll("[^0-9X]", "").length() >= 10)) {
            out.isbn = identifier.replaceAll("(?i)urn:isbn:", "").trim();
        }
        NodeList metas = opf.getElementsByTagNameNS("*", "meta");
        for (int i = 0; i < metas.getLength(); i++) {
            Element m = (Element) metas.item(i);
            String prop = m.getAttribute("property");
            if ("rendition:layout".equalsIgnoreCase(prop) && "pre-paginated".equalsIgnoreCase(m.getTextContent().trim())) {
                out.fixedLayout = true;
            }
        }
        NodeList spines = opf.getElementsByTagNameNS("*", "spine");
        if (spines.getLength() > 0) {
            Element spine = (Element) spines.item(0);
            if ("rtl".equalsIgnoreCase(spine.getAttribute("page-progression-direction"))) {
                out.rtl = true;
            }
        }
        if (out.language != null && (out.language.startsWith("ar") || out.language.startsWith("he") || out.language.startsWith("fa") || out.language.startsWith("ur"))) {
            out.rtl = true;
        }

        Map<String, String> manifestHref = new LinkedHashMap<>();
        Map<String, String> manifestMedia = new LinkedHashMap<>();
        String navHref = null;
        String ncxHref = null;
        NodeList items = opf.getElementsByTagNameNS("*", "item");
        for (int i = 0; i < items.getLength(); i++) {
            Element item = (Element) items.item(i);
            String id = item.getAttribute("id");
            String href = item.getAttribute("href");
            String media = item.getAttribute("media-type");
            String props = item.getAttribute("properties");
            manifestHref.put(id, href);
            manifestMedia.put(id, media);
            if (props != null && Arrays.asList(props.split("\\s+")).contains("nav")) navHref = href;
            if ("application/x-dtbncx+xml".equalsIgnoreCase(media)) ncxHref = href;
        }

        List<String> spineHrefs = new ArrayList<>();
        NodeList itemrefs = opf.getElementsByTagNameNS("*", "itemref");
        for (int i = 0; i < itemrefs.getLength(); i++) {
            Element ref = (Element) itemrefs.item(i);
            String idref = ref.getAttribute("idref");
            String href = manifestHref.get(idref);
            if (href != null) spineHrefs.add(resolveRelativePath(opfPath, decodeUrl(href)));
        }
        if (spineHrefs.isEmpty()) {
            for (var e : manifestHref.entrySet()) {
                String m = manifestMedia.get(e.getKey());
                if (m != null && (m.contains("html") || m.contains("xml"))) {
                    spineHrefs.add(resolveRelativePath(opfPath, decodeUrl(e.getValue())));
                }
            }
        }

        Map<String, String> tocTitles = new LinkedHashMap<>();
        List<TocItem> parsedToc = parseToc(zip, opfPath, navHref, ncxHref, spineHrefs, tocTitles);

        int idx = 0;
        for (String fullHref : spineHrefs) {
            ZipEntry entry = zip.getEntry(fullHref);
            if (entry == null) entry = findZipEntryIgnoreCase(zip, fullHref);
            if (entry == null) continue;
            String rawHtml;
            try (InputStream in = zip.getInputStream(entry)) {
                byte[] bytes = in.readNBytes(2 * 1024 * 1024);
                rawHtml = new String(bytes, StandardCharsets.UTF_8);
            }
            boolean chapterRtl = out.rtl || rawHtml.toLowerCase(Locale.ROOT).contains("dir=\"rtl\"") || rawHtml.toLowerCase(Locale.ROOT).contains("dir='rtl'");
            String body = extractBody(rawHtml);
            String plain = htmlToPlainText(body);
            int words = countWords(plain);
            out.totalWords += words;
            String chapterTitle = tocTitles.getOrDefault(fullHref, extractTitleFromHtml(rawHtml, idx + 1));
            if (includeContent) {
                String sanitizedHtml = inlineEpubImages(zip, fullHref, sanitizeHtml(body));
                out.chapters.add(new ChapterContent(idx, "ch-" + idx, chapterTitle, fullHref, sanitizedHtml, plain, words, chapterRtl));
            } else {
                out.chapters.add(new ChapterContent(idx, "ch-" + idx, chapterTitle, fullHref, "", "", words, chapterRtl));
            }
            idx++;
        }

        if (parsedToc.isEmpty()) {
            for (ChapterContent ch : out.chapters) {
                out.toc.add(new TocItem(ch.title(), ch.href(), ch.index(), 0, 1));
            }
        } else {
            out.toc.addAll(parsedToc);
        }
        return out;
    }

    private List<TocItem> parseToc(
            ZipFile zip, String opfPath, String navHref, String ncxHref,
            List<String> spineHrefs, Map<String, String> titleByHref) {
        List<TocItem> toc = new ArrayList<>();
        try {
            if (navHref != null) {
                String navPath = resolveRelativePath(opfPath, decodeUrl(navHref));
                ZipEntry e = zip.getEntry(navPath);
                if (e != null) {
                    try (InputStream in = zip.getInputStream(e)) {
                        Document doc = parseXml(in);
                        NodeList navs = doc.getElementsByTagNameNS("*", "nav");
                        for (int i = 0; i < navs.getLength(); i++) {
                            Element nav = (Element) navs.item(i);
                            String type = nav.getAttributeNS("http://www.idpf.org/2007/ops", "type");
                            if (type != null && !type.isBlank() && !type.contains("toc")) continue;
                            NodeList links = nav.getElementsByTagNameNS("*", "a");
                            for (int j = 0; j < links.getLength(); j++) {
                                Element a = (Element) links.item(j);
                                String label = a.getTextContent().replaceAll("\\s+", " ").trim();
                                String href = a.getAttribute("href");
                                if (label.isEmpty() || href.isEmpty()) continue;
                                String cleanHref = href.contains("#") ? href.substring(0, href.indexOf('#')) : href;
                                String resolved = resolveRelativePath(navPath, decodeUrl(cleanHref));
                                int chIdx = findChapterIndex(spineHrefs, resolved);
                                titleByHref.putIfAbsent(resolved, label);
                                toc.add(new TocItem(label, resolved, Math.max(0, chIdx), 0, 1));
                            }
                            if (!toc.isEmpty()) return toc;
                        }
                    }
                }
            }
            if (ncxHref != null) {
                String ncxPath = resolveRelativePath(opfPath, decodeUrl(ncxHref));
                ZipEntry e = zip.getEntry(ncxPath);
                if (e != null) {
                    try (InputStream in = zip.getInputStream(e)) {
                        Document doc = parseXml(in);
                        NodeList points = doc.getElementsByTagNameNS("*", "navPoint");
                        for (int i = 0; i < points.getLength(); i++) {
                            Element np = (Element) points.item(i);
                            NodeList texts = np.getElementsByTagNameNS("*", "text");
                            NodeList contents = np.getElementsByTagNameNS("*", "content");
                            if (texts.getLength() == 0 || contents.getLength() == 0) continue;
                            String label = texts.item(0).getTextContent().replaceAll("\\s+", " ").trim();
                            String src = ((Element) contents.item(0)).getAttribute("src");
                            if (label.isEmpty() || src.isEmpty()) continue;
                            String cleanHref = src.contains("#") ? src.substring(0, src.indexOf('#')) : src;
                            String resolved = resolveRelativePath(ncxPath, decodeUrl(cleanHref));
                            int chIdx = findChapterIndex(spineHrefs, resolved);
                            titleByHref.putIfAbsent(resolved, label);
                            toc.add(new TocItem(label, resolved, Math.max(0, chIdx), 0, 1));
                        }
                    }
                }
            }
        } catch (Exception ignored) {}
        return toc;
    }

    private int findChapterIndex(List<String> spineHrefs, String target) {
        for (int i = 0; i < spineHrefs.size(); i++) {
            if (spineHrefs.get(i).equalsIgnoreCase(target)) return i;
        }
        return 0;
    }

    private String inlineEpubImages(ZipFile zip, String chapterPath, String html) {
        Matcher m = IMG_SRC_PATTERN.matcher(html);
        StringBuffer sb = new StringBuffer();
        int embedded = 0;
        while (m.find() && embedded < 30) {
            String before = m.group(1);
            String src = m.group(2);
            String after = m.group(3);
            if (src.startsWith("data:") || src.startsWith("http")) {
                m.appendReplacement(sb, Matcher.quoteReplacement(m.group(0)));
                continue;
            }
            String imgPath = resolveRelativePath(chapterPath, decodeUrl(src));
            ZipEntry entry = zip.getEntry(imgPath);
            if (entry == null) entry = findZipEntryIgnoreCase(zip, imgPath);
            if (entry != null && entry.getSize() > 0 && entry.getSize() <= 1500000) {
                try (InputStream in = zip.getInputStream(entry)) {
                    byte[] bytes = in.readNBytes(1500000);
                    String mime = imgPath.toLowerCase(Locale.ROOT).endsWith(".png") ? "image/png"
                            : imgPath.toLowerCase(Locale.ROOT).endsWith(".webp") ? "image/webp"
                            : imgPath.toLowerCase(Locale.ROOT).endsWith(".svg") ? "image/svg+xml"
                            : "image/jpeg";
                    String dataUri = "data:" + mime + ";base64," + Base64.getEncoder().encodeToString(bytes);
                    embedded++;
                    m.appendReplacement(sb, Matcher.quoteReplacement("<img" + before + "src=\"" + dataUri + "\"" + after + ">"));
                    continue;
                } catch (Exception ignored) {}
            }
            m.appendReplacement(sb, Matcher.quoteReplacement(m.group(0)));
        }
        m.appendTail(sb);
        return sb.toString();
    }

    private boolean hasContentDrm(ZipFile zip) {
        if (zip.getEntry("META-INF/rights.xml") != null) return true;
        ZipEntry enc = zip.getEntry("META-INF/encryption.xml");
        if (enc == null) return false;
        try (InputStream in = zip.getInputStream(enc)) {
            String xml = new String(in.readNBytes(256 * 1024), StandardCharsets.UTF_8).toLowerCase(Locale.ROOT);
            // Allow IDPF / Adobe font obfuscation if only font files are obfuscated; reject content DRM
            if (xml.contains("http://www.idpf.org/2008/embedding") && !xml.contains(".xhtml") && !xml.contains(".html") && !xml.contains(".xml")) {
                return false;
            }
            return xml.contains("encrypteddata") && !xml.contains("http://www.idpf.org/2008/embedding");
        } catch (Exception e) {
            return true;
        }
    }

    private List<TocItem> extractPdfOutline(PDDocument doc) {
        List<TocItem> out = new ArrayList<>();
        try {
            PDDocumentOutline outline = doc.getDocumentCatalog().getDocumentOutline();
            if (outline == null) return out;
            collectOutlineItems(doc, outline.getFirstChild(), 1, out);
        } catch (Exception ignored) {}
        return out;
    }

    private void collectOutlineItems(PDDocument doc, PDOutlineItem item, int level, List<TocItem> out) throws IOException {
        PDOutlineItem cur = item;
        int guard = 0;
        while (cur != null && guard++ < 500) {
            PDPage page = cur.findDestinationPage(doc);
            int pageIdx = page != null ? doc.getPages().indexOf(page) + 1 : 1;
            if (cur.getTitle() != null && !cur.getTitle().isBlank()) {
                out.add(new TocItem(cur.getTitle().trim(), "page=" + pageIdx, Math.max(0, pageIdx - 1), pageIdx, level));
            }
            if (cur.getFirstChild() != null && level < 4) {
                collectOutlineItems(doc, cur.getFirstChild(), level + 1, out);
            }
            cur = cur.getNextSibling();
        }
    }

    private boolean checkPdfHasText(PDDocument doc) {
        try {
            PDFTextStripper stripper = new PDFTextStripper();
            int sampleEnd = Math.min(doc.getNumberOfPages(), 5);
            stripper.setStartPage(1);
            stripper.setEndPage(sampleEnd);
            String text = stripper.getText(doc);
            return text != null && text.trim().length() > 15;
        } catch (Exception e) {
            return false;
        }
    }

    private List<ChapterContent> splitPlainTextChapters(String raw, String fallbackTitle) {
        String[] blocks = raw.split("\\n\\s*\\n+");
        List<ChapterContent> chapters = new ArrayList<>();
        StringBuilder current = new StringBuilder();
        int idx = 0;
        for (String p : blocks) {
            String trimmed = p.trim();
            if (trimmed.isEmpty()) continue;
            if (current.length() + trimmed.length() > 12000 && current.length() > 1500) {
                String txt = current.toString();
                chapters.add(new ChapterContent(idx, "ch-" + idx, (fallbackTitle != null ? fallbackTitle : "Section") + " · Part " + (idx + 1), "section-" + idx, plainTextToHtml(txt), txt, countWords(txt), false));
                idx++;
                current = new StringBuilder();
            }
            if (current.length() > 0) current.append("\n\n");
            current.append(trimmed);
        }
        if (current.length() > 0 || chapters.isEmpty()) {
            String txt = current.toString();
            chapters.add(new ChapterContent(idx, "ch-" + idx, (fallbackTitle != null ? fallbackTitle : "Document") + (chapters.isEmpty() ? "" : " · Part " + (idx + 1)), "section-" + idx, plainTextToHtml(txt), txt, countWords(txt), false));
        }
        return chapters;
    }

    private String plainTextToHtml(String txt) {
        String[] paras = txt.split("\\n\\n+");
        StringBuilder sb = new StringBuilder();
        for (String p : paras) {
            sb.append("<p>").append(escapeHtml(p).replace("\n", "<br/>")).append("</p>");
        }
        return sb.toString();
    }

    private static String escapeHtml(String s) {
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;");
    }

    private Path copyToTemp(BookFile file, String ext) {
        Resource resource;
        try {
            resource = storageService.load(file.getStorageKey());
        } catch (IOException e) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Stored ebook file not found. Please restore or reattach the file.");
        }
        try {
            Path temp = Files.createTempFile("booklynn-read-", "." + ext);
            try (InputStream in = resource.getInputStream()) {
                Files.copy(in, temp, StandardCopyOption.REPLACE_EXISTING);
            }
            return temp;
        } catch (IOException e) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Could not prepare ebook for reading.");
        }
    }

    private Book getOwnedBook(UUID bookId, UUID userId) {
        return bookRepository.findByIdAndCreatedBy_Id(bookId, userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found"));
    }

    private BookFile getOwnedFile(UUID fileId, UUID bookId) {
        return fileRepository.findByIdAndBook_Id(fileId, bookId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Book file not found"));
    }

    private static void deleteQuietly(Path p) {
        if (p != null) {
            try { Files.deleteIfExists(p); } catch (IOException ignored) {}
        }
    }

    private static String extractBody(String html) {
        Matcher m = BODY_PATTERN.matcher(html);
        if (m.find()) return m.group(1);
        return html;
    }

    private static String sanitizeHtml(String html) {
        return html
                .replaceAll("(?is)<script[^>]*>.*?</script>", "")
                .replaceAll("(?is)<style[^>]*>.*?</style>", "")
                .replaceAll("(?i)\\son[a-z]+\\s*=\\s*[\"'][^\"']*[\"']", "");
    }

    private static String htmlToPlainText(String html) {
        String withBreaks = html
                .replaceAll("(?i)<br\\s*/?>", "\n")
                .replaceAll("(?i)</(p|div|h1|h2|h3|h4|h5|h6|li|tr|blockquote)>", "\n\n")
                .replaceAll("(?is)<[^>]+>", " ");
        return decodeHtmlEntities(withBreaks)
                .replaceAll("[ \\t]+", " ")
                .replaceAll(" ?\\n ?", "\n")
                .replaceAll("\\n{3,}", "\n\n")
                .trim();
    }

    private static String decodeHtmlEntities(String s) {
        return s.replace("&nbsp;", " ")
                .replace("&amp;", "&")
                .replace("&lt;", "<")
                .replace("&gt;", ">")
                .replace("&quot;", "\"")
                .replace("&#39;", "'")
                .replace("&apos;", "'")
                .replace("&mdash;", "—")
                .replace("&ndash;", "–")
                .replace("&hellip;", "…")
                .replace("&ldquo;", "“")
                .replace("&rdquo;", "”")
                .replace("&lsquo;", "‘")
                .replace("&rsquo;", "’");
    }

    private static String extractTitleFromHtml(String html, int num) {
        Matcher h = HEADING_PATTERN.matcher(html);
        if (h.find()) {
            String t = htmlToPlainText(h.group(1)).trim();
            if (!t.isEmpty() && t.length() <= 120) return t;
        }
        Matcher m = TITLE_TAG_PATTERN.matcher(html);
        if (m.find()) {
            String t = htmlToPlainText(m.group(1)).trim();
            if (!t.isEmpty() && t.length() <= 120) return t;
        }
        return "Chapter " + num;
    }

    private static int countWords(String text) {
        if (text == null || text.isBlank()) return 0;
        return text.trim().split("\\s+").length;
    }

    private static int countOccurrences(String haystack, String needle) {
        int count = 0, from = 0;
        while ((from = haystack.indexOf(needle, from)) != -1) {
            count++;
            from += needle.length();
        }
        return count;
    }

    private static String buildSnippet(String text, int idx, int len) {
        int start = Math.max(0, idx - 60);
        int end = Math.min(text.length(), idx + len + 90);
        String prefix = start > 0 ? "…" : "";
        String suffix = end < text.length() ? "…" : "";
        return prefix + text.substring(start, end).replaceAll("\\s+", " ").trim() + suffix;
    }

    private String findOpfPath(ZipFile zip) {
        ZipEntry entry = zip.getEntry("META-INF/container.xml");
        if (entry == null) entry = findZipEntryIgnoreCase(zip, "META-INF/container.xml");
        if (entry == null) return null;
        try (InputStream in = zip.getInputStream(entry)) {
            String xml = new String(in.readNBytes(256 * 1024), StandardCharsets.UTF_8);
            Matcher m = ROOTFILE_PATTERN.matcher(xml);
            if (m.find()) return m.group(1).trim();
        } catch (Exception ignored) {}
        return null;
    }

    private String findAnyOpfEntry(ZipFile zip) {
        Enumeration<? extends ZipEntry> entries = zip.entries();
        while (entries.hasMoreElements()) {
            ZipEntry e = entries.nextElement();
            if (e.getName().toLowerCase(Locale.ROOT).endsWith(".opf")) return e.getName();
        }
        return null;
    }

    private ZipEntry findZipEntryIgnoreCase(ZipFile zip, String path) {
        String clean = path.replace('\\', '/');
        Enumeration<? extends ZipEntry> entries = zip.entries();
        while (entries.hasMoreElements()) {
            ZipEntry e = entries.nextElement();
            if (e.getName().equalsIgnoreCase(clean)) return e;
        }
        return null;
    }

    private Document parseXml(InputStream in) throws Exception {
        DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
        factory.setNamespaceAware(true);
        factory.setValidating(false);
        factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", false);
        factory.setFeature("http://xml.org/sax/features/external-general-entities", false);
        factory.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
        DocumentBuilder builder = factory.newDocumentBuilder();
        return builder.parse(in);
    }

    private String getTagValue(Document doc, String... tags) {
        for (String tag : tags) {
            NodeList nodes = doc.getElementsByTagName(tag);
            if (nodes != null && nodes.getLength() > 0) {
                String val = nodes.item(0).getTextContent();
                if (val != null && !val.isBlank()) return val.trim();
            }
        }
        return null;
    }

    private String resolveRelativePath(String basePath, String relativePath) {
        if (relativePath == null) return "";
        if (relativePath.startsWith("/")) relativePath = relativePath.substring(1);
        int slash = basePath != null ? basePath.lastIndexOf('/') : -1;
        String combined = slash >= 0 ? basePath.substring(0, slash + 1) + relativePath : relativePath;
        List<String> segs = new ArrayList<>();
        for (String p : combined.replace('\\', '/').split("/")) {
            if (p.isEmpty() || ".".equals(p)) continue;
            if ("..".equals(p)) {
                if (!segs.isEmpty()) segs.remove(segs.size() - 1);
            } else segs.add(p);
        }
        return String.join("/", segs);
    }

    private static String decodeUrl(String s) {
        try {
            return URLDecoder.decode(s, StandardCharsets.UTF_8);
        } catch (Exception e) {
            return s;
        }
    }

    private static String stripExt(String name) {
        int dot = name.lastIndexOf('.');
        return (dot > 0 ? name.substring(0, dot) : name).replace('_', ' ').replace('-', ' ').trim();
    }

    private static String trimToNull(String v) {
        return v == null || v.isBlank() ? null : v.trim();
    }

    private static String firstNonBlank(String a, String b, String fallback) {
        if (a != null && !a.isBlank()) return a.trim();
        if (b != null && !b.isBlank()) return b.trim();
        return fallback;
    }
}
