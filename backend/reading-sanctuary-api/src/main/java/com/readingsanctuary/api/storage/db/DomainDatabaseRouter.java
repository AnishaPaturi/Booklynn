package com.readingsanctuary.api.storage.db;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import javax.sql.DataSource;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import com.zaxxer.hikari.HikariConfig;
import com.zaxxer.hikari.HikariDataSource;

import jakarta.annotation.PreDestroy;

/**
 * Manages routing and lazy bounded connection pools across all 17 Neon PostgreSQL
 * domain databases while keeping H2 unit tests and single-DB fallback safe.
 */
@Service
public class DomainDatabaseRouter {

    private static final Logger log = LoggerFactory.getLogger(DomainDatabaseRouter.class);

    public static final List<String> DOMAIN_KEYS = List.of(
            "auth",
            "catalogue",
            "visual_assets",
            "libraries",
            "shelves",
            "reading_progress",
            "reading_history",
            "statistics",
            "bookmarks",
            "annotations",
            "document_metadata",
            "audiobook_catalogue",
            "audiobook_progress",
            "voice_notes",
            "preferences",
            "notifications",
            "activity"
    );

    private volatile Map<String,Object> lastSnapshot;
    private long lastCheckedNanos;
    private final boolean routingEnabled;
    private final String primaryUrl;
    private final String username;
    private final String password;
    private final JdbcTemplate primaryJdbc;
    private final Map<String, HikariDataSource> pools = new ConcurrentHashMap<>();
    private final Map<String, JdbcTemplate> templates = new ConcurrentHashMap<>();
    private final ExecutorService mirrorExecutor = Executors.newFixedThreadPool(2, r -> {
        Thread t = new Thread(r, "booklynn-domain-mirror");
        t.setDaemon(true);
        return t;
    });

    public DomainDatabaseRouter(
            @Value("${app.domain-routing.enabled:false}") boolean routingEnabled,
            @Value("${spring.datasource.url:}") String primaryUrl,
            @Value("${spring.datasource.username:}") String username,
            @Value("${spring.datasource.password:}") String password,
            JdbcTemplate primaryJdbc) {
        this.routingEnabled = routingEnabled;
        this.primaryUrl = primaryUrl != null ? primaryUrl : "";
        this.username = username != null ? username : "";
        this.password = password != null ? password : "";
        this.primaryJdbc = primaryJdbc;
    }

    public boolean isRoutingEnabled() {
        return routingEnabled && primaryUrl.startsWith("jdbc:postgresql://");
    }

    public static String databaseNameFor(String domainKey) {
        if (!DOMAIN_KEYS.contains(domainKey)) {
            throw new IllegalArgumentException("Unknown domain database key: " + domainKey);
        }
        return "booklynn_" + domainKey;
    }

    public String resolveJdbcUrl(String domainKey) {
        String dbName = databaseNameFor(domainKey);
        String envVar = "BOOKLYNN_DB_" + domainKey.toUpperCase(Locale.ROOT) + "_URL";
        String explicit = System.getenv(envVar);
        if (explicit != null && !explicit.isBlank()) {
            return explicit.trim();
        }
        if (!primaryUrl.startsWith("jdbc:postgresql://")) {
            return primaryUrl;
        }
        int qIdx = primaryUrl.indexOf('?');
        String base = qIdx >= 0 ? primaryUrl.substring(0, qIdx) : primaryUrl;
        String query = qIdx >= 0 ? primaryUrl.substring(qIdx) : "";
        int lastSlash = base.lastIndexOf('/');
        if (lastSlash < "jdbc:postgresql://".length()) {
            return primaryUrl;
        }
        return base.substring(0, lastSlash + 1) + dbName + query;
    }

    public JdbcTemplate templateFor(String domainKey) {
        if (!isRoutingEnabled()) {
            return primaryJdbc;
        }
        return templates.computeIfAbsent(domainKey, key -> new JdbcTemplate(dataSourceFor(key)));
    }

