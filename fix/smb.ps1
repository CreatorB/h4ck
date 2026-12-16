param(
  [switch]$DryRun,
  [switch]$SkipNetworkReset,
  [switch]$Elevated,
  [switch]$ServerMode,
  [string]$ShareName = "",
  [string]$TestPath = "",
  [string]$Branch = "main"
)

$ErrorActionPreference = 'Continue'
$guestKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters'
$guestName = 'AllowInsecureGuestAccess'
$logPath = Join-Path $env:TEMP 'h4ck-smb-fix.log'
$rawBase = 'https://raw.githubusercontent.com/CreatorB/h4ck'
$failures = New-Object System.Collections.Generic.List[string]

if ($env:H4CK_SMB_BRANCH) { $Branch = $env:H4CK_SMB_BRANCH }
if ($env:H4CK_SMB_DRY_RUN -eq '1') { $DryRun = $true }
if ($env:H4CK_SMB_SKIP_NETWORK_RESET -eq '1') { $SkipNetworkReset = $true }
if ($env:H4CK_SMB_TEST_PATH) { $TestPath = $env:H4CK_SMB_TEST_PATH }

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Step($message) { Write-Host "==> $message" }
function Write-Warn($message) { Write-Host "PERINGATAN: $message" }
function Write-Log($message) {
  try {
    Add-Content -LiteralPath $logPath -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $message) -Encoding UTF8 -ErrorAction SilentlyContinue
  } catch {
  }
}

function Invoke-Step($name, $scriptblock) {
  if ($DryRun) {
    Write-Host "[dry-run] $name"
    return $true
  }
  Write-Step $name
  try {
    & $scriptblock
    Write-Log "$name OK"
    return $true
  } catch {
    Write-Host "GAGAL: $name -> $($_.Exception.Message)"
    Write-Log "$name GAGAL $($_.Exception.Message)"
    $failures.Add($name)
    return $false
  }
}

if (-not (Test-Admin) -and -not $DryRun) {
  if ($Elevated) {
    Write-Host "Proses ini bukan Administrator. Jalankan dari PowerShell sebagai Administrator."
    exit 1
  }
  Write-Host "==> Membuka PowerShell sebagai Administrator (terima prompt UAC)"
  $env:H4CK_SMB_BRANCH = $Branch
  $env:H4CK_SMB_DRY_RUN = if ($DryRun) { '1' } else { '' }
  $env:H4CK_SMB_SKIP_NETWORK_RESET = if ($SkipNetworkReset) { '1' } else { '' }
  $env:H4CK_SMB_TEST_PATH = $TestPath
  $scriptPath = $PSCommandPath
  $tempCopy = $false
  if (-not $scriptPath) {
    $scriptPath = Join-Path $env:TEMP 'h4ck-smb.ps1'
    $tempCopy = $true
    $urls = @("$rawBase/$Branch/fix/smb.ps1", "$rawBase/dev/fix/smb.ps1")
    $taken = $false
    foreach ($u in $urls) {
      try {
        Invoke-WebRequest -Uri $u -OutFile $scriptPath -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
        Write-Host "Salinan skrip untuk elevate diambil dari $u"
        $taken = $true
        break
      } catch {
      }
    }
    if (-not $taken) {
      Write-Host "GAGAL mengunduh salinan skrip untuk elevate dari branch '$Branch' dan dev."
      exit 1
    }
  }
  try {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $scriptPath), '-Elevated')
    $argList += @('-Branch', ('"{0}"' -f $Branch))
    if ($SkipNetworkReset) { $argList += '-SkipNetworkReset' }
    if ($TestPath) { $argList += @('-TestPath', ('"{0}"' -f $TestPath)) }
    $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
    exit $proc.ExitCode
  } catch {
    Write-Host "Elevation dibatalkan atau gagal: $($_.Exception.Message)"
    exit 1
  } finally {
    if ($tempCopy) { Remove-Item -LiteralPath $scriptPath -Force -ErrorAction SilentlyContinue }
  }
}

