
package pl.terenowagra.backend.ranking;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import pl.terenowagra.backend.ranking.dto.RankingEntry;

import java.util.List;

@Service
public class RankingService {

    private final JdbcTemplate jdbcTemplate;

    public RankingService(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    // =====================================================
    // RANKING OGÓLNY I TYGODNIOWY
    // =====================================================

    public List<RankingEntry> pobierzRankingOgolem(int limit) {
        return pobierzRanking(false, limit);
    }

    public List<RankingEntry> pobierzRankingTygodniowo(int limit) {
        return pobierzRanking(true, limit);
    }

    public RankingEntry pobierzMojaPozycjeOgolem(long userId) {
        return pobierzMojaPozycje(false, userId);
    }

    public RankingEntry pobierzMojaPozycjeTygodniowo(long userId) {
        return pobierzMojaPozycje(true, userId);
    }

    private List<RankingEntry> pobierzRanking(
            boolean tygodniowy,
            int limit
    ) {
        String sql = sqlRankingu(tygodniowy, false);

        return jdbcTemplate.query(
                sql,
                this::mapujRankingEntry,
                limit
        );
    }

    private RankingEntry pobierzMojaPozycje(
            boolean tygodniowy,
            long userId
    ) {
        String sql = sqlRankingu(tygodniowy, true);

        List<RankingEntry> wyniki = jdbcTemplate.query(
                sql,
                this::mapujRankingEntry,
                userId
        );

        return wyniki.isEmpty() ? null : wyniki.get(0);
    }

    private String sqlRankingu(
            boolean tygodniowy,
            boolean tylkoMojaPozycja
    ) {
        String bounds = tygodniowy
                ? """
                  WITH bounds AS (
                      SELECT date_trunc(
                          'week',
                          CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Warsaw'
                      ) AS week_start
                  ),
                  """
                : "WITH ";

        String crossJoin = tygodniowy
                ? "CROSS JOIN bounds b "
                : "";

        String filtrTygodnia = tygodniowy
                ? """
                  AND pt.created_at >=
                      (b.week_start AT TIME ZONE 'Europe/Warsaw')
                  AND pt.created_at <
                      ((b.week_start + INTERVAL '1 week')
                          AT TIME ZONE 'Europe/Warsaw')
                  """
                : "";

        String filtrUzytkownika = tylkoMojaPozycja
                ? "WHERE user_id = ? "
                : "";

        String limitSql = tylkoMojaPozycja
                ? ""
                : "LIMIT ?";

        return bounds + """
                totals AS (
                    SELECT
                        u.id AS user_id,
                        u.username,
                        u.avatar_url,
                        COALESCE(SUM(pt.amount), 0)::bigint AS points
                    FROM users u
                    """ + crossJoin + """
                    LEFT JOIN point_transactions pt
                        ON pt.user_id = u.id
                    """ + filtrTygodnia + """
                    WHERE u.is_active = TRUE
                    GROUP BY u.id, u.username, u.avatar_url
                ),
                ranked AS (
                    SELECT
                        ROW_NUMBER() OVER (
                            ORDER BY points DESC, username ASC
                        ) AS position,
                        user_id,
                        username,
                        avatar_url,
                        points
                    FROM totals
                )
                SELECT position, user_id, username, avatar_url, points
                FROM ranked
                """ + filtrUzytkownika + """
                ORDER BY position
                """ + limitSql;
    }

    // =====================================================
    // RANKING ZNAJOMYCH
    // =====================================================

    public List<RankingEntry> pobierzRankingZnajomych(
            long userId,
            boolean tygodniowy,
            int limit
    ) {
        String sql = sqlRankinguZnajomych(tygodniowy, false);

        return jdbcTemplate.query(
                sql,
                this::mapujRankingEntry,
                userId,
                userId,
                userId,
                limit
        );
    }

    public RankingEntry pobierzMojaPozycjeWsrodZnajomych(
            long userId,
            boolean tygodniowy
    ) {
        String sql = sqlRankinguZnajomych(tygodniowy, true);

        List<RankingEntry> wyniki = jdbcTemplate.query(
                sql,
                this::mapujRankingEntry,
                userId,
                userId,
                userId,
                userId
        );

        return wyniki.isEmpty() ? null : wyniki.get(0);
    }

    private String sqlRankinguZnajomych(
            boolean tygodniowy,
            boolean tylkoMojaPozycja
    ) {
        String bounds = tygodniowy
                ? """
                  WITH bounds AS (
                      SELECT date_trunc(
                          'week',
                          CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Warsaw'
                      ) AS week_start
                  ),
                  """
                : "WITH ";

        String crossJoin = tygodniowy
                ? "CROSS JOIN bounds b "
                : "";

        String filtrTygodnia = tygodniowy
                ? """
                  AND pt.created_at >=
                      (b.week_start AT TIME ZONE 'Europe/Warsaw')
                  AND pt.created_at <
                      ((b.week_start + INTERVAL '1 week')
                          AT TIME ZONE 'Europe/Warsaw')
                  """
                : "";

        String filtrUzytkownika = tylkoMojaPozycja
                ? "WHERE user_id = ? "
                : "";

        String limitSql = tylkoMojaPozycja
                ? ""
                : "LIMIT ?";

        return bounds + """
                friends AS (
                    SELECT requester_id AS user_id
                    FROM friendships
                    WHERE status = 'ACCEPTED'
                      AND addressee_id = ?

                    UNION

                    SELECT addressee_id AS user_id
                    FROM friendships
                    WHERE status = 'ACCEPTED'
                      AND requester_id = ?

                    UNION

                    SELECT ? AS user_id
                ),
                totals AS (
                    SELECT
                        u.id AS user_id,
                        u.username,
                        u.avatar_url,
                        COALESCE(SUM(pt.amount), 0)::bigint AS points
                    FROM users u
                    JOIN friends f
                        ON f.user_id = u.id
                    """ + crossJoin + """
                    LEFT JOIN point_transactions pt
                        ON pt.user_id = u.id
                    """ + filtrTygodnia + """
                    WHERE u.is_active = TRUE
                    GROUP BY u.id, u.username, u.avatar_url
                ),
                ranked AS (
                    SELECT
                        ROW_NUMBER() OVER (
                            ORDER BY points DESC, username ASC
                        ) AS position,
                        user_id,
                        username,
                        avatar_url,
                        points
                    FROM totals
                )
                SELECT position, user_id, username, avatar_url, points
                FROM ranked
                """ + filtrUzytkownika + """
                ORDER BY position
                """ + limitSql;
    }

    // =====================================================
    // METODY DLA PROFILE DASHBOARD
    // =====================================================

    public Integer pobierzPozycjeOgolem(long userId) {
        RankingEntry entry = pobierzMojaPozycjeOgolem(userId);
        return entry == null ? null : entry.position();
    }

    public Integer pobierzPozycjeTygodniowo(long userId) {
        RankingEntry entry = pobierzMojaPozycjeTygodniowo(userId);
        return entry == null ? null : entry.position();
    }

    public Integer pobierzPozycjeWsrodZnajomych(long userId) {
        RankingEntry entry =
                pobierzMojaPozycjeWsrodZnajomych(userId, false);

        return entry == null ? null : entry.position();
    }

    public Integer pobierzPozycjeWsrodZnajomychTygodniowo(
            long userId
    ) {
        RankingEntry entry =
                pobierzMojaPozycjeWsrodZnajomych(userId, true);

        return entry == null ? null : entry.position();
    }

    // =====================================================
    // MAPOWANIE
    // =====================================================

    private RankingEntry mapujRankingEntry(
            java.sql.ResultSet rs,
            int rowNum
    ) throws java.sql.SQLException {
        return new RankingEntry(
                rs.getInt("position"),
                rs.getLong("user_id"),
                rs.getString("username"),
                rs.getString("avatar_url"),
                rs.getLong("points")
        );
    }
}
