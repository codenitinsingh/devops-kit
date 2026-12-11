# Shared PowerShell helpers for devops-kit (PowerShell 5.1 compatible)

function Ensure-DevOpsToolsOnPath {
    $candidates = @(
        "$env:USERPROFILE\.local\bin",
        "$env:USERPROFILE\.local\go\bin",
        "$env:USERPROFILE\go\bin",
        "$env:USERPROFILE\.local\node",
        "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\pnpm.pnpm_Microsoft.Winget.Source_8wekyb3d8bbwe",
        "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Git.MinGit_Microsoft.Winget.Source_8wekyb3d8bbwe\cmd",
        "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GitHub.cli_Microsoft.Winget.Source_8wekyb3d8bbwe\bin",
        "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Cloudflare.cloudflared_Microsoft.Winget.Source_8wekyb3d8bbwe"
    )
    foreach ($dir in $candidates) {
        if ((Test-Path $dir) -and ($env:PATH -notlike "*$dir*")) {
            $env:PATH = "$dir;$env:PATH"
        }
    }
}

function Get-DevOpsKitRoot {
    return (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

function Ensure-CleanGitIgnore {
    param([Parameter(Mandatory=$true)][string]$RepoPath)
    $gitignorePath = Join-Path $RepoPath ".gitignore"
    $templatePath = Join-Path (Get-DevOpsKitRoot) "templates\gitignore.template"
    if (-not (Test-Path $gitignorePath)) {
        Copy-Item -Path $templatePath -Destination $gitignorePath -Force
        return $true
    }
    $existing = Get-Content -Path $gitignorePath -Raw -ErrorAction SilentlyContinue
    $required = @("node_modules/", "venv/", ".venv/", "__pycache__/", ".env", "*.mp4", "*.mp3", "*.wav")
    $missing = @()
    foreach ($rule in $required) {
        if ($existing -notmatch [regex]::Escape($rule)) {
            $missing += $rule
        }
    }
    if ($missing.Count -gt 0) {
        $appendBlock = "`r`n# Added by devops-kit (lightweight & heavy-media protection)`r`n" + ($missing -join "`r`n") + "`r`n"
        Add-Content -Path $gitignorePath -Value $appendBlock -Encoding UTF8
        return $true
    }
    return $false
}

function Get-OversizedOrMediaFiles {
    param(
        [Parameter(Mandatory=$true)][string]$RepoPath,
        [int]$MaxSizeMB = 10
    )
    $blockedExt = @(".mp4",".mov",".mkv",".avi",".webm",".flv",".wmv",".m4v",".mp3",".wav",".flac",".aac",".ogg",".m4a",".opus",".zip",".7z",".rar",".iso",".bin")
    $maxBytes = $MaxSizeMB * 1MB
    $flagged = @()
    Push-Location $RepoPath
    try {
        # Check untracked (non-ignored) + modified tracked files
        $candidates = & git status --porcelain=v1 -uall 2>$null | ForEach-Object {
            if ($_.Length -gt 3) { $_.Substring(3).Trim('"') }
        }
        foreach ($rel in $candidates) {
            if (-not $rel) { continue }
            $full = Join-Path $RepoPath $rel
            if (Test-Path $full -PathType Leaf) {
                $item = Get-Item $full -ErrorAction SilentlyContinue
                if ($item) {
                    $ext = $item.Extension.ToLowerInvariant()
                    if (($blockedExt -contains $ext) -or ($item.Length -gt $maxBytes)) {
                        $flagged += [PSCustomObject]@{
                            Path = $rel
                            SizeMB = [math]::Round($item.Length / 1MB, 2)
                            Reason = if ($blockedExt -contains $ext) { "Heavy media/archive extension ($ext)" } else { "Exceeds ${MaxSizeMB}MB" }
                        }
                    }
                }
            }
        }
    } finally {
        Pop-Location
    }
    return $flagged
}

function Sync-GitRepo {
    param(
        [Parameter(Mandatory=$true)][string]$RepoPath,
        [string]$CommitMessage = "",
        [switch]$AllowUnpushedOnly
    )
    Ensure-DevOpsToolsOnPath
    if (-not (Test-Path (Join-Path $RepoPath ".git"))) {
        return [PSCustomObject]@{ Repo = $RepoPath; Status = "skipped"; Detail = "Not a git repository" }
    }

    Ensure-CleanGitIgnore -RepoPath $RepoPath | Out-Null

    $flagged = Get-OversizedOrMediaFiles -RepoPath $RepoPath
    if ($flagged.Count -gt 0) {
        $list = ($flagged | ForEach-Object { "$($_.Path) ($($_.SizeMB) MB - $($_.Reason))" }) -join "; "
        return [PSCustomObject]@{ Repo = $RepoPath; Status = "blocked"; Detail = "Heavy/media files detected (move to Google Drive & keep in .gitignore): $list" }
    }

    Push-Location $RepoPath
    try {
        $dirty = & git status --porcelain 2>$null
        $branch = (& git rev-parse --abbrev-ref HEAD 2>$null).Trim()
        if (-not $branch -or $branch -eq "HEAD") { $branch = "main" }

        $committed = $false
        if ($dirty -and -not $AllowUnpushedOnly) {
            & git add -A
            $staged = & git diff --cached --name-only 2>$null
            if ($staged) {
                if (-not $CommitMessage) {
                    $fileList = ($staged | Select-Object -First 4) -join ", "
                    $extra = if ($staged.Count -gt 4) { " (+$($staged.Count - 4) more)" } else { "" }
                    $stamp = Get-Date -Format "yyyy-MM-dd HH:mm"
                    $CommitMessage = "chore: sync updates ($fileList$extra) [$stamp]"
                }
                & git commit -m $CommitMessage | Out-Null
                if ($LASTEXITCODE -eq 0) { $committed = $true }
            }
        }

        $remote = (& git remote 2>$null | Select-Object -First 1)
        if (-not $remote) {
            return [PSCustomObject]@{ Repo = $RepoPath; Status = if ($committed) { "committed_no_remote" } else { "no_remote" }; Detail = "No git remote configured" }
        }

        $upstream = & git rev-parse --abbrev-ref "@{u}" 2>$null
        $needsPush = $committed
        if (-not $upstream) {
            $needsPush = $true
        } else {
            $ahead = (& git rev-list --count "@{u}..HEAD" 2>$null)
            if ([int]$ahead -gt 0) { $needsPush = $true }
        }

        if ($needsPush) {
            if (-not $upstream) {
                & git push -u $remote $branch 2>&1 | Out-Null
            } else {
                & git push 2>&1 | Out-Null
            }
            if ($LASTEXITCODE -ne 0) {
                return [PSCustomObject]@{ Repo = $RepoPath; Status = "push_failed"; Detail = "git push failed on branch $branch" }
            }
            return [PSCustomObject]@{ Repo = $RepoPath; Status = "pushed"; Detail = "Synced and pushed on $branch" }
        }

        return [PSCustomObject]@{ Repo = $RepoPath; Status = "clean"; Detail = "Already up to date" }
    } finally {
        Pop-Location
    }
}
