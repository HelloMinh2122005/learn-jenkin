package com.devops.jenkin.services;

import com.devops.jenkin.dtos.CreateUserRequest;
import com.devops.jenkin.dtos.UpdateUserRequest;
import com.devops.jenkin.dtos.UserResponse;
import com.devops.jenkin.entities.UserEntity;
import com.devops.jenkin.exceptions.DuplicateUsernameException;
import com.devops.jenkin.repositories.UserRepository;
import jakarta.persistence.EntityNotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
public class UserService {

    private final UserRepository userRepository;

    @Transactional
    public UserResponse createUser(CreateUserRequest request) {
        // Edge case: null request
        if (request == null) {
            throw new IllegalArgumentException("Request must not be null");
        }
        // Edge case: blank fields
        validateFields(request.username(), "Username");
        validateFields(request.email(), "Email");
        validateFields(request.fullName(), "Full name");

        // Edge case: duplicate username
        if (userRepository.existsByUsername(request.username().trim())) {
            throw new DuplicateUsernameException(request.username());
        }

        UserEntity user = UserEntity.builder()
                .username(request.username().trim())
                .email(request.email().trim())
                .fullName(request.fullName().trim())
                .build();
        return toResponse(userRepository.save(user));
    }

    @Transactional
    public UserResponse updateUser(Long id, UpdateUserRequest request) {
        // Edge case: null id or request
        if (id == null) throw new IllegalArgumentException("ID must not be null");
        if (request == null) throw new IllegalArgumentException("Request must not be null");

        validateFields(request.email(), "Email");
        validateFields(request.fullName(), "Full name");

        UserEntity user = findOrThrow(id);
        user.setEmail(request.email().trim());
        user.setFullName(request.fullName().trim());
        return toResponse(userRepository.save(user));
    }

    @Transactional
    public void deleteUser(Long id) {
        // Edge case: null id
        if (id == null) throw new IllegalArgumentException("ID must not be null");
        findOrThrow(id);
        userRepository.deleteById(id);
    }

    @Transactional(readOnly = true)
    public List<UserResponse> getAllUsers() {
        return userRepository.findAll()
                .stream()
                .map(this::toResponse)
                .toList();
    }

    @Transactional(readOnly = true)
    public UserResponse getUserById(Long id) {
        // Edge case: null id
        if (id == null) throw new IllegalArgumentException("ID must not be null");
        return toResponse(findOrThrow(id));
    }

    // ── helpers ──────────────────────────────────────────────────────────────

    private void validateFields(String value, String fieldName) {
        if (value == null || value.isBlank()) {
            throw new IllegalArgumentException(fieldName + " must not be blank");
        }
    }

    private UserEntity findOrThrow(Long id) {
        return userRepository.findById(id)
                .orElseThrow(() -> new EntityNotFoundException("User not found with id: " + id));
    }

    private UserResponse toResponse(UserEntity user) {
        return new UserResponse(user.getId(), user.getUsername(), user.getEmail(), user.getFullName());
    }
}
