param(
  [string]$Root = "",
  [int]$Port = 8891,
  [string]$Prefix = "file",
  [string]$User = "h4ck",
  [string]$Password = "",
  [string]$PasswordFile = "",
  [string]$AllowIp = "127.0.0.1,192.168.0.0/16",
  [string]$Bind = "127.0.0.1",
  [string]$InstallDir = "",
  [string]$Release = "dav-v1.0.0",
  [switch]$NoAutostart,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

function Write-Step($message) { Write-Host "==> $message" }

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Read-Secret {
  if ($PasswordFile) {
    if (-not (Test-Path -LiteralPath $PasswordFile)) { throw "Berkas sandi tidak ditemukan: $PasswordFile" }
    $raw = Get-Content -LiteralPath $PasswordFile -Raw
    return ($raw -replace "[\r\n]+$", '')
  }
  if ($Password) { return $Password }
  if ($env:H4CK_DAV_PASSWORD) { return $env:H4CK_DAV_PASSWORD }
  return ""
}

function New-RandomSecret {
  $bytes = New-Object byte[] 12
  [Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
  return ([Convert]::ToBase64String($bytes) -replace '\+', 'a' -replace '/', 'b' -replace '=', '')
}

if (-not $InstallDir) { $InstallDir = Join-Path $env:LOCALAPPDATA 'h4ck' }
if (-not $Root) { $Root = Join-Path $env:USERPROFILE 'Server File' }
if (-not (Test-Path -LiteralPath $Root)) { $Root = (Get-Location).Path }

$secret = Read-Secret
if (-not $secret) { $secret = New-RandomSecret }

$osArch = $env:PROCESSOR_ARCHITECTURE
if ($osArch -eq 'ARM64') { $asset = 'h4ck-dav-windows-arm64.exe' } else { $asset = 'h4ck-dav-windows-amd64.exe' }
$url = "https://github.com/CreatorB/h4ck/releases/download/$Release/$asset"
$binary = Join-Path $InstallDir 'dav.exe'
$taskName = 'h4ck-webdav'

Write-Step "folder yang dibagikan : $Root"
Write-Step "alamat listen         : $Bind`:$Port"
Write-Step "awalan URL            : /$Prefix"
Write-Step "user login            : $User"

if ($DryRun) {
  Write-Host "== rencana (dry-run) =="
  Write-Host "1. unduh $url"
  Write-Host "2. simpan ke $binary"
  Write-Host "3. buat scheduled task '$taskName' (ATLOGON) yang menjalankan:"
  Write-Host "   $binary -root `"$Root`" -addr $Bind`:$Port -prefix $Prefix -user $User -pass <sandi> -allow-ip $AllowIp"
  Write-Host "4. aturan firewall: TCP $Port masuk untuk profil Private (butuh Administrator)"
  Write-Host "5. arahkan web server (Apache) ke 127.0.0.1`:$Port dengan ProxyPass /$Prefix"
  Write-Host "6. mulai proses lalu cek: curl -u $User https://localhost:$Port/$Prefix/ -X PROPFIND"
  exit 0
}

New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null

Write-Step "mengunduh $asset"
Invoke-WebRequest -Uri $url -OutFile $binary -UseBasicParsing -TimeoutSec 180
Write-Step "binary tersimpan: $binary"

$arguments = "-root `"$Root`" -addr $Bind`:$Port -prefix $Prefix -user $User -pass `"$secret`" -allow-ip `"$AllowIp`""

if ($NoAutostart) {
  Write-Step "menjalankan tanpa autostart"
  Start-Process -FilePath $binary -ArgumentList $arguments -WindowStyle Hidden
} else {
  Write-Step "membuat scheduled task '$taskName'"
  $action = New-ScheduledTaskAction -Execute $binary -Argument $arguments -WorkingDirectory $Root
  $trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Days 3650) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
  Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Description 'h4ck WebDAV server' -Force | Out-Null
  Start-ScheduledTask -TaskName $taskName
}

if ($Bind -ne '127.0.0.1') {
  Write-Step "menambahkan aturan firewall TCP $Port"
  $ruleName = "h4ck WebDAV ($Port)"
  if (-not (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow -Protocol TCP -LocalPort $Port -Profile Private | Out-Null
  }
}

Start-Sleep -Seconds 3
Write-Host ""
Write-Host "WebDAV siap."
Write-Host "  folder   : $Root"
Write-Host "  URL      : http://<ip-pc>:$Port/$Prefix/"
Write-Host "  user     : $User"
Write-Host "  sandi    : $secret"
Write-Host ""
Write-Host "Petakan ke drive di Windows (cmd):"
Write-Host "  net use W: http://<ip-pc>:$Port/$Prefix /user:$User $secret"
Write-Host ""
Write-Host "Agar memakai port 80 (tanpa nomor port), arahkan Apache:"
Write-Host "  ProxyPass /$Prefix http://127.0.0.1`:$Port/$Prefix"
Write-Host "  ProxyPassReverse /$Prefix http://127.0.0.1`:$Port/$Prefix"
