package com.readingsanctuary.api.dearlife;

import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.text.Normalizer;
import java.time.Duration;
import java.util.Base64;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicBoolean;
import javax.imageio.ImageIO;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Resolve historical search-page references without blocking startup, book reads,
 * or the Dear Life delivery worker. Only active, metadata-authorized books are selected.
 */
@Service
class DearLifeCoverLookup {
    private static final Logger log=LoggerFactory.getLogger(DearLifeCoverLookup.class);
    private final JdbcTemplate db;
    private final TransactionTemplate tx;
    private final DearLifeClient client;
    private final AtomicBoolean running=new AtomicBoolean();
    private final ObjectMapper json=new ObjectMapper();
    private final HttpClient http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();

    DearLifeCoverLookup(JdbcTemplate db, TransactionTemplate tx, DearLifeClient client) {
        this.db=db; this.tx=tx; this.client=client;
    }

    @Scheduled(fixedDelayString="${dear-life.cover-lookup-interval-ms:5000}",initialDelay=15000)
    void tick() {
        if(!client.enabled() || !running.compareAndSet(false,true))return;
        Thread.ofVirtual().name("dear-life-cover-lookup").start(()->{
            try { resolveOne(); }
            catch(RuntimeException failure) { log.warn("Dear Life cover lookup postponed ({})",failure.getClass().getSimpleName()); }
            finally { running.set(false); }
        });
    }

    private void resolveOne() {
        var candidates=db.queryForList("""
            select e.account,b.id,b.title,a.author
            from dear_life_export e join books b on b.id=e.book_id and b.created_by=e.account
            cross join lateral (select min(au.name) as author from book_authors ba
              join authors au on au.id=ba.author_id where ba.book_id=b.id) a
            left join dear_life_cover_lookup c on c.book_id=b.id
            where e.kind='metadata' and b.cover_storage_key is null
              and (b.original_cover_reference_url is null or
                b.original_cover_reference_url !~ '^https://covers[.]openlibrary[.]org/b/(isbn|id)/[0-9X]{1,16}-[SML][.]jpg$')
              and a.author is not null and length(trim(a.author))>0
              and length(b.title) between 1 and 240 and length(a.author) between 1 and 240
              and (c.book_id is null or c.title<>b.title or c.author<>a.author
                or (c.cover is null and c.attempts<3 and c.next_at<=now()))
            order by coalesce(c.next_at,'-infinity'::timestamptz),b.id limit 1
            """);
        if(candidates.isEmpty())return;
        var item=candidates.getFirst();
        UUID book=(UUID)item.get("id"),account=(UUID)item.get("account");
        String title=(String)item.get("title"),author=(String)item.get("author");
        // Claim with a bounded lease, allowing a later attempt if the process stops.
        var claims=db.queryForList("""
            insert into dear_life_cover_lookup as c(book_id,title,author,attempts,next_at)
            select ?,?,?,1,now()+interval '30 minutes'
            where exists(select 1 from dear_life_export where kind='metadata' and account=? and rid=?)
            on conflict(book_id) do update set
              attempts=case when c.title=excluded.title and c.author=excluded.author then c.attempts+1 else 1 end,
              title=excluded.title,author=excluded.author,cover=null,next_at=excluded.next_at
            where c.title<>excluded.title or c.author<>excluded.author
              or (c.cover is null and c.attempts<3 and c.next_at<=now())
            returning attempts
            """,book,title,author,account,book);
        if(claims.isEmpty())return;
        int attempt=((Number)claims.getFirst().get("attempts")).intValue();
        String result=safeTerm(title)&&safeTerm(author)?lookup(title,author):null;
        tx.executeWithoutResult(ignored->{
            if(db.update("""
                update dear_life_cover_lookup set cover=?,next_at=now()+interval '6 hours'
                where book_id=? and title=? and author=? and attempts=?
                  and exists(select 1 from dear_life_export where kind='metadata' and account=? and rid=?)
                """,result,book,title,author,attempt,account,book)==1 && result!=null) {
                db.update("""
                    insert into dear_life_outbox as q(account,kind,rid,occurred)
                    select account,kind,rid,occurred from dear_life_export
                    where kind='metadata' and account=? and rid=?
                    on conflict(account,kind,rid) do update set revision=q.revision+1,eid=gen_random_uuid(),
                      occurred=excluded.occurred,created=clock_timestamp(),removed=false,state='pending',
                      attempts=0,next_at=now(),digest=null,error=null
                    """,account,book);
            }
        });
    }

