package com.example.compactheaders.memory;

public record AllocationReport(
        int objectCount,
        long checksum,
        long estimatedPayloadBytes,
        long estimatedArrayReferenceBytes,
        long estimatedTotalLogicalBytes,
        MemorySnapshot before,
        MemorySnapshot after,
        long usedDeltaBytes,
        long generatedAtEpochMillis
) {
}
