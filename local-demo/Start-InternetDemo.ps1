$ErrorActionPreference = 'Stop'
$toolRoot = Join-Path $env:USERPROFILE 'hpt-tools'
$ngrok = Join-Path $toolRoot 'ngrok\ngrok.exe'
$config = Join-Path $toolRoot 'ngrok\ngrok.yml'
if (!(Test-Path $config)) { throw 'First run Configure-Ngrok.ps1 to enter your token locally.' }
if (!(Test-Path $ngrok)) { throw 'ngrok.exe is missing from hpt-tools/ngrok.' }
& "$PSScriptRoot\Start-BackendServices.ps1"
try { $existing = Invoke-RestMethod 'http://127.0.0.1:8787/health' -TimeoutSec 2 } catch { $existing = $null }
if ($existing -and $existing.service -ne 'hpt-internet-gateway') { throw 'Port 8787 is occupied by another service.' }
if (!$existing) {
    Start-Process "$toolRoot\node-v22.23.5-win-x64\node.exe" -ArgumentList 'internet-gateway.cjs' -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -RedirectStandardOutput "$PSScriptRoot\logs\gateway.stdout.log" -RedirectStandardError "$PSScriptRoot\logs\gateway.stderr.log"
    Start-Sleep -Seconds 1
}
$gateway = Invoke-RestMethod 'http://127.0.0.1:8787/health' -TimeoutSec 5
if ($gateway.service -ne 'hpt-internet-gateway') { throw 'Gateway did not start.' }
try { $tunnels = (Invoke-RestMethod 'http://127.0.0.1:4040/api/tunnels' -TimeoutSec 2).tunnels } catch { $tunnels = @() }
$tunnel = $tunnels | Where-Object { $_.config.addr -eq 'http://127.0.0.1:8787' -and $_.proto -eq 'https' } | Select-Object -First 1
if (!$tunnel) {
    if ($tunnels.Count -gt 0) { throw 'Another ngrok endpoint is already running. It was not stopped.' }
    Start-Process $ngrok -ArgumentList @('http','http://127.0.0.1:8787',"--config=$config",'--inspect=false','--log=stdout','--log-format=json') -WindowStyle Hidden -RedirectStandardOutput "$PSScriptRoot\logs\ngrok.stdout.log" -RedirectStandardError "$PSScriptRoot\logs\ngrok.stderr.log"
    for ($attempt=0; $attempt -lt 30; $attempt++) {
        Start-Sleep -Seconds 1
        try {
            $tunnel = (Invoke-RestMethod 'http://127.0.0.1:4040/api/tunnels' -TimeoutSec 2).tunnels | Where-Object { $_.config.addr -eq 'http://127.0.0.1:8787' -and $_.proto -eq 'https' } | Select-Object -First 1
        } catch {}
        if ($tunnel) { break }
    }
}
if (!$tunnel) { throw 'Tunnel did not become ready. Check ngrok logs locally.' }
$url = $tunnel.public_url.TrimEnd('/')
$health = Invoke-RestMethod "$url/health" -Headers @{'ngrok-skip-browser-warning'='1'} -TimeoutSec 20
if ($health.service -ne 'hpt-internet-gateway') { throw 'Public endpoint verification failed.' }
[IO.File]::WriteAllText("$PSScriptRoot\internet-endpoint.json", (@{HPT_AUTH_API_URL=$url;HPT_ANALYSIS_API_URL=$url} | ConvertTo-Json))
Write-Host "Public endpoint ready: $url"
Write-Host 'Keep this PC awake and online. No USB or shared Wi-Fi is required by the app.'
