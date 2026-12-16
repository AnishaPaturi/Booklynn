package com.readingsanctuary.api.phased;

import java.util.*;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/ai")
public class AiAssistantController {

    private final AiProviderService ai;
    private final EbookReaderService readerService;
    private final JdbcTemplate db;

    public AiAssistantController(AiProviderService ai, EbookReaderService readerService, JdbcTemplate db) {
        this.ai = ai;
        this.readerService = readerService;
        this.db = db;
    }

    @GetMapping("/status")
    public Map<String, Object> status() {
        boolean configured = ai.isConfigured();
        return Map.of(
                "available", configured,
                "status", configured ? "AVAILABLE" : "PROVIDER_UNAVAILABLE",
                "model", configured && ai.model() != null ? ai.model() : "",
                "message", configured
                        ? "AI assistant and review generation ready."
                        : "AI provider not configured on server. Configure AI_CHAT_URL, AI_CHAT_KEY, and AI_CHAT_MODEL to enable live AI responses."
        );
    }

    public record ChatMessage(String role, String content) {}

    public record AssistRequest(
            UUID bookId,
            UUID bookFileId,
            String action,
            String question,
            String selectedText,
            Integer boundaryChapter,
            Integer boundaryPage,
            boolean allowSpoilers,
            boolean consentGranted,
            List<ChatMessage> history
    ) {}

    @PostMapping("/assist")
    public Map<String, Object> assist(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody AssistRequest req,
            @RequestHeader(value = "X-Document-Password", required = false) String password) {
        UUID userId = UUID.fromString(jwt.getSubject());
        if (req.bookId() == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "bookId is required");
        }
        var books = db.queryForList(
                "select id, title, description, reading_status::text as status, current_page, total_pages from books where id=? and created_by=? and deleted_at is null",
                req.bookId(), userId);
        if (books.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found");
        }
        if (!req.consentGranted()) {
            return Map.of(
                    "status", "AWAITING_CONFIRMATION",
                    "spoilerProtected", !req.allowSpoilers(),
                    "message", "User consent is required before sending passages or personal notes to the AI provider."
            );
        }
        if (!ai.isConfigured()) {
            return Map.of(
                    "status", "PROVIDER_UNAVAILABLE",
                    "available", false,
                    "spoilerProtected", !req.allowSpoilers(),
                    "message", "AI reading assistant is currently unavailable because no backend AI provider is configured."
            );
        }

        var book = books.getFirst();
        String title = Objects.toString(book.get("title"), "Untitled");

        // Architecture-enforced spoiler boundary: never retrieve content beyond boundaryChapter / boundaryPage
        int safeChapter = req.boundaryChapter() != null ? Math.max(0, req.boundaryChapter()) : 0;
        int safePage = req.boundaryPage() != null ? Math.max(1, req.boundaryPage()) : 1;

        String boundedExcerpt = req.bookFileId() != null
                ? readerService.extractSpoilerSafeContext(userId, req.bookId(), req.bookFileId(), safeChapter, safePage, req.allowSpoilers(), password)
                : "";

        // Bound retrieved user highlights & notes by reading boundary when spoiler protection is active
        var highlights = req.allowSpoilers()
                ? db.queryForList("select selected_text, color, page_number, chapter_title, annotation_note from book_highlights where book_id=? order by created_at desc limit 25", req.bookId())
                : db.queryForList("""
                    select selected_text, color, page_number, chapter_title, annotation_note
                      from book_highlights
                     where book_id=?
                       and (chapter_index is null or chapter_index <= ?)
                       and (page_number is null or page_number <= ?)
                     order by created_at desc limit 25
                    """, req.bookId(), safeChapter, safePage);

        var notes = req.allowSpoilers()
                ? db.queryForList("select title, content, note_category, chapter_title from book_notes where book_id=? order by updated_at desc limit 15", req.bookId())
                : db.queryForList("""
                    select title, content, note_category, chapter_title
                      from book_notes
                     where book_id=? and (chapter_index is null or chapter_index <= ?)
                     order by updated_at desc limit 15
                    """, req.bookId(), safeChapter);

        StringBuilder context = new StringBuilder();
        context.append("Book: ").append(title).append("\n");
        context.append("Spoiler boundary active: ").append(!req.allowSpoilers())
                .append(" (chapterIndex<=").append(safeChapter).append(", page<=").append(safePage).append(")\n");
        if (req.selectedText() != null && !req.selectedText().isBlank()) {
            context.append("Selected passage:\n\"\"\"\n").append(req.selectedText().trim()).append("\n\"\"\"\n\n");
        }
        if (!boundedExcerpt.isBlank()) {
            context.append("Authorized book text up to current boundary:\n").append(boundedExcerpt).append("\n\n");
        }
        if (!highlights.isEmpty()) {
            context.append("User highlights:\n");
            for (var h : highlights) {
                context.append("- \"").append(h.get("selected_text")).append("\"");
                if (h.get("annotation_note") != null) context.append(" (Note: ").append(h.get("annotation_note")).append(")");
                context.append("\n");
            }
        }
        if (!notes.isEmpty()) {
            context.append("User notes:\n");
            for (var n : notes) {
                context.append("- [").append(n.get("note_category")).append("] ").append(n.get("title"))
                        .append(": ").append(n.get("content")).append("\n");
            }
        }

        String systemPrompt = """
            You are Booklynn's careful, spoiler-aware reading companion.
            Only use the provided authorized book text, selected passage, and user notes.
            NEVER reveal or speculate about events, twists, or character fates beyond the provided reading boundary.
            If a question cannot be answered from the bounded context without spoilers, explicitly say that answering requires going past the current reading boundary and ask the user whether they want to allow spoilers.
            Distinguish clearly between verified facts in the supplied excerpt, the user's own notes, and your interpretation.
            Never invent quotations or events.
            """;

        var msgs = new ArrayList<Map<String, String>>();
        msgs.add(Map.of("role", "user", "content", context.toString()));
        if (req.history() != null) {
            int start = Math.max(0, req.history().size() - 6);
            for (int i = start; i < req.history().size(); i++) {
                var m = req.history().get(i);
                if (m.content() != null && !m.content().isBlank() && Set.of("user", "assistant").contains(m.role())) {
                    msgs.add(Map.of("role", m.role(), "content", m.content().trim()));
                }
            }
        }
        String q = req.question() != null && !req.question().isBlank()
                ? req.question().trim()
                : (req.action() != null ? req.action() : "Explain this passage.");
        msgs.add(Map.of("role", "user", "content", q));

        var result = ai.chatMessages(userId, systemPrompt, msgs, 700, 3000L);
        return Map.of(
                "status", result.status(),
                "available", ai.isConfigured(),
                "spoilerProtected", !req.allowSpoilers(),
                "boundaryChapter", safeChapter,
                "boundaryPage", safePage,
                "answer", Objects.requireNonNullElse(result.content(), ""),
                "message", Objects.requireNonNullElse(result.error(), ""),
                "provenance", "AI interpretation grounded in bounded excerpt (" + boundedExcerpt.length() + " chars) and " + (highlights.size() + notes.size()) + " journal entries"
        );
    }
}
