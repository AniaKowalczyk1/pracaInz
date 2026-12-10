
package pl.terenowagra.backend.friends;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.Modifying;
import org.springframework.transaction.annotation.Transactional;

public interface FriendshipRepository
        extends JpaRepository<Friendship, Long> {

    @Query("""
        SELECT f
        FROM Friendship f
        WHERE f.status IN ('PENDING', 'ACCEPTED')
          AND (
              (f.requesterId = :userId
               AND f.addresseeId IN :otherIds)
              OR
              (f.addresseeId = :userId
               AND f.requesterId IN :otherIds)
          )
        """)
    List<Friendship> findActiveRelations(
            @Param("userId") Long userId,
            @Param("otherIds") Collection<Long> otherIds
    );

    boolean existsByRequesterIdAndAddresseeIdAndStatus(
            Long requesterId,
            Long addresseeId,
            String status
    );

    List<Friendship> findByAddresseeIdAndStatus(
            Long addresseeId,
            String status
    );

    java.util.Optional<Friendship> findByIdAndAddresseeIdAndStatus(
            Long id,
            Long addresseeId,
            String status
    );


    @Query("""
    SELECT f
    FROM Friendship f
    WHERE f.status = 'ACCEPTED'
      AND (
          f.requesterId = :userId
          OR f.addresseeId = :userId
      )
    ORDER BY f.updatedAt DESC
    """)
    List<Friendship> findAcceptedFriends(
            @Param("userId") Long userId
    );



    @Query("""
    SELECT f FROM Friendship f
    WHERE f.status = 'ACCEPTED'
      AND (
          (f.requesterId = :userId AND f.addresseeId = :friendId)
          OR
          (f.requesterId = :friendId AND f.addresseeId = :userId)
      )
    """)
    Optional<Friendship> findAcceptedFriendshipBetween(
            @Param("userId") Long userId,
            @Param("friendId") Long friendId
    );
}
