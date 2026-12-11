package com.readingsanctuary.api.security;

import com.readingsanctuary.api.config.SecurityConfig;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.web.cors.CorsConfiguration;

import static org.assertj.core.api.Assertions.assertThat;

class WebOriginConfigurationTest {

    @Test
    void allowsOnlyConfiguredOrigins() {
        SecurityConfig security = new SecurityConfig();
        ReflectionTestUtils.setField(security, "allowedOrigins",
                " https://books.example.com, , https://preview.example.com ");
        CorsConfiguration cors = corsFor(security);
        assertThat(cors.checkOrigin("https://books.example.com"))
                .isEqualTo("https://books.example.com");
        assertThat(cors.checkOrigin("https://preview.example.com"))
                .isEqualTo("https://preview.example.com");
        assertThat(cors.checkOrigin("https://books.example.com.untrusted.test")).isNull();
        assertThat(cors.checkOrigin("https://unconfigured.example.com")).isNull();
        assertThat(cors.getAllowedMethods()).contains("POST", "PUT", "PATCH", "DELETE", "OPTIONS");
    }

    @Test
    void blankProductionAllowlistDeniesBrowserOrigins() {
        SecurityConfig security = new SecurityConfig();
        ReflectionTestUtils.setField(security, "allowedOrigins", "");
        assertThat(corsFor(security).checkOrigin("https://books.example.com")).isNull();
    }

    private CorsConfiguration corsFor(SecurityConfig security) {
        MockHttpServletRequest request =
                new MockHttpServletRequest("OPTIONS", "/api/v1/sync/devices");
        return security.corsConfigurationSource().getCorsConfiguration(request);
    }
}
