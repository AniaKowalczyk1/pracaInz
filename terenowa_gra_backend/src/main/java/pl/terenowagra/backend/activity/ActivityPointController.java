
package pl.terenowagra.backend.activity;

import jakarta.validation.Valid;
import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.sql.Timestamp;
import java.util.List;

@RestController
@RequestMapping("/api/activities")
public class ActivityPointController {

    private final ActivityRepository activityRepository;
    private final JdbcTemplate jdbcTemplate;

    public ActivityPointController(
            ActivityRepository activityRepository,
            JdbcTemplate jdbcTemplate
    ) {
        this.activityRepository = activityRepository;
        this.jdbcTemplate = jdbcTemplate;
    }

    public record CreatePointRequest(
            @NotNull
            @DecimalMin("-90.0")
            @DecimalMax("90.0")
            Double latitude,

            @NotNull
            @DecimalMin("-180.0")
            @DecimalMax("180.0")
            Double longitude,

            @NotNull
            java.time.Instant recordedAt,

            @PositiveOrZero
            Double accuracyMeters,

            @PositiveOrZero
            Integer segmentNumber
    ) {}

    @PostMapping("/{activityId}/points")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public int savePoints(
            @PathVariable Long activityId,
            @Valid @RequestBody List<@Valid CreatePointRequest> points,
            Authentication authentication
    ) {
        if (authentication == null
                || !authentication.isAuthenticated()) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować."
            );
        }

        final Long userId;

        try {
            userId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik."
            );
        }

        Boolean moznaZapisac = jdbcTemplate.query(
                """
                SELECT territory_settled_at IS NULL
                FROM activities
                WHERE id = ? AND user_id = ?
                FOR UPDATE
                """,
                rs -> rs.next() ? rs.getBoolean(1) : null,
                activityId,
                userId
        );

        if (moznaZapisac == null) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND,
                    "Nie znaleziono aktywności."
            );
        }

        if (!moznaZapisac) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Aktywność została już rozliczona. Nie można zmienić GPS."
            );
        }

        if (points == null || points.isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Lista punktów GPS jest pusta."
            );
        }

        String sql = """
            INSERT INTO activity_points
                (activity_id, sequence_number, segment_number, recorded_at,
                 location, accuracy_meters)
            VALUES (
                ?, ?, ?, ?,
                ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography,
                ?
            )
            """;

        // Ponowne wysłanie całej trasy zastępuje poprzedni zestaw punktów.
        // Dzięki temu retry nie tworzy duplikatów.
        jdbcTemplate.update(
                "DELETE FROM activity_points WHERE activity_id = ?",
                activityId
        );

        for (int i = 0; i < points.size(); i++) {
            CreatePointRequest point = points.get(i);

            int segmentNumber = point.segmentNumber() != null
                    ? point.segmentNumber()
                    : 0;

            jdbcTemplate.update(
                    sql,
                    activityId,
                    i,
                    segmentNumber,
                    Timestamp.from(point.recordedAt()),
                    point.longitude(),
                    point.latitude(),
                    point.accuracyMeters()
            );
        }

        return points.size();
    }
}
