
package pl.terenowagra.backend.friends;

public record UserSearchResponse(
        Long id,
        String username,
        String avatarUrl,
        String friendshipStatus
) {
}
