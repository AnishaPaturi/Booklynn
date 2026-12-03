package com.readingsanctuary.api.bookreview.entity;

import java.time.OffsetDateTime;
import java.util.UUID;

import com.readingsanctuary.api.book.entity.Book;
import jakarta.persistence.*;

@Entity
@Table(name = "book_reviews")
public class BookReview {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "book_id", nullable = false, unique = true)
    private Book book;

    private Integer rating;
    private Integer spice;
    private Integer fluff;
    private Integer tear;
    private Integer humor;
    private Boolean readAgain;

    @Column(columnDefinition = "TEXT")
    private String review;

    @Column(name = "created_at", nullable = false)
    private OffsetDateTime createdAt;

    @Column(name = "updated_at", nullable = false)
    private OffsetDateTime updatedAt;

    @PrePersist
    protected void onCreate() {
        createdAt = OffsetDateTime.now();
        updatedAt = createdAt;
    }

    @PreUpdate
    protected void onUpdate() {
        updatedAt = OffsetDateTime.now();
    }

    public UUID getId() { return id; }
    public Book getBook() { return book; }
    public Integer getRating() { return rating; }
    public String getReview() { return review; }
    public OffsetDateTime getCreatedAt() { return createdAt; }
    public OffsetDateTime getUpdatedAt() { return updatedAt; }

    public void setBook(Book book) { this.book = book; }
    public void setRating(Integer rating) { this.rating = rating; }
    public void setReview(String review) { this.review = review; }
    public Integer getSpice() { return spice; }
    public void setSpice(Integer value) { this.spice = value; }
    public Integer getFluff() { return fluff; }
    public void setFluff(Integer value) { this.fluff = value; }
    public Integer getTear() { return tear; }
    public void setTear(Integer value) { this.tear = value; }
    public Integer getHumor() { return humor; }
    public void setHumor(Integer value) { this.humor = value; }
    public Boolean getReadAgain() { return readAgain; }
    public void setReadAgain(Boolean value) { this.readAgain = value; }
}
