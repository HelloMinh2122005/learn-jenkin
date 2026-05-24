package com.devops.jenkin.services;

import com.devops.jenkin.dtos.CreateUserRequest;
import com.devops.jenkin.dtos.UpdateUserRequest;
import com.devops.jenkin.dtos.UserResponse;
import com.devops.jenkin.entities.UserEntity;
import com.devops.jenkin.exceptions.DuplicateUsernameException;
import com.devops.jenkin.repositories.UserRepository;
import jakarta.persistence.EntityNotFoundException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class UserServiceTest {

    @Mock
    private UserRepository userRepository;

    @InjectMocks
    private UserService userService;

    // ── shared fixtures ───────────────────────────────────────────────────────

    private UserEntity sampleEntity;

    @BeforeEach
    void setUp() {
        sampleEntity = UserEntity.builder()
                .id(1L)
                .username("john")
                .email("john@example.com")
                .fullName("John Doe")
                .build();
    }

    // ══════════════════════════════════════════════════════════════════════════
    // createUser
    // ══════════════════════════════════════════════════════════════════════════
    @Nested
    @DisplayName("createUser")
    class CreateUser {

        @Test
        @DisplayName("happy path – saves and returns response")
        void createUser_success() {
            when(userRepository.existsByUsername("john")).thenReturn(false);
            when(userRepository.save(any(UserEntity.class))).thenReturn(sampleEntity);

            UserResponse result = userService.createUser(
                    new CreateUserRequest("john", "john@example.com", "John Doe"));

            assertThat(result.id()).isEqualTo(1L);
            assertThat(result.username()).isEqualTo("john");
            verify(userRepository).save(any(UserEntity.class));
        }

        @Test
        @DisplayName("trims whitespace before saving")
        void createUser_trimsWhitespace() {
            when(userRepository.existsByUsername("john")).thenReturn(false);
            when(userRepository.save(any(UserEntity.class))).thenReturn(sampleEntity);

            userService.createUser(new CreateUserRequest("  john  ", "  john@example.com  ", "  John Doe  "));

            verify(userRepository).existsByUsername("john"); // trimmed before lookup
        }

        @Test
        @DisplayName("null request → IllegalArgumentException")
        void createUser_nullRequest_throws() {
            assertThatThrownBy(() -> userService.createUser(null))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("must not be null");
        }

        @Test
        @DisplayName("blank username → IllegalArgumentException")
        void createUser_blankUsername_throws() {
            assertThatThrownBy(() -> userService.createUser(
                    new CreateUserRequest("  ", "john@example.com", "John Doe")))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("Username");
        }

        @Test
        @DisplayName("blank email → IllegalArgumentException")
        void createUser_blankEmail_throws() {
            assertThatThrownBy(() -> userService.createUser(
                    new CreateUserRequest("john", "", "John Doe")))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("Email");
        }

        @Test
        @DisplayName("blank fullName → IllegalArgumentException")
        void createUser_blankFullName_throws() {
            assertThatThrownBy(() -> userService.createUser(
                    new CreateUserRequest("john", "john@example.com", null)))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("Full name");
        }

        @Test
        @DisplayName("duplicate username → DuplicateUsernameException")
        void createUser_duplicateUsername_throws() {
            when(userRepository.existsByUsername("john")).thenReturn(true);

            assertThatThrownBy(() -> userService.createUser(
                    new CreateUserRequest("john", "john@example.com", "John Doe")))
                    .isInstanceOf(DuplicateUsernameException.class)
                    .hasMessageContaining("john");

            verify(userRepository, never()).save(any());
        }
    }

    // ══════════════════════════════════════════════════════════════════════════
    // updateUser
    // ══════════════════════════════════════════════════════════════════════════
    @Nested
    @DisplayName("updateUser")
    class UpdateUser {

        @Test
        @DisplayName("happy path – updates and returns response")
        void updateUser_success() {
            when(userRepository.findById(1L)).thenReturn(Optional.of(sampleEntity));
            when(userRepository.save(any())).thenReturn(sampleEntity);

            UserResponse result = userService.updateUser(1L,
                    new UpdateUserRequest("new@example.com", "New Name"));

            assertThat(result).isNotNull();
            verify(userRepository).save(sampleEntity);
        }

        @Test
        @DisplayName("null id → IllegalArgumentException")
        void updateUser_nullId_throws() {
            assertThatThrownBy(() -> userService.updateUser(null,
                    new UpdateUserRequest("e@e.com", "Name")))
                    .isInstanceOf(IllegalArgumentException.class);
        }

        @Test
        @DisplayName("null request → IllegalArgumentException")
        void updateUser_nullRequest_throws() {
            assertThatThrownBy(() -> userService.updateUser(1L, null))
                    .isInstanceOf(IllegalArgumentException.class);
        }

        @Test
        @DisplayName("user not found → EntityNotFoundException")
        void updateUser_notFound_throws() {
            when(userRepository.findById(99L)).thenReturn(Optional.empty());

            assertThatThrownBy(() -> userService.updateUser(99L,
                    new UpdateUserRequest("e@e.com", "Name")))
                    .isInstanceOf(EntityNotFoundException.class)
                    .hasMessageContaining("99");
        }

        @Test
        @DisplayName("blank email → IllegalArgumentException")
        void updateUser_blankEmail_throws() {
            assertThatThrownBy(() -> userService.updateUser(1L,
                    new UpdateUserRequest("", "Name")))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("Email");
        }
    }

    // ══════════════════════════════════════════════════════════════════════════
    // deleteUser
    // ══════════════════════════════════════════════════════════════════════════
    @Nested
    @DisplayName("deleteUser")
    class DeleteUser {

        @Test
        @DisplayName("happy path – deletes existing user")
        void deleteUser_success() {
            when(userRepository.findById(1L)).thenReturn(Optional.of(sampleEntity));

            userService.deleteUser(1L);

            verify(userRepository).deleteById(1L);
        }

        @Test
        @DisplayName("null id → IllegalArgumentException")
        void deleteUser_nullId_throws() {
            assertThatThrownBy(() -> userService.deleteUser(null))
                    .isInstanceOf(IllegalArgumentException.class);
        }

        @Test
        @DisplayName("user not found → EntityNotFoundException")
        void deleteUser_notFound_throws() {
            when(userRepository.findById(42L)).thenReturn(Optional.empty());

            assertThatThrownBy(() -> userService.deleteUser(42L))
                    .isInstanceOf(EntityNotFoundException.class)
                    .hasMessageContaining("42");

            verify(userRepository, never()).deleteById(any());
        }
    }

    // ══════════════════════════════════════════════════════════════════════════
    // getAllUsers
    // ══════════════════════════════════════════════════════════════════════════
    @Nested
    @DisplayName("getAllUsers")
    class GetAllUsers {

        @Test
        @DisplayName("returns mapped list")
        void getAllUsers_returnsList() {
            when(userRepository.findAll()).thenReturn(List.of(sampleEntity));

            List<UserResponse> result = userService.getAllUsers();

            assertThat(result).hasSize(1);
            assertThat(result.get(0).username()).isEqualTo("john");
        }

        @Test
        @DisplayName("empty table → empty list")
        void getAllUsers_emptyTable_returnsEmpty() {
            when(userRepository.findAll()).thenReturn(List.of());

            assertThat(userService.getAllUsers()).isEmpty();
        }
    }

    // ══════════════════════════════════════════════════════════════════════════
    // getUserById
    // ══════════════════════════════════════════════════════════════════════════
    @Nested
    @DisplayName("getUserById")
    class GetUserById {

        @Test
        @DisplayName("happy path – returns user")
        void getUserById_success() {
            when(userRepository.findById(1L)).thenReturn(Optional.of(sampleEntity));

            UserResponse result = userService.getUserById(1L);

            assertThat(result.id()).isEqualTo(1L);
            assertThat(result.email()).isEqualTo("john@example.com");
        }

        @Test
        @DisplayName("null id → IllegalArgumentException")
        void getUserById_nullId_throws() {
            assertThatThrownBy(() -> userService.getUserById(null))
                    .isInstanceOf(IllegalArgumentException.class);
        }

        @Test
        @DisplayName("user not found → EntityNotFoundException")
        void getUserById_notFound_throws() {
            when(userRepository.findById(7L)).thenReturn(Optional.empty());

            assertThatThrownBy(() -> userService.getUserById(7L))
                    .isInstanceOf(EntityNotFoundException.class)
                    .hasMessageContaining("7");
        }
    }
}
