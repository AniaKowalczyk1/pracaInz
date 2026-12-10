
package pl.terenowagra.backend.auth;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface UserRepository extends JpaRepository<User, Long> {

    Optional<User> findByUsername(String username);

    Optional<User> findByEmailIgnoreCase(String email);

    boolean existsByUsername(String username);

    boolean existsByEmailIgnoreCase(String email);

    @Query("""
        SELECT u
        FROM User u
        WHERE u.active = true
          AND u.id <> :currentUserId
          AND LOWER(u.username) LIKE
              LOWER(CONCAT('%', :query, '%'))
        """)
    Page<User> searchActiveUsers(
            @Param("currentUserId") Long currentUserId,
            @Param("query") String query,
            Pageable pageable
    );

    @Query("""
    SELECT u
    FROM User u
    WHERE u.active = true
      AND u.id = :userId
      AND u.id <> :currentUserId
    """)
    Optional<User> findActiveUserByIdForSearch(
            @Param("userId") Long userId,
            @Param("currentUserId") Long currentUserId
    );

    boolean existsByUsernameAndIdNot(String username, Long id);

    boolean existsByEmailIgnoreCaseAndIdNot(String email, Long id);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT u FROM User u WHERE LOWER(u.email) = LOWER(:email)")
    Optional<User> findByEmailIgnoreCaseForUpdate(
            @Param("email") String email
    );

}
