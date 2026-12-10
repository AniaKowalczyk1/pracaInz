package pl.terenowagra.backend.activity;

import jakarta.transaction.Transactional;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

@RestController
@RequestMapping("/api/activities")
public class ActivityController {

    private final ActivityRepository repository;
    private final JdbcTemplate jdbcTemplate;

    public ActivityController(ActivityRepository repository, JdbcTemplate jdbcTemplate) {
        this.repository = repository;
        this.jdbcTemplate = jdbcTemplate;
    }

    public record CreateActivityRequest(
            @NotNull UUID clientRequestId,
            @NotNull Instant startTime,
            Instant endTime,
            @PositiveOrZero double distanceMeters,
            @Min(0) long durationSeconds
    ) {}

    private Long getAuthenticatedUserId(Authentication authentication) {
        if (authentication == null || !authentication.isAuthenticated()) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować, aby wykonać tę operację."
            );
        }

        try {
            return Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nie udało się odczytać użytkownika z tokenu."
            );
        }
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public Activity create(
            @Valid @RequestBody CreateActivityRequest request,
            Authentication authentication
    ) {
        Long userId = getAuthenticatedUserId(authentication);

        if (request.endTime() != null
                && request.endTime().isBefore(request.startTime())) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Koniec aktywności nie może być przed jej rozpoczęciem."
            );
        }

        Long activityId = jdbcTemplate.queryForObject(
                """
                INSERT INTO activities (
                    user_id,
                    client_request_id,
                    start_time,
                    end_time,
                    distance_meters,
                    duration_seconds,
                    points,
                    status,
                    created_at,
                    newly_claimed_cells
                )
                VALUES (?, ?, ?, ?, ?, ?, 0, 'IN_PROGRESS', NOW(), 0)
                ON CONFLICT (user_id, client_request_id)
                WHERE client_request_id IS NOT NULL
                DO UPDATE SET
                    client_request_id = EXCLUDED.client_request_id
                RETURNING id
                """,
                Long.class,
                userId,
                request.clientRequestId(),
                Timestamp.from(request.startTime()),
                request.endTime() != null
                        ? Timestamp.from(request.endTime())
                        : null,
                request.distanceMeters(),
                request.durationSeconds()
        );

        return repository.findByIdAndUserId(activityId, userId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.INTERNAL_SERVER_ERROR,
                        "Nie udało się odczytać utworzonej aktywności."
                ));
    }

    @GetMapping
    public List<Activity> getAll(Authentication authentication) {
        Long userId = getAuthenticatedUserId(authentication);
        return repository.findAllByUserId(userId);
    }

    @GetMapping("/{id}")
    public Activity getById(
            @PathVariable Long id,
            Authentication authentication
    ) {
        Long userId = getAuthenticatedUserId(authentication);

        return repository.findByIdAndUserId(id, userId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono aktywności o podanym ID."
                ));
    }


    @GetMapping("/{id}/summary")
    public Map<String, Object> getActivitySummary(
            @PathVariable Long id,
            Authentication authentication
    ) {
        Long userId = getAuthenticatedUserId(authentication);

        // Sprawdzamy, czy aktywność należy do zalogowanego użytkownika.
        if (repository.findByIdAndUserId(id, userId).isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND,
                    "Nie znaleziono aktywności."
            );
        }

        Map<String, Object> activity = jdbcTemplate.queryForMap(
                """
                SELECT
                    points,
                    distance_meters,
                    duration_seconds,
                    newly_claimed_cells,
                    status
                FROM activities
                WHERE id = ? AND user_id = ?
                """,
                id,
                userId
        );

        Map<String, Object> rewards = jdbcTemplate.queryForMap(
                """
                SELECT
                    COALESCE(SUM(amount) FILTER (
                        WHERE reason = 'DISTANCE'
                    ), 0) AS distance_points,
    
                    COALESCE(SUM(amount) FILTER (
                        WHERE reason = 'CELL_CAPTURE' AND amount = 10
                    ), 0) AS neutral_points,
    
                    COALESCE(COUNT(*) FILTER (
                        WHERE reason = 'CELL_CAPTURE' AND amount = 10
                    ), 0) AS neutral_cells,
    
                    COALESCE(SUM(amount) FILTER (
                        WHERE reason = 'CELL_CAPTURE' AND amount = 20
                    ), 0) AS enemy_points,
    
                    COALESCE(COUNT(*) FILTER (
                        WHERE reason = 'CELL_CAPTURE' AND amount = 20
                    ), 0) AS enemy_cells
    
                FROM point_transactions
                WHERE activity_id = ?
                """,
                id
        );

        Map<String, Object> result = new java.util.HashMap<>();
        result.putAll(activity);
        result.putAll(rewards);

        return result;
    }

}
