
package pl.terenowagra.backend.activity;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;

@Repository
public class ActivityHistoryRepository {

    private final JdbcTemplate jdbcTemplate;

    public ActivityHistoryRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    // Dane jednej aktywności do wyświetlenia na liście lub w szczegółach.
    public record ActivityRow(
            Long id,
            Instant startTime,
            Instant endTime,
            double distanceMeters,
            long durationSeconds,
            int points,
            String status
    ) {}

    // Jedna komórka zdobyta podczas aktywności.
    public record CellHistoryRow(
            String cellId,
            Instant capturedAt
    ) {}


    public record FriendActivityRow(
            Long id,
            Long userId,
            String username,
            String avatarUrl,
            Instant startTime,
            Instant endTime,
            double distanceMeters,
            long durationSeconds,
            int points,
            String status
    ) {}


    // Pobranie strony historii aktywności użytkownika.
    public List<ActivityRow> pobierzListe(
            Long userId,
            int limit,
            long offset
    ) {
        String sql = """
                SELECT id,
                       start_time,
                       end_time,
                       distance_meters,
                       duration_seconds,
                       points,
                       status
                FROM activities
                WHERE user_id = ?
                ORDER BY start_time DESC NULLS LAST, id DESC
                LIMIT ? OFFSET ?
                """;

        return jdbcTemplate.query(
                sql,
                (rs, rowNum) -> mapActivity(rs),
                userId,
                limit,
                offset
        );
    }

    // Liczba wszystkich aktywności użytkownika.
    public long policzAktywnosci(Long userId) {
        Long count = jdbcTemplate.queryForObject(
                """
                SELECT COUNT(*)
                FROM activities
                WHERE user_id = ?
                """,
                Long.class,
                userId
        );

        return count != null ? count : 0L;
    }

    // Pobranie jednej aktywności z kontrolą właściciela.
    public ActivityRow pobierzAktywnosc(
            Long activityId,
            Long userId
    ) {
        List<ActivityRow> result = jdbcTemplate.query(
                """
                SELECT id,
                       start_time,
                       end_time,
                       distance_meters,
                       duration_seconds,
                       points,
                       status
                FROM activities
                WHERE id = ?
                  AND user_id = ?
                """,
                (rs, rowNum) -> mapActivity(rs),
                activityId,
                userId
        );

        return result.isEmpty() ? null : result.get(0);
    }

    // Pobranie punktów GPS w kolejności ich zapisania.
    public List<pl.terenowagra.backend.activity.dto.ActivityPointResponse>
    pobierzPunktyTrasy(Long activityId) {

        return jdbcTemplate.query(
                """
                SELECT
                    ST_Y(location::geometry) AS latitude,
                    ST_X(location::geometry) AS longitude,
                    recorded_at,
                    sequence_number,
                    accuracy_meters,
                    segment_number
                FROM activity_points
                WHERE activity_id = ?
                  AND location IS NOT NULL
                ORDER BY sequence_number ASC
                """,
                (rs, rowNum) -> new pl.terenowagra.backend.activity.dto.ActivityPointResponse(
                        rs.getDouble("latitude"),
                        rs.getDouble("longitude"),
                        odczytajInstant(rs, "recorded_at"),
                        rs.getInt("sequence_number"),
                        rs.getObject("accuracy_meters", Double.class),
                        rs.getInt("segment_number")
                ),
                activityId
        );
    }

    // Pobranie komórek, które zostały zdobyte w danej aktywności.
    public List<CellHistoryRow> pobierzKomorkiZHistorii(
            Long activityId,
            Long userId
    ) {
        return jdbcTemplate.query(
                """
                SELECT DISTINCT ON (cell_id)
                       cell_id,
                       claimed_at
                FROM territory_claims
                WHERE activity_id = ?
                  AND user_id = ?
                  AND cell_id IS NOT NULL
                ORDER BY cell_id, claimed_at ASC
                """,
                (rs, rowNum) -> new CellHistoryRow(
                        rs.getString("cell_id"),
                        odczytajInstant(rs, "claimed_at")
                ),
                activityId,
                userId
        );
    }

    private ActivityRow mapActivity(ResultSet rs) throws SQLException {
        return new ActivityRow(
                rs.getLong("id"),
                odczytajInstant(rs, "start_time"),
                odczytajInstant(rs, "end_time"),
                rs.getDouble("distance_meters"),
                rs.getLong("duration_seconds"),
                rs.getInt("points"),
                rs.getString("status")
        );
    }

