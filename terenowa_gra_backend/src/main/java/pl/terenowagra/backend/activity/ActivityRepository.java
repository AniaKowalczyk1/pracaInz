
package pl.terenowagra.backend.activity;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface ActivityRepository extends JpaRepository<Activity, Long> {

    List<Activity> findAllByUserId(Long userId);

    Optional<Activity> findByIdAndUserId(Long id, Long userId);

    Optional<Activity> findByUserIdAndClientRequestId(
            Long userId,
            UUID clientRequestId
    );
}
