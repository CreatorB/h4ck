param(
  [string]$User = "",
  [int]$Port = 22,
  [string]$Password = "",
  [string]$PasswordFile = "",
  [switch]$CreateUser,
  [switch]$NoAutostart,
  [switch]$RelaxPasswordPolicy,
  [string]$PubKey = "",
  [string]$PubKeyUrl = "",
  [string]$Branch = "main"
)

$ErrorActionPreference = 'Stop'
if ($env:H4CK_SSH_BRANCH) { $Branch = $env:H4CK_SSH_BRANCH }

function Get-CurrentSha {
  param([string]$Ref)
  try {
    $api = "https://api.github.com/repos/CreatorB/h4ck/commits/$Ref"
    $r = Invoke-RestMethod -Uri $api -Headers @{ 'User-Agent' = 'h4ck-ssh-installer' } -TimeoutSec 20
    if ($r.sha) { return $r.sha }
  } catch {
  }
  return $Ref
}

$Ref = Get-CurrentSha -Ref $Branch
$base = "https://raw.githubusercontent.com/CreatorB/h4ck/$Ref/ssh"
$defaultPassword = "12345678"
$logPath = 'C:\Windows\Temp\h4ck-ssh-install.log'
$cfgPath = 'C:\Windows\Temp\h4ck-ssh-config.json'
$taskName = 'H4ckSshSetup'

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Is-System {
  return ([Security.Principal.WindowsIdentity]::GetCurrent().Name -eq 'NT AUTHORITY\SYSTEM')
}

function Write-Step($message) { Write-Host "==> $message" }

function Read-Secret {
  if ($PasswordFile) {
    if (-not (Test-Path -LiteralPath $PasswordFile)) { throw "Berkas sandi tidak ditemukan: $PasswordFile" }
    $raw = Get-Content -LiteralPath $PasswordFile -Raw
    return ($raw -replace "[\r\n]+$", '')
  }
  if ($Password) { return $Password }
  if ($env:H4CK_SSH_PASSWORD) { return $env:H4CK_SSH_PASSWORD }
  return $defaultPassword
}

$script:Secret = Read-Secret

if ($env:H4CK_SSH_CONFIG -and (Test-Path -LiteralPath $env:H4CK_SSH_CONFIG)) {
  try {
    $cfg = Get-Content -LiteralPath $env:H4CK_SSH_CONFIG -Raw | ConvertFrom-Json
    if ($cfg.user) { $User = $cfg.user }
    if ($cfg.port) { $Port = [int]$cfg.port }
    if ($cfg.password) { $script:Secret = $cfg.password }
    if ($cfg.create_user -eq '1') { $CreateUser = $true }
    if ($cfg.no_autostart -eq '1') { $NoAutostart = $true }
    if ($cfg.relax_policy -eq '1') { $RelaxPasswordPolicy = $true }
    if ($cfg.branch) { $Branch = $cfg.branch }
    if ($cfg.ref) { $Ref = $cfg.ref }
    if ($cfg.pubkey) { $PubKey = $cfg.pubkey }
    if ($cfg.pubkey_url) { $PubKeyUrl = $cfg.pubkey_url }
  } catch {
    Write-Warning "Gagal membaca konfigurasi: $($_.Exception.Message)"
  }
}

$base = "https://raw.githubusercontent.com/CreatorB/h4ck/$Ref/ssh"

if (-not $PubKey -and $env:H4CK_SSH_PUBKEY) { $PubKey = $env:H4CK_SSH_PUBKEY }
if (-not $PubKeyUrl -and $env:H4CK_SSH_PUBKEY_URL) { $PubKeyUrl = $env:H4CK_SSH_PUBKEY_URL }

$env:H4CK_SSH_PASSWORD = $script:Secret
$env:H4CK_SSH_PORT = "$Port"
$env:H4CK_SSH_USER = $User
$env:H4CK_SSH_CREATE_USER = if ($CreateUser) { '1' } else { '' }
$env:H4CK_SSH_NO_AUTOSTART = if ($NoAutostart) { '1' } else { '' }
$env:H4CK_SSH_RELAX_POLICY = if ($RelaxPasswordPolicy) { '1' } else { '' }
$env:H4CK_SSH_PUBKEY = $PubKey
$env:H4CK_SSH_PUBKEY_URL = $PubKeyUrl

