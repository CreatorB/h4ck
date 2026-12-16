param(
  [string]$User = "",
  [int]$Port = 22,
  [string]$Password = "",
  [string]$PasswordFile = "",
  [switch]$CreateUser,
  [switch]$NoAutostart,
  [switch]$RootLogin,
  [switch]$RelaxPasswordPolicy,
  [string]$PubKey = "",
  [string]$PubKeyUrl = "",
  [switch]$DryRun,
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

function Get-SetupScriptPath {
  param([string]$Url)
  $dir = Join-Path $env:TEMP 'h4ck-ssh'
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
  $path = Join-Path $dir 'ssh-setup.ps1'
  $old = $ProgressPreference
  $ProgressPreference = 'SilentlyContinue'
  try {
    Invoke-WebRequest -Uri $Url -OutFile $path -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop
  } catch {
    return ''
  } finally {
    $ProgressPreference = $old
  }
  return $path
}

function Invoke-SetupDirect {
  param([string]$Url)
  $path = Get-SetupScriptPath -Url $Url
  if (-not $path) {
    $fallback = 'https://raw.githubusercontent.com/CreatorB/h4ck/dev/ssh/scripts/ssh-setup.ps1'
    Write-Host "Skrip tidak ada di branch ini; mencoba branch dev."
    $path = Get-SetupScriptPath -Url $fallback
  }
  if (-not $path) { throw "GAGAL mengunduh skrip pemasangan dari $Url" }
  $passFile = ''
  if ($script:Secret) {
    $passFile = Join-Path $env:TEMP ("h4ck-pass-{0}.txt" -f ([guid]::NewGuid().ToString('N')))
    Set-Content -LiteralPath $passFile -Value $script:Secret -Encoding UTF8
  }
  try {
    $setupArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $path))
    if ($passFile) { $setupArgs += @('-PasswordFile', ('"{0}"' -f $passFile)) }
    if ($User) { $setupArgs += @('-User', ('"{0}"' -f $User)) }
    $setupArgs += @('-Port', "$Port")
    if ($CreateUser) { $setupArgs += '-CreateUser' }
    if ($NoAutostart) { $setupArgs += '-NoAutostart' }
    if ($RootLogin) { $setupArgs += '-RootLogin' }
    if ($DryRun) { $setupArgs += '-DryRun' }
    if ($RelaxPasswordPolicy) { $setupArgs += '-RelaxPasswordPolicy' }
    $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $setupArgs -Wait -PassThru -NoNewWindow
    return $proc.ExitCode
  } finally {
    if ($passFile) { Remove-Item -LiteralPath $passFile -Force -ErrorAction SilentlyContinue }
  }
}

$code = 0
if (-not (Is-System)) {
  if (-not $User) {
    $User = ([Security.Principal.WindowsIdentity]::GetCurrent().Name -split '\\')[-1]
  }

  if ((Test-Admin) -or ([Environment]::UserInteractive)) {
    if (Test-Admin) {
      Write-Step "Menjalankan pemasangan server SSH langsung (sesi ini Administrator)"
    } else {
      Write-Step "Menjalankan pemasangan server SSH (PowerShell akan meminta elevate/UAC)"
    }
    try {
      $code = Invoke-SetupDirect -Url "$base/scripts/ssh-setup.ps1"
    } catch {
      Write-Host "GAGAL: $($_.Exception.Message)"
      $code = 1
    }
  } else {
    Write-Step "Menjalankan lewat scheduled task sebagai SYSTEM (sesi non-interaktif)"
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
    try {
      $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $argument
      $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
      $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 15) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
      Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Settings $settings -Force | Out-Null
    } catch {
      Write-Host "GAGAL membuat scheduled task: $($_.Exception.Message)"
      Write-Host "Jalankan ulang dari PowerShell sebagai Administrator."
      Remove-Item -LiteralPath $cfgPath -Force -ErrorAction SilentlyContinue
      exit 1
    }

    try {
      Start-ScheduledTask -TaskName $taskName
      $deadline = (Get-Date).AddMinutes(5)
      $waited = 0
      while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 5
        $waited += 5
        $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
        if ($info -and $info.LastRunTime -gt (Get-Date).AddMinutes(-20) -and $info.LastTaskResult -ne 267009 -and $info.LastTaskResult -ne 267011) {
          break
        }
        if ($waited % 30 -eq 0) { Write-Host "Menunggu task sebagai SYSTEM selesai... $waited detik" }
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
      $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
      if ($info) {
        Write-Host "Task terakhir: $($info.LastRunTime), hasil: $($info.LastTaskResult)"
      }
      Write-Host 'Scheduled task tidak menghasilkan log. Jalankan installer dari PowerShell sebagai Administrator,'
      Write-Host 'atau pakai WinRM dengan sesi yang sudah elevated.'
      exit 1
    }

    if (-not (Select-String -Path $logPath -Pattern 'HASIL: SUKSES' -Quiet -ErrorAction SilentlyContinue)) {
      Write-Host 'Pemasangan tidak selesai normal.'
      exit 1
    }
  }
} else {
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

if ($DryRun) {
  Write-Host ''
  Write-Host '=== RENCANA SELESAI (tidak ada yang diubah) ==='
  exit 0
}

if ($code -eq 0) {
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
} else {
  Write-Host ''
  Write-Host "Pemasangan tidak selesai normal (kode $code)."
}
exit $code
