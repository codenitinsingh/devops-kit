param(
    [string]$TaskName = "Antigravity-Daily-Git-Sync",
    [string]$SyncTime = "21:30"
)

$ErrorActionPreference = "Stop"
$scriptPath = Join-Path $PSScriptRoot "sync-repos.ps1"
$arg = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$scriptPath`" -CheckContributions"

$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $arg
$triggerDaily = New-ScheduledTaskTrigger -Daily -At $SyncTime
$triggerLogon = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger @($triggerDaily, $triggerLogon) -Settings $settings -Description "Daily lightweight GitHub sync and contribution check for Antigravity projects." -Force | Out-Null
Write-Host "Scheduled task '$TaskName' registered (runs at user logon and daily at $SyncTime)." -ForegroundColor Green
