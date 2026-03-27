param(
    [int]$Objects = 25000000,
    [string]$Xms = "1536m",
    [string]$Xmx = "1536m",
    [int]$BaselinePort = 8086,
    [int]$CompactPort = 8087,
    [string]$JarPath = "target/compact-object-headers-demo-0.0.1-SNAPSHOT.jar"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
$resolvedJar = Join-Path $repoRoot $JarPath
if (-not (Test-Path $resolvedJar)) {
    throw "Jar not found at $resolvedJar. Run: mvn -DskipTests package"
}

$javaCommand = "java"
$client = [System.Net.Http.HttpClient]::new()
$client.Timeout = [TimeSpan]::FromSeconds(300)

function Wait-ForHttpReady {
    param(
        [System.Net.Http.HttpClient]$HttpClient,
        [int]$Port,
        [int]$TimeoutSeconds = 120
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $uri = "http://localhost:$Port/actuator/health"

    while ((Get-Date) -lt $deadline) {
        try {
            $response = $HttpClient.GetAsync($uri).Result
            if ($response.IsSuccessStatusCode) {
                return
            }
        } catch {
            Start-Sleep -Milliseconds 500
        }
        Start-Sleep -Milliseconds 500
    }

    throw "Timed out waiting for app readiness on port $Port"
}

function Parse-LongPayloadHistogram {
    param(
        [int]$ProcessId
    )

    $match = jcmd $ProcessId GC.class_histogram | Select-String -Pattern "com.example.compactheaders.memory.LongPayload"
    if (-not $match) {
        Write-Warning "LongPayload class not found in histogram for PID $ProcessId - the JVM may have run out of memory during allocation"
        return [PSCustomObject]@{
            Instances = [int64]0
            Bytes = [int64]0
            RawLine = ""
        }
    }
    $line = $match.Line

    $parts = $line.Trim() -split "\s+"
    return [PSCustomObject]@{
        Instances = [int64]$parts[1]
        Bytes = [int64]$parts[2]
        RawLine = $line.Trim()
    }
}

function Convert-BytesToMegabytes {
    param(
        [int64]$Bytes
    )

    return [int64][math]::Round($Bytes / 1MB, 0)
}

function Run-Mode {
    param(
        [string]$Name,
        [int]$Port,
        [bool]$UseCompactHeaders,
        [int]$ObjectCount,
        [string]$InitialXms,
        [string]$InitialXmx,
        [string]$ExecutableJar,
        [string]$WorkingDirectory,
        [System.Net.Http.HttpClient]$HttpClient
    )

    $args = @(
        "-Xms$InitialXms",
        "-Xmx$InitialXmx"
    )

    if ($UseCompactHeaders) {
        $args += "-XX:+UnlockExperimentalVMOptions"
        $args += "-XX:+UseCompactObjectHeaders"
    }

    $args += "-Dserver.port=$Port"
    $args += "-jar"
    $args += $ExecutableJar

    $process = Start-Process -FilePath $javaCommand -ArgumentList $args -WorkingDirectory $WorkingDirectory -PassThru

    try {
        Wait-ForHttpReady -HttpClient $HttpClient -Port $Port

        $postBody = [System.Net.Http.StringContent]::new("")
        $loadJson = $HttpClient.PostAsync("http://localhost:$Port/api/memory/load?objects=$ObjectCount&gc=true", $postBody).Result.Content.ReadAsStringAsync().Result
        $statusJson = $HttpClient.GetStringAsync("http://localhost:$Port/api/memory/status").Result

        $load = $loadJson | ConvertFrom-Json
        $status = $statusJson | ConvertFrom-Json
        $hist = Parse-LongPayloadHistogram -ProcessId $process.Id

        return [PSCustomObject]@{
            Mode = $Name
            Port = $Port
            Pid = $process.Id
            Objects = [int64]$status.retainedObjectCount
            UsedDeltaBytes = [int64]$load.usedDeltaBytes
            LiveUsedBytes = [int64]$status.liveSnapshot.usedBytes
            HistogramInstances = [int64]$hist.Instances
            HistogramBytes = [int64]$hist.Bytes
            HistogramLine = $hist.RawLine
        }
    }
    finally {
        if (-not $process.HasExited) {
            $null = $process.CloseMainWindow()
            Start-Sleep -Milliseconds 400
            if (-not $process.HasExited) {
                Stop-Process -Id $process.Id -Force
            }
        }
    }
}

Write-Host "Running baseline mode..."
$baselineStart = Get-Date
$baselineRaw = Run-Mode -Name "baseline" -Port $BaselinePort -UseCompactHeaders:$false -ObjectCount $Objects -InitialXms $Xms -InitialXmx $Xmx -ExecutableJar $resolvedJar -WorkingDirectory $repoRoot -HttpClient $client
$baselineElapsed = '{0:mm\:ss\.fff}' -f ((Get-Date) - $baselineStart)

Write-Host "Running compact mode..."
$compactStart = Get-Date
$compactRaw = Run-Mode -Name "compact" -Port $CompactPort -UseCompactHeaders:$true -ObjectCount $Objects -InitialXms $Xms -InitialXmx $Xmx -ExecutableJar $resolvedJar -WorkingDirectory $repoRoot -HttpClient $client
$compactElapsed = '{0:mm\:ss\.fff}' -f ((Get-Date) - $compactStart)

$liveUsedReduction = [int64]($baselineRaw.LiveUsedBytes - $compactRaw.LiveUsedBytes)
$histogramReduction = [int64]($baselineRaw.HistogramBytes - $compactRaw.HistogramBytes)

$liveUsedPct = if ($baselineRaw.LiveUsedBytes -ne 0) { [math]::Round(($liveUsedReduction * 100.0) / $baselineRaw.LiveUsedBytes, 2) } else { 0 }
$histPct = if ($baselineRaw.HistogramBytes -ne 0) { [math]::Round(($histogramReduction * 100.0) / $baselineRaw.HistogramBytes, 2) } else { 0 }

$baseline = [PSCustomObject]@{
    Mode = $baselineRaw.Mode
    'Used Megabytes' = Convert-BytesToMegabytes -Bytes $baselineRaw.LiveUsedBytes
    'Histogram Megabytes' = Convert-BytesToMegabytes -Bytes $baselineRaw.HistogramBytes
    'Time Taken' = $baselineElapsed
}

$compact = [PSCustomObject]@{
    Mode = $compactRaw.Mode
    'Used Megabytes' = Convert-BytesToMegabytes -Bytes $compactRaw.LiveUsedBytes
    'Histogram Megabytes' = Convert-BytesToMegabytes -Bytes $compactRaw.HistogramBytes
    'Time Taken' = $compactElapsed
}

$result = [PSCustomObject]@{
    'Histogram Instances' = $baselineRaw.HistogramInstances.ToString('#,0', [System.Globalization.CultureInfo]::InvariantCulture)
    Baseline = $baseline
    Compact = $compact
    Comparison = [PSCustomObject]@{
        'Live Used Reduction Megabytes' = Convert-BytesToMegabytes -Bytes $liveUsedReduction
        'Live Used Reduction Percentage' = ('{0:0.##}%' -f $liveUsedPct)
        'Long Payload Histogram Reduction Megabytes' = Convert-BytesToMegabytes -Bytes $histogramReduction
        'Long Payload Histogram Reduction Percentage' = ('{0:0.##}%' -f $histPct)
    }
}

""
"=== Summary ==="
[PSCustomObject]@{ 'Histogram Instances' = $result.'Histogram Instances' } | Format-List
$result.Baseline | Format-List
$result.Compact | Format-List
$result.Comparison | Format-List
