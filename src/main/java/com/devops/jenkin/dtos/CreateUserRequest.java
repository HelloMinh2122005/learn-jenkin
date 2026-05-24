package com.devops.jenkin.dtos;

public record CreateUserRequest(
        String username,
        String email,
        String fullName
) {}
