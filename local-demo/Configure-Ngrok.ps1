$ErrorActionPreference = 'Stop'
$directory = Join-Path $env:USERPROFILE 'hpt-tools\ngrok'
$configPath = Join-Path $directory 'ngrok.yml'
New-Item -ItemType Directory -Force -Path $directory | Out-Null
if (Test-Path -LiteralPath $configPath) {
    Write-Host 'ngrok is already configured. Existing configuration was preserved.'
    exit 0
}
Write-Host 'Copy ONLY your authtoken from https://dashboard.ngrok.com/get-started/your-authtoken'
Write-Host 'Paste it below. Input is hidden and is not sent to the chat.'
$secret = Read-Host 'ngrok authtoken' -AsSecureString
$pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
try {
    $value = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer).Trim()
    if ($value -notmatch '^[A-Za-z0-9_-]{20,}$') { throw 'Invalid token format. Paste only the token, not a command.' }
    $content = "version: '3'`nagent:`n  authtoken: '$value'`n  web_addr: 127.0.0.1:4040`n"
    [IO.File]::WriteAllText($configPath, $content, [Text.UTF8Encoding]::new($false))
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    & "$env:SystemRoot\System32\icacls.exe" $configPath /inheritance:r /grant:r "*$($sid):(F)" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Configuration saved, but file permission setup failed.' }
    Write-Host 'Configuration saved locally. No token was printed.'
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    $value = $null
    $content = $null
    $secret.Dispose()
}
Read-Host 'Press Enter to close'
