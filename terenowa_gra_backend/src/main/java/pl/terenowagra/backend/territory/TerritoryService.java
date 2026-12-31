
package pl.terenowagra.backend.territory;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.OffsetDateTime;
import java.util.*;

@Service
public class TerritoryService {

    private final JdbcTemplate jdbcTemplate;
    private final H3Service h3Service;

    public TerritoryService(
            JdbcTemplate jdbcTemplate,
            H3Service h3Service
    ) {
        this.jdbcTemplate = jdbcTemplate;
        this.h3Service = h3Service;
    }


    private static final int PUNKTY_ZA_KM = 1;
    private static final int PUNKTY_ZA_NEUTRALNA_KOMORKE = 10;
    private static final int PUNKTY_ZA_PRZEJETA_KOMORKE = 20;
    private static final int ROZDZIELCZOSC_H3 = 10;

    @Transactional
    public int zdobadzPola(Long activityId, Long userId) {
        // Blokujemy rekord aktywności, aby dwie równoległe próby
        // nie rozliczyły tej samej aktywności jednocześnie.
        List<Boolean> aktywnosci = jdbcTemplate.query(
                """
                SELECT territory_settled_at IS NULL
                FROM activities
                WHERE id = ? AND user_id = ?
                FOR UPDATE
                """,
                (rs, rowNum) -> rs.getBoolean(1),
                activityId,
                userId
        );

        if (aktywnosci.isEmpty()) {
            throw new IllegalArgumentException(
                    "Aktywność nie istnieje lub nie należy do użytkownika."
            );
        }

        if (!aktywnosci.get(0)) {
            Integer zapamietanePola = jdbcTemplate.queryForObject(
                    """
                    SELECT newly_claimed_cells
                    FROM activities
                    WHERE id = ? AND user_id = ?
                    """,
                    Integer.class,
                    activityId,
                    userId
            );

            return zapamietanePola == null ? 0 : zapamietanePola;
        }

        jdbcTemplate.update(
                """
                INSERT INTO user_statistics (
                    user_id,
                    total_points,
                    total_distance_meters,
                    activities_count,
                    territories_owned,
                    updated_at
                )
                VALUES (?, 0, 0, 1, 0, NOW())
                ON CONFLICT (user_id)
                DO UPDATE SET
                    activities_count = user_statistics.activities_count + 1,
                    updated_at = NOW()
                """,
                userId
        );

        // Obliczamy dystans z zapisanych punktów GPS.
        Double dystans = jdbcTemplate.queryForObject(
                """
                SELECT COALESCE(SUM(segment_meters), 0)
                FROM (
                    SELECT ST_Distance(
                        location,
                        LAG(location) OVER (
                            PARTITION BY segment_number
                            ORDER BY sequence_number
                        )
                    ) AS segment_meters
                    FROM activity_points
                    WHERE activity_id = ?
                      AND location IS NOT NULL
                ) p
                """,
                Double.class,
                activityId
        );

        double dystansMetry = dystans == null ? 0.0 : dystans;

        // Bierzemy wyłącznie komórki, w których znajdują się zapisane
        // punkty GPS. Nie wyznaczamy komórek pomiędzy punktami trasy.
        List<PunktGPS> punkty = jdbcTemplate.query(
                """
                SELECT
                    ST_Y(location::geometry) AS latitude,
                    ST_X(location::geometry) AS longitude
                FROM activity_points
                WHERE activity_id = ?
                  AND location IS NOT NULL
                ORDER BY sequence_number
                """,
                (rs, rowNum) -> new PunktGPS(
                        rs.getDouble("latitude"),
                        rs.getDouble("longitude")
                ),
                activityId
        );

        Set<String> komorki = new TreeSet<>();

        for (PunktGPS punkt : punkty) {
            komorki.add(
                    h3Service.wyznaczPole(
                            punkt.latitude(),
                            punkt.longitude()
                    )
            );
        }

        int nowePola = 0;
        int punktyZaKomorki = 0;

        for (String cellId : komorki) {
            int punktyZaKomorke = przejmijKomorke(
                    cellId,
                    userId,
                    activityId
            );

            if (punktyZaKomorke > 0) {
                nowePola++;
                punktyZaKomorki += punktyZaKomorke;
            }
        }

        // 1 punkt za każdy pełny kilometr.
        int punktyZaDystans = (int) Math.floor(
                dystansMetry / 1000.0
        ) * PUNKTY_ZA_KM;

        // Nagroda dystansowa jest zapisywana najwyżej raz.
        int zapisanoDystans = jdbcTemplate.update(
                """
                INSERT INTO point_transactions
                    (user_id, activity_id, cell_id, amount, reason, created_at)
                VALUES (?, ?, NULL, ?, 'DISTANCE', NOW())
                ON CONFLICT (activity_id)
                    WHERE activity_id IS NOT NULL
                      AND reason = 'DISTANCE'
                DO NOTHING
                """,
                userId,
                activityId,
                punktyZaDystans
        );

        if (zapisanoDystans > 0) {
            zaktualizujPunktyUzytkownika(
                    userId,
                    punktyZaDystans,
                    dystansMetry
            );
        }

        // Pobieramy sumę wszystkich punktów przyznanych za tę aktywność.
        // Uwzględnia punkty za dystans i przejęte komórki H3.
        Long sumaPunktow = jdbcTemplate.queryForObject(
                """
                SELECT COALESCE(SUM(amount), 0)
                FROM point_transactions
                WHERE activity_id = ?
                """,
                Long.class,
                activityId
        );

        int punktyAktywnosci = Math.toIntExact(
                sumaPunktow == null ? 0L : sumaPunktow
        );

        // Zapisujemy końcowe podsumowanie aktywności.
        jdbcTemplate.update(
                """
                UPDATE activities
                SET points = ?,
                    distance_meters = ?,
                    newly_claimed_cells = ?,
                    territory_settled_at = NOW(),
                    status = 'COMPLETED'
                WHERE id = ? AND user_id = ?
                """,
                punktyAktywnosci,
                dystansMetry,
                nowePola,
                activityId,
                userId
        );

        return nowePola;
    }


