package com.readingsanctuary.api.config;

import java.util.Arrays;
import java.util.List;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.servlet.util.matcher.PathPatternRequestMatcher;
import org.springframework.security.web.util.matcher.AndRequestMatcher;
import org.springframework.security.web.util.matcher.OrRequestMatcher;
import org.springframework.security.web.util.matcher.RequestHeaderRequestMatcher;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

@Configuration
public class SecurityConfig {
    @Value("${app.cors.allowed-origins:http://localhost:3000,http://localhost:8080,http://localhost:*,http://127.0.0.1:*,https://localhost:*,https://127.0.0.1:*}")
    private String allowedOrigins;

    @Value("${app.mobile-only:false}")
    private boolean mobileOnly;

    @Value("${app.ios-book-uploads.enabled:false}")
    private boolean iosBookUploadsEnabled;

    @Value("${app.book-objects.enabled:false}")
    private boolean bookObjectsEnabled;

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
        http.cors(Customizer.withDefaults()).csrf(csrf -> csrf.disable())
            .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .authorizeHttpRequests(auth -> {
                if (mobileOnly) {
                    if (iosBookUploadsEnabled && bookObjectsEnabled) {
                        var paths = PathPatternRequestMatcher.withDefaults();
                        var uploadPaths = new OrRequestMatcher(
                                paths.matcher("/api/v1/books/upload"),
                                paths.matcher("/api/v1/books/upload-chunks"),
                                paths.matcher("/api/v1/books/upload-chunks/**"),
                                paths.matcher("/api/v1/books/confirm"));
                        var iosClient = new RequestHeaderRequestMatcher("X-Booklynn-Client", "ios");
                        auth.requestMatchers(new AndRequestMatcher(iosClient, uploadPaths)).authenticated();
                    }
                    auth.requestMatchers("/api/v1/sync/**", "/api/v1/books/upload",
                            "/api/v1/books/upload-chunks/**", "/api/v1/books/confirm").denyAll();
                }
                auth.requestMatchers(HttpMethod.OPTIONS, "/**").permitAll()
                .requestMatchers(HttpMethod.POST, "/api/v1/users/register",
                    "/api/v1/auth/login", "/api/v1/auth/google", "/api/v1/auth/recover").permitAll()
                .requestMatchers("/actuator/health", "/actuator/info", "/error").permitAll()
                .anyRequest().authenticated();
            })
            .oauth2ResourceServer(oauth2 -> oauth2.jwt(Customizer.withDefaults()));
        return http.build();
    }

    @Bean
    public CorsConfigurationSource corsConfigurationSource() {
        CorsConfiguration config = new CorsConfiguration();
        List<String> origins = Arrays.stream(allowedOrigins.split(","))
            .map(String::trim).toList();
        config.setAllowedOriginPatterns(mobileOnly ? List.of() : origins);
        config.setAllowedMethods(List.of("GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS", "HEAD"));
        config.setAllowedHeaders(List.of(
            "Authorization",
            "Content-Type",
            "Accept",
            "Origin",
            "X-Requested-With",
            "*"
        ));
        config.setExposedHeaders(List.of("Authorization", "Content-Disposition", "Content-Type", "Accept"));
        config.setAllowCredentials(true);
        config.setMaxAge(3600L);
        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", config);
        return source;
    }
}