    private DataSource dataSourceFor(String domainKey) {
        return pools.computeIfAbsent(domainKey, key -> {
            HikariConfig cfg = new HikariConfig();
            cfg.setPoolName("booklynn-" + key);
            cfg.setJdbcUrl(resolveJdbcUrl(key));
            String prefix = "BOOKLYNN_DB_" + key.toUpperCase(Locale.ROOT);
            String domainUsername = System.getenv(prefix + "_USERNAME");
            String domainPassword = System.getenv(prefix + "_PASSWORD");
            String explicitUrl = System.getenv(prefix + "_URL");
            if (explicitUrl != null && !explicitUrl.isBlank()) {
                if (domainUsername == null || domainUsername.isBlank()
                        || domainPassword == null || domainPassword.isBlank()) {
                    throw new IllegalStateException("Missing independent credentials for domain " + key);
                }
                cfg.setUsername(domainUsername);
                cfg.setPassword(domainPassword);
            } else {
                cfg.setUsername(username);
                cfg.setPassword(password);
            }
            cfg.setDriverClassName("org.postgresql.Driver");
            cfg.setMaximumPoolSize(2);
            cfg.setMinimumIdle(0);
            cfg.setIdleTimeout(60000);
            cfg.setConnectionTimeout(10000);
            cfg.setMaxLifetime(600000);
            return new HikariDataSource(cfg);
        });
    }

    /**
     * Asynchronously mirrors an idempotent SQL mutation into its dedicated Neon domain DB
     * without blocking the primary request thread.
     */
    public void mirrorAsync(String domainKey, String sql, Object... args) {
        if (!isRoutingEnabled()) {
            return;
        }
        mirrorExecutor.submit(() -> {
            try {
                templateFor(domainKey).update(sql, args);
            } catch (Exception ex) {
                log.warn("Domain DB mirror failed for {} ({})", domainKey, ex.getClass().getSimpleName());
            }
        });
    }

    public synchronized Map<String, Object> healthSnapshot() {
        if (lastSnapshot != null && System.nanoTime() - lastCheckedNanos < 60_000_000_000L) {
            return lastSnapshot;
        }
        long totalBytes = 0;
        int matched = 0;
        Map<String, Object> domains = new LinkedHashMap<>();
        int healthy = 0;
        for (String key : DOMAIN_KEYS) {
            String dbName = databaseNameFor(key);
            if (!isRoutingEnabled()) {
                domains.put(key, Map.of(
                        "database", dbName,
                        "status", "PRIMARY_FALLBACK",
                        "routingEnabled", routingEnabled
                ));
                continue;
            }
            long start = System.currentTimeMillis();
            try (Connection conn = dataSourceFor(key).getConnection();
                 PreparedStatement ps = conn.prepareStatement(
                         "SELECT count(*),current_database(),pg_database_size(current_database()) FROM information_schema.tables WHERE table_schema='public'");
                 ResultSet rs = ps.executeQuery()) {
                if (!rs.next()) throw new java.sql.SQLException("No diagnostic result");
                int tableCount = rs.getInt(1);
                boolean expected = dbName.equals(rs.getString(2));
                long bytes = rs.getLong(3);
                if (expected) {
                    totalBytes += bytes;
                    matched++;
                }
                long latencyMs = System.currentTimeMillis() - start;
                if (expected && tableCount > 0) healthy++;
                domains.put(key, Map.of(
                        "database", dbName,
                        "status", !expected ? "UNEXPECTED_DATABASE" : tableCount == 0 ? "EMPTY" : "UP",
                        "databaseBytes", bytes,
                        "tableCount", tableCount,
                        "latencyMs", latencyMs
                ));
            } catch (Exception ex) {
                domains.put(key, Map.of(
                        "database", dbName,
                        "status", "DOWN",
                        "error", "connection_failed"
                ));
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("routingEnabled", isRoutingEnabled());
        result.put("configuredDomains", DOMAIN_KEYS.size());
        result.put("healthyDomains", healthy);
        result.put("domains", Collections.unmodifiableMap(domains));
        result.put("matchedDatabases", matched);
        result.put("matchedDatabaseBytes", totalBytes);
        result.put("checkedAt", java.time.Instant.now().toString());
        lastCheckedNanos = System.nanoTime();
        lastSnapshot = Collections.unmodifiableMap(result);
        return lastSnapshot;
    }

    @PreDestroy
    public void shutdown() {
        mirrorExecutor.shutdownNow();
        pools.values().forEach(HikariDataSource::close);
        pools.clear();
        templates.clear();
    }
}
