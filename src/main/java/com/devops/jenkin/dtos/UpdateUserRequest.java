package com.devops.jenkin.dtos;

public record UpdateUserRequest(
        String email,
        String fullName
) {}
