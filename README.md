# Compact Object Headers Demo (Spring Boot 4.0.4)

This app allocates and retains a very large number of tiny Java objects so you can compare heap usage with and without:

- `-XX:+UseCompactObjectHeaders`

## What this demonstrates

`LongPayload` intentionally has only one field (`long value`).
With many instances, object-header cost dominates memory use.
Compact Object Headers can reduce per-object overhead, which is visible at scale.

## Requirements

- JDK 25 (or newer) with Compact Object Headers support
- Maven 3.9+

## Run without compact headers

```powershell
mvn spring-boot:run -Dspring-boot.run.jvmArguments="-Xms2g -Xmx2g"
```

## Run with compact headers

Some JDK builds require unlocking experimental options:

```powershell
mvn spring-boot:run -Dspring-boot.run.jvmArguments="-Xms2g -Xmx2g -XX:+UnlockExperimentalVMOptions -XX:+UseCompactObjectHeaders"
```

## Trigger allocation

Default is 25,000,000 objects (~hundreds of MB retained):

```powershell
curl -X POST "http://localhost:8080/api/memory/load"
```

Custom object count:

```powershell
curl -X POST "http://localhost:8080/api/memory/load?objects=35000000&gc=true"
```

Check status and live heap snapshot:

```powershell
curl "http://localhost:8080/api/memory/status"
```

Clear retained references:

```powershell
curl -X DELETE "http://localhost:8080/api/memory/clear?gc=true"
```

## Optional startup autoload

Enable this to allocate immediately at boot:

```powershell
mvn spring-boot:run -Dspring-boot.run.jvmArguments="-Xms2g -Xmx2g -XX:+UnlockExperimentalVMOptions -XX:+UseCompactObjectHeaders" -Dspring-boot.run.arguments="--demo.autoload.enabled=true --demo.autoload.objects=25000000"
```

## Suggested comparison workflow

1. Start app without compact headers, run `/api/memory/load`, capture `/api/memory/status` output.
2. Restart app with compact headers enabled, run the same load, capture status again.
3. Compare `usedDeltaBytes` and `liveSnapshot.usedBytes` values.

For deeper analysis, use class histogram tools (`jcmd <pid> GC.class_histogram`) in both runs.

## One-command automation

Build the jar first:

```powershell
mvn -DskipTests package
```

Then run both modes and print a comparison summary + JSON:

```powershell
./scripts/compare-compact-headers.ps1
```

Optional overrides:

```powershell
./scripts/compare-compact-headers.ps1 -Objects 30000000 -Xms 2g -Xmx 2g -BaselinePort 8090 -CompactPort 8091
```
