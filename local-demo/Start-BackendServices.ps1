$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
New-Item -ItemType Directory -Force -Path "$root\logs" | Out-Null
$toolRoot = Join-Path $env:USERPROFILE 'hpt-tools'
$adb = Join-Path $toolRoot 'android-sdk\platform-tools\adb.exe'
$mysql = Join-Path $toolRoot 'mysql-8.4.8-winx64\bin\mysqld.exe'
$node = Join-Path $toolRoot 'node-v22.23.5-win-x64\node.exe'
$tracking = Join-Path $root 'app\backend\player_tracking'
function Test-Port([int]$Port) {
    $client = New-Object Net.Sockets.TcpClient
    try { $client.Connect('127.0.0.1', $Port); return $true } catch { return $false } finally { $client.Dispose() }
}
function Wait-Port([int]$Port) {
    for ($i=0; $i -lt 30; $i++) { if (Test-Port $Port) { return }; Start-Sleep -Seconds 1 }
    throw "Port $Port did not start. See local-demo/logs."
}
if (!(Test-Port 33307)) {
    Start-Process $mysql -ArgumentList "--defaults-file=$toolRoot\hpt-my.ini" -WindowStyle Hidden -RedirectStandardOutput "$root\logs\mysql.stdout.log" -RedirectStandardError "$root\logs\mysql.stderr.log"
    Wait-Port 33307
}
if (!(Test-Port 3000)) {
    Start-Process $node -ArgumentList 'server.js' -WorkingDirectory "$root\..\backend\auth" -WindowStyle Hidden -RedirectStandardOutput "$root\logs\auth.stdout.log" -RedirectStandardError "$root\logs\auth.stderr.log"
    Wait-Port 3000
}
$auth = Invoke-RestMethod 'http://127.0.0.1:3000/health' -TimeoutSec 15
if ($auth.database -ne 'connected') { throw 'Auth database health check failed.' }
if (!(Test-Port 8000)) {
    $env:HPT_AUTH_API_URL = 'http://127.0.0.1:3000'
    $env:HPT_API_HOST = '127.0.0.1'
    $env:HPT_API_PORT = '8000'
    $env:HPT_YOLO_MODEL = "$tracking\yolov8x.pt"
    Start-Process "$tracking\.venv\Scripts\python.exe" -ArgumentList 'run_server.py' -WorkingDirectory $tracking -WindowStyle Hidden -RedirectStandardOutput "$root\logs\analysis.stdout.log" -RedirectStandardError "$root\logs\analysis.stderr.log"
    Wait-Port 8000
}
# Windows PowerShell can misdecode JSON without a charset in Content-Type.
$healthResponse = Invoke-WebRequest -UseBasicParsing 'http://127.0.0.1:8000/health' -TimeoutSec 15
$analysis = [Text.Encoding]::UTF8.GetString($healthResponse.RawContentStream.ToArray()) | ConvertFrom-Json
if ($analysis.status -ne 'ok' -or $analysis.model -ne "$tracking\yolov8x.pt") { throw 'Unexpected analysis service; check port 8000.' }
Write-Host 'Both backend health checks passed.'

