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
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

@Configuration
public class SecurityConfig {
    @Value("${app.cors.allowed-origins:http://localhost:3000,http://localhost:8080,http://localhost:*,http://127.0.0.1:*,https://localhost:*,https://127.0.0.1:*}")
    private String allowedOrigins;

    @Value("${app.mobile-only:false}")
    private boolean mobileOnly;

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http, com.readingsanctuary.api.auth.BrowserSessionController browser) throws Exception {
        http.cors(Customizer.withDefaults()).csrf(csrf -> csrf.disable())
            .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .authorizeHttpRequests(auth -> {
                auth.requestMatchers(HttpMethod.OPTIONS, "/**").permitAll()
                .requestMatchers(HttpMethod.POST, "/api/v1/users/register",
                    "/api/v1/auth/login", "/api/v1/auth/google", "/api/v1/browser/login", "/api/v1/browser/logout", "/api/v1/auth/recover").permitAll()
                .requestMatchers("/actuator/health", "/actuator/info", "/error").permitAll()
                .requestMatchers(HttpMethod.GET, "/api/v1/books/*/files/*/stream").permitAll()
                .requestMatchers(HttpMethod.HEAD, "/api/v1/books/*/files/*/stream").permitAll()
                .requestMatchers(HttpMethod.GET,
                    "/api/v1/widgets/covers/*",
                    "/api/v1/widgets/library",
                    "/api/v1/widgets/audiobooks",
                    "/api/v1/widgets/voice-notes", "/api/v1/widgets/reader"
                ).permitAll()
                .anyRequest().authenticated();
            })
            .oauth2ResourceServer(oauth2 -> oauth2.bearerTokenResolver(browser).jwt(Customizer.withDefaults()));
        return http.build();
    }

    @Bean
    public CorsConfigurationSource corsConfigurationSource() {
        CorsConfiguration config = new CorsConfiguration();
        List<String> origins = Arrays.stream(allowedOrigins.split(","))
            .map(String::trim).filter(origin -> !origin.isEmpty()).toList();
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
        config.setExposedHeaders(List.of("Authorization", "Content-Disposition", "Content-Type", "Accept", "Content-Range", "Accept-Ranges", "Content-Length"));
        config.setAllowCredentials(true);
        config.setMaxAge(3600L);
        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", config);
        return source;
    }
}
