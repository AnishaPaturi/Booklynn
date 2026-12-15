package com.readingsanctuary.api;

import com.readingsanctuary.api.book.dto.*;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.book.service.BookService;
import com.readingsanctuary.api.bookmetadata.author.entity.Author;
import com.readingsanctuary.api.bookmetadata.author.repository.AuthorRepository;
import com.readingsanctuary.api.bookreading.dto.UpdateReadingRequest;
import com.readingsanctuary.api.bookreading.service.BookReadingService;
import com.readingsanctuary.api.bookshelf.service.BookshelfService;
import com.readingsanctuary.api.bookreview.service.BookReviewService;
import com.readingsanctuary.api.bookreview.dto.BookReviewRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.*;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import tools.jackson.databind.ObjectMapper;

@RestController
@RequestMapping("/api/v1/library")
public class LibraryController {
    private final JdbcTemplate db;
    private final ObjectMapper json;
    private final BookService books;
    private final BookRepository repo;
    private final AuthorRepository authors;
    private final BookReadingService reading;
    private final BookshelfService shelves;
    private final BookReviewService reviews;

    public LibraryController(JdbcTemplate db, ObjectMapper json, BookService books, BookRepository repo,
            AuthorRepository authors, BookReadingService reading, BookshelfService shelves, BookReviewService reviews) {
        this.db=db;
        this.json=json;
        this.books=books;
        this.repo=repo;
        this.authors=authors;
        this.reading=reading;
        this.shelves=shelves;
        this.reviews=reviews;
    }

    private UUID owner(Jwt jwt) { return UUID.fromString(jwt.getSubject()); }

    @GetMapping
    @Transactional(readOnly=true, isolation=org.springframework.transaction.annotation.Isolation.REPEATABLE_READ)
    public Map<String,Object> snapshot(@AuthenticationPrincipal Jwt jwt) {
        UUID u=owner(jwt);
        return Map.of(
            "books", books.getAllBooks(u),
            "deleted", books.getDeletedBooks(u),
            "shelves", shelves.getAll(u),
            "copies", db.queryForList("""
                select b.id, b.dnf_reason as reason, (select digest from jacket_side where book_id=b.id and side='spine') as spine, (select digest from jacket_side where book_id=b.id and side='back') as back, c.revision, c.favorite,
                       c.details::text as details, r.review, coalesce(c.half_stars/2.0,r.rating) as stars
                  from books b left join library_copy c on c.book_id=b.id
                  left join book_reviews r on r.book_id=b.id where b.created_by=?
                """,u),
            "activity", db.queryForList("""
                select activity_date as day,pages_read,epub_locations,chapters_listened,listening_seconds,reading_seconds
                from daily_activity_summary where user_id=? order by activity_date desc
                """,u),
            "layout", db.queryForList("select widget_x, widget_y, view_mode from library_layout where user_id=?",u),
            "hidden", db.queryForList("select edition from hidden_edition where user_id=?", String.class,u),
            "alerts", db.queryForList("select id,title,body,is_read from notifications where user_id=? order by created_at desc limit 50",u)
        );
    }

    public record Layout(@Min(0) @Max(100) int x, @Min(0) @Max(100) int y,
                         @NotNull @Pattern(regexp="Spines|Covers|List") String mode) {}
    @PostMapping("/layout")
    public Layout layout(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody Layout layout) {
        db.update("""
            insert into library_layout(user_id,widget_x,widget_y,view_mode) values (?,?,?,?)
            on conflict (user_id) do update set widget_x=excluded.widget_x, widget_y=excluded.widget_y,
            view_mode=excluded.view_mode
            """,owner(jwt),layout.x(),layout.y(),layout.mode());
        return layout;
    }

    @GetMapping("/{id}/cycles")
    public List<Map<String,Object>> cycles(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return db.queryForList("""
            select r.id, r.started_at, r.completed_at, r.stopped_at, r.previous_status, r.page_number,
                   r.total_pages, r.details::text as details, r.stars, r.review, r.reason, r.archived_at
            from library_reading_cycle r join books b on r.book_id=b.id
            where r.book_id=? and b.created_by=? order by r.archived_at desc
            """,id,owner(jwt));
    }

    public record Feedback(@NotBlank @Size(max=100) String edition, boolean hide) {}

