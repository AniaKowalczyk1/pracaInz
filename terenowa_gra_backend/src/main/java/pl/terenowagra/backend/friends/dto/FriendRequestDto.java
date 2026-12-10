
package pl.terenowagra.backend.friends.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;

public record FriendRequestDto(
        @NotNull
        @Positive
        Long addresseeId
) {
}