if (-not (Is-System)) {
  if (-not (Test-Admin)) {
    Write-Host "Sesi ini bukan Administrator. Jalankan dari PowerShell sebagai Administrator."
    exit 1
  }

  if (-not $User) {
    $User = ([Security.Principal.WindowsIdentity]::GetCurrent().Name -split '\\')[-1]
  }

  Write-Step "Menjalankan lewat scheduled task sebagai SYSTEM (butuh untuk Windows Capability)"
  $payload = @{
    user         = $User
    port         = $Port
    password     = $script:Secret
    create_user  = if ($CreateUser) { '1' } else { '' }
    no_autostart = if ($NoAutostart) { '1' } else { '' }
    relax_policy = if ($RelaxPasswordPolicy) { '1' } else { '' }
    branch       = $Branch
    ref          = $Ref
    pubkey       = $PubKey
    pubkey_url   = $PubKeyUrl
  } | ConvertTo-Json
  Set-Content -LiteralPath $cfgPath -Value $payload -Encoding UTF8

  if (Test-Path $logPath) { Remove-Item -LiteralPath $logPath -Force -ErrorAction SilentlyContinue }

  $inner = "`$env:H4CK_SSH_CONFIG='$cfgPath'; irm $base/install.ps1 | iex"
  $argument = '-NoProfile -ExecutionPolicy Bypass -Command "' + $inner + '"'
  $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $argument
  $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
  $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 15) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
  Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Settings $settings -Force | Out-Null

  try {
    Start-ScheduledTask -TaskName $taskName
    $deadline = (Get-Date).AddMinutes(15)
    while ((Get-Date) -lt $deadline) {
      Start-Sleep -Seconds 5
      $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
      if ($info -and $info.LastRunTime -gt (Get-Date).AddMinutes(-20) -and $info.LastTaskResult -ne 267009 -and $info.LastTaskResult -ne 267011) {
        break
      }
    }
  } finally {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $cfgPath -Force -ErrorAction SilentlyContinue
  }

  if (Test-Path $logPath) {
    Write-Host ''
    Write-Host '--- log pemasangan (SYSTEM) ---'
    Get-Content -LiteralPath $logPath | ForEach-Object { Write-Host $_ }
  } else {
    Write-Host "Tidak ada log pemasangan di $logPath"
    exit 1
  }

  if (-not (Select-String -Path $logPath -Pattern 'HASIL: SUKSES' -Quiet -ErrorAction SilentlyContinue)) {
    Write-Host 'Pemasangan tidak selesai normal.'
    exit 1
  }
  $code = 0
} else {
  if (-not $User) {
    Write-Host "Akun target tidak diketahui. Jalankan dengan -User NAMA, atau set H4CK_SSH_USER."
    exit 1
  }
  Write-Step "Menjalankan pemasangan sebagai SYSTEM"
  $setupCode = (Invoke-WebRequest -Uri "$base/scripts/ssh-setup.ps1?v=$([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())" -UseBasicParsing).Content
  try {
    Invoke-Expression $setupCode
    $code = $LASTEXITCODE
  } catch {
    Write-Host "GAGAL: $($_.Exception.Message)"
    $code = 1
  }
}

$acct = if ($User) { $User } else { ([Security.Principal.WindowsIdentity]::GetCurrent().Name -split '\\')[-1] }
$idx = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
  Sort-Object RouteMetric | Select-Object -First 1).InterfaceIndex
$ip = (Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $idx -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -notlike '169.254*' } | Select-Object -First 1).IPAddress
if (-not $ip) { $ip = 'IP-PERANGKAT' }

Write-Host ''
Write-Host '=== SIAP ==='
Write-Host "Perintah : ssh $acct@$ip -p $Port"
Write-Host "Sandi    : $script:Secret"
if ($PubKey -or $PubKeyUrl) { Write-Host "Key      : public key operator terpasang (login tanpa sandi pakai -i <file-private-key>)" }
Write-Host 'Catatan  : pakai -o StrictHostKeyChecking=accept-new saat pertama kali'
exit $code
