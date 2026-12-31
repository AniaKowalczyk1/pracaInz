package pl.terenowagra.backend.activity;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.server.ResponseStatusException;
import pl.terenowagra.backend.auth.User;
import pl.terenowagra.backend.auth.UserRepository;
import pl.terenowagra.backend.friends.FriendshipRepository;

import java.util.Optional;

import org.mockito.junit.jupiter.MockitoSettings;
import org.mockito.quality.Strictness;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
@MockitoSettings(strictness = Strictness.LENIENT)
class FriendActivityControllerTest {

    @Mock
    private FriendshipRepository friendshipRepository;

    @Mock
    private ActivityHistoryRepository activityHistoryRepository;

    @Mock
    private ActivityHistoryService activityHistoryService;

    @Mock
    private UserRepository userRepository;

    @Mock
    private Authentication authentication;

    private FriendActivityController controller;

    private static final Long USER_A = 1L;
    private static final Long USER_B = 2L;
    private static final Long ACTIVITY_ID = 100L;

    @BeforeEach
    void setUp() {
        controller = new FriendActivityController(
                friendshipRepository,
                activityHistoryRepository,
                activityHistoryService,
                userRepository
        );

        when(authentication.isAuthenticated()).thenReturn(true);
        when(authentication.getName()).thenReturn(String.valueOf(USER_A));
    }

    @Test
    void powinnoZablokowacSzczegolyAktywnosciOsobieSpozaZnajomych() {
        // given: aktywność należy do USER_B, ale USER_A nie jest jego znajomym
        when(activityHistoryRepository.pobierzWlascicielaAktywnosci(ACTIVITY_ID))
                .thenReturn(USER_B);
        when(friendshipRepository.findAcceptedFriendshipBetween(USER_A, USER_B))
                .thenReturn(Optional.empty());

        // when & then
        ResponseStatusException ex = assertThrows(
                ResponseStatusException.class,
                () -> controller.getFriendActivityDetails(ACTIVITY_ID, authentication)
        );

        assertEquals(HttpStatus.NOT_FOUND, ex.getStatusCode());
        verify(activityHistoryService, never()).pobierzSzczegoly(anyLong(), anyLong());
    }

    @Test
    void powinnoZablokowacHistorieAktywnosciOsobieSpozaZnajomych() {
        // given: konto USER_B istnieje i jest aktywne, ale brak zaakceptowanej znajomości
        User userB = mock(User.class);
        when(userB.isActive()).thenReturn(true);
        when(userRepository.findById(USER_B)).thenReturn(Optional.of(userB));
        when(friendshipRepository.findAcceptedFriendshipBetween(USER_A, USER_B))
                .thenReturn(Optional.empty());

        // when & then
        ResponseStatusException ex = assertThrows(
                ResponseStatusException.class,
                () -> controller.getFriendActivityHistory(USER_B, 0, 10, authentication)
        );

        assertEquals(HttpStatus.FORBIDDEN, ex.getStatusCode());
        verify(activityHistoryService, never()).pobierzListeZnajomego(anyLong(), anyInt(), anyInt());
    }
}
