package com.example.compactheaders.memory;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
public class StartupLoadRunner implements ApplicationRunner {

    private static final Logger LOGGER = LoggerFactory.getLogger(StartupLoadRunner.class);

    private final MemoryLoadService memoryLoadService;

    @Value("${demo.autoload.enabled:false}")
    private boolean enabled;

    @Value("${demo.autoload.objects:25000000}")
    private int objects;

    @Value("${demo.autoload.gc:true}")
    private boolean gc;

    public StartupLoadRunner(MemoryLoadService memoryLoadService) {
        this.memoryLoadService = memoryLoadService;
    }

    @Override
    public void run(ApplicationArguments args) {
        if (!enabled) {
            LOGGER.info("Startup autoload is disabled");
            return;
        }

        LOGGER.info("Allocating {} LongPayload objects at startup", objects);
        AllocationReport report = memoryLoadService.allocate(objects, gc);
        LOGGER.info("Allocation complete. usedDeltaBytes={}", report.usedDeltaBytes());
    }
}
