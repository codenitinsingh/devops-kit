param(
    [Parameter(Mandatory=$true)][string]$Repo,
    [string]$BaseDir = "C:\Antigravity_Projects",
    [switch]$LinkVercel
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")
Ensure-DevOpsToolsOnPath

# Accept "owner/repo", "repo", or full GitHub URL
$repoRef = $Repo.Trim()
if ($repoRef -match 'github\.com[:/]([^/]+/[^/.]+)') {
    $repoRef = $matches[1]
} elseif ($repoRef -notmatch '/') {
    $owner = (& gh api user --jq ".login").Trim()
    $repoRef = "$owner/$repoRef"
}

$repoName = ($repoRef -split '/')[1]
$cleanSlug = ($repoName -replace '[^a-zA-Z0-9-]+', '-').Trim('-')

$logPath = Join-Path $BaseDir "projects_log.json"
$logData = Get-Content -Path $logPath -Raw | ConvertFrom-Json
$maxNum = 0
Get-ChildItem -Path $BaseDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.Name -match '^(\d{2})_') {
        $n = [int]$matches[1]
        if ($n -gt $maxNum) { $maxNum = $n }
    }
}
foreach ($p in $logData.projects) {
    if ($p.number -and ([int]$p.number -gt $maxNum)) { $maxNum = [int]$p.number }
}

$nextNum = $maxNum + 1
$numStr = "{0:D2}" -f $nextNum
$today = Get-Date -Format "yyyy-MM-dd"
$folderName = "${numStr}_${today}_${cleanSlug}"
$targetDir = Join-Path $BaseDir $folderName

& gh repo clone $repoRef $targetDir
Ensure-CleanGitIgnore -RepoPath $targetDir | Out-Null

$repoUrl = "https://github.com/$repoRef"
$entry = [PSCustomObject]@{
    number      = $numStr
    createdDate = $today
    name        = $cleanSlug
    folderName  = $folderName
    folderPath  = $targetDir
    liveStatus  = "cloned-sync"
    githubRepo  = $repoUrl
}
$projectsList = @($logData.projects) + $entry
$logOut = [PSCustomObject]@{
    rootWorkspace = $BaseDir
    githubOwner   = $logData.githubOwner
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

Write-Host "Imported $repoRef -> $targetDir" -ForegroundColor Green
Write-Host "Open in Cursor: cursor `"$targetDir`"" -ForegroundColor Cyan
Write-Host "Expose local backend via Cloudflare Tunnel: .\start-tunnel.ps1 -ProjectPath `"$targetDir`" -Port 8000" -ForegroundColor Cyan
