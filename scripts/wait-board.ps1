$BIND = "169.254.126.224"
$BOARD = "169.254.171.210"
for ($i = 1; $i -le 30; $i++) {
  Write-Host "try $i"
  $ok = $false
  try {
    $p = & ping -n 1 -w 1000 $BOARD 2>$null
    if ($LASTEXITCODE -eq 0) { $ok = $true }
  } catch {}
  if ($ok) {
    Write-Host "PING OK"
    & ssh -o BindAddress=$BIND -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 "root@$BOARD" "echo SSH_OK; uptime"
    exit 0
  }
  Start-Sleep -Seconds 4
}
Write-Host "BOARD_DOWN"
exit 1
