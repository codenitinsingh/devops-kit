param(
    [Parameter(Mandatory=$true)][string]$Name,
    [string]$Description = "Lightweight web app powered by my local PC and synced via GitHub.",
    [string]$BaseDir = "C:\Users\nick\.gemini\antigravity\scratch",
    [switch]$Private,
    [switch]$NoPagesBridge,
    [switch]$NoGitHubCreate
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")
Ensure-DevOpsToolsOnPath

$kitRoot = Get-DevOpsKitRoot
$projectDir = Join-Path $BaseDir $Name

if (-not (Test-Path $projectDir)) {
    New-Item -ItemType Directory -Path $projectDir -Force | Out-Null
}

# 1. Clean .gitignore
Ensure-CleanGitIgnore -RepoPath $projectDir | Out-Null

# 2. Starter lightweight Python server (zero external dependencies)
$serverPath = Join-Path $projectDir "server.py"
if (-not (Test-Path $serverPath)) {
    $serverCode = @"
import http.server
import os
import socketserver
from pathlib import Path

PORT = int(os.environ.get("PORT", "8080"))
WEB_DIR = Path(__file__).parent / "public"
if not WEB_DIR.exists():
    WEB_DIR = Path(__file__).parent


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
    Set-Content -Path $serverPath -Value $serverCode -Encoding UTF8
}

# 3. Starter public/index.html if empty
$publicDir = Join-Path $projectDir "public"
if (-not (Test-Path $publicDir)) {
    New-Item -ItemType Directory -Path $publicDir -Force | Out-Null
    $appHtml = @"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>$Name</title>
</head>
<body>
  <h1>$Name</h1>
  <p>$Description</p>
  <p>Running directly from local PC hardware via Cloudflare Tunnel.</p>
</body>
</html>
"@
    Set-Content -Path (Join-Path $publicDir "index.html") -Value $appHtml -Encoding UTF8
}

# 4. GitHub Pages bridge in docs/
if (-not $NoPagesBridge) {
    $docsDir = Join-Path $projectDir "docs"
    New-Item -ItemType Directory -Path $docsDir -Force | Out-Null
    Copy-Item -Path (Join-Path $kitRoot "templates\github-pages-bridge\index.html") -Destination (Join-Path $docsDir "index.html") -Force
    $tunnelCfg = @{
        project = $Name
        url = ""
        updatedAt = ""
        autoRedirect = $true
        description = $Description
    } | ConvertTo-Json -Depth 3
    Set-Content -Path (Join-Path $docsDir "tunnel.json") -Value $tunnelCfg -Encoding UTF8
}

# 5. README.md
$readmePath = Join-Path $projectDir "README.md"
if (-not (Test-Path $readmePath)) {
    $readme = @"
# $Name

$Description

## Run Locally & Publish Tunnel
``````powershell
& "$kitRoot\scripts\start-tunnel.ps1" -ProjectPath "$projectDir" -Port 8080
``````

## Heavy Media (Google Drive)
``````powershell
python "$kitRoot\scripts\gdrive-media.py" add "<google-drive-share-url>" --name intro-video --type video --project "$projectDir"
``````
"@
    Set-Content -Path $readmePath -Value $readme -Encoding UTF8
}

# 6. Initialize Git & push to GitHub
Push-Location $projectDir
try {
    if (-not (Test-Path ".git")) {
        & git init -b main | Out-Null
    }
    & git add -A
    $staged = & git diff --cached --name-only
    if ($staged) {
        & git commit -m "feat: initial lightweight scaffold for $Name" | Out-Null
    }

    if (-not $NoGitHubCreate) {
        $visFlag = if ($Private) { "--private" } else { "--public" }
        $existingRemote = & git remote 2>$null
        if (-not $existingRemote) {
            & gh repo create $Name $visFlag --source=. --remote=origin --push --description $Description
        } else {
            & git push -u origin main
        }

        if (-not $NoPagesBridge -and -not $Private) {
            $owner = (& gh api user --jq ".login").Trim()
            if ($owner) {
                & gh api "repos/$owner/$Name/pages" -X POST -f "source[branch]=main" -f "source[path]=/docs" 2>$null | Out-Null
                Write-Host "GitHub Pages URL: https://$owner.github.io/$Name/" -ForegroundColor Green
            }
        }
    }
    Write-Host "Project ready at: $projectDir" -ForegroundColor Cyan
} finally {
    Pop-Location
}