    @PostMapping("/feedback")
    public Feedback feedback(@AuthenticationPrincipal Jwt jwt,@Valid @RequestBody Feedback f) {
        db.update(f.hide() ? "insert into hidden_edition values (?,?) on conflict do nothing" :
            "delete from hidden_edition where user_id=? and edition=?",owner(jwt),f.edition());
        return f;
    }

    public record Changes(
        @NotNull UUID operation, UUID id, long revision, @NotBlank String action,
        @Size(max=500) String title, @Size(max=255) String author, @Size(max=20) String isbn,
        @Size(max=255) String publisher, @Size(max=50) String language, LocalDate publicationDate,
        @Size(max=255) String series, @Size(max=20000) String description,
        @Positive Integer totalPages, @PositiveOrZero Integer currentPage,
        LocalDate startedAt, LocalDate completedAt, ReadingStatus readingStatus,
        @Size(max=100) String reason, @Min(0) @Max(5) Double stars, @Size(max=12000) String review,
        boolean favorite, UUID shelf, @Positive Long audioDurationSeconds,
        @Size(max=15) Map<String,String> details, boolean separateEdition, Boolean restart
    ) {}

    private static void require(boolean valid) {
        if(!valid) throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
    }

    private ResponseStatusException conflict() { return new ResponseStatusException(HttpStatus.CONFLICT); }

