package pl.terenowagra.backend.profile;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.ResourceHandlerRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

import java.nio.file.Path;

@Configuration
public class AvatarWebConfig implements WebMvcConfigurer {

    @Override
    public void addResourceHandlers(ResourceHandlerRegistry registry) {
        Path katalog = Path.of("uploads", "avatars")
                .toAbsolutePath()
                .normalize();

        registry.addResourceHandler("/uploads/avatars/**")
                .addResourceLocations(
                        katalog.toUri().toString()
                );
    }
}