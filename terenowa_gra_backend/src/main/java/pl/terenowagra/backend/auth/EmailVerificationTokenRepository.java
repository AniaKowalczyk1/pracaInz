package pl.terenowagra.backend.auth;

import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.Optional;

public interface EmailVerificationTokenRepository
        extends JpaRepository<EmailVerificationToken, Long> {

    // Pobranie aktualnego, aktywnego kodu.
    Optional<EmailVerificationToken>
    findTopByUser_IdAndVerifiedAtIsNullAndInvalidatedAtIsNullOrderByCreatedAtDesc(
            Long userId
    );

    // Pobranie ostatnio wysłanego kodu – także historycznego.
    Optional<EmailVerificationToken>
    findTopByUser_IdOrderBySentAtDesc(Long userId);

    // Liczenie wysłanych kodów w określonym przedziale czasu.
    long countByUser_IdAndSentAtGreaterThanEqual(
            Long userId,
            Instant since
    );
}