    private Instant odczytajInstant(
            ResultSet rs,
            String column
    ) throws SQLException {
        Timestamp timestamp = rs.getTimestamp(column);
        return timestamp != null ? timestamp.toInstant() : null;
    }

    public List<FriendActivityRow> pobierzListeZnajomych(
            Long currentUserId,
            int limit,
            long offset
    ) {
        String sql = """
        WITH accepted_friends AS (
            SELECT DISTINCT
                CASE
                    WHEN requester_id = ? THEN addressee_id
                    ELSE requester_id
                END AS friend_id
            FROM friendships
            WHERE status = 'ACCEPTED'
              AND (requester_id = ? OR addressee_id = ?)
        )
        SELECT
            a.id,
            a.user_id,
            u.username,
            COALESCE(u.avatar_url, '') AS avatar_url,
            a.start_time,
            a.end_time,
            a.distance_meters,
            a.duration_seconds,
            a.points,
            a.status
        FROM activities a
        JOIN accepted_friends f ON f.friend_id = a.user_id
        JOIN users u ON u.id = a.user_id
        WHERE a.end_time IS NOT NULL
          AND u.is_active = TRUE
        ORDER BY a.start_time DESC NULLS LAST, a.id DESC
        LIMIT ? OFFSET ?
        """;

        return jdbcTemplate.query(
                sql,
                (rs, rowNum) -> new FriendActivityRow(
                        rs.getLong("id"),
                        rs.getLong("user_id"),
                        rs.getString("username"),
                        rs.getString("avatar_url"),
                        rs.getTimestamp("start_time") != null
                                ? rs.getTimestamp("start_time").toInstant()
                                : null,
                        rs.getTimestamp("end_time") != null
                                ? rs.getTimestamp("end_time").toInstant()
                                : null,
                        rs.getDouble("distance_meters"),
                        rs.getLong("duration_seconds"),
                        rs.getInt("points"),
                        rs.getString("status")
                ),
                currentUserId,
                currentUserId,
                currentUserId,
                limit,
                offset
        );
    }

    public long policzAktywnosciZnajomych(Long currentUserId) {
        String sql = """
        WITH accepted_friends AS (
            SELECT DISTINCT
                CASE
                    WHEN requester_id = ? THEN addressee_id
                    ELSE requester_id
                END AS friend_id
            FROM friendships
            WHERE status = 'ACCEPTED'
              AND (requester_id = ? OR addressee_id = ?)
        )
        SELECT COUNT(*)
        FROM activities a
        JOIN accepted_friends f ON f.friend_id = a.user_id
        JOIN users u ON u.id = a.user_id
        WHERE a.end_time IS NOT NULL
          AND u.is_active = TRUE
        """;

        Long count = jdbcTemplate.queryForObject(
                sql,
                Long.class,
                currentUserId,
                currentUserId,
                currentUserId
        );

        return count != null ? count : 0L;
    }


    public Long pobierzWlascicielaAktywnosci(Long activityId) {
        String sql = """
        SELECT a.user_id
        FROM activities a
        JOIN users u ON u.id = a.user_id
        WHERE a.id = ?
          AND u.is_active = TRUE
        """;

        List<Long> owners = jdbcTemplate.query(
                sql,
                (rs, rowNum) -> rs.getLong("user_id"),
                activityId
        );

        return owners.isEmpty() ? null : owners.get(0);
    }

    // Pobranie aktywności konkretnego znajomego.
    public List<ActivityRow> pobierzListeZnajomego(
            Long userId,
            int limit,
            long offset
    ) {
        String sql = """
            SELECT id,
                   start_time,
                   end_time,
                   distance_meters,
                   duration_seconds,
                   points,
                   status
            FROM activities
            WHERE user_id = ?
              AND end_time IS NOT NULL
            ORDER BY start_time DESC NULLS LAST, id DESC
            LIMIT ? OFFSET ?
            """;

        return jdbcTemplate.query(
                sql,
                (rs, rowNum) -> mapActivity(rs),
                userId,
                limit,
                offset
        );
    }

    // Liczba zakończonych aktywności konkretnego znajomego.
    public long policzAktywnosciZnajomego(Long userId) {
        Long count = jdbcTemplate.queryForObject(
                """
                SELECT COUNT(*)
                FROM activities
                WHERE user_id = ?
                  AND end_time IS NOT NULL
                """,
                Long.class,
                userId
        );

        return count != null ? count : 0L;
    }
}
