package com.readingsanctuary.api.phased;

import java.math.BigDecimal;
import java.util.*;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1")
public class IllustratedReviewController {

    private final JdbcTemplate db;
    private final ObjectMapper json;
    private final AiProviderService ai;

    public IllustratedReviewController(JdbcTemplate db, ObjectMapper json, AiProviderService ai) {
        this.db = db;
        this.json = json;
        this.ai = ai;
    }

    private UUID owner(Jwt jwt) {
        return UUID.fromString(jwt.getSubject());
    }

    private void requireBookOwned(UUID userId, UUID bookId) {
        Boolean ok = db.queryForObject(
                "select exists(select 1 from books where id=? and created_by=? and deleted_at is null)",
                Boolean.class, bookId, userId);
        if (!Boolean.TRUE.equals(ok)) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Book not found");
    }

    @GetMapping("/illustrated-reviews")
    @Transactional(readOnly = true)
    public Map<String, Object> collection(@AuthenticationPrincipal Jwt jwt) {
        UUID userId = owner(jwt);
        var reviews = db.queryForList("""
            select r.id, r.book_id, b.title as book_title, b.publication_date, b.total_pages, b.completed_at,
                   c.details::text as book_details,
                   r.reading_cycle_id, r.source_scope, r.title_heading, r.rating_stars,
                   r.recommendation_verdict, r.document_json::text as document_json,
                   r.design_json::text as design_json, r.source_entry_ids::text as source_entry_ids,
                   r.ai_provenance::text as ai_provenance, r.generation_status,
                   r.privacy_settings::text as privacy_settings, r.version, r.created_at, r.updated_at
              from illustrated_reviews r
              join books b on b.id = r.book_id
              left join library_copy c on c.book_id = b.id
             where r.user_id = ? and r.is_deleted = false and b.deleted_at is null
             order by r.updated_at desc
            """, userId);

        var completedWithoutReview = db.queryForList("""
            select b.id, b.title, b.completed_at, b.total_pages
              from books b
             where b.created_by = ? and b.deleted_at is null and b.reading_status = 'COMPLETED'
               and not exists (
                   select 1 from illustrated_reviews r
                    where r.book_id = b.id and r.user_id = ? and r.is_deleted = false
               )
             order by b.completed_at desc nulls last, b.updated_at desc
            """, userId, userId);

        return Map.of(
                "reviews", reviews,
                "completedWithoutReview", completedWithoutReview,
                "aiAvailable", ai.isConfigured()
        );
    }

    @GetMapping("/books/{bookId}/illustrated-reviews")
    @Transactional(readOnly = true)
    public List<Map<String, Object>> listForBook(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        return db.queryForList("""
            select id, book_id, reading_cycle_id, source_scope, title_heading, rating_stars,
                   recommendation_verdict, document_json::text as document_json,
                   design_json::text as design_json, source_entry_ids::text as source_entry_ids,
                   ai_provenance::text as ai_provenance, generation_status,
                   privacy_settings::text as privacy_settings, version, created_at, updated_at
              from illustrated_reviews
             where user_id = ? and book_id = ? and is_deleted = false
             order by updated_at desc
            """, userId, bookId);
    }

    public record CreateReviewRequest(
            UUID readingCycleId,
            String sourceScope,
            String titleHeading,
            Double ratingStars,
            String recommendationVerdict,
            JsonNode document,
            JsonNode design,
            List<String> sourceEntryIds,
            JsonNode privacySettings,
            boolean useAiGeneration,
            boolean consentGranted,
            String idempotencyKey
    ) {}

