package com.readingsanctuary.api.widget;

import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import org.springframework.security.web.FilterChainProxy;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class WidgetHttpSecurityTest {

    @Autowired WebApplicationContext context;

    @Autowired
    @Qualifier("springSecurityFilterChain")
    FilterChainProxy securityFilter;

    private MockMvc mvc;

    @BeforeEach
    void setup() {
        mvc = MockMvcBuilders
            .webAppContextSetup(context)
            .addFilters(securityFilter)
            .build();
    }

    @Test
    void widgetReadsRequireValidToken() throws Exception {
        String[] paths = {
            "/api/v1/widgets/library",
            "/api/v1/widgets/audiobooks",
            "/api/v1/widgets/reader",
            "/api/v1/widgets/voice-notes",
            "/api/v1/widgets/covers/" + UUID.randomUUID()
        };

        for (String path : paths) {
            mvc.perform(get(path))
                .andExpect(status().isUnauthorized());

            mvc.perform(get(path)
                .header("X-Widget-Token", "invalid"))
                .andExpect(status().isUnauthorized());
        }
    }

    @Test
    void tokenManagementRequiresAccountAuthentication()
            throws Exception {

        mvc.perform(get("/api/v1/widgets/tokens"))
            .andExpect(status().isUnauthorized());

        mvc.perform(post("/api/v1/widgets/tokens")
            .contentType("application/json")
            .content("{\"deviceName\":\"Scriptable\"}"))
            .andExpect(status().isUnauthorized());

        mvc.perform(delete("/api/v1/widgets/tokens/"
            + UUID.randomUUID()))
            .andExpect(status().isUnauthorized());
    }

    @Test
    void readerWritesRequireAccountAuthentication()
            throws Exception {

        mvc.perform(put("/api/v1/widgets/reader/preferences")
            .contentType("application/json")
            .content("{\"enabled\":true}"))
            .andExpect(status().isUnauthorized());

        mvc.perform(put("/api/v1/widgets/reader/snapshot")
            .contentType("application/json")
            .content("{}"))
            .andExpect(status().isUnauthorized());
    }
}