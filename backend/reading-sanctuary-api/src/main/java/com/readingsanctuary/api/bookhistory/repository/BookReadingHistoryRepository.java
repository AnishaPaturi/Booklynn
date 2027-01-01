package com.readingsanctuary.api.bookhistory.repository;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import com.readingsanctuary.api.book.enums.ReadingStatus;
import com.readingsanctuary.api.bookhistory.entity.BookReadingHistory;

public interface BookReadingHistoryRepository
        extends JpaRepository<BookReadingHistory, UUID> {

    List<BookReadingHistory> findAllByBook_IdOrderByChangedAtDesc(UUID bookId);

    @Query("SELECT h FROM BookReadingHistory h JOIN FETCH h.book b WHERE b.createdBy.id = :userId ORDER BY h.changedAt DESC")
    List<BookReadingHistory> findAllForLibrary(@Param("userId") UUID userId);

    @Query("SELECT h FROM BookReadingHistory h JOIN FETCH h.book b WHERE b.createdBy.id = :userId AND b.id IN :bookIds ORDER BY h.changedAt DESC")
    List<BookReadingHistory> findForLibraryBooks(@Param("userId") UUID userId,
            @Param("bookIds") java.util.Collection<UUID> bookIds);

    @Query("SELECT h FROM BookReadingHistory h JOIN FETCH h.book b " +
           "WHERE b.createdBy.id = :userId " +
           "AND b.readingStatus <> :deletedStatus " +
           "AND h.newStatus = 'COMPLETED' " +
           "AND h.changedAt >= :start AND h.changedAt <= :end " +
           "ORDER BY h.changedAt ASC")
    List<BookReadingHistory> findCompletedHistoryBetween(
            @Param("userId") UUID userId,
            @Param("start") OffsetDateTime start,
            @Param("end") OffsetDateTime end,
            @Param("deletedStatus") ReadingStatus deletedStatus);
}
