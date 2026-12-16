package com.readingsanctuary.api.book.controller;

import java.util.List;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import com.readingsanctuary.api.book.service.BookEditionDiscoveryService;

@RestController
@RequestMapping("/api/v1/book-discovery")
public class BookEditionDiscoveryController {
    private final BookEditionDiscoveryService discovery;

    public BookEditionDiscoveryController(BookEditionDiscoveryService discovery) {
        this.discovery = discovery;
    }

    @GetMapping("/editions")
    public List<BookEditionDiscoveryService.Edition> editions(
            @RequestParam String title, @RequestParam String author) {
        return discovery.find(title, author);
    }
}
