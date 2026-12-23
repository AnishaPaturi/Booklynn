package com.readingsanctuary.api.widget;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.OffsetDateTime;
import java.util.Base64;
import java.util.HexFormat;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
public class WidgetTokenService {

    private final JdbcTemplate db;
    private final SecureRandom random = new SecureRandom();

    public WidgetTokenService(JdbcTemplate db) {
        this.db = db;
    }

    public record IssuedToken(
        UUID id,
        String token,
        OffsetDateTime expiresAt
    ) {}

    public IssuedToken issue(UUID userId, String deviceName) {
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);

        String token = Base64.getUrlEncoder()
            .withoutPadding().encodeToString(bytes);

        UUID id = UUID.randomUUID();
        OffsetDateTime expiry = OffsetDateTime.now().plusDays(90);

        String name = deviceName == null || deviceName.isBlank()
            ? "Scriptable" : deviceName.trim();

        if (name.length() > 100) {
            name = name.substring(0, 100);
        }

        db.update("""
            INSERT INTO widget_access_tokens
                (id, user_id, token_hash, device_name, expires_at)
            VALUES (?, ?, ?, ?, ?)
            """, id, userId, hash(token), name, expiry);

        return new IssuedToken(id, token, expiry);
    }

    public UUID authenticate(String token) {
        if (token == null ||
            !token.matches("[A-Za-z0-9_-]{43}")) {
            throw unauthorized();
        }

        var users = db.query("""
            SELECT user_id
            FROM widget_access_tokens
            WHERE token_hash = ?
              AND revoked_at IS NULL
              AND expires_at > now()
            """,
            (rs, row) -> rs.getObject("user_id", UUID.class),
            hash(token));

        if (users.size() != 1) {
            throw unauthorized();
        }

        return users.get(0);
    }

    public void revoke(UUID userId, UUID tokenId) {
        db.update("""
            UPDATE widget_access_tokens
            SET revoked_at = now()
            WHERE id = ? AND user_id = ?
              AND revoked_at IS NULL
            """, tokenId, userId);
    }

    private String hash(String token) {
        try {
            return HexFormat.of().formatHex(
                MessageDigest.getInstance("SHA-256")
                    .digest(token.getBytes(StandardCharsets.UTF_8))
            );
        } catch (java.security.NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    private ResponseStatusException unauthorized() {
        return new ResponseStatusException(
            HttpStatus.UNAUTHORIZED,
            "Invalid or expired widget access token"
        );
    }
}
