
package pl.terenowagra.backend.profile;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import pl.terenowagra.backend.profile.dto.*;
import pl.terenowagra.backend.ranking.RankingService;

@Service
public class ProfileDashboardService {

    private final ProfileDashboardRepository repository;
    private final RankingService rankingService;

    public ProfileDashboardService(
            ProfileDashboardRepository repository,
            RankingService rankingService
    ) {
        this.repository = repository;
        this.rankingService = rankingService;
    }

    @Transactional(readOnly = true)
    public ProfileDashboardResponse getDashboard(long userId) {

        ProfileData profile =
                repository.pobierzProfil(userId);

        StatisticsData statistics =
                repository.pobierzStatystyki(userId);

        LastActivityData lastActivity =
                repository.pobierzOstatniaAktywnosc(userId);

        RankingData ranking = new RankingData(
                rankingService.pobierzPozycjeOgolem(userId),
                rankingService.pobierzPozycjeTygodniowo(userId),
                rankingService.pobierzPozycjeWsrodZnajomych(userId),
                rankingService.pobierzPozycjeWsrodZnajomychTygodniowo(userId)
        );

        return new ProfileDashboardResponse(
                profile,
                statistics,
                ranking,
                lastActivity
        );
    }
}
