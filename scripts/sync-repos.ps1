param(
    [string]$ConfigPath = "",
    [switch]$CheckContributions
)

$ErrorActionPreference = "Continue"
. (Join-Path $PSScriptRoot "common.ps1")
Ensure-DevOpsToolsOnPath

$kitRoot = Get-DevOpsKitRoot
if (-not $ConfigPath) {
    $ConfigPath = Join-Path $kitRoot "repos.json"
}

$logDir = Join-Path $env:LOCALAPPDATA "devops-kit"
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
$logFile = Join-Path $logDir "sync.log"

$cfg = Get-Content -Path $ConfigPath -Raw | ConvertFrom-Json
$repos = New-Object System.Collections.Generic.List[string]

foreach ($root in $cfg.scanRoots) {
    if (Test-Path $root) {
        if (Test-Path (Join-Path $root ".git")) {
            $repos.Add((Resolve-Path $root).Path)
        }
        Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            if (Test-Path (Join-Path $_.FullName ".git")) {
                $repos.Add($_.FullName)
            }
        }
    }
}

foreach ($extra in $cfg.extraRepos) {
    if ($extra -and (Test-Path (Join-Path $extra ".git"))) {
        $resolved = (Resolve-Path $extra).Path
        if (-not $repos.Contains($resolved)) { $repos.Add($resolved) }
    }
}

$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
Add-Content -Path $logFile -Value "=== Sync Run: $timestamp ===" -Encoding UTF8

$results = @()
foreach ($repo in $repos) {
    $res = Sync-GitRepo -RepoPath $repo
    $results += $res
    $line = "[$($res.Status)] $($res.Repo) :: $($res.Detail)"
    Add-Content -Path $logFile -Value $line -Encoding UTF8
    Write-Host $line
}

if ($CheckContributions) {
    $today = Get-Date -Format "yyyy-MM-dd"
    $login = (& gh api user --jq ".login" 2>$null).Trim()
    if ($login) {
        $q = 'query($login: String!) { user(login: $login) { contributionsCollection { contributionCalendar { weeks { contributionDays { date contributionCount } } } } } }'
        $jsonRaw = & gh api graphql -f "query=$q" -F "login=$login" 2>$null
        if ($jsonRaw) {
            $cal = ($jsonRaw | ConvertFrom-Json).data.user.contributionsCollection.contributionCalendar
            $allDays = $cal.weeks | ForEach-Object { $_.contributionDays }
            $todayDay = $allDays | Where-Object { $_.date -eq $today } | Select-Object -First 1
            if ($todayDay) {
                $msg = "GitHub contributions today ($today) for ${login}: $($todayDay.contributionCount)"
                Add-Content -Path $logFile -Value $msg -Encoding UTF8
                Write-Host $msg -ForegroundColor Green
            }
        }
    }
}
