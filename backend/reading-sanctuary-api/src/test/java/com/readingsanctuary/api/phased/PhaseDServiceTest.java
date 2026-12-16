package com.readingsanctuary.api.phased;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.encryption.AccessPermission;
import org.apache.pdfbox.pdmodel.encryption.StandardProtectionPolicy;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.util.ReflectionTestUtils;

import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.bookfile.entity.BookFile;
import com.readingsanctuary.api.bookfile.repository.BookFileRepository;
import com.readingsanctuary.api.bookfile.service.LocalFileStorageService;

import tools.jackson.databind.ObjectMapper;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class PhaseDServiceTest {

    @Mock
    private BookRepository bookRepository;

    @Mock
    private BookFileRepository fileRepository;

    @Mock
    private LocalFileStorageService storageService;

    private byte[] buildTestEpub(boolean withDrm, int chapters) throws Exception {
        ByteArrayOutputStream baos = new ByteArrayOutputStream();
        try (ZipOutputStream zos = new ZipOutputStream(baos, StandardCharsets.UTF_8)) {
            zos.putNextEntry(new ZipEntry("mimetype"));
            zos.write("application/epub+zip".getBytes(StandardCharsets.US_ASCII));
            zos.closeEntry();

            zos.putNextEntry(new ZipEntry("META-INF/container.xml"));
            zos.write("""
                <?xml version="1.0"?>
                <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
                  <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
                </container>
                """.getBytes(StandardCharsets.UTF_8));
            zos.closeEntry();

            if (withDrm) {
                zos.putNextEntry(new ZipEntry("META-INF/rights.xml"));
                zos.write("<rights/>".getBytes(StandardCharsets.UTF_8));
                zos.closeEntry();
            }

            StringBuilder manifest = new StringBuilder();
            StringBuilder spine = new StringBuilder();
            for (int i = 1; i <= chapters; i++) {
                manifest.append("<item id=\"ch").append(i).append("\" href=\"ch").append(i)
                        .append(".xhtml\" media-type=\"application/xhtml+xml\"/>\n");
                spine.append("<itemref idref=\"ch").append(i).append("\"/>\n");
            }

            zos.putNextEntry(new ZipEntry("OEBPS/content.opf"));
            String opf = """
                <?xml version="1.0" encoding="utf-8"?>
                <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
                  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
                    <dc:title>Booklynn Chronicles</dc:title>
                    <dc:creator>Ada Archivist</dc:creator>
                    <dc:language>en</dc:language>
                  </metadata>
                  <manifest>
                """ + manifest + """
                  </manifest>
                  <spine>
                """ + spine + """
                  </spine>
                </package>
                """;
            zos.write(opf.getBytes(StandardCharsets.UTF_8));
            zos.closeEntry();

            for (int i = 1; i <= chapters; i++) {
                zos.putNextEntry(new ZipEntry("OEBPS/ch" + i + ".xhtml"));
                String marker = i == 11 ? "SECRET_CH11_TWIST_VILLAINS_IDENTITY" : "safe chapter passage " + i;
                String html = "<html><head><title>Chapter " + i + "</title></head><body><h1>Chapter " + i
                        + "</h1><p>Content for chapter " + i + ": " + marker + ".</p></body></html>";
                zos.write(html.getBytes(StandardCharsets.UTF_8));
                zos.closeEntry();
            }
        }
        return baos.toByteArray();
    }

    private byte[] buildTestPdf(String text, String password) throws Exception {
        try (PDDocument doc = new PDDocument()) {
            PDPage page = new PDPage();
            doc.addPage(page);
            try (PDPageContentStream cs = new PDPageContentStream(doc, page)) {
                cs.beginText();
                cs.setFont(new PDType1Font(Standard14Fonts.FontName.HELVETICA), 12);
                cs.newLineAtOffset(50, 700);
                cs.showText(text);
                cs.endText();
            }
            if (password != null) {
                AccessPermission ap = new AccessPermission();
                StandardProtectionPolicy spp = new StandardProtectionPolicy(password, password, ap);
                doc.protect(spp);
            }
            ByteArrayOutputStream baos = new ByteArrayOutputStream();
            doc.save(baos);
            return baos.toByteArray();
        }
    }

    @Test
    void inspectAndSpoilerBoundary_enforceEpubAndPdfRules() throws Exception {
        EbookReaderService service = new EbookReaderService(bookRepository, fileRepository, storageService, List.of());

        byte[] epubBytes = buildTestEpub(false, 12);
        var inspectOk = service.inspectUpload(new MockMultipartFile("file", "chronicles.epub", "application/epub+zip", epubBytes), null);
        assertThat(inspectOk.supported()).isTrue();
        assertThat(inspectOk.drmProtected()).isFalse();
        assertThat(inspectOk.title()).isEqualTo("Booklynn Chronicles");
        assertThat(inspectOk.author()).isEqualTo("Ada Archivist");

        byte[] drmBytes = buildTestEpub(true, 2);
        var inspectDrm = service.inspectUpload(new MockMultipartFile("file", "locked.epub", "application/epub+zip", drmBytes), null);
        assertThat(inspectDrm.supported()).isFalse();
        assertThat(inspectDrm.drmProtected()).isTrue();

        var inspectUnsupported = service.inspectUpload(new MockMultipartFile("file", "notes.bin", "application/octet-stream", "abc".getBytes()), null);
        assertThat(inspectUnsupported.supported()).isFalse();

        byte[] pdfPwdBytes = buildTestPdf("Secret parchment letter", "archivist123");
        var inspectLockedPdf = service.inspectUpload(new MockMultipartFile("file", "sealed.pdf", "application/pdf", pdfPwdBytes), null);
        assertThat(inspectLockedPdf.supported()).isTrue();
        assertThat(inspectLockedPdf.passwordRequired()).isTrue();

        var inspectUnlockedPdf = service.inspectUpload(new MockMultipartFile("file", "sealed.pdf", "application/pdf", pdfPwdBytes), "archivist123");
        assertThat(inspectUnlockedPdf.supported()).isTrue();
        assertThat(inspectUnlockedPdf.passwordRequired()).isFalse();

        UUID userId = UUID.randomUUID();
        UUID bookId = UUID.randomUUID();
        UUID fileId = UUID.randomUUID();
        Book book = new Book();
        ReflectionTestUtils.setField(book, "id", bookId);
        BookFile bf = new BookFile();
        ReflectionTestUtils.setField(bf, "id", fileId);
        bf.setBook(book);
        bf.setFileFormat("EPUB");
        bf.setStorageKey("books/test.epub");

        when(bookRepository.findByIdAndCreatedBy_Id(bookId, userId)).thenReturn(Optional.of(book));
        when(fileRepository.findByIdAndBook_Id(fileId, bookId)).thenReturn(Optional.of(bf));
        when(storageService.load("books/test.epub")).thenAnswer(inv -> new ByteArrayResource(epubBytes));

        String ch10Context = service.extractSpoilerSafeContext(userId, bookId, fileId, 9, null, false, null);
        assertThat(ch10Context).contains("Chapter 10");
        assertThat(ch10Context).doesNotContain("SECRET_CH11_TWIST_VILLAINS_IDENTITY");

        String unlockedContext = service.extractSpoilerSafeContext(userId, bookId, fileId, 9, null, true, null);
        assertThat(unlockedContext).contains("SECRET_CH11_TWIST_VILLAINS_IDENTITY");
    }

    @Test
    void aiProvider_returnsHonestUnavailableWhenUnconfigured() {
        AiProviderService ai = new AiProviderService(new ObjectMapper());
        if (!ai.isConfigured()) {
            var res = ai.chatJson(UUID.randomUUID(), "sys", "Summarize chapter 1", 200, 1000);
            assertThat(res.status()).isEqualTo("PROVIDER_UNAVAILABLE");
            assertThat(res.content()).isNull();
            assertThat(res.error()).isNotBlank();
        }
    }
}
