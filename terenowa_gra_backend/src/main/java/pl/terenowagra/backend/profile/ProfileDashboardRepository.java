package pl.terenowagra.backend.profile;

import org.springframework.dao.EmptyResultDataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import pl.terenowagra.backend.profile.dto.*;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.List;

@Repository
public class ProfileDashboardRepository {

    private final JdbcTemplate jdbcTemplate;

    public ProfileDashboardRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    // =====================================================
    // PROFIL
    // =====================================================

    public ProfileData pobierzProfil(long userId) {
        return jdbcTemplate.queryForObject("""
                SELECT id, username, avatar_url
                FROM users
                WHERE id = ?
                  AND is_active = TRUE
                """,
                (rs, rowNum) -> new ProfileData(
                        rs.getLong("id"),
                        rs.getString("username"),
                        rs.getString("avatar_url") == null
                                ? ""
                                : rs.getString("avatar_url")
                ),
                userId
        );
    }

    // =====================================================
    // STATYSTYKI
    // =====================================================

    public StatisticsData pobierzStatystyki(long userId) {
        try {
            return jdbcTemplate.queryForObject("""
                    SELECT
                        COALESCE(total_points, 0) AS total_points,
                        COALESCE(total_distance_meters, 0) AS total_distance,
                        COALESCE(activities_count, 0) AS activities_count,
                        COALESCE(territories_owned, 0) AS territories_owned
                    FROM user_statistics
                    WHERE user_id = ?
                    """,
                    (rs, rowNum) -> new StatisticsData(
                            rs.getLong("total_points"),
                            rs.getLong("total_distance"),
                            rs.getLong("activities_count"),
                            rs.getLong("territories_owned")
                    ),
                    userId
            );
        } catch (EmptyResultDataAccessException e) {
            return new StatisticsData(0, 0, 0, 0);
        }
    }

    // =====================================================
    // OSTATNIA AKTYWNOŚĆ
    // =====================================================

    public LastActivityData pobierzOstatniaAktywnosc(long userId) {
        List<LastActivityData> wyniki = jdbcTemplate.query("""
                SELECT
                    id,
                    start_time,
                    distance_meters,
                    duration_seconds,
                    points
                FROM activities
                WHERE user_id = ?
                ORDER BY start_time DESC
                LIMIT 1
                """,
                (rs, rowNum) -> mapujAktywnosc(rs),
                userId
        );

        return wyniki.isEmpty() ? null : wyniki.get(0);
    }

    private LastActivityData mapujAktywnosc(ResultSet rs)
            throws SQLException {

        var timestamp = rs.getTimestamp("start_time");

        return new LastActivityData(
                rs.getLong("id"),
                timestamp == null ? null : timestamp.toInstant(),
                rs.getLong("distance_meters"),
                rs.getLong("duration_seconds"),
                rs.getLong("points")
        );
    }


}