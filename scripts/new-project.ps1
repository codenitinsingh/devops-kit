param(
    [Parameter(Mandatory=$true)][string]$Name,
    [string]$Description = "Lightweight web app powered by my local PC and synced via GitHub.",
    [string]$BaseDir = "C:\Antigravity_Projects",
    [string]$RepoName = "",
    [switch]$Private,
    [switch]$NoPagesBridge,
    [switch]$NoGitHubCreate
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")
Ensure-DevOpsToolsOnPath

$kitRoot = Get-DevOpsKitRoot
if (-not (Test-Path $BaseDir)) {
    New-Item -ItemType Directory -Path $BaseDir -Force | Out-Null
}

# Clean hyphenated project name for folder & repo
$cleanSlug = ($Name.Trim() -replace '[^a-zA-Z0-9-]+', '-').Trim('-')
if (-not $cleanSlug) { throw "Project name must contain alphanumeric characters." }
if (-not $RepoName) { $RepoName = $cleanSlug.ToLowerInvariant() }

# Compute next 2-digit sequence number from existing folders and projects_log.json
$maxNum = 0
Get-ChildItem -Path $BaseDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.Name -match '^(\d{2})_') {
        $n = [int]$matches[1]
        if ($n -gt $maxNum) { $maxNum = $n }
    }
}
$logPath = Join-Path $BaseDir "projects_log.json"
$logData = $null
if (Test-Path $logPath) {
    $logData = Get-Content -Path $logPath -Raw | ConvertFrom-Json
    foreach ($p in $logData.projects) {
        if ($p.number -and ([int]$p.number -gt $maxNum)) { $maxNum = [int]$p.number }
    }
} else {
    $logData = [PSCustomObject]@{
        rootWorkspace = $BaseDir
        githubOwner   = "codenitinsingh"
        nextNumber    = 1
        projects      = @()
    }
}

$nextNum = $maxNum + 1
$numStr = "{0:D2}" -f $nextNum
$today = Get-Date -Format "yyyy-MM-dd"
$folderName = "${numStr}_${today}_${cleanSlug}"
$projectDir = Join-Path $BaseDir $folderName

New-Item -ItemType Directory -Path $projectDir -Force | Out-Null
$srcDir = Join-Path $projectDir "src"
$publicDir = Join-Path $srcDir "public"
$configDir = Join-Path $projectDir "config"
New-Item -ItemType Directory -Path $publicDir -Force | Out-Null
New-Item -ItemType Directory -Path $configDir -Force | Out-Null

# 1. Clean .gitignore
Ensure-CleanGitIgnore -RepoPath $projectDir | Out-Null

# 2. Lightweight /config files
$envExample = @"
# Copy to .env locally (never commit .env to GitHub)
PORT=8080
APP_NAME=$cleanSlug
"@
Set-Content -Path (Join-Path $configDir ".env.example") -Value $envExample -Encoding UTF8

$settingsJson = @{
    project = $cleanSlug
    folder  = $folderName
    port    = 8080
} | ConvertTo-Json -Depth 3
Set-Content -Path (Join-Path $configDir "settings.json") -Value $settingsJson -Encoding UTF8

# 3. Lightweight /src Python server + starter page (zero external dependencies)
$serverCode = @"
import http.server
import os
import socketserver
from pathlib import Path

PORT = int(os.environ.get("PORT", "8080"))
WEB_DIR = Path(__file__).parent / "public"


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(WEB_DIR), **kwargs)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


if __name__ == "__main__":
    with socketserver.ThreadingTCPServer(("127.0.0.1", PORT), Handler) as httpd:
        print(f"Serving {WEB_DIR} at http://127.0.0.1:{PORT}", flush=True)
        httpd.serve_forever()
"@
Set-Content -Path (Join-Path $srcDir "server.py") -Value $serverCode -Encoding UTF8

$appHtml = @"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>$cleanSlug</title>
</head>
<body>
  <h1>$cleanSlug</h1>
  <p>$Description</p>
  <p>Running directly from local PC hardware via Cloudflare Tunnel.</p>
</body>
</html>
"@
Set-Content -Path (Join-Path $publicDir "index.html") -Value $appHtml -Encoding UTF8

# 4. GitHub Pages bridge in docs/
if (-not $NoPagesBridge) {
    $docsDir = Join-Path $projectDir "docs"
    New-Item -ItemType Directory -Path $docsDir -Force | Out-Null
    Copy-Item -Path (Join-Path $kitRoot "templates\github-pages-bridge\index.html") -Destination (Join-Path $docsDir "index.html") -Force
    $tunnelCfg = @{
        project      = $cleanSlug
        url          = ""
        updatedAt    = ""
        autoRedirect = $true
        description  = $Description
    } | ConvertTo-Json -Depth 3
    Set-Content -Path (Join-Path $docsDir "tunnel.json") -Value $tunnelCfg -Encoding UTF8
}

# 5. README.md
$readme = @"
# $cleanSlug

$Description

- **Workspace Folder:** ``$projectDir``
- **Created:** $today (Project #$numStr)

## Structure
- ``src/`` — Application source code (``src/server.py``, ``src/public/``)
- ``config/`` — Lightweight settings & ``.env.example``
- ``docs/`` — Lightweight GitHub Pages Cloudflare Tunnel bridge

## Run Locally & Publish Live Tunnel
``````powershell
powershell -ExecutionPolicy Bypass -File "$kitRoot\scripts\start-tunnel.ps1" -ProjectPath "$projectDir" -Port 8080
``````

## Link Heavy Media (Google Drive)
``````powershell
python "$kitRoot\scripts\gdrive-media.py" add "<google-drive-share-url>" --name intro-video --type video --project "$projectDir"
``````
"@
Set-Content -Path (Join-Path $projectDir "README.md") -Value $readme -Encoding UTF8

# 6. Initialize Git & push to GitHub
$repoUrl = "(local only)"
$liveStatus = "local"
Push-Location $projectDir
try {
    & git init -b main | Out-Null
    & git add -A
    $staged = & git diff --cached --name-only
    if ($staged) {
        & git commit -m "feat: initial scaffold for $folderName" | Out-Null
    }

    if (-not $NoGitHubCreate) {
        $visFlag = if ($Private) { "--private" } else { "--public" }
        & gh repo create $RepoName $visFlag --source=. --remote=origin --push --description $Description
        $owner = (& gh api user --jq ".login").Trim()
        if ($owner) {
            $repoUrl = "https://github.com/$owner/$RepoName"
            $liveStatus = "synced"
            if (-not $NoPagesBridge -and -not $Private) {
                & gh api "repos/$owner/$RepoName/pages" -X POST -f "source[branch]=main" -f "source[path]=/docs" 2>$null | Out-Null
                $liveStatus = "github-pages-ready"
                Write-Host "GitHub Pages URL: https://$owner.github.io/$RepoName/" -ForegroundColor Green
            }
        }
    }
} finally {
    Pop-Location
}

# 7. Update projects_log.json and PROJECT_INDEX.md
$entry = [PSCustomObject]@{
    number      = $numStr
    createdDate = $today
    name        = $cleanSlug
    folderName  = $folderName
    folderPath  = $projectDir
    liveStatus  = $liveStatus
    githubRepo  = $repoUrl
}
$projectsList = @($logData.projects) + $entry
$logOut = [PSCustomObject]@{
    rootWorkspace = $BaseDir
    githubOwner   = if ($logData.githubOwner) { $logData.githubOwner } else { "codenitinsingh" }
    nextNumber    = $nextNum + 1
    projects      = $projectsList
}
$logOut | ConvertTo-Json -Depth 5 | Set-Content -Path $logPath -Encoding UTF8

$indexPath = Join-Path $BaseDir "PROJECT_INDEX.md"
$rows = ($projectsList | ForEach-Object {
    "| $($_.number) | $($_.createdDate) | ``$($_.folderName)`` | ``$($_.folderPath)`` | $($_.liveStatus) | $($_.githubRepo) |"
}) -join "`r`n"

$indexContent = @"
# Antigravity Projects — Master Index

- **Permanent Root Workspace:** ``$BaseDir``
- **GitHub Account:** ``codenitinsingh`` (https://github.com/codenitinsingh)
- **Naming Convention:** ``NN_YYYY-MM-DD_Project-Name`` (auto-incremented two-digit number + ISO date + hyphenated project name)
- **Standard Project Layout:** ``src/``, ``config/.env.example``, ``README.md``, ``.gitignore``, plus ``docs/`` (GitHub Pages Cloudflare Tunnel bridge)

| # | Created Date | Folder Name | Folder Path | Live Status | GitHub Repository |
| :--- | :--- | :--- | :--- | :--- | :--- |
$rows
"@
Set-Content -Path $indexPath -Value $indexContent -Encoding UTF8

Write-Host "Project created and indexed at: $projectDir" -ForegroundColor Cyan
