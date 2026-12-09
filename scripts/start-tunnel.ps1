param(
    [string]$ProjectPath = ".",
    [int]$Port = 8080,
    [string]$StartServerCmd = "",
    [switch]$SkipPagesPush
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")
Ensure-DevOpsToolsOnPath

$resolvedProject = (Resolve-Path $ProjectPath).Path
$serverProc = $null
$tunnelProc = $null

function Update-TunnelBridge {
    param([string]$RepoDir, [string]$TunnelUrl)
    $candidates = @(
        (Join-Path $RepoDir "docs\tunnel.json"),
        (Join-Path $RepoDir "tunnel.json")
    )
    $target = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $target) { return }

    $json = Get-Content -Path $target -Raw | ConvertFrom-Json
    $json.url = $TunnelUrl
    $json.updatedAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    $json | ConvertTo-Json -Depth 4 | Set-Content -Path $target -Encoding UTF8

    if (-not $SkipPagesPush -and (Test-Path (Join-Path $RepoDir ".git"))) {
        $res = Sync-GitRepo -RepoPath $RepoDir -CommitMessage "chore: update live tunnel URL"
        Write-Host "GitHub Pages bridge sync: $($res.Status) ($($res.Detail))" -ForegroundColor Green
    }
}

try {
    # Start local server if requested or if server.py exists and port is free
    $portBusy = $false
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $tcp.Connect("127.0.0.1", $Port)
        $tcp.Close()
        $portBusy = $true
    } catch { $portBusy = $false }

    if (-not $portBusy) {
        if ($StartServerCmd) {
            Write-Host "Starting custom server: $StartServerCmd" -ForegroundColor Cyan
            $env:PORT = "$Port"
            $serverProc = Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile","-Command",$StartServerCmd -WorkingDirectory $resolvedProject -PassThru -NoNewWindow
        } elseif (Test-Path (Join-Path $resolvedProject "src\server.py")) {
            Write-Host "Starting Python src\server.py on port $Port..." -ForegroundColor Cyan
            $env:PORT = "$Port"
            $serverProc = Start-Process -FilePath "python" -ArgumentList "src\server.py" -WorkingDirectory $resolvedProject -PassThru -NoNewWindow
        } elseif (Test-Path (Join-Path $resolvedProject "server.py")) {
            Write-Host "Starting Python server.py on port $Port..." -ForegroundColor Cyan
            $env:PORT = "$Port"
            $serverProc = Start-Process -FilePath "python" -ArgumentList "server.py" -WorkingDirectory $resolvedProject -PassThru -NoNewWindow
        } else {
            Write-Host "Starting built-in Python static server on port $Port..." -ForegroundColor Cyan
            $serverProc = Start-Process -FilePath "python" -ArgumentList "-m","http.server","$Port","--bind","127.0.0.1" -WorkingDirectory $resolvedProject -PassThru -NoNewWindow
        }
        Start-Sleep -Seconds 2
    } else {
        Write-Host "Port $Port is already serving locally; attaching tunnel to http://127.0.0.1:$Port" -ForegroundColor Yellow
    }

    $logFile = Join-Path $env:TEMP ("cloudflared-" + [guid]::NewGuid().ToString("N") + ".log")
    Write-Host "Launching Cloudflare Quick Tunnel -> http://127.0.0.1:$Port" -ForegroundColor Cyan
    $tunnelProc = Start-Process -FilePath "cloudflared" -ArgumentList "tunnel","--no-autoupdate","--url","http://127.0.0.1:$Port" -RedirectStandardError $logFile -PassThru -NoNewWindow

    $liveUrl = $null
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 1
        if (Test-Path $logFile) {
            $raw = Get-Content -Path $logFile -Raw -ErrorAction SilentlyContinue
            if ($raw -match "(https://[a-z0-9-]+\.trycloudflare\.com)") {
                $liveUrl = $matches[1]
                break
            }
        }
        if ($tunnelProc.HasExited) { break }
    }

    if (-not $liveUrl) {
        throw "Failed to obtain Cloudflare Tunnel URL. Check $logFile"
    }

    Write-Host ""
    Write-Host "LIVE TUNNEL URL: $liveUrl" -ForegroundColor Green
    Update-TunnelBridge -RepoDir $resolvedProject -TunnelUrl $liveUrl
    Write-Host "Press Ctrl+C to stop the tunnel and local server." -ForegroundColor Gray

    while (-not $tunnelProc.HasExited) {
        Start-Sleep -Seconds 2
    }
} finally {
    if ($tunnelProc -and -not $tunnelProc.HasExited) { Stop-Process -Id $tunnelProc.Id -Force -ErrorAction SilentlyContinue }
    if ($serverProc -and -not $serverProc.HasExited) { Stop-Process -Id $serverProc.Id -Force -ErrorAction SilentlyContinue }
    if ($logFile -and (Test-Path $logFile)) { Remove-Item $logFile -Force -ErrorAction SilentlyContinue }
}
