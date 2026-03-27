package com.example.compactheaders.memory;

public record MemorySnapshot(long usedBytes, long totalBytes, long maxBytes) {

    public static MemorySnapshot capture() {
        Runtime runtime = Runtime.getRuntime();
        long total = runtime.totalMemory();
        long free = runtime.freeMemory();
        long used = total - free;
        long max = runtime.maxMemory();
        return new MemorySnapshot(used, total, max);
    }
}
