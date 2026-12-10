
package pl.terenowagra.backend.auth;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Optional;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import java.time.Instant;

public interface RefreshTokenRepository
        extends JpaRepository<RefreshToken, Long> {

    Optional<RefreshToken> findByTokenHash(String tokenHash);

    @Modifying
    @Query("""
    UPDATE RefreshToken r
    SET r.revokedAt = :now
    WHERE r.user.id = :userId
      AND r.revokedAt IS NULL
""")
    int revokeAllByUserId(
            @Param("userId") Long userId,
            @Param("now") Instant now
    );

}
