package com.example.compactheaders.memory;

import org.springframework.stereotype.Service;

@Service
public class MemoryLoadService {

    private volatile LongPayload[] retained;
    private volatile AllocationReport lastReport;

    public synchronized AllocationReport allocate(int objectCount, boolean gcBeforeAndAfter) {
        if (objectCount <= 0) {
            throw new IllegalArgumentException("objectCount must be greater than 0");
        }

        if (gcBeforeAndAfter) {
            forceGcPause();
        }

        MemorySnapshot before = MemorySnapshot.capture();

        LongPayload[] data = new LongPayload[objectCount];
        long checksum = 0L;
        for (int i = 0; i < objectCount; i++) {
            LongPayload payload = new LongPayload(i);
            data[i] = payload;
            checksum += payload.value();
        }

        retained = data;

        if (gcBeforeAndAfter) {
            forceGcPause();
        }

        MemorySnapshot after = MemorySnapshot.capture();
        long estimatedPayloadBytes = objectCount * 8L;
        long estimatedArrayReferenceBytes = objectCount * 4L;
        long estimatedTotalLogicalBytes = estimatedPayloadBytes + estimatedArrayReferenceBytes;

        AllocationReport report = new AllocationReport(
                objectCount,
                checksum,
                estimatedPayloadBytes,
                estimatedArrayReferenceBytes,
                estimatedTotalLogicalBytes,
                before,
                after,
                after.usedBytes() - before.usedBytes(),
                System.currentTimeMillis()
        );
        lastReport = report;
        return report;
    }

    public synchronized void clear(boolean runGc) {
        retained = null;
        if (runGc) {
            forceGcPause();
        }
    }

    public AllocationReport getLastReport() {
        return lastReport;
    }

    public int getRetainedCount() {
        LongPayload[] current = retained;
        return current == null ? 0 : current.length;
    }

    private static void forceGcPause() {
        System.gc();
        try {
            Thread.sleep(250L);
        } catch (InterruptedException interruptedException) {
            Thread.currentThread().interrupt();
        }
    }
}
