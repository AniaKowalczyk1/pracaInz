
package pl.terenowagra.backend.ranking;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import pl.terenowagra.backend.ranking.dto.RankingEntry;

import java.util.List;

@RestController
@RequestMapping("/api/rankings")
public class RankingController {

    private final RankingService rankingService;

    public RankingController(RankingService rankingService) {
        this.rankingService = rankingService;
    }

    @GetMapping("/overall")
    public List<RankingEntry> getOverallRanking(
            @RequestParam(defaultValue = "50") int limit
    ) {
        return rankingService.pobierzRankingOgolem(ograniczLimit(limit));
    }

    @GetMapping("/weekly")
    public List<RankingEntry> getWeeklyRanking(
            @RequestParam(defaultValue = "50") int limit
    ) {
        return rankingService.pobierzRankingTygodniowo(ograniczLimit(limit));
    }

    @GetMapping("/me/overall")
    public RankingEntry getMyOverallRanking(Authentication authentication) {
        return pobierzMojaPozycje(
                rankingService.pobierzMojaPozycjeOgolem(
                        pobierzIdUzytkownika(authentication)
                )
        );
    }

    @GetMapping("/me/weekly")
    public RankingEntry getMyWeeklyRanking(Authentication authentication) {
        return pobierzMojaPozycje(
                rankingService.pobierzMojaPozycjeTygodniowo(
                        pobierzIdUzytkownika(authentication)
                )
        );
    }

    @GetMapping("/friends/overall")
    public List<RankingEntry> getFriendsOverallRanking(
            Authentication authentication,
            @RequestParam(defaultValue = "100") int limit
    ) {
        return rankingService.pobierzRankingZnajomych(
                pobierzIdUzytkownika(authentication),
                false,
                ograniczLimit(limit)
        );
    }

    @GetMapping("/friends/weekly")
    public List<RankingEntry> getFriendsWeeklyRanking(
            Authentication authentication,
            @RequestParam(defaultValue = "100") int limit
    ) {
        return rankingService.pobierzRankingZnajomych(
                pobierzIdUzytkownika(authentication),
                true,
                ograniczLimit(limit)
        );
    }

    @GetMapping("/friends/me/overall")
    public RankingEntry getMyFriendsOverallRanking(
            Authentication authentication
    ) {
        return pobierzMojaPozycje(
                rankingService.pobierzMojaPozycjeWsrodZnajomych(
                        pobierzIdUzytkownika(authentication),
                        false
                )
        );
    }

    @GetMapping("/friends/me/weekly")
    public RankingEntry getMyFriendsWeeklyRanking(
            Authentication authentication
    ) {
        return pobierzMojaPozycje(
                rankingService.pobierzMojaPozycjeWsrodZnajomych(
                        pobierzIdUzytkownika(authentication),
                        true
                )
        );
    }

    private long pobierzIdUzytkownika(Authentication authentication) {
        if (authentication == null || authentication.getName() == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Brak uwierzytelnionego użytkownika"
            );
        }

        try {
            return Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowe ID użytkownika w tokenie"
            );
        }
    }

    private RankingEntry pobierzMojaPozycje(RankingEntry entry) {
        if (entry == null) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND,
                    "Nie znaleziono aktywnego użytkownika w rankingu"
            );
        }

        return entry;
    }

    private int ograniczLimit(int limit) {
        return Math.max(1, Math.min(limit, 100));
    }
}
