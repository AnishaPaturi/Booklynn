package com.readingsanctuary.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;

import com.readingsanctuary.api.ai.AiGatewayService;
import com.readingsanctuary.api.book.service.BookUploadService;
import com.readingsanctuary.api.book.service.ChunkedBookUploadService;
import com.readingsanctuary.api.storage.db.DomainDatabaseRouter;
import com.readingsanctuary.api.text.service.DocumentTextExtractionService;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

class DomainRouterAndAiGatewayTest {

    @Test
    void fallbackDoesNotClaimSeventeenLiveDatabases() {
        var router = new DomainDatabaseRouter(false,"jdbc:postgresql://localhost/test","","",mock(JdbcTemplate.class));
        try {
            var snapshot = router.healthSnapshot();
            assertThat(snapshot).containsEntry("healthyDomains",0)
                .containsEntry("matchedDatabases",0).containsEntry("matchedDatabaseBytes",0L);
            assertThat(router.healthSnapshot()).isSameAs(snapshot);
        } finally {
            router.shutdown();
        }
    }

    @Test
    void domainRouterResolvesAll17NeonDatabases() {
        var router = new DomainDatabaseRouter(
                true,
                "jdbc:postgresql://ep-demo.neon.tech:5432/neondb?sslmode=require",
                "user",
                "pass",
                mock(JdbcTemplate.class)
        );
        assertThat(DomainDatabaseRouter.DOMAIN_KEYS).hasSize(17);
        for (String key : DomainDatabaseRouter.DOMAIN_KEYS) {
            String resolved = router.resolveJdbcUrl(key);
            assertThat(resolved).contains("/booklynn_" + key + "?sslmode=require");
        }
        router.shutdown();
    }

    @Test
    void epubExtractionBypassesTikaFontboxCrashWithEmbeddedTtf(@TempDir Path tempDir) throws Exception {
        Path epub = tempDir.resolve("font-embedded.epub");
        try (ZipOutputStream zos = new ZipOutputStream(Files.newOutputStream(epub))) {
            zos.putNextEntry(new ZipEntry("META-INF/container.xml"));
            zos.write("""
                <?xml version="1.0"?>
                <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
                  <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
                </container>
                """.getBytes(StandardCharsets.UTF_8));
            zos.closeEntry();

            zos.putNextEntry(new ZipEntry("OEBPS/content.opf"));
            zos.write("""
                <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
                  <manifest>
                    <item id="ch1" href="chapter1.xhtml" media-type="application/xhtml+xml"/>
                    <item id="font1" href="fonts/serif.ttf" media-type="font/ttf"/>
                  </manifest>
                  <spine><itemref idref="ch1"/></spine>
                </package>
                """.getBytes(StandardCharsets.UTF_8));
            zos.closeEntry();

            zos.putNextEntry(new ZipEntry("OEBPS/fonts/serif.ttf"));
            zos.write(new byte[]{0, 1, 0, 0, 12, 34, 56, 78});
            zos.closeEntry();

            zos.putNextEntry(new ZipEntry("OEBPS/chapter1.xhtml"));
            zos.write("<html><body><h1>Chapter One</h1><p>She opened the book &amp; began to read.</p></body></html>"
                    .getBytes(StandardCharsets.UTF_8));
            zos.closeEntry();
        }

        var extractor = new DocumentTextExtractionService(null, null, null);
        String text = extractor.extractEpubPlainTextFromFile(epub);
        assertThat(text).contains("Chapter One").contains("She opened the book & began to read.");
    }

    @Test
    void realTestBookEpubExtractsCleanlyIfPresent() throws Exception {
        Path realEpub = Path.of("C:/Users/anish/Downloads/TestBooks/1 Monstrous Serpent - E.V. Olsen.epub");
        if (!Files.exists(realEpub)) {
            return;
        }
        var extractor = new DocumentTextExtractionService(null, null, null);
        String text = extractor.extractEpubPlainTextFromFile(realEpub);
        assertThat(text.length()).isGreaterThan(500);
    }

    @Test
    void chunkedUploadSupportsStatusInspectionAndLargeSizes() throws Exception {
        var service = new ChunkedBookUploadService(mock(BookUploadService.class));
        UUID user = UUID.randomUUID();
        long size964Mb = 964L * 1024 * 1024;
        var started = service.start(user, "audiobook.m4b", size964Mb);
        service.append(user, started.uploadId(), 0L, new MockMultipartFile("file", new byte[]{1, 2, 3, 4}));
        var status = service.status(user, started.uploadId());
        assertThat(status.totalSize()).isEqualTo(size964Mb);
        assertThat(status.receivedBytes()).isEqualTo(4L);
        service.cancel(user, started.uploadId());
    }

    @Test
    void elevenLabsAlignmentAndFigurineHeuristicWorkDeterministically() throws Exception {
        ObjectMapper mapper = new ObjectMapper();
        JsonNode alignment = mapper.readTree("""
            {
              "characters": ["S","h","e"," ","r","e","a","d"],
              "character_start_times_seconds": [0.0,0.05,0.1,0.15,0.2,0.25,0.3,0.35],
              "character_end_times_seconds":   [0.05,0.1,0.15,0.2,0.25,0.3,0.35,0.45]
            }
            """);
        List<Map<String, Object>> words = AiGatewayService.extractWordTimingsFromAlignment("She read", alignment);
        assertThat(words).hasSize(2);
        assertThat(words.get(0).get("word")).isEqualTo("She");
        assertThat(words.get(1).get("word")).isEqualTo("read");

        var fig = AiGatewayService.parseFigurineHeuristic(
                "Place this figurine on the second shelf, sitting on the edge with both legs dangling and holding a book", 3);
        assertThat(fig.get("targetTierIndex")).isEqualTo(1);
        assertThat(fig.get("pose")).isEqualTo("DANGLING_LEGS");
        assertThat(fig.get("heldAccessory")).isEqualTo("open_book");
    }

    @Test
    void recommendBooksHandlesBlankQueryGracefully() {
        var gateway = new AiGatewayService(
                mock(com.readingsanctuary.api.phased.AiProviderService.class),
                mock(JdbcTemplate.class),
                mock(DomainDatabaseRouter.class),
                new ObjectMapper()
        );
        var res = gateway.recommendBooks(UUID.randomUUID(), "   ", "NATURAL", true, true, "ANY", List.of());
        assertThat(res.get("status")).isEqualTo("EMPTY");
        assertThat((List<?>) res.get("books")).isEmpty();
    }
}
