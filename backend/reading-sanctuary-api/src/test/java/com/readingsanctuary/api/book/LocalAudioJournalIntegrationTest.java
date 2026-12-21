package com.readingsanctuary.api.book;

import static org.assertj.core.api.Assertions.*;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;
import com.readingsanctuary.api.book.controller.LocalAudioProgressController;
import com.readingsanctuary.api.book.controller.LocalAudioProgressController.*;
import com.readingsanctuary.api.book.entity.Book;
import com.readingsanctuary.api.book.repository.BookRepository;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@SpringBootTest
@Transactional
class LocalAudioJournalIntegrationTest {
    @Autowired UserRepository users;
    @Autowired BookRepository books;
    @Autowired JdbcTemplate db;
    @Autowired LocalAudioProgressController controller;

    private Jwt token(UUID id) {
        return Jwt.withTokenValue("test").header("alg","none").subject(id.toString()).build();
    }

    @Test void retryStaleProgressDeletionAndAccountBoundaries() {
        User user = users.saveAndFlush(new User(UUID.randomUUID()+"@example.com", "hashed",
            "Reader",null,null,null));
        Book book = new Book();
        book.setTitle("Journal fixture");
        book.setCreatedBy(user);
        UUID id = books.saveAndFlush(book).getId();
        Jwt jwt = token(user.getId());
        String hash = "a".repeat(64);
        db.update("insert into local_file_fingerprints(user_id,book_id,sha256) values(?,?,?)",user.getId(),id,hash);
        var now = OffsetDateTime.now();
        var saved = new Progress(hash,5200,1.25,false,now);
        controller.put(jwt,id,saved);
        assertThat(controller.put(jwt,id,new Progress(hash,0,1,false,now.minusDays(1))).positionMs()).isEqualTo(5200);
        var bookmark = new Entry(UUID.randomUUID(),"bookmark",now,false,hash,5200L,"Title","Note","quote",true,now,null,null);
        var session = new Entry(UUID.randomUUID(),"session",now,false,null,null,null,null,null,false,now.minusMinutes(1),now,50000L);
        var batch = new Batch(List.of(bookmark,session));
        controller.saveEntries(jwt,id,batch);
        controller.saveEntries(jwt,id,batch);
        var page = controller.entries(jwt,id,null);
        assertThat(page).hasSize(2);
        assertThat(controller.entries(jwt,id,page.getFirst().id())).hasSize(1);
        var deleted = new Entry(bookmark.id(),"bookmark",now.plusSeconds(1),true,null,null,null,null,null,false,now,null,null);
        controller.saveEntries(jwt,id,new Batch(List.of(deleted)));
        controller.saveEntries(jwt,id,batch);
        assertThat(controller.entries(jwt,id,null)).filteredOn(Entry::deleted).hasSize(1);
        Jwt other = token(UUID.randomUUID());
        assertThatThrownBy(()->controller.entries(other,id,null)).isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(()->controller.saveEntries(other,id,batch)).isInstanceOf(ResponseStatusException.class);
    }
}