    @PostMapping("/books/{bookId}/illustrated-reviews")
    @Transactional
    public ResponseEntity<Map<String, Object>> create(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @RequestBody CreateReviewRequest req) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        if (req.document() == null || !req.document().isObject() || req.design() == null || !req.design().isObject()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "document and design objects are required");
        }
        String idemKey = req.idempotencyKey() != null && !req.idempotencyKey().isBlank()
                ? req.idempotencyKey().trim()
                : UUID.randomUUID().toString();
        var existingJob = db.queryForList(
                "select id, review_id, status, error_message from ai_generation_jobs where user_id=? and idempotency_key=?",
                userId, idemKey);
        if (!existingJob.isEmpty()) {
            Object existingReviewId = existingJob.getFirst().get("review_id");
            if (existingReviewId != null) {
                var reviewRow = loadReview(userId, bookId, (UUID) existingReviewId);
                return ResponseEntity.ok(Map.of("review", reviewRow, "job", existingJob.getFirst()));
            }
        }

        String scope = req.sourceScope() != null && Set.of("CURRENT_SESSION", "ALL_HISTORY", "SELECTED_SESSIONS").contains(req.sourceScope())
                ? req.sourceScope() : "CURRENT_SESSION";
        String heading = req.titleHeading() != null && !req.titleHeading().isBlank() ? req.titleHeading().trim() : "BOOK REVIEW";
        if (heading.length() > 160) heading = heading.substring(0, 160);

        JsonNode finalDoc = req.document();
        JsonNode finalDesign = req.design();
        String generationStatus = "MANUAL_DRAFT";
        String aiStatusNote = null;
        Map<String, Object> provenance = new LinkedHashMap<>();
        provenance.put("mode", req.useAiGeneration() ? "AI_REQUESTED" : "EDITORIAL_COMPOSER");
        provenance.put("sourceScope", scope);

        if (req.useAiGeneration()) {
            if (!req.consentGranted()) {
                generationStatus = "AWAITING_CONFIRMATION";
                aiStatusNote = "Explicit user confirmation is required before sending Journal notes to the AI provider.";
            } else if (!ai.isConfigured()) {
                generationStatus = "PROVIDER_UNAVAILABLE";
                aiStatusNote = "Live AI generation requires a configured backend AI provider. Saved a grounded editorial scrapbook draft from your actual Journal entries instead.";
            } else {
                var aiRes = runAiReviewSynthesis(userId, bookId, req.document(), req.design(), scope);
                if ("COMPLETED".equals(aiRes.status()) && aiRes.jsonContent() != null) {
                    if (aiRes.jsonContent().has("document") && aiRes.jsonContent().get("document").isObject()) {
                        finalDoc = aiRes.jsonContent().get("document");
                    }
                    if (aiRes.jsonContent().has("design") && aiRes.jsonContent().get("design").isObject()) {
                        finalDesign = aiRes.jsonContent().get("design");
                    }
                    generationStatus = "COMPLETED";
                    provenance.put("model", ai.model());
                    provenance.put("mode", "AI_GENERATED");
                } else {
                    generationStatus = aiRes.status();
                    aiStatusNote = aiRes.error();
                }
            }
        }
        provenance.put("statusNote", aiStatusNote);

        UUID reviewId = UUID.randomUUID();
        String docJson = finalDoc.toString();
        String designJson = finalDesign.toString();
        String sourceIdsJson = writeJson(req.sourceEntryIds() != null ? req.sourceEntryIds() : List.of(), "[]");
        String provJson = writeJson(provenance, "{}");
        String privJson = req.privacySettings() != null ? req.privacySettings().toString() : "{}";
        BigDecimal rating = req.ratingStars() != null ? BigDecimal.valueOf(Math.max(0, Math.min(5, req.ratingStars()))) : null;

        db.update("""
            insert into illustrated_reviews(
                id, user_id, book_id, reading_cycle_id, source_scope, title_heading,
                rating_stars, recommendation_verdict, document_json, design_json,
                source_entry_ids, ai_provenance, generation_status, privacy_settings, version
            ) values (?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb, ?::jsonb, ?::jsonb, ?::jsonb, ?, ?::jsonb, 1)
            """, reviewId, userId, bookId, req.readingCycleId(), scope, heading,
                rating, req.recommendationVerdict(), docJson, designJson,
                sourceIdsJson, provJson, generationStatus, privJson);

        db.update("""
            insert into illustrated_review_versions(review_id, version, document_json, design_json, change_summary, edited_by)
            values (?, 1, ?::jsonb, ?::jsonb, ?, ?)
            """, reviewId, docJson, designJson, "Initial review page", req.useAiGeneration() && "COMPLETED".equals(generationStatus) ? "AI_INITIAL" : "USER");

        UUID jobId = UUID.randomUUID();
        db.update("""
            insert into ai_generation_jobs(id, user_id, book_id, review_id, job_type, idempotency_key, status, error_message)
            values (?, ?, ?, ?, 'ILLUSTRATED_REVIEW', ?, ?, ?)
            on conflict (user_id, idempotency_key) do nothing
            """, jobId, userId, bookId, reviewId, idemKey, generationStatus, aiStatusNote);

        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of(
                "review", loadReview(userId, bookId, reviewId),
                "generationStatus", generationStatus,
                "message", Objects.requireNonNullElse(aiStatusNote, "Illustrated review saved.")
        ));
    }

    public record UpdateReviewRequest(
            String titleHeading,
            Double ratingStars,
            String recommendationVerdict,
            JsonNode document,
            JsonNode design,
            JsonNode privacySettings,
            String changeSummary,
            Integer expectedVersion
    ) {}

    @PutMapping("/books/{bookId}/illustrated-reviews/{reviewId}")
    @Transactional
    public Map<String, Object> update(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID reviewId,
            @RequestBody UpdateReviewRequest req) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        if (req.document() == null || !req.document().isObject() || req.design() == null || !req.design().isObject()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "document and design objects are required");
        }
        var current = loadReview(userId, bookId, reviewId);
        int curVersion = ((Number) current.get("version")).intValue();
        if (req.expectedVersion() != null && req.expectedVersion() != curVersion) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "A newer version of this review exists. Reload first.");
        }
        int nextVersion = curVersion + 1;
        String docJson = req.document().toString();
        String designJson = req.design().toString();
        String privJson = req.privacySettings() != null ? req.privacySettings().toString() : null;
        BigDecimal rating = req.ratingStars() != null ? BigDecimal.valueOf(Math.max(0, Math.min(5, req.ratingStars()))) : null;

        db.update("""
            update illustrated_reviews
               set title_heading = coalesce(?, title_heading),
                   rating_stars = coalesce(?, rating_stars),
                   recommendation_verdict = coalesce(?, recommendation_verdict),
                   document_json = ?::jsonb,
                   design_json = ?::jsonb,
                   privacy_settings = coalesce(?::jsonb, privacy_settings),
                   version = ?,
                   updated_at = now()
             where id = ? and book_id = ? and user_id = ?
            """, req.titleHeading(), rating, req.recommendationVerdict(), docJson, designJson,
                privJson, nextVersion, reviewId, bookId, userId);

        db.update("""
            insert into illustrated_review_versions(review_id, version, document_json, design_json, change_summary, edited_by)
            values (?, ?, ?::jsonb, ?::jsonb, ?, 'USER')
            """, reviewId, nextVersion, docJson, designJson,
                req.changeSummary() != null && !req.changeSummary().isBlank() ? req.changeSummary().trim() : "Manual edit");

        return loadReview(userId, bookId, reviewId);
    }

    public record AiEditReviewRequest(
            String instruction,
            JsonNode currentDocument,
            JsonNode currentDesign,
            List<String> recentInstructions,
            boolean consentGranted
    ) {}

    @PostMapping("/books/{bookId}/illustrated-reviews/{reviewId}/ai-edit")
    @Transactional
    public Map<String, Object> aiEdit(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID reviewId,
            @RequestBody AiEditReviewRequest req) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        loadReview(userId, bookId, reviewId);
        if (req.instruction() == null || req.instruction().isBlank() || req.instruction().length() > 800) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Instruction must be 1 to 800 characters.");
        }
        if (!req.consentGranted()) {
            return Map.of(
                    "status", "AWAITING_CONFIRMATION",
                    "message", "Confirm permission to send this review draft to the AI editor."
            );
        }
        if (!ai.isConfigured()) {
            return Map.of(
                    "status", "PROVIDER_UNAVAILABLE",
                    "available", false,
                    "message", "Conversational AI review editing requires a configured backend AI provider. Use the manual editor controls to customize text, colours, layout, and illustrations directly."
            );
        }

        String systemPrompt = """
            You are editing a structured illustrated book review document and its visual design configuration.
            Preserve ALL sections, text, quotations, ratings, and visual attributes the user did NOT ask to change.
            NEVER invent direct book quotations, ratings, or personal feelings not already grounded in the document or user instruction.
            Return strict JSON: {"summary": "short description of changes", "documentPatch": {...}, "designPatch": {...}}.
            Only include keys that changed in documentPatch and designPatch.
            """;
        String userPrompt = writeJson(Map.of(
                "instruction", req.instruction(),
                "recentInstructions", req.recentInstructions() != null ? req.recentInstructions() : List.of(),
                "currentDocument", req.currentDocument(),
                "currentDesign", req.currentDesign()
        ), "{}");
        var res = ai.chatJson(userId, systemPrompt, userPrompt, 1200, 3000L);
        if (!"COMPLETED".equals(res.status()) || res.jsonContent() == null) {
            return Map.of("status", res.status(), "message", Objects.requireNonNullElse(res.error(), "Edit could not be completed."));
        }
        return Map.of(
                "status", "COMPLETED",
                "summary", res.jsonContent().path("summary").asString("Conversational AI edit"),
                "documentPatch", res.jsonContent().path("documentPatch"),
                "designPatch", res.jsonContent().path("designPatch")
        );
    }

    @GetMapping("/books/{bookId}/illustrated-reviews/{reviewId}/versions")
    @Transactional(readOnly = true)
    public List<Map<String, Object>> versions(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @PathVariable UUID reviewId) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        loadReview(userId, bookId, reviewId);
        return db.queryForList("""
            select id, review_id, version, document_json::text as document_json,
                   design_json::text as design_json, change_summary, edited_by, created_at
              from illustrated_review_versions
             where review_id = ?
             order by version desc
            """, reviewId);
    }

    @PostMapping("/books/{bookId}/illustrated-reviews/{reviewId}/restore/{version}")
    @Transactional
    public Map<String, Object> restoreVersion(
            @AuthenticationPrincipal Jwt jwt,
            @PathVariable UUID bookId,
            @PathVariable UUID reviewId,
            @PathVariable int version) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        var current = loadReview(userId, bookId, reviewId);
        var target = db.queryForList("""
            select document_json::text as doc, design_json::text as design
              from illustrated_review_versions where review_id = ? and version = ?
            """, reviewId, version);
        if (target.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Version not found");
        int nextVersion = ((Number) current.get("version")).intValue() + 1;
        String doc = (String) target.getFirst().get("doc");
        String design = (String) target.getFirst().get("design");
        db.update("""
            update illustrated_reviews
               set document_json = ?::jsonb, design_json = ?::jsonb, version = ?, updated_at = now()
             where id = ? and user_id = ?
            """, doc, design, nextVersion, reviewId, userId);
        db.update("""
            insert into illustrated_review_versions(review_id, version, document_json, design_json, change_summary, edited_by)
            values (?, ?, ?::jsonb, ?::jsonb, ?, 'USER')
            """, reviewId, nextVersion, doc, design, "Restored from version " + version);
        return loadReview(userId, bookId, reviewId);
    }

    @DeleteMapping("/books/{bookId}/illustrated-reviews/{reviewId}")
    @Transactional
    public ResponseEntity<Void> delete(
            @AuthenticationPrincipal Jwt jwt, @PathVariable UUID bookId, @PathVariable UUID reviewId) {
        UUID userId = owner(jwt);
        requireBookOwned(userId, bookId);
        int n = db.update(
                "update illustrated_reviews set is_deleted = true, updated_at = now() where id=? and book_id=? and user_id=?",
                reviewId, bookId, userId);
        if (n == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Review not found");
        return ResponseEntity.noContent().build();
    }

    private AiProviderService.ChatResult runAiReviewSynthesis(
            UUID userId, UUID bookId, JsonNode baseDoc, JsonNode baseDesign, String scope) {
        var highlights = db.queryForList(
                "select id, selected_text, color, page_number, chapter_title, annotation_note, is_favorite_quote from book_highlights where book_id=? order by created_at desc limit 40",
                bookId);
        var notes = db.queryForList(
                "select id, title, content, note_category, chapter_title from book_notes where book_id=? order by updated_at desc limit 30",
                bookId);
        var annotations = db.queryForList(
                "select id, selected_text, note_text, page_number, chapter_title from annotations where book_id=? and user_id=? order by created_at desc limit 30",
                bookId, userId);
        String systemPrompt = """
            Generate a personalized structured illustrated book review JSON and book-specific visual design JSON.
            GROUNDING RULES:
            1. Ground personal feelings, favourite moments, character reflections, and quotations strictly in the user's real highlights, notes, and annotations.
            2. NEVER invent direct book quotations, star ratings, recommendation verdicts, or personal opinions not supported by user entries.
            3. Leave personal sections brief or explicitly note when user entries are sparse.
            4. Return JSON with keys "document" and "design" matching the provided base schema.
            """;
        String userPrompt = writeJson(Map.of(
                "scope", scope,
                "baseDocument", baseDoc,
                "baseDesign", baseDesign,
                "highlights", highlights,
                "notes", notes,
                "annotations", annotations
        ), "{}");
        return ai.chatJson(userId, systemPrompt, userPrompt, 1500, 5000L);
    }

    private Map<String, Object> loadReview(UUID userId, UUID bookId, UUID reviewId) {
        var rows = db.queryForList("""
            select id, book_id, reading_cycle_id, source_scope, title_heading, rating_stars,
                   recommendation_verdict, document_json::text as document_json,
                   design_json::text as design_json, source_entry_ids::text as source_entry_ids,
                   ai_provenance::text as ai_provenance, generation_status,
                   privacy_settings::text as privacy_settings, version, created_at, updated_at
              from illustrated_reviews
             where id = ? and book_id = ? and user_id = ? and is_deleted = false
            """, reviewId, bookId, userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Illustrated review not found");
        return rows.getFirst();
    }

    private String writeJson(Object obj, String fallback) {
        try { return json.writeValueAsString(obj); } catch (Exception e) { return fallback; }
    }
}
