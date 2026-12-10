
package pl.terenowagra.backend.auth;

import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.Optional;

public interface PasswordResetTokenRepository
        extends JpaRepository<PasswordResetToken, Long> {

    Optional<PasswordResetToken>
    findTopByUser_IdAndUsedAtIsNullAndInvalidatedAtIsNullOrderByCreatedAtDesc(
            Long userId
    );

    Optional<PasswordResetToken>
    findTopByUser_IdOrderBySentAtDesc(Long userId);

    long countByUser_IdAndSentAtGreaterThanEqual(
            Long userId,
            Instant sentAt
    );

    void flush();
}
