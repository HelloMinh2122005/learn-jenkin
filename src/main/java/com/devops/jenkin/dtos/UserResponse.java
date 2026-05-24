package com.devops.jenkin.dtos;

public record UserResponse(
        Long id,
        String username,
        String email,
        String fullName
) {}