Write-Host "Sistem operasi : Windows"
Write-Host "Tujuan         : perbaiki akses folder berbagi Windows (SMB)"
Write-Host ""

if ($ServerMode) {
  Write-Step "Mode server: mengizinkan akses guest ke folder berbagi"
  $serverParams = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'
  $lsa = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'
  Invoke-Step "RestrictNullSessAccess = 0 (null session boleh ke semua share)" {
    New-ItemProperty -Path $serverParams -Name 'RestrictNullSessAccess' -Value 0 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
  } | Out-Null
  Invoke-Step "RestrictNullSessAccess = 0 di sisi LSA (null session tanpa kredensial)" {
    New-ItemProperty -Path $lsa -Name 'RestrictNullSessAccess' -Value 0 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
  } | Out-Null
  Invoke-Step "LimitBlankPasswordUse = 0 di sisi LSA (akun Guest tanpa sandi boleh masuk)" {
    New-ItemProperty -Path $lsa -Name 'LimitBlankPasswordUse' -Value 0 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
  } | Out-Null
  Invoke-Step "LimitBlankPasswordUse = 0 (akun Guest tanpa sandi boleh masuk)" {
    New-ItemProperty -Path $serverParams -Name 'LimitBlankPasswordUse' -Value 0 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
  } | Out-Null
  Invoke-Step "RestrictAnonymous = 0 (server tidak membatasi enumerate)" {
    New-ItemProperty -Path $lsa -Name 'RestrictAnonymous' -Value 0 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
  } | Out-Null
  Invoke-Step "Restart layanan LanmanServer" {
    Restart-Service LanmanServer -Force -ErrorAction Stop
  } | Out-Null
  Invoke-Step "Aturan firewall SMB-In aktif untuk port 445" {
    $rule = Get-NetFirewallRule -DisplayName 'File and Printer Sharing (SMB-In)' -ErrorAction SilentlyContinue
    if ($rule) {
      $rule | Set-NetFirewallRule -Enabled True -Direction Inbound -Action Allow -Profile Any -ErrorAction SilentlyContinue
    } else {
      New-NetFirewallRule -DisplayName 'File and Printer Sharing (SMB-In)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 445 -Profile Any -ErrorAction Stop | Out-Null
    }
  } | Out-Null
  Invoke-Step "Akun Guest server aktif (logon tanpa sandi ditolak kalau akun ini mati)" {
    $guestAccount = Get-LocalUser -Name Guest -ErrorAction SilentlyContinue
    if ($guestAccount -and -not $guestAccount.Enabled) {
      Enable-LocalUser -Name Guest -ErrorAction Stop
      Write-Host "  Akun Guest diaktifkan."
    }
  } | Out-Null
  if ($ShareName) {
    Invoke-Step "Share '$ShareName' memberi akses Everyone" {
      $share = Get-SmbShare -Name $ShareName -ErrorAction Stop
      $acl = Get-SmbShareAccess -Name $ShareName -ErrorAction SilentlyContinue
      if (-not ($acl | Where-Object { $_.AccountName -eq 'Everyone' -and $_.AccessControlType -eq 'Allow' })) {
        Grant-SmbShareAccess -Name $ShareName -AccountName 'Everyone' -AccessRight Full -Force -ErrorAction Stop | Out-Null
      }
      Write-Host "  Path share: $($share.Path)"
    } | Out-Null
  }
  if ($TestPath) {
    Write-Step "Menguji akses ke $TestPath"
    try {
      $items = @(Get-ChildItem -Path $TestPath -ErrorAction Stop | Select-Object -First 5)
      Write-Host "Akses OK: $TestPath terbaca, contoh isi:"
      foreach ($i in $items) { Write-Host "  - $($i.Name)" }
    } catch {
      Write-Warn "Gagal akses $TestPath : $($_.Exception.Message)"
    }
  }
  Write-Host ''
  Write-Host '=== HASIL SERVER ==='
  if ($DryRun) {
    Write-Host 'Rencana selesai, tidak ada yang diubah.'
  } elseif ($failures.Count -eq 0) {
    Write-Host 'Server siap melayani akses guest.'
  } else {
    Write-Host "Ada $($failures.Count) langkah gagal:"
    foreach ($f in $failures) { Write-Host "  - $f" }
  }
  Write-Host "Log: $logPath"
  if ($failures.Count -gt 0) { exit 1 }
  exit 0
}

