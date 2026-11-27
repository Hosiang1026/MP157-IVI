$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Split-Path -Parent $PSScriptRoot)).Path
$nas = Join-Path $root "nas-map"
$drive = $root.Substring(0, 1).ToLowerInvariant()
$wslNas = "/mnt/$drive" + (($nas.Substring(2)) -replace "\\", "/")

wsl -e bash -lc "cd '$wslNas' && docker compose down"
Write-Host "stopped"
