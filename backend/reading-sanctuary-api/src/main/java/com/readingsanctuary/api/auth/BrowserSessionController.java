package com.readingsanctuary.api.auth;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import java.security.MessageDigest;
import java.nio.charset.StandardCharsets;
import java.util.HexFormat;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.security.oauth2.server.resource.web.DefaultBearerTokenResolver;
import org.springframework.security.oauth2.server.resource.web.BearerTokenResolver;

// Only the explicitly configured first-party origin may opt into cookie auth.
// The token fingerprint binds each request to the same browser login even
// if another tab replaces the cookie while an old form is still open.
@RestController
@RequestMapping("/api/v1/browser")
public class BrowserSessionController implements BearerTokenResolver {
    private final DefaultBearerTokenResolver bearer = new DefaultBearerTokenResolver();
    private final AuthService auth;
    private final String origin;
    private static final String COOKIE = "__Host-Booklynn";
    public BrowserSessionController(AuthService auth, @Value("${app.browser-origin:http://localhost:51481}") String origin) {
        this.auth = auth;
        this.origin = origin;
    }

    private String fingerprint(String token) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(token.getBytes(StandardCharsets.US_ASCII)));
        } catch (java.security.NoSuchAlgorithmException ex) { throw new IllegalStateException(ex); }
    }

    @Override
    public String resolve(HttpServletRequest request) {
        String header = bearer.resolve(request);
        if (header != null || !origin.equals(request.getHeader("Origin")) || request.getCookies() == null)
            return header;
        for (var cookie : request.getCookies()) {
            if (COOKIE.equals(cookie.getName()) &&
                    fingerprint(cookie.getValue()).equals(request.getHeader("X-Booklynn-Session")))
                return cookie.getValue();
        }
        return null;
    }

    private ResponseEntity<Map<String,String>> reply(String token, long seconds) {
        var cookie = ResponseCookie.from(COOKIE, token).secure(true).httpOnly(true)
            .sameSite("Strict").path("/").maxAge(seconds).build();
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
            .header(HttpHeaders.SET_COOKIE, cookie.toString())
            .body(Map.of("session",token.isEmpty()?"":fingerprint(token)));
    }

    @PostMapping("/login")
    public ResponseEntity<Map<String,String>> login(@RequestHeader("Origin") String from,
            @Valid @RequestBody LoginRequest credentials) {
        if (!origin.equals(from)) throw new ResponseStatusException(HttpStatus.FORBIDDEN);
        LoginResponse login = auth.login(credentials);
        return reply(login.accessToken(),login.expiresIn());
    }

    @PostMapping("/logout")
    public ResponseEntity<Map<String,String>> logout(@RequestHeader("Origin") String from,
            @RequestHeader("X-Booklynn-Session") String session,
            @CookieValue(name=COOKIE,required=false) String cookie) {
        if (!origin.equals(from)) throw new ResponseStatusException(HttpStatus.FORBIDDEN);
        if (cookie != null && !fingerprint(cookie).equals(session))
            throw new ResponseStatusException(HttpStatus.CONFLICT);
        return reply("",0);
    }
}
