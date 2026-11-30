$ErrorActionPreference = 'Stop'
$toolRoot = Join-Path $env:USERPROFILE 'hpt-tools'
$configPath = Join-Path $PSScriptRoot 'internet-endpoint.json'
if (!(Test-Path $configPath)) { throw 'Run Start-InternetDemo.ps1 first.' }
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
$url = [string]$config.HPT_AUTH_API_URL
if ($url -notmatch '^https://[a-zA-Z0-9.-]+$' -or $config.HPT_ANALYSIS_API_URL -ne $url) {
    throw 'Expected a single verified HTTPS gateway URL.'
}
$source = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$apk = Join-Path $source 'build\app\outputs\flutter-apk\app-debug.apk'
$output = Join-Path $PSScriptRoot 'internet-apk'
New-Item -ItemType Directory -Force -Path $output | Out-Null
if (Test-Path $apk) {
    $backup = Join-Path $output ('previous-app-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.apk')
    Copy-Item -LiteralPath $apk -Destination $backup
}
$env:JAVA_HOME = Join-Path $toolRoot 'jdk-17.0.21+9'
$env:ANDROID_HOME = Join-Path $toolRoot 'android-sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:PATH = "$env:JAVA_HOME\bin;$toolRoot\flutter\bin;$env:PATH"
Push-Location $source
try {
    & "$toolRoot\flutter\bin\flutter.bat" build apk --debug "--dart-define=HPT_AUTH_API_URL=$url" "--dart-define=HPT_ANALYSIS_API_URL=$url"
    if ($LASTEXITCODE -ne 0) { throw 'Android build failed.' }
    Copy-Item -LiteralPath $apk -Destination (Join-Path $output 'HPT-Internet-Demo.apk')
} finally { Pop-Location }
Write-Host "APK ready: $output\HPT-Internet-Demo.apk"
Write-Host 'Install as an update; do not uninstall the existing app.'