    private void zaktualizujPunktyUzytkownika(
            Long userId,
            int punkty,
            double dystansMetry
    ) {
        jdbcTemplate.update(
                """
                INSERT INTO user_statistics (
                    user_id,
                    total_points,
                    total_distance_meters,
                    activities_count,
                    territories_owned,
                    updated_at
                )
                VALUES (?, ?, ?, 0, 0, NOW())
                ON CONFLICT (user_id)
                DO UPDATE SET
                    total_points = user_statistics.total_points
                        + EXCLUDED.total_points,
                    total_distance_meters =
                        user_statistics.total_distance_meters
                        + EXCLUDED.total_distance_meters,
                    updated_at = NOW()
                """,
                userId,
                punkty,
                dystansMetry
        );
    }

    private void odswiezLiczbeTerytoriow(Long userId) {
        jdbcTemplate.update(
                """
                INSERT INTO user_statistics (
                    user_id,
                    total_points,
                    total_distance_meters,
                    activities_count,
                    territories_owned,
                    updated_at
                )
                VALUES (
                    ?, 0, 0, 0,
                    (SELECT COUNT(*) FROM user_cells WHERE user_id = ?),
                    NOW()
                )
                ON CONFLICT (user_id)
                DO UPDATE SET
                    territories_owned = (
                        SELECT COUNT(*)
                        FROM user_cells
                        WHERE user_id = ?
                    ),
                    updated_at = NOW()
                """,
                userId,
                userId,
                userId
        );
    }



    private int przejmijKomorke(
            String cellId,
            Long userId,
            Long activityId
    ) {
        // Transakcyjna blokada komórki — serializuje próby przejęcia.
        jdbcTemplate.query(
                "SELECT pg_advisory_xact_lock(hashtextextended(?, 0))",
                rs -> null,
                cellId
        );

        List<Long> wlasciciele = jdbcTemplate.query(
                """
                SELECT user_id
                FROM user_cells
                WHERE cell_id = ?
                FOR UPDATE
                """,
                (rs, rowNum) -> rs.getLong("user_id"),
                cellId
        );

        Long poprzedniWlasciciel = wlasciciele.isEmpty()
                ? null
                : wlasciciele.get(0);

        if (userId.equals(poprzedniWlasciciel)) {
            return 0;
        }

        int nagroda = poprzedniWlasciciel == null
                ? PUNKTY_ZA_NEUTRALNA_KOMORKE
                : PUNKTY_ZA_PRZEJETA_KOMORKE;

        // Zamykamy poprzedni wpis historii.
        jdbcTemplate.update(
                """
                UPDATE territory_claims
                SET released_at = NOW()
                WHERE cell_id = ?
                  AND released_at IS NULL
                """,
                cellId
        );

        // Zapis aktualnego właściciela.
        jdbcTemplate.update(
                """
                INSERT INTO user_cells
                    (user_id, cell_id, resolution, activity_id, captured_at)
                VALUES (?, ?, ?, ?, NOW())
                ON CONFLICT (cell_id)
                DO UPDATE SET
                    user_id = EXCLUDED.user_id,
                    resolution = EXCLUDED.resolution,
                    activity_id = EXCLUDED.activity_id,
                    captured_at = EXCLUDED.captured_at
                """,
                userId,
                cellId,
                ROZDZIELCZOSC_H3,
                activityId
        );

        // Zapis historii nowego przejęcia.
        jdbcTemplate.update(
                """
                INSERT INTO territory_claims
                    (territory_id, cell_id, user_id,
                     activity_id, claimed_at, released_at)
                VALUES (NULL, ?, ?, ?, NOW(), NULL)
                """,
                cellId,
                userId,
                activityId
        );

        // Jedna transakcja punktowa na komórkę w aktywności.
        int zapisanoNagrode = jdbcTemplate.update(
                """
                INSERT INTO point_transactions
                    (user_id, activity_id, cell_id, amount, reason, created_at)
                VALUES (?, ?, ?, ?, 'CELL_CAPTURE', NOW())
                ON CONFLICT (activity_id, cell_id)
                    WHERE activity_id IS NOT NULL
                      AND cell_id IS NOT NULL
                DO NOTHING
                """,
                userId,
                activityId,
                cellId,
                nagroda
        );

        if (zapisanoNagrode == 0) {
            // Nie powinniśmy normalnie trafić tu przy pierwszym
            // rozliczeniu aktywności. Rzucenie wyjątku wycofa transakcję
            // i zapobiegnie zmianie właściciela bez nagrody.
            throw new IllegalStateException(
                    "Nagroda za tę komórkę została już zapisana."
            );
        }

        // Punkty trafiają do nowego właściciela.
        zaktualizujPunktyUzytkownika(userId, nagroda, 0.0);

        // Odświeżamy liczbę komórek obu graczy.
        odswiezLiczbeTerytoriow(userId);

        if (poprzedniWlasciciel != null) {
            odswiezLiczbeTerytoriow(poprzedniWlasciciel);
        }

        return nagroda;
    }


