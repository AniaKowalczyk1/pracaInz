
package pl.terenowagra.backend.friends.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;

public record FriendshipResponseDto(
        @NotBlank
        @Pattern(regexp = "ACCEPT|REJECT")
        String action
) {
}
