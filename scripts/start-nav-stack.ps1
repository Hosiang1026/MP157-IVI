$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Split-Path -Parent $PSScriptRoot)).Path
$drive = $root.Substring(0, 1).ToLowerInvariant()
$wslRoot = "/mnt/$drive" + ($root.Substring(2) -replace "\\", "/")
wsl -e bash -lc "chmod +x '$wslRoot/scripts/start-nav-stack.sh' '$wslRoot/scripts/gen-map-tiles-hangzhou.py'; BIND_IP=0.0.0.0 bash '$wslRoot/scripts/start-nav-stack.sh'"
Write-Host "set IVI_NAS_HOST=169.254.126.224  (or 127.0.0.1 on PC)"