    private static String encode(String term){return URLEncoder.encode(term,StandardCharsets.UTF_8);}
    private static boolean safeTerm(String term){
        return term!=null&&!term.isBlank()&&term.length()<=240
            && !term.matches("(?is).*(https?://|file:|content:|data:|bearer\\s|[a-z]:[\\\\/]).*");
    }
    static String normalized(String text) {
        return Normalizer.normalize(text,Normalizer.Form.NFKD).toLowerCase(Locale.ROOT)
            .replaceAll("\\p{M}","").replaceAll("[^\\p{L}\\p{N}]+"," ").strip();
    }
    private static boolean matches(JsonNode title,JsonNode authors,String wantedTitle,String wantedAuthor) {
        String t=normalized(wantedTitle),a=normalized(wantedAuthor);
        if(t.isEmpty()||a.isEmpty()||!normalized(title.asText("")).equals(t))return false;
        for(JsonNode name:authors)if(normalized(name.asText("")).equals(a))return true;
        return false;
    }
    static String openLibraryCover(JsonNode response,String title,String author) {
        for(JsonNode doc:response.path("docs")) {
            JsonNode id=doc.path("cover_i");
            if(matches(doc.path("title"),doc.path("author_name"),title,author)
                && id.isIntegralNumber() && id.asText().matches("[1-9][0-9]{0,15}"))
                return "https://covers.openlibrary.org/b/id/"+id.asText()+"-M.jpg";
        }
        return null;
    }
    static String googleVolume(JsonNode response,String title,String author) {
        for(JsonNode item:response.path("items")) {
            var info=item.path("volumeInfo");
            String id=item.path("id").asText("");
            var links=info.path("imageLinks");
            if(matches(info.path("title"),info.path("authors"),title,author)
                && id.matches("[A-Za-z0-9_-]{1,64}")
                && (links.path("thumbnail").isTextual()||links.path("smallThumbnail").isTextual()))return id;
        }
        return null;
    }
    private HttpResponse<byte[]> request(URI uri,int limit) throws IOException,InterruptedException {
        var req=HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(6))
            .header("User-Agent","Booklynn/1.0").GET().build();
        return http.send(req,ignored->HttpResponse.BodySubscribers.limiting(
            HttpResponse.BodySubscribers.ofByteArray(),limit));
    }
    private JsonNode search(URI uri) throws IOException,InterruptedException {
        var res=request(uri,512*1024);
        if(res.statusCode()!=200)throw new IOException("Catalogue temporarily unavailable");
        return json.readTree(res.body());
    }
    private String lookup(String title,String author) {
        try {
            var uri=URI.create("https://openlibrary.org/search.json?title="+encode(title)
                +"&author="+encode(author)+"&fields=title,author_name,cover_i&limit=12");
            String cover=openLibraryCover(search(uri),title,author);
            if(cover!=null)return cover;
        } catch(InterruptedException stop) { Thread.currentThread().interrupt(); return null; }
        catch(IOException|RuntimeException unavailable) { /* Try the next catalogue. */ }
        try {
            var uri=URI.create("https://www.googleapis.com/books/v1/volumes?q="
                +encode("intitle:\""+title.replace("\""," ")+"\" inauthor:\""+author.replace("\""," ")+"\"")
                +"&maxResults=10&fields=items(id,volumeInfo(title,authors,imageLinks))");
            String volume=googleVolume(search(uri),title,author);
            if(volume==null)return null;
            // Construct the image URI from a validated volume ID, never from arbitrary stored URLs.
            URI image=URI.create("https://books.google.com/books/content?id="+volume
                +"&printsec=frontcover&img=1&zoom=1&source=gbs_api");
            var res=request(image,1024*1024);
            if(res.statusCode()/100==3) {
                URI location=image.resolve(res.headers().firstValue("location").orElse(""));
                String host=location.getHost();
                if(!"https".equals(location.getScheme())||location.getUserInfo()!=null
                    ||(location.getPort()!=-1&&location.getPort()!=443)
                    ||!("books.google.com".equals(host)||"books.googleusercontent.com".equals(host)))return null;
                res=request(location,1024*1024);
            }
            return res.statusCode()==200?thumbnail(res.body()):null;
        } catch(InterruptedException stop) { Thread.currentThread().interrupt();return null; }
        catch(IOException|RuntimeException unavailable) { return null; }
    }

    static String thumbnail(byte[] bytes) throws IOException {
        try(var input=ImageIO.createImageInputStream(new ByteArrayInputStream(bytes))) {
            if(input==null)return null;
            var readers=ImageIO.getImageReaders(input);
            if(!readers.hasNext())return null;
            var reader=readers.next();
            try {
                reader.setInput(input);
                int w=reader.getWidth(0),h=reader.getHeight(0);
                if(w<32||h<32||(long)w*h>16000000)return null;
                var source=reader.read(0);
                double scale=Math.min(1.0,320.0/Math.max(w,h));
                var thumb=new BufferedImage(Math.max(1,(int)(w*scale)),Math.max(1,(int)(h*scale)),BufferedImage.TYPE_INT_RGB);
                var graphics=thumb.createGraphics();
                try {
                    graphics.setColor(java.awt.Color.WHITE);
                    graphics.fillRect(0,0,thumb.getWidth(),thumb.getHeight());
                    graphics.setRenderingHint(RenderingHints.KEY_INTERPOLATION,RenderingHints.VALUE_INTERPOLATION_BILINEAR);
                    graphics.drawImage(source,0,0,thumb.getWidth(),thumb.getHeight(),null);
                } finally { graphics.dispose(); }
                var out=new ByteArrayOutputStream();
                if(!ImageIO.write(thumb,"jpeg",out)||out.size()>65000)return null;
                return "data:image/jpeg;base64,"+Base64.getEncoder().encodeToString(out.toByteArray());
            } finally { reader.dispose(); }
        }
    }
}
