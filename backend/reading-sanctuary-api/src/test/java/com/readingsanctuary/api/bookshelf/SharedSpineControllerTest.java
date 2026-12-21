package com.readingsanctuary.api.bookshelf;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.imageio.ImageIO;

import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.bookshelf.controller.SharedSpineController;

class SharedSpineControllerTest {

    private Jwt jwt(UUID userId) {
        return Jwt.withTokenValue("tok")
                .header("alg", "none")
                .subject(userId.toString())
                .build();
    }

    private byte[] verticalPngBytes() throws Exception {
        BufferedImage img = new BufferedImage(60, 320, BufferedImage.TYPE_INT_RGB);
        var g = img.createGraphics();
        g.setColor(new Color(90, 50, 150));
        g.fillRect(0, 0, 60, 320);
        g.dispose();
        var out = new ByteArrayOutputStream();
        ImageIO.write(img, "png", out);
        return out.toByteArray();
    }

    @Test
    void nativeStorageRejectsEvenOptedInUploadsBeforeReadingFiles() {
        var controller = new SharedSpineController(null);
        assertThatThrownBy(() -> controller.shareSpine(null, "9780140328721", true, null, null, null))
                .isInstanceOf(org.springframework.web.server.ResponseStatusException.class)
                .hasMessageContaining("410");
    }

    @Test
    void validatesIsbn10AndIsbn13Checksums() {
        assertThat(SharedSpineController.normalizeAndValidateIsbn("978-1-63557-556-9"))
                .isEqualTo("9781635575569");
        assertThat(SharedSpineController.normalizeAndValidateIsbn("0-306-40615-2"))
                .isEqualTo("0306406152");
        assertThat(SharedSpineController.normalizeAndValidateIsbn("0-439-42089-X"))
                .isEqualTo("043942089X");

        assertThatThrownBy(() -> SharedSpineController.normalizeAndValidateIsbn("978-1-63557-556-0"))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> SharedSpineController.normalizeAndValidateIsbn("not-an-isbn"))
                .isInstanceOf(ResponseStatusException.class);
    }

    @Test
    void rejectsShareWhenOptInNotExplicitlyConfirmed() throws Exception {
        JdbcTemplate db = mock(JdbcTemplate.class);
        var controller = new SharedSpineController(db);
        org.springframework.test.util.ReflectionTestUtils.setField(controller, "binaryUploadsEnabled", true);
        var file = new MockMultipartFile("file", "spine.png", "image/png", verticalPngBytes());

        assertThatThrownBy(() -> controller.shareSpine(
                jwt(UUID.randomUUID()),
                "9781635575569",
                false,
                "A Court of Thorns and Roses",
                "Sarah J. Maas",
                file))
                .isInstanceOf(ResponseStatusException.class);

        verify(db, never()).update(anyString(), (Object[]) any());
    }

    @Test
    void storesAndLooksUpOptInSharedSpineByNormalizedIsbn() throws Exception {
        JdbcTemplate db = mock(JdbcTemplate.class);
        UUID savedId = UUID.randomUUID();
        when(db.queryForObject(anyString(), any(Class.class), anyString(), anyString()))
                .thenReturn(savedId);
        when(db.queryForList(anyString(), anyString()))
                .thenReturn(List.of(Map.of("id", savedId, "isbn", "9781635575569", "verified_count", 1)));

        var controller = new SharedSpineController(db);
        org.springframework.test.util.ReflectionTestUtils.setField(controller, "binaryUploadsEnabled", true);
        var file = new MockMultipartFile("file", "spine.png", "image/png", verticalPngBytes());

        Map<String, Object> result = controller.shareSpine(
                jwt(UUID.randomUUID()),
                "978-1-63557-556-9",
                true,
                "A Court of Thorns and Roses",
                "Sarah J. Maas",
                file);

        assertThat(result).containsEntry("shared", true);
        assertThat(result).containsEntry("isbn", "9781635575569");
        assertThat(result).containsEntry("id", savedId);

        List<Map<String, Object>> lookup = controller.lookupByIsbn("978-1-63557-556-9");
        assertThat(lookup).hasSize(1);
        assertThat(lookup.getFirst()).containsEntry("id", savedId);
    }
}