Invoke-Step "Mengizinkan akses guest tanpa kredensial (AllowInsecureGuestAccess)" {
  if (-not (Test-Path $guestKey)) { New-Item -Path $guestKey -Force -ErrorAction Stop | Out-Null }
  New-ItemProperty -Path $guestKey -Name $guestName -Value 1 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
} | Out-Null

Invoke-Step "Mengizinkan logon guest tanpa kredensial (EnableInsecureGuestLogons)" {
  $policyKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\System'
  if (-not (Test-Path $policyKey)) { New-Item -Path $policyKey -Force -ErrorAction Stop | Out-Null }
  New-ItemProperty -Path $policyKey -Name 'EnableInsecureGuestLogons' -Value 1 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
  New-ItemProperty -Path $guestKey -Name 'EnableInsecureGuestLogons' -Value 1 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
  Set-SmbClientConfiguration -EnableInsecureGuestLogons $true -Force -Confirm:$false -ErrorAction Stop | Out-Null
} | Out-Null

Invoke-Step "Mematikan kewajiban tanda tangan SMB pada sisi klien" {
  Set-SmbClientConfiguration -RequireSecuritySignature $false -EnableSecuritySignature $false -Confirm:$false -ErrorAction Stop | Out-Null
} | Out-Null

Invoke-Step "Restart layanan LanmanWorkstation agar kebijakan guest berlaku" {
  Restart-Service LanmanWorkstation -Force -ErrorAction Stop
} | Out-Null

if (-not $SkipNetworkReset) {
  Invoke-Step "Reset Winsock (netsh winsock reset)" {
    netsh winsock reset | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "netsh winsock reset keluar dengan kode $LASTEXITCODE" }
  } | Out-Null

  Invoke-Step "Reset stack TCP/IP (netsh int ip reset)" {
    netsh int ip reset | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "netsh int ip reset keluar dengan kode $LASTEXITCODE" }
  } | Out-Null

  Invoke-Step "Bersihkan cache DNS (ipconfig /flushdns)" {
    ipconfig /flushdns | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "ipconfig /flushdns keluar dengan kode $LASTEXITCODE" }
  } | Out-Null
}

Write-Step "Memeriksa hasil"
if (-not $DryRun) {
  try {
    $cfg = Get-SmbClientConfiguration -ErrorAction Stop
    Write-Host "RequireSecuritySignature : $($cfg.RequireSecuritySignature)"
    Write-Host "EnableSecuritySignature  : $($cfg.EnableSecuritySignature)"
    Write-Host "EnableInsecureGuestLogons : $($cfg.EnableInsecureGuestLogons)"
  } catch {
    Write-Warn "Gagal membaca konfigurasi SMB: $($_.Exception.Message)"
  }
  try {
    $policyKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\System'
    $policyValue = (Get-ItemProperty -Path $policyKey -Name 'EnableInsecureGuestLogons' -ErrorAction Stop).EnableInsecureGuestLogons
    Write-Host "Policies\Windows NT\System\EnableInsecureGuestLogons : $policyValue"
  } catch {
    Write-Warn "Nilai EnableInsecureGuestLogons di kebijakan tidak terbaca: $($_.Exception.Message)"
  }
  try {
    $value = (Get-ItemProperty -Path $guestKey -Name $guestName -ErrorAction Stop).$guestName
    Write-Host "$guestName : $value"
  } catch {
    Write-Warn "Nilai $guestName tidak terbaca: $($_.Exception.Message)"
  }
}