    @PostMapping
    @Transactional
    public Map<String,UUID> change(@AuthenticationPrincipal Jwt jwt,@Valid @RequestBody Changes in) {
        UUID u=owner(jwt);
        db.queryForObject("select id from users where id=? and is_active for update",UUID.class,u);
        var existing=db.queryForList("select book_id from library_operation where user_id=? and operation_id=?",
            UUID.class,u,in.operation());
        if(!existing.isEmpty()) return Map.of("id",existing.getFirst());

        UUID id=in.id();
        boolean adding=id==null;
        if(adding) {
            require("save".equals(in.action()) && in.title()!=null && !in.title().isBlank());
            boolean isbn=in.isbn()!=null && !in.isbn().isBlank();
            if(isbn && db.queryForObject("select exists(select 1 from books where created_by=? and deleted_at is null and replace(isbn,'-','')=replace(?,'-',''))",Boolean.class,u,in.isbn()))
                throw conflict();
            if(!in.separateEdition() && db.queryForObject("""
                    select exists(select 1 from books b where created_by=? and deleted_at is null
                    and lower(trim(title))=lower(trim(?)) and (not exists(select 1 from book_authors where book_id=b.id)
                    or exists(select 1 from book_authors ba join authors a on ba.author_id=a.id
                        where ba.book_id=b.id and lower(a.name)=lower(trim(?)))))
                    """,Boolean.class,u,in.title(),in.author())) throw conflict();
            id=books.createBook(new CreateBookRequest(in.title(),in.description(),in.language(),
                in.publisher(),in.publicationDate(),in.isbn()),u).id();
            repo.flush();
        }
        if(in.action().equals("shelf")||in.action().equals("unshelf")) require(in.shelf()!=null);
        var book=repo.findByIdAndCreatedBy_Id(id,u).orElseThrow(()->new ResponseStatusException(HttpStatus.NOT_FOUND));
        if((book.getDeletedAt()!=null)!=in.action().equals("restore")) throw conflict();
        db.update("insert into library_copy(book_id,revision) values (?,0) on conflict do nothing",id);
        if(db.update("update library_copy set revision=revision+1 where book_id=? and revision=?",id,in.revision())!=1)
            throw conflict();
        switch(in.action()) {
            case "trash" -> books.deleteBook(id,u);
            case "restore" -> books.restoreBook(id,u);
            case "favorite" -> db.update("update library_copy set favorite=? where book_id=?",in.favorite(),id);
            case "shelf" -> shelves.addBook(u,in.shelf(),id);
            case "unshelf" -> shelves.removeBook(u,in.shelf(),id);
            case "removeReview" -> { reviews.delete(u,id); db.update("update library_copy set half_stars=null where book_id=?",id); }
            case "review" -> {
                require(in.stars()!=null && in.stars()*2==Math.rint(in.stars()*2));
                int halves=(int)(in.stars()*2);
                db.update("update library_copy set half_stars=? where book_id=?",halves,id);
                var old=db.queryForList("select spice,fluff,tear,humor,read_again from book_reviews where book_id=?",id);
                Map<String,Object> r=old.isEmpty()?Map.of():old.getFirst();
                reviews.save(u,id,new BookReviewRequest(halves>0&&halves%2==0?halves/2:null,in.review(),(Integer)r.get("spice"),
                    (Integer)r.get("fluff"),(Integer)r.get("tear"),(Integer)r.get("humor"),(Boolean)r.get("read_again")));
            }
            case "save","status" -> {
                require(in.readingStatus()!=null && in.readingStatus()!=ReadingStatus.DELETED);
                boolean restart=Boolean.TRUE.equals(in.restart());
                boolean newReading=in.readingStatus()==ReadingStatus.CURRENTLY_READING;
                boolean wasCompleted=book.getReadingStatus()==ReadingStatus.COMPLETED;
                if(restart || (wasCompleted&&in.readingStatus()!=ReadingStatus.COMPLETED)) {
                    require(!adding);
                    db.update("""
                        insert into library_reading_cycle(book_id,started_at,completed_at,stopped_at,
                            previous_status,page_number,total_pages,details,stars,review,reason)
                        select b.id,b.started_at,b.completed_at,b.dnf_at,b.reading_status,b.current_page,
                            b.total_pages,c.details,coalesce(c.half_stars/2.0,r.rating),r.review,b.dnf_reason
                        from books b join library_copy c on c.book_id=b.id
                        left join book_reviews r on r.book_id=b.id where b.id=? and b.created_by=?
                        """,id,u);
                    book.setCompletedAt(null);
                    book.setStartedAt(null);
                    if(newReading && wasCompleted) restart=true;
                }
                if(in.action().equals("save")) {
                    require(in.title()!=null&&!in.title().isBlank()&&in.author()!=null&&!in.author().isBlank());
                    require(in.startedAt()==null||in.completedAt()==null||!in.completedAt().isBefore(in.startedAt()));
                    require(in.details()!=null&&in.details().values().stream().allMatch(v->v!=null&&v.length()<=600));
                    var formats=Arrays.asList(in.details().getOrDefault("formats","").split("\\|"));
                    require(!formats.isEmpty() && Set.of("Physical","Ebook","Audiobook").containsAll(formats));
                    String elapsed=in.details().getOrDefault("seconds","");
                    if(!elapsed.isBlank())require(elapsed.matches("[0-9]{1,9}") &&
                        (in.audioDurationSeconds()==null||Long.parseLong(elapsed)<=in.audioDurationSeconds()));
                    if(!in.author().equals(book.getEditionAuthor())) {
                        var author=authors.findByNameIgnoreCase(in.author().trim()).orElseGet(()->{
                            var a=new Author();
                            a.setName(in.author().trim());
                            return authors.save(a);
                        });
                        book.getAuthors().clear();
                        book.getAuthors().add(author);
                    }
                    book.setAudioDurationSeconds(in.audioDurationSeconds());
                    books.updateBook(id,new UpdateBookRequest(in.title(),in.description(),in.language(),
                        in.publisher(),in.publicationDate(),in.isbn(),null,null,null,null,null,null,null,null,null,null,
                        null,null,null,null,null,in.series()==null?"":in.series()),u);
                    db.update("update library_copy set details=?::jsonb where book_id=?",json.writeValueAsString(in.details()),id);
                }
                if(restart) db.update("update library_copy set details=details-'seconds'-'chapter'-'location' where book_id=?",id);
                LocalDate start=restart?null:in.startedAt();
                if(start==null&&newReading&&book.getStartedAt()==null)start=LocalDate.now();
                int page=restart?0:in.currentPage()==null?Objects.requireNonNullElse(book.getCurrentPage(),0):in.currentPage();
                reading.updateReading(u,id,new UpdateReadingRequest(in.readingStatus(),page,in.totalPages(),start,
                    in.completedAt(),null,in.reason(),null));
                if(in.shelf()!=null)shelves.addBook(u,in.shelf(),id);
            }
            default -> throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        }
        db.update("insert into library_operation(user_id,operation_id,book_id) values (?,?,?)",u,in.operation(),id);
        return Map.of("id",id);
    }
}
