package com.readingsanctuary.api;

import com.readingsanctuary.api.book.extractor.BookMetadataExtractor;
import com.readingsanctuary.api.book.extractor.ExtractedBookMetadata;
import java.awt.Color;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.*;
import java.util.zip.ZipFile;
import javax.imageio.ImageIO;
import org.springframework.http.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/library")
public class JacketController {
    private final JdbcTemplate db;
    @org.springframework.beans.factory.annotation.Value("${booklynn.storage.binary-uploads-enabled:false}")
    private boolean binaryUploadsEnabled;

    private void requireBinaryUploadsEnabled() {
        if (!binaryUploadsEnabled) {
            throw new ResponseStatusException(HttpStatus.GONE,
                    "Cloud file processing is disabled. Process artwork and books on your device.");
        }
    }

    private final List<BookMetadataExtractor> extractors;
    public JacketController(JdbcTemplate db,List<BookMetadataExtractor> extractors) {
        this.db=db;
        this.extractors=extractors;
    }

    private static void check(boolean ok) {
        if (!ok) throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT);
    }

    // Preview without creating an upload record or making a catalogue request.
    @PostMapping("/inspect")
    public ExtractedBookMetadata inspect(@RequestParam("file") MultipartFile file) throws IOException {
        requireBinaryUploadsEnabled();
        String name=Objects.requireNonNullElse(file.getOriginalFilename(),"");
        String ext=name.substring(name.lastIndexOf('.')+1).toLowerCase(Locale.ROOT);
        check(Set.of("pdf","epub","mp3","m4a","m4b").contains(ext)&&file.getSize()>0&&file.getSize()<=536870912L);
        var extractor=extractors.stream().filter(e->e.supports(ext)).findFirst()
            .orElseThrow(()->new ResponseStatusException(HttpStatus.UNSUPPORTED_MEDIA_TYPE));
        Path temp=Files.createTempFile("booklynn-metadata-","."+ext);
        try {
            file.transferTo(temp);
            if(ext.equals("epub")) {
                try(var zip=new ZipFile(temp.toFile())) {
                    check(zip.size()<15000 && zip.getEntry("META-INF/container.xml")!=null
                        && zip.getEntry("META-INF/encryption.xml")==null);
                    long size=0;
                    for(var entry:Collections.list(zip.entries())) {
                        check(entry.getSize()>=0 && entry.getSize()<67108864);
                        size+=entry.getSize();
                        check(size<536870912L);
                    }
                }
            }
            if(ext.equals("pdf")) {
                try(var input=Files.newInputStream(temp)) {
                    check(Arrays.equals(input.readNBytes(5),new byte[]{37,80,68,70,45}));
                }
            }
            return extractor.extract(temp.toFile(),name);
        } catch(Exception e) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_CONTENT);
        } finally {
            Files.deleteIfExists(temp);
        }
    }

    private UUID owned(Jwt jwt,UUID id,String side) {
        UUID owner=UUID.fromString(jwt.getSubject());
        check(Set.of("spine","back").contains(side));
        if(!db.queryForObject("select exists(select 1 from books where id=? and created_by=? and deleted_at is null)",Boolean.class,id,owner))
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return owner;
    }

    @PostMapping("/{id}/jacket/{side}")
    @Transactional
    public Map<String,String> store(@PathVariable UUID id,@PathVariable String side,
            @RequestParam("file") MultipartFile file,@AuthenticationPrincipal Jwt jwt,
            @RequestParam(defaultValue="0") int left,@RequestParam(defaultValue="100") int right,
            @RequestParam(defaultValue="0") int top,@RequestParam(defaultValue="100") int bottom) throws Exception {
        requireBinaryUploadsEnabled();
        UUID owner=owned(jwt,id,side);
        check(file.getSize()>0&&file.getSize()<=12582912&&left>=0&&top>=0&&right<=100&&bottom<=100&&left<right&&top<bottom);
        byte[] bytes;
        try(var input=file.getInputStream();var stream=ImageIO.createImageInputStream(input)){
            var readers=ImageIO.getImageReaders(stream);
            check(readers.hasNext());
            var reader=readers.next();
            try {
                check(Set.of("jpeg","png").contains(reader.getFormatName().toLowerCase(Locale.ROOT)));
                reader.setInput(stream,true,true);
                int w=reader.getWidth(0),h=reader.getHeight(0);
                check((long)w*h<=24000000L);
                int x=w*left/100,y=h*top/100,ww=w*right/100-x,hh=h*bottom/100-y;
                double ratio=(double)ww/hh;
                check(hh>=160&&ww>=20&&(side.equals("spine")?ratio>=.035&&ratio<=.40:ratio>=.35&&ratio<=1.4));
                var image=reader.read(0);
                int height=Math.min(hh,900),width=(int)Math.round(height*ratio);
                var out=new BufferedImage(width,height,BufferedImage.TYPE_INT_RGB);
                var g=out.createGraphics();
                try {
                    g.setColor(Color.WHITE);
                    g.fillRect(0,0,width,height);
                    g.setRenderingHint(RenderingHints.KEY_INTERPOLATION,RenderingHints.VALUE_INTERPOLATION_BICUBIC);
                    g.drawImage(image,0,0,width,height,x,y,x+ww,y+hh,null);
                } finally { g.dispose(); }
                var buffer=new ByteArrayOutputStream();
                ImageIO.write(out,"jpeg",buffer);
                bytes=buffer.toByteArray();
                check(bytes.length<=1048576);
            } finally { reader.dispose(); }
        }
        String hash=HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
        db.queryForObject("select id from users where id=? for update",UUID.class,owner);
        db.update("insert into jacket_image values (?,?,?) on conflict do nothing",owner,hash,bytes);
        db.update("""
            insert into jacket_side values (?,?,?,?) on conflict(book_id,side)
            do update set digest=excluded.digest
            """,id,side,owner,hash);
        return Map.of("digest",hash);
    }

    @GetMapping("/{id}/jacket/{side}")
    public ResponseEntity<byte[]> image(@PathVariable UUID id,@PathVariable String side,
            @AuthenticationPrincipal Jwt jwt,@RequestParam(defaultValue="false") boolean rgba) throws IOException {
        UUID owner=owned(jwt,id,side);
        byte[] bytes=db.query("""
            select jpeg from jacket_side s join jacket_image i using(owner_id,digest)
            where s.book_id=? and s.side=? and s.owner_id=?
            """,(rs,row)->rs.getBytes(1),id,side,owner).stream().findFirst()
            .orElseThrow(()->new ResponseStatusException(HttpStatus.NOT_FOUND));
        var response=ResponseEntity.ok().cacheControl(CacheControl.noStore());
        if(!rgba) return response.contentType(MediaType.IMAGE_JPEG).body(bytes);
        var image=ImageIO.read(new ByteArrayInputStream(bytes));
        int w=image.getWidth(),h=image.getHeight();
        var output=new ByteArrayOutputStream();
        try(var out=new DataOutputStream(output)) {
            out.writeInt(w);
            out.writeInt(h);
            for(int y=h-1;y>=0;y--)for(int x=0;x<w;x++)out.writeInt((image.getRGB(x,y)<<8)|255);
        }
        return response.contentType(MediaType.APPLICATION_OCTET_STREAM).body(output.toByteArray());
    }

    @DeleteMapping("/{id}/jacket/{side}")
    public void remove(@PathVariable UUID id,@PathVariable String side,@AuthenticationPrincipal Jwt jwt){
        UUID owner=owned(jwt,id,side);
        db.update("delete from jacket_side where book_id=? and side=? and owner_id=?",id,side,owner);
    }
}