if ($TestPath) {
  Write-Step "Menguji akses ke $TestPath"
  $serverName = ($TestPath -replace '^\\\\', '') -split '\\' | Select-Object -First 1
  if ($serverName) {
    try {
      $resolved = [System.Net.Dns]::GetHostAddresses($serverName) | Select-Object -ExpandProperty IPAddressToString
      Write-Host "Server $serverName -> $($resolved -join ', ')"
    } catch {
      Write-Warn "Nama $serverName tidak bisa di-resolve: $($_.Exception.Message)"
    }
    $probe = Test-NetConnection -ComputerName $serverName -Port 445 -WarningAction SilentlyContinue
    Write-Host "Port 445 $serverName -> $($probe.TcpTestSucceeded)"
  }
  try {
    $items = @(Get-ChildItem -Path $TestPath -ErrorAction Stop | Select-Object -First 5)
    Write-Host "Akses OK: $TestPath terbaca, contoh isi:"
    foreach ($i in $items) { Write-Host "  - $($i.Name)" }
  } catch {
    Write-Warn "Gagal akses $TestPath : $($_.Exception.Message)"
    if ($_.Exception.Message -match 'guest access') {
      Write-Warn 'Akses guest tanpa kredensial diblokir. Klien dan server harus dua-duanya diperbaiki:'
      Write-Warn '  Sisi klien (PC yang gagal membuka):'
      Write-Warn '    1. HKLM\SOFTWARE\Policies\Microsoft\Windows NT\System\EnableInsecureGuestLogons = 1'
      Write-Warn '    2. Set-SmbClientConfiguration -EnableInsecureGuestLogons $true -Force'
      Write-Warn '  Sisi server (PC yang holds folder):'
      Write-Warn '    3. HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters\RestrictNullSessAccess = 0'
      Write-Warn '    4. HKLM\SYSTEM\CurrentControlSet\Control\Lsa\RestrictNullSessAccess = 0'
      Write-Warn '    5. HKLM\SYSTEM\CurrentControlSet\Control\Lsa\LimitBlankPasswordUse = 0'
      Write-Warn '    6. Share permissions share itu harus memberi Everyone (atau Users) Allow.'
      Write-Warn '    7. Firewall server: aturan File and Printer Sharing (SMB-In) aktif'
    } elseif ($_.Exception.Message -match 'not find|Cannot find path') {
      Write-Warn 'Jalur tidak ditemukan. Periksa satu per satu:'
      Write-Warn '  1. Nama share lengkap, dan apit bila ada spasi (cmd: dir "\\server\Share Name").'
      Write-Warn '  2. Klien: EnableInsecureGuestLogons = 1 (lihat langkah di atas).'
      Write-Warn '  3. Server: RestrictNullSessAccess = 0 di LanmanServer\Parameters dan di Control\Lsa.'
      Write-Warn '  4. Server: nama share persis sama, dan share tidak disembunyikan dari daftar.'
    }
    Write-Warn 'Bila PC baru saja diperbaiki, restart PC lalu ulangi tes ini.'
    Write-Warn 'Bila kebijakan guest sudah terpasang tapi masih ditolak, restart layanan LanmanWorkstation lalu tes lagi.'
  }
}

Write-Host ''
Write-Host '=== HASIL ==='
if ($DryRun) {
  Write-Host 'Rencana selesai, tidak ada yang diubah.'
} elseif ($failures.Count -eq 0) {
  Write-Host 'Semua perbaikan terpasang.'
  if (-not $SkipNetworkReset) {
    Write-Host 'Restart komputer agar reset Winsock dan TCP/IP berlaku penuh.'
  }
} else {
  Write-Host "Ada $($failures.Count) langkah gagal:"
  foreach ($f in $failures) { Write-Host "  - $f" }
}
Write-Host "Log: $logPath"
if ($failures.Count -gt 0) { exit 1 }
exit 0
