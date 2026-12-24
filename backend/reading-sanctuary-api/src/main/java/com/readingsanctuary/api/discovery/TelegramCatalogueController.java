package com.readingsanctuary.api.discovery;

import java.util.List;
import java.util.Map;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

@RestController
@RequestMapping("/api/v1/discovery/catalogue")
@ConditionalOnProperty(name = "booklynn.telegram.catalogue.enabled", havingValue = "true")
public class TelegramCatalogueController {
    private final JdbcTemplate jdbc;
    private final boolean showTestFixture;

    public TelegramCatalogueController(
            @Value("${booklynn.db.catalogue.url}") String url,
            @Value("${booklynn.db.catalogue.username}") String username,
            @Value("${booklynn.db.catalogue.password}") String password,
            @Value("${booklynn.telegram.catalogue.show-test-fixture:false}") boolean showTestFixture) {
        this.showTestFixture = showTestFixture;
        DriverManagerDataSource source = new DriverManagerDataSource(url, username, password);
        this.jdbc = new JdbcTemplate(source);
    }

    @GetMapping
    public List<Map<String,Object>> catalogue(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam(defaultValue = "") String q,
            @RequestParam(defaultValue = "50") int limit,
            @RequestParam(defaultValue = "0") int offset) {
        if (jwt == null) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        if (q.length() > 200 || limit < 1 || limit > 100 || offset < 0 || offset > 100000)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        String term = q.strip();
        return jdbc.queryForList("""
            SELECT b.id, b.title, b.author, b.description, b.series,
                   b.series_number, b.cover_url, b.created_at,
                   array_to_string(b.tropes, ', ') AS tropes,
                   array_to_string(b.genres, ', ') AS genres,
                   (SELECT m.message_url FROM telegram_catalogue.messages m
                    JOIN telegram_catalogue.sources s ON s.channel_id=m.channel_id
                    WHERE m.book_id=b.id AND (s.enabled OR (? AND m.channel_id=-1005754796108 AND m.message_id=1684
                          AND b.title='The Midnight Garden' AND b.author='Alex Example')) AND m.state='indexed'
                      AND m.message_url IS NOT NULL
                    ORDER BY m.posted_at DESC NULLS LAST, m.message_id DESC LIMIT 1) AS message_url
            FROM telegram_catalogue.books b
            WHERE EXISTS (SELECT 1 FROM telegram_catalogue.messages m
                          JOIN telegram_catalogue.sources s ON s.channel_id=m.channel_id
                          WHERE m.book_id=b.id AND (s.enabled OR (? AND m.channel_id=-1005754796108 AND m.message_id=1684
                          AND b.title='The Midnight Garden' AND b.author='Alex Example')) AND m.state='indexed')
              AND (strpos(lower(b.title),lower(?)) > 0
                OR strpos(lower(b.author),lower(?)) > 0
                OR strpos(lower(coalesce(b.series,'')),lower(?)) > 0
                OR EXISTS (SELECT 1 FROM unnest(b.tropes || b.genres) AS tag(value)
                           WHERE strpos(lower(tag.value),lower(?)) > 0))
            ORDER BY b.created_at DESC,b.id DESC
            LIMIT ? OFFSET ?
            """, showTestFixture,showTestFixture,term,term,term,term,limit,offset);
    }
}
