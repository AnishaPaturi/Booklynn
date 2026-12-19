package com.readingsanctuary.api.bookshelf.controller;

import java.awt.Color;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;

import javax.imageio.ImageIO;

import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

/**
 * Opt-in community catalogue for real book spine textures keyed by normalized ISBN.
 * Private jacket uploads in JacketController remain private unless a user explicitly
 * confirms sharing through this endpoint.
 */
@RestController
@RequestMapping("/api/v1/spines/shared")
public class SharedSpineController {

    private final JdbcTemplate db;

    @org.springframework.beans.factory.annotation.Value("${booklynn.storage.binary-uploads-enabled:false}")
    private boolean binaryUploadsEnabled;

    private void requireArtworkWritesEnabled() {
        if (!binaryUploadsEnabled) {
            throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.GONE, "Cloud artwork storage is disabled. Keep artwork on your device.");
        }
    }


    public SharedSpineController(JdbcTemplate db) {
        this.db = db;
    }

    public static String normalizeAndValidateIsbn(String raw) {
        if (raw == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "A valid ISBN-10 or ISBN-13 is required to share a spine.");
        }
        String cleaned = raw.replaceAll("[^0-9Xx]", "").toUpperCase(Locale.ROOT);
        if (isValidIsbn10(cleaned) || isValidIsbn13(cleaned)) {
            return cleaned;
        }
        throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid ISBN checksum or length; keep crop private or enter a valid ISBN-10/13.");
    }

    static boolean isValidIsbn10(String s) {
        if (s == null || s.length() != 10) return false;
        int sum = 0;
        for (int i = 0; i < 9; i++) {
            char ch = s.charAt(i);
            if (!Character.isDigit(ch)) return false;
            sum += (10 - i) * (ch - '0');
        }
        char last = s.charAt(9);
        int check = (last == 'X') ? 10 : (Character.isDigit(last) ? last - '0' : -1);
        if (check < 0) return false;
        sum += check;
        return sum % 11 == 0;
    }

    static boolean isValidIsbn13(String s) {
        if (s == null || s.length() != 13) return false;
        if (!s.startsWith("978") && !s.startsWith("979")) return false;
        int sum = 0;
        for (int i = 0; i < 13; i++) {
            char ch = s.charAt(i);
            if (!Character.isDigit(ch)) return false;
            int digit = ch - '0';
            sum += (i % 2 == 0) ? digit : digit * 3;
        }
        return sum % 10 == 0;
    }

    @GetMapping
    public List<Map<String, Object>> lookupByIsbn(@RequestParam String isbn) {
        String normalized = normalizeAndValidateIsbn(isbn);
        return db.queryForList("""
            SELECT id, isbn, title, author, width, height, verified_count, created_at
              FROM shared_edition_spines
             WHERE isbn = ? AND report_count < 3
             ORDER BY verified_count DESC, created_at DESC
             LIMIT 10
            """, normalized);
    }

    @GetMapping("/{id}/image")
    public ResponseEntity<byte[]> fetchSharedImage(@PathVariable UUID id) {
        byte[] bytes = db.query("""
            SELECT image_bytes
              FROM shared_edition_spines
             WHERE id = ? AND report_count < 3
            """, (rs, row) -> rs.getBytes(1), id).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND));
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .contentType(MediaType.IMAGE_JPEG)
                .body(bytes);
    }

    @PostMapping
    @Transactional
    public Map<String, Object> shareSpine(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam String isbn,
            @RequestParam(defaultValue = "false") boolean optInConfirmed,
            @RequestParam(required = false) String title,
            @RequestParam(required = false) String author,
            @RequestParam("file") MultipartFile file) throws Exception {
requireArtworkWritesEnabled();
        if (!optInConfirmed) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Explicit opt-in confirmation is required before sharing a spine publicly.");
        }
        UUID contributorId = UUID.fromString(jwt.getSubject());
        String normalizedIsbn = normalizeAndValidateIsbn(isbn);
        if (file == null || file.getSize() <= 0 || file.getSize() > 12_582_912) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT, "Spine image size out of range.");
        }

        byte[] normalizedJpeg;
        int outW;
        int outH;
        try (var input = file.getInputStream(); var stream = ImageIO.createImageInputStream(input)) {
            var readers = ImageIO.getImageReaders(stream);
            if (!readers.hasNext()) {
                throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT, "Unsupported spine image format.");
            }
            var reader = readers.next();
            try {
                String fmt = reader.getFormatName().toLowerCase(Locale.ROOT);
                if (!Set.of("jpeg", "png").contains(fmt)) {
                    throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT, "Only PNG or JPEG spine images are accepted.");
                }
                reader.setInput(stream, true, true);
                int w = reader.getWidth(0);
                int h = reader.getHeight(0);
                if ((long) w * h > 24_000_000L || h < 120 || w < 20) {
                    throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT, "Spine image dimensions out of range.");
                }
                double ratio = (double) w / h;
                if (ratio < 0.035 || ratio > 0.45) {
                    throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT, "Spine aspect ratio must be vertical.");
                }
                BufferedImage src = reader.read(0);
                outH = Math.min(h, 900);
                outW = Math.max(24, (int) Math.round(outH * ratio));
                var out = new BufferedImage(outW, outH, BufferedImage.TYPE_INT_RGB);
                var g = out.createGraphics();
                try {
                    g.setColor(Color.WHITE);
                    g.fillRect(0, 0, outW, outH);
                    g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BICUBIC);
                    g.drawImage(src, 0, 0, outW, outH, null);
                } finally {
                    g.dispose();
                }
                var buf = new ByteArrayOutputStream();
                ImageIO.write(out, "jpeg", buf);
                normalizedJpeg = buf.toByteArray();
                if (normalizedJpeg.length > 1_048_576) {
                    throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT, "Normalized spine exceeds 1MB.");
                }
            } finally {
                reader.dispose();
            }
        }

        String sha = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(normalizedJpeg));
        UUID id = UUID.randomUUID();
        String cleanTitle = title == null ? null : title.strip().substring(0, Math.min(title.strip().length(), 480));
        String cleanAuthor = author == null ? null : author.strip().substring(0, Math.min(author.strip().length(), 240));

        db.update("""
            INSERT INTO shared_edition_spines
                (id, isbn, title, author, contributor_id, image_sha256, image_bytes, width, height, verified_count)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
            ON CONFLICT (isbn, image_sha256)
            DO UPDATE SET verified_count = shared_edition_spines.verified_count + 1
            """, id, normalizedIsbn, cleanTitle, cleanAuthor, contributorId, sha, normalizedJpeg, outW, outH);

        UUID persistedId = db.queryForObject(
                "SELECT id FROM shared_edition_spines WHERE isbn = ? AND image_sha256 = ?",
                UUID.class, normalizedIsbn, sha);
        return Map.of(
                "id", Objects.requireNonNullElse(persistedId, id),
                "isbn", normalizedIsbn,
                "sha256", sha,
                "shared", true
        );
    }

    @PostMapping("/{id}/report")
    public Map<String, Object> reportMismatch(@PathVariable UUID id) {
        int updated = db.update("UPDATE shared_edition_spines SET report_count = report_count + 1 WHERE id = ?", id);
        if (updated == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        }
        return Map.of("reported", true);
    }
}