    private record PunktGPS(
            double latitude,
            double longitude
    ) {}


    public List<String> pobierzZdobytePola(Long userId) {
        return jdbcTemplate.queryForList(
                """
                SELECT cell_id
                FROM user_cells
                WHERE user_id = ?
                ORDER BY captured_at DESC
                """,
                String.class,
                userId
        );
    }

    public List<Map<String, Object>> pobierzGeometriePol(Long userId) {

        List<String> cellIds = pobierzZdobytePola(userId);

        List<Map<String, Object>> wynik = new ArrayList<>();

        for (String cellId : cellIds) {
            Map<String, Object> pole = new HashMap<>();

            pole.put("cellId", cellId);
            pole.put("userId", userId);
            pole.put(
                    "vertices",
                    h3Service.pobierzGranicePola(cellId)
            );

            wynik.add(pole);
        }

        return wynik;
    }

    public Map<String, Long> pobierzWlascicieliKomorek(
            List<String> cellIds
    ) {
        if (cellIds == null || cellIds.isEmpty()) {
            return Collections.emptyMap();
        }

        List<String> unikalneCellIds = cellIds.stream()
                .filter(Objects::nonNull)
                .distinct()
                .toList();

        if (unikalneCellIds.isEmpty()) {
            return Collections.emptyMap();
        }

        String placeholders = String.join(
                ",",
                Collections.nCopies(unikalneCellIds.size(), "?")
        );

        String sql = """
            SELECT cell_id, user_id
            FROM user_cells
            WHERE cell_id IN (%s)
            """.formatted(placeholders);

        Map<String, Long> wynik = new HashMap<>();

        jdbcTemplate.query(
                sql,
                rs -> {
                    wynik.put(
                            rs.getString("cell_id"),
                            rs.getLong("user_id")
                    );
                },
                unikalneCellIds.toArray()
        );

        return wynik;
    }

    public List<Map<String, Object>> pobierzSiatkeZWlascicielami(
            double minLat,
            double minLng,
            double maxLat,
            double maxLng
    ) {
        // 1. Pobierz komórki dla widocznego obszaru.
        List<Map<String, Object>> komorki =
                h3Service.pobierzSiatke(
                        minLat,
                        minLng,
                        maxLat,
                        maxLng
                );

        // 2. Pobierz identyfikatory komórek.
        List<String> cellIds = komorki.stream()
                .map(komorka -> (String) komorka.get("cellId"))
                .toList();

        // 3. Pobierz właścicieli tylko tych komórek.
        Map<String, Long> wlasciciele =
                pobierzWlascicieliKomorek(cellIds);

        // 4. Dodaj userId do każdej komórki.
        for (Map<String, Object> komorka : komorki) {
            String cellId = (String) komorka.get("cellId");

            komorka.put("userId", wlasciciele.get(cellId));
        }

        // 5. Zwróć gotową siatkę.
        return komorki;
    }


    public List<Map<String, Object>> pobierzHistorie(Long userId) {

        return jdbcTemplate.query(
                """
                SELECT
                    activity_id,
                    cell_id,
                    claimed_at,
                    released_at
                FROM territory_claims
                WHERE user_id = ?
                ORDER BY claimed_at DESC
                """,
                (rs, rowNum) -> {
                    Map<String, Object> wpis = new LinkedHashMap<>();

                    OffsetDateTime claimedAt =
                            rs.getObject("claimed_at", OffsetDateTime.class);

                    OffsetDateTime releasedAt =
                            rs.getObject("released_at", OffsetDateTime.class);

                    String cellId = rs.getString("cell_id");

                    wpis.put(
                            "activityId",
                            rs.getObject("activity_id", Long.class)
                    );

                    wpis.put("cellId", cellId);
                    wpis.put("claimedAt", claimedAt);
                    wpis.put("releasedAt", releasedAt);
                    wpis.put("active", releasedAt == null);

                    // Granice sześciokątnej komórki H3.
                    wpis.put(
                            "vertices",
                            h3Service.pobierzGranicePola(cellId)
                    );

                    return wpis;
                },
                userId
        );
    }

}
