package com.readingsanctuary.api.auth;

import com.readingsanctuary.api.user.repository.UserRepository;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/auth")
public class AccountRecoveryController {
    private final UserRepository users;
    private final PasswordEncoder passwords;
    private final SecureRandom random = new SecureRandom();

    public AccountRecoveryController(UserRepository users, PasswordEncoder passwords) {
        this.users = users;
        this.passwords = passwords;
    }

    public record CreateCode(@NotBlank @Size(max = 72) String password) {}
    public record Recover(
            @NotBlank @Pattern(regexp = "[A-Za-z0-9_-]{43}") String code,
            @NotBlank @Size(min = 8, max = 72) String password) {}

    @PostMapping("/recovery-code")
    @Transactional
    public ResponseEntity<Map<String, String>> create(
            @AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CreateCode request) {
        final var user = users.lockBookImports(UUID.fromString(jwt.getSubject())).orElse(null);
        final var password = request.password().strip();
        if (user == null || !user.isActive() || user.getPasswordHash() == null
                || password.getBytes(StandardCharsets.UTF_8).length > 72
                || !passwords.matches(password, user.getPasswordHash())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Enter your current Booklynn password.");
        }
        final byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        final String code = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        user.setRecoveryCodeHash(hash(code));
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(Map.of("code", code));
    }

    @PostMapping("/recover")
    @Transactional
    public ResponseEntity<Map<String, String>> recover(@Valid @RequestBody Recover request) {
        final var password = request.password().strip();
        if (password.length() < 8 || password.getBytes(StandardCharsets.UTF_8).length > 72) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Choose a password with at least 8 characters and at most 72 bytes.");
        }
        final var user = users.lockRecoveryCode(hash(request.code()))
                .filter(account -> account.isActive() && account.getPasswordHash() != null)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.BAD_REQUEST,
                        "Invalid or already used recovery code."));
        user.setPasswordHash(passwords.encode(password));
        user.setRecoveryCodeHash(null);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(Map.of("email", user.getEmail()));
    }

    private String hash(String code) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(code.getBytes(StandardCharsets.US_ASCII)));
        } catch (java.security.NoSuchAlgorithmException error) {
            throw new IllegalStateException(error);
        }
    }
}
