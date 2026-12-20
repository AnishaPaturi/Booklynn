package com.readingsanctuary.api.phased;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.stereotype.Service;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@Service
public class AiProviderService {

    private final ObjectMapper json;
    private final HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(8)).build();
    private final Map<UUID, Long> lastRequestAt = new ConcurrentHashMap<>();

    public AiProviderService(ObjectMapper json) {
        this.json = json;
    }

    private String url() {
        String explicit = firstNonBlank(System.getenv("AI_CHAT_URL"), System.getenv("FIGURE_CHAT_URL"));
        if (explicit != null) return explicit;
        if (hasGeminiKey()) {
            return "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions";
        }
        return null;
    }

    private String key() {
        String explicit = firstNonBlank(System.getenv("AI_CHAT_KEY"), System.getenv("FIGURE_CHAT_KEY"));
        if (explicit != null) return explicit;
        return firstNonBlank(System.getenv("GEMINI_API_KEY"), null);
    }

    public String model() {
        String explicit = firstNonBlank(System.getenv("AI_CHAT_MODEL"), System.getenv("FIGURE_CHAT_MODEL"));
        if (explicit != null) return explicit;
        if (hasGeminiKey()) {
            return "gemini-2.5-flash";
        }
        return null;
    }

    private boolean hasGeminiKey() {
        String g = System.getenv("GEMINI_API_KEY");
        return g != null && !g.isBlank();
    }

    JsonNode parseStructuredReply(String content) {
        String text = content.trim();
        if (text.startsWith("```") && text.endsWith("```") && text.length() >= 6) {
            text = text.substring(3, text.length() - 3).trim();
            if (text.startsWith("json")) text = text.substring(4).trim();
        }
        JsonNode parsed = json.readTree(text);
        if (parsed == null || !parsed.isContainer()) throw new IllegalArgumentException("JSON object or array required");
        return parsed;
    }

    public boolean isConfigured() {
        String u = url();
        String k = key();
        String m = model();
        return u != null && u.startsWith("https://") && k != null && !k.isBlank() && m != null && !m.isBlank();
    }

    public record ChatResult(
            String status, // COMPLETED, PROVIDER_UNAVAILABLE, RATE_LIMITED, FAILED
            String content,
            JsonNode jsonContent,
            String error
    ) {}

    public ChatResult chatJson(UUID userId, String systemPrompt, String userContent, int maxTokens, long cooldownMs) {
        return callProvider(userId, systemPrompt, List.of(Map.of("role", "user", "content", userContent)), true, maxTokens, cooldownMs);
    }

    public ChatResult chatMessages(UUID userId, String systemPrompt, List<Map<String, String>> messages, int maxTokens, long cooldownMs) {
        return callProvider(userId, systemPrompt, messages, false, maxTokens, cooldownMs);
    }

    private ChatResult callProvider(
            UUID userId,
            String systemPrompt,
            List<Map<String, String>> messages,
            boolean jsonObject,
            int maxTokens,
            long cooldownMs) {
        if (!isConfigured()) {
            return new ChatResult(
                    "PROVIDER_UNAVAILABLE",
                    null,
                    null,
                    "AI provider is not configured on this server. Set AI_CHAT_URL, AI_CHAT_KEY, and AI_CHAT_MODEL to enable AI features."
            );
        }
        long now = System.currentTimeMillis();
        Long prev = lastRequestAt.get(userId);
        if (prev != null && now - prev < cooldownMs) {
            return new ChatResult("RATE_LIMITED", null, null, "Please wait a few seconds before sending another AI request.");
        }
        lastRequestAt.put(userId, now);
        try {
            var fullMessages = new java.util.ArrayList<Map<String, String>>();
            fullMessages.add(Map.of("role", "system", "content", systemPrompt));
            fullMessages.addAll(messages);
            var payload = new java.util.LinkedHashMap<String, Object>();
            payload.put("model", model());
            payload.put("messages", fullMessages);
            payload.put("max_tokens", maxTokens);
            if (jsonObject) {
                payload.put("response_format", Map.of("type", "json_object"));
            }
            HttpRequest req = HttpRequest.newBuilder(URI.create(url()))
                    .timeout(Duration.ofSeconds(45))
                    .header("Authorization", "Bearer " + key())
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(payload)))
                    .build();
            HttpResponse<String> res = client.send(req, HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() == 429) {
                return new ChatResult("RATE_LIMITED", null, null, "AI provider rate limit reached. Please try again shortly.");
            }
            if (res.statusCode() != 200) {
                return new ChatResult("FAILED", null, null, "AI provider returned status " + res.statusCode() + ".");
            }
            JsonNode root = json.readTree(res.body());
            String content = root.path("choices").path(0).path("message").path("content").asString("");
            if (content.isBlank()) {
                return new ChatResult("FAILED", null, null, "AI provider returned an empty response.");
            }
            if (jsonObject) {
                JsonNode parsed;
                try {
                    parsed = parseStructuredReply(content);
                } catch (RuntimeException invalid) {
                    return new ChatResult("FAILED", null, null, "AI returned invalid JSON. Try a shorter instruction.");
                }
                return new ChatResult("COMPLETED", content, parsed, null);
            }
            return new ChatResult("COMPLETED", content, null, null);
        } catch (InterruptedException ie) {
            Thread.currentThread().interrupt();
            return new ChatResult("CANCELLED", null, null, "AI request was cancelled.");
        } catch (Exception e) {
            return new ChatResult("FAILED", null, null, "AI request failed. Check provider connectivity and configuration.");
        }
    }

    private static String firstNonBlank(String a, String b) {
        if (a != null && !a.isBlank()) return a.trim();
        if (b != null && !b.isBlank()) return b.trim();
        return null;
    }
}
