package com.example.compactheaders.memory;

import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class MemoryLoadController {

    private final MemoryLoadService memoryLoadService;

    public MemoryLoadController(MemoryLoadService memoryLoadService) {
        this.memoryLoadService = memoryLoadService;
    }

    @PostMapping("/api/memory/load")
    public AllocationReport allocate(
            @RequestParam(defaultValue = "25000000") int objects,
            @RequestParam(defaultValue = "true") boolean gc
    ) {
        return memoryLoadService.allocate(objects, gc);
    }

    @DeleteMapping("/api/memory/clear")
    public String clear(@RequestParam(defaultValue = "true") boolean gc) {
        memoryLoadService.clear(gc);
        return "cleared";
    }

    @GetMapping("/api/memory/status")
    public MemoryStatus status() {
        return new MemoryStatus(
                memoryLoadService.getRetainedCount(),
                memoryLoadService.getLastReport(),
                MemorySnapshot.capture()
        );
    }

    public record MemoryStatus(int retainedObjectCount, AllocationReport lastReport, MemorySnapshot liveSnapshot) {
    }
}
