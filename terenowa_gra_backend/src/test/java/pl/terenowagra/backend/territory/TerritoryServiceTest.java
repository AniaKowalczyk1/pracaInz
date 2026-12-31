package pl.terenowagra.backend.territory;

import org.mockito.junit.jupiter.MockitoSettings;
import org.mockito.quality.Strictness;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
@MockitoSettings(strictness = Strictness.LENIENT)
class TerritoryServiceTest {

    @Mock
    private JdbcTemplate jdbcTemplate;

    @Mock
    private H3Service h3Service;

    private TerritoryService territoryService;

    private static final Long ACTIVITY_ID = 100L;
    private static final Long USER_A = 1L;
    private static final Long USER_B = 2L;
    private static final String CELL_ID = "8a1f184a547ffff";

    @BeforeEach
    void setUp() {
        territoryService = new TerritoryService(jdbcTemplate, h3Service);
    }

    /**
     * Pomocnicza metoda ustawiająca zachowanie zapytań wspólnych dla każdego testu.
     */
    private void przygotujAktywnosc(double dystansMetry, Long poprzedniWlasciciel, long sumaPunktow) {
        // 1. Aktywność istnieje i nie jest jeszcze rozliczona (territory_settled_at IS NULL)
        when(jdbcTemplate.query(
                contains("SELECT territory_settled_at IS NULL"),
                any(RowMapper.class),
                eq(ACTIVITY_ID),
                eq(USER_A)
        )).thenReturn(List.of(true));

        // 2. Dystans obliczony przez PostGIS
        when(jdbcTemplate.queryForObject(
                contains("SELECT COALESCE(SUM(segment_meters), 0)"),
                eq(Double.class),
                eq(ACTIVITY_ID)
        )).thenReturn(dystansMetry);

        // 3. Jeden punkt GPS w activity_points
        when(jdbcTemplate.query(
                contains("ST_Y(location::geometry)"),
                any(RowMapper.class),
                eq(ACTIVITY_ID)
        )).thenAnswer(invocation -> {
            RowMapper<?> mapper = invocation.getArgument(1);
            var rs = mock(java.sql.ResultSet.class);
            when(rs.getDouble("latitude")).thenReturn(52.2297);
            when(rs.getDouble("longitude")).thenReturn(21.0122);
            return List.of(mapper.mapRow(rs, 0));
        });

        // 4. Wyznaczenie komórki H3
        when(h3Service.wyznaczPole(52.2297, 21.0122)).thenReturn(CELL_ID);

        // 5. Poprzedni właściciel komórki w user_cells (null = pole wolne)
        when(jdbcTemplate.query(
                contains("SELECT user_id"),
                any(RowMapper.class),
                eq(CELL_ID)
        )).thenReturn(poprzedniWlasciciel == null ? List.of() : List.of(poprzedniWlasciciel));

        // 6. Symulacja poprawnego zapisu punktów w point_transactions
        when(jdbcTemplate.update(contains("INSERT INTO point_transactions"), any(Object[].class)))
                .thenReturn(1);

        // 7. Końcowa suma punktów z point_transactions
        when(jdbcTemplate.queryForObject(
                contains("SELECT COALESCE(SUM(amount), 0)"),
                eq(Long.class),
                eq(ACTIVITY_ID)
        )).thenReturn(sumaPunktow);
    }

    @Test
    void powinnoPrzejacWolnePoleINaliczyc10Punktow() {
        // given: pole jest wolne (null), dystans 0 m
        przygotujAktywnosc(0.0, null, 10L);

        // when
        int nowePola = territoryService.zdobadzPola(ACTIVITY_ID, USER_A);

        // then
        assertEquals(1, nowePola);
        verify(jdbcTemplate).update(
                contains("INSERT INTO point_transactions"),
                eq(USER_A), eq(ACTIVITY_ID), eq(CELL_ID), eq(10)
        );
        verify(jdbcTemplate).update(
                contains("INSERT INTO user_cells"),
                eq(USER_A), eq(CELL_ID), eq(10), eq(ACTIVITY_ID)
        );
        verify(jdbcTemplate).update(
                contains("INSERT INTO territory_claims"),
                eq(CELL_ID), eq(USER_A), eq(ACTIVITY_ID)
        );
    }

    @Test
    void powinnoPrzejacCudzePoleINaliczyc20Punktow() {
        // given: pole należy do USER_B
        przygotujAktywnosc(0.0, USER_B, 20L);

        // when
        int nowePola = territoryService.zdobadzPola(ACTIVITY_ID, USER_A);

        // then
        assertEquals(1, nowePola);
        verify(jdbcTemplate).update(
                contains("INSERT INTO point_transactions"),
                eq(USER_A), eq(ACTIVITY_ID), eq(CELL_ID), eq(20)
        );
        // Sprawdzenie zamknięcia poprzedniego wpisu w historii
        verify(jdbcTemplate).update(
                contains("UPDATE territory_claims"),
                eq(CELL_ID)
        );
    }

    @Test
    void niePowinnoPrzejmowacWlasnegoPola() {
        // given: pole należy już do USER_A
        przygotujAktywnosc(0.0, USER_A, 0L);

        // when
        int nowePola = territoryService.zdobadzPola(ACTIVITY_ID, USER_A);

        // then
        assertEquals(0, nowePola);
        verify(jdbcTemplate, never()).update(contains("INSERT INTO user_cells"), any(Object[].class));
        verify(jdbcTemplate, never()).update(contains("INSERT INTO territory_claims"), any(Object[].class));
    }

    @Test
    void powinnoNaliczycPunktyZaDystansIPole() {
        // given: 2500 m = 2 pełne kilometry (2 pkt) + wolne pole (10 pkt) = 12 pkt
        przygotujAktywnosc(2500.0, null, 12L);

        // when
        territoryService.zdobadzPola(ACTIVITY_ID, USER_A);

        // then
        verify(jdbcTemplate).update(
                contains("'DISTANCE'"),
                eq(USER_A), eq(ACTIVITY_ID), eq(2)
        );
        verify(jdbcTemplate).update(
                contains("'CELL_CAPTURE'"),
                eq(USER_A), eq(ACTIVITY_ID), eq(CELL_ID), eq(10)
        );
    }

    @Test
    void powinnoLiczycDystansOsobnoDlaKazdegoOdcinka() {
        // given: aktywność ma 2 odcinki GPS (bez doliczania luki między nimi)
        przygotujAktywnosc(350.0, null, 10L);

        // when
        territoryService.zdobadzPola(ACTIVITY_ID, USER_A);

        // then: sprawdzamy, czy zapytanie ST_Distance grupuje po segment_number
        verify(jdbcTemplate).queryForObject(
                contains("PARTITION BY segment_number"),
                eq(Double.class),
                eq(ACTIVITY_ID)
        );
    }
}
