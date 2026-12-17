package com.readingsanctuary.api.storage.db;

import java.util.Map;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/system/databases")
public class DomainDatabaseHealthController {

    private final DomainDatabaseRouter router;

    public DomainDatabaseHealthController(DomainDatabaseRouter router) {
        this.router = router;
    }

    @GetMapping("/health")
    public Map<String, Object> health() {
        return router.healthSnapshot();
    }
}
