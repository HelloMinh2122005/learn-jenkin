package com.devops.jenkin.services;

import com.devops.jenkin.repositories.HelloRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

@Service
@RequiredArgsConstructor
public class HelloService {

    private final HelloRepository helloRepository;

    public String hello() {
        return helloRepository.hello();
    }
}
