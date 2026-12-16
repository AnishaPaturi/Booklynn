package com.readingsanctuary.api.user.repository;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Lock;
import jakarta.persistence.LockModeType;
import org.springframework.data.repository.query.Param;

import com.readingsanctuary.api.user.entity.User;

public interface UserRepository extends JpaRepository<User, UUID> {
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT u FROM User u WHERE u.id = :userId")
    Optional<User> lockBookImports(@Param("userId") UUID userId);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT u FROM User u WHERE u.recoveryCodeHash = :hash")
    Optional<User> lockRecoveryCode(@Param("hash") String hash);

    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("DELETE FROM User u WHERE u.id = :userId")
    int deleteAccountRow(@Param("userId") UUID userId);

    boolean existsByEmailIgnoreCase(String email);
    Optional<User> findByEmailIgnoreCase(String email);
    Optional<User> findFirstByDisplayNameIgnoreCase(String displayName);
    List<User> findAllByDisplayNameIgnoreCase(String displayName);
    Optional<User> findByDisplayNameIgnoreCase(String displayName);
    Optional<User> findByGoogleSub(String googleSub);

    @Query("SELECT u FROM User u WHERE " +
           "LOWER(u.email) = LOWER(:input) OR " +
           "LOWER(u.email) LIKE LOWER(CONCAT(:input, '@%')) OR " +
           "LOWER(u.displayName) = LOWER(:input) OR " +
           "LOWER(REPLACE(u.displayName, ' ', '')) = LOWER(REPLACE(:input, ' ', '')) OR " +
           "LOWER(u.displayName) LIKE LOWER(CONCAT(:input, ' %'))")
    List<User> findLoginCandidates(@Param("input") String input);
}
