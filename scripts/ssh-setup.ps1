param(
  [string]$User = "",
  [int]$Port = 22,
  [string]$PasswordFile = "",
  [switch]$RootLogin,
  [switch]$NoAutostart,
  [switch]$DryRun,
  [switch]$Status,
  [switch]$Elevated,
  [switch]$RelaxPasswordPolicy,
  [switch]$CreateUser
)

$ErrorActionPreference = 'Stop'
$capName = 'OpenSSH.Server~~~~0.0.1.0'
$cfgPath = Join-Path $env:ProgramData 'ssh\sshd_config'
$ruleName = 'OpenSSH-Server-In-TCP'
$script:Password = ''

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Step($message) { Write-Host "==> $message" }

function Write-Log($message) {
  try {
    Add-Content -LiteralPath (Join-Path $env:TEMP 'h4ck-install.log') -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $message) -Encoding UTF8 -ErrorAction SilentlyContinue
  } catch {
  }
}

function Read-Password {
  if ($PasswordFile) {
    if (-not (Test-Path -LiteralPath $PasswordFile)) {
      throw "Berkas sandi tidak ditemukan: $PasswordFile"
    }
    $raw = Get-Content -LiteralPath $PasswordFile -Raw -ErrorAction Stop
    return ($raw -replace "[\r\n]+$", '')
  }
  if ($env:H4CK_SSH_PASSWORD) {
    return $env:H4CK_SSH_PASSWORD
  }
  return ''
}

function Remove-PasswordFile {
  if (-not $PasswordFile) { return }
  $leaf = Split-Path -Leaf $PasswordFile
  if ($leaf -notlike 'h4ck-pass.*') { return }
  if (Test-Path -LiteralPath $PasswordFile) {
    Remove-Item -LiteralPath $PasswordFile -Force -ErrorAction SilentlyContinue
  }
}

function Get-SshdExe {
  $path = Join-Path $env:WINDIR 'System32\OpenSSH\sshd.exe'
  if (Test-Path $path) { return $path }
  return ''
}

function Show-Status {
  Write-Step "Status OpenSSH Server"
  $svc = Get-Service -Name sshd -ErrorAction SilentlyContinue
  $running = $false
  if ($svc) {
    $startup = (Get-CimInstance Win32_Service -Filter "Name='sshd'" -ErrorAction SilentlyContinue).StartMode
    Write-Host "Layanan sshd   : $($svc.Status), startup: $startup"
    $running = ($svc.Status -eq 'Running')
  } else {
    Write-Host "Layanan sshd   : belum terpasang"
  }

  $listener = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue
  if ($listener) {
    Write-Host "Port $Port     : listening di $($listener.LocalAddress -join ', ')"
  } else {
    Write-Host "Port $Port     : belum listening"
  }

  $rule = Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
  if ($rule) {
    $filter = $rule | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue
    Write-Host "Firewall       : $($rule.Enabled), aksi $($rule.Action), port $($filter.LocalPort -join ', '), profil $($rule.Profile)"
  } else {
    Write-Host "Firewall       : aturan $ruleName belum ada"
  }

  if (Test-Path $cfgPath) {
    $pw = Select-String -Path $cfgPath -Pattern '^\s*PasswordAuthentication' -ErrorAction SilentlyContinue | Select-Object -First 1
    $pr = Select-String -Path $cfgPath -Pattern '^\s*Port' -ErrorAction SilentlyContinue | Select-Object -First 1
    Write-Host "Konfigurasi    : $($pr.Line) / $($pw.Line)"
  } else {
    Write-Host "Konfigurasi    : $cfgPath belum ada"
  }

  $idx = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
    Sort-Object RouteMetric | Select-Object -First 1).InterfaceIndex
  $shown = (Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $idx -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notlike '169.254*' } | Select-Object -First 1).IPAddress
  if (-not $shown) {
    $shown = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
      Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254*' } |
      Select-Object -ExpandProperty IPAddress) -join ', '
  }
  if (-not $shown) { $shown = 'tidak ditemukan' }
  Write-Host "IP lokal       : $shown"
  Write-Host "Perintah       : ssh -p $Port <akun>@$shown"
  return $running
}

if ((-not (Test-Admin)) -and (-not $DryRun) -and (-not $Status)) {
  if ($Elevated) {
    Write-Error "Proses ini bukan Administrator. Jalankan dari PowerShell sebagai Administrator."
    exit 1
  }
  Write-Host "==> Membuka PowerShell sebagai Administrator (terima prompt UAC)"
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-Elevated')
  if ($User) { $argList += @('-User', ('"{0}"' -f $User)) }
  $argList += @('-Port', "$Port")
  if ($PasswordFile) { $argList += @('-PasswordFile', ('"{0}"' -f $PasswordFile)) }
  if ($RootLogin) { $argList += '-RootLogin' }
  if ($NoAutostart) { $argList += '-NoAutostart' }
  if ($DryRun) { $argList += '-DryRun' }
  if ($Status) { $argList += '-Status' }
  if ($RelaxPasswordPolicy) { $argList += '-RelaxPasswordPolicy' }
  if ($CreateUser) { $argList += '-CreateUser' }
  try {
    $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
    exit $proc.ExitCode
  } catch {
    Write-Host "Elevation dibatalkan atau gagal: $($_.Exception.Message)"
    exit 1
  }
}

if ($Status) {
  $ok = Show-Status
  exit $(if ($ok) { 0 } else { 1 })
}

$target = if ($User) { $User } else { ([Security.Principal.WindowsIdentity]::GetCurrent().Name -split '\\')[-1] }
$permitRoot = if ($RootLogin) { 'yes' } else { 'no' }

$passwordSource = if ($PasswordFile) { 'berkas sementara' } elseif ($env:H4CK_SSH_PASSWORD) { 'variabel lingkungan' } else { 'tidak diisi' }
Write-Host "Sistem operasi : Windows"
Write-Host "Akun           : $target"
Write-Host "Port           : $Port"
Write-Host "Sandi          : disembunyikan (sumber: $passwordSource)"
Write-Host ""

try {
  $script:Password = Read-Password
  Write-Log "mulai: user=$target port=$Port dryrun=$DryRun elevate=$Elevated"
  if ((-not $DryRun) -and (-not $script:Password)) {
    throw "Sandi kosong. Berikan --password, variabel H4CK_SSH_PASSWORD, atau berkas sandi."
  }

  Write-Step "Memasang OpenSSH Server (Windows Capability)"
  if ($DryRun) {
    Write-Host "[dry-run] cek status capability, pasang bila belum ada: $capName"
  } else {
    $cap = Get-WindowsCapability -Online -Name $capName -ErrorAction SilentlyContinue
    if ($cap -and $cap.State -eq 'Installed') {
      Write-Host "OpenSSH Server sudah terpasang."
    } else {
      Write-Host "Mengunduh paket OpenSSH Server (butuh koneksi internet)..."
      Add-WindowsCapability -Online -Name $capName | Out-Null
      Write-Host "OpenSSH Server terpasang."
    }
  }

  Write-Step "Mengatur $cfgPath"
  $lines = @()
  if (Test-Path $cfgPath) {
    if (-not $DryRun) {
      Copy-Item $cfgPath ("{0}.bak-h4ck-{1}" -f $cfgPath, (Get-Date -Format 'yyyyMMddHHmmss'))
    }
    $lines = @(Get-Content $cfgPath | Where-Object { $_ -notmatch '^\s*(Port|PasswordAuthentication|PubkeyAuthentication|PermitRootLogin)\s' })
  }
  $block = @(
    '# BEGIN h4ck-ssh',
    "Port $Port",
    'PasswordAuthentication yes',
    'PubkeyAuthentication yes',
    "PermitRootLogin $permitRoot",
    '# END h4ck-ssh'
  )
  if ($DryRun) {
    Write-Host "[dry-run] tulis blok terkelola ke $cfgPath"
  } else {
    $all = @($block + $lines)
    [System.IO.File]::WriteAllLines($cfgPath, $all, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "Blok terkelola ditulis, salinan lama: $cfgPath.bak-h4ck-*"
  }

  $keygen = Join-Path $env:WINDIR 'System32\OpenSSH\ssh-keygen.exe'
  if (Test-Path $keygen) {
    if ($DryRun) {
      Write-Host "[dry-run] & $keygen -A"
    } else {
      & $keygen -A | Out-Null
    }
  }

  $sshdExe = Get-SshdExe
  if ($sshdExe) {
    Write-Step "Validasi konfigurasi ($sshdExe -t)"
    if ($DryRun) {
      Write-Host "[dry-run] & $sshdExe -t"
    } else {
      & $sshdExe -t
      if ($LASTEXITCODE -ne 0) {
        throw "Konfigurasi sshd tidak valid. Perbaiki $cfgPath lalu ulangi."
      }
      Write-Log "validasi sshd -t OK"
    }
  }

  if ($RelaxPasswordPolicy) {
    Write-Step "Melonggarkan kebijakan sandi Windows (minimum panjang 1, kompleksitas 0)"
    if ($DryRun) {
      Write-Host "[dry-run] secedit: atur MinimumPasswordLength=1 dan PasswordComplexity=0"
    } else {
      $pol = Join-Path $env:TEMP 'h4ck-security.pol'
      try {
        & secedit /export /cfg $pol | Out-Null
        $content = Get-Content $pol
        $content = $content -replace 'MinimumPasswordLength = \d+', 'MinimumPasswordLength = 1'
        $content = $content -replace 'PasswordComplexity = \d+', 'PasswordComplexity = 0'
        Set-Content -Path $pol -Value $content -Encoding Unicode
        & secedit /configure /cfg $pol /areas securityoptions /quiet | Out-Null
        Write-Host "Kebijakan sandi dilonggarkan. Kembalikan lewat: secpol.msc > Account Policies > Security Options."
      } finally {
        if (Test-Path $pol) { Remove-Item $pol -Force -ErrorAction SilentlyContinue }
      }
    }
  }

  Write-Step "Menyetel sandi akun $target"
  if ($DryRun) {
    Write-Host "[dry-run] Set-LocalUser / net user untuk $target"
  } else {
    if (-not $script:Password) {
      throw "Sandi kosong. Berikan --password, variabel H4CK_SSH_PASSWORD, atau berkas sandi."
    }
    $secure = ConvertTo-SecureString -String $script:Password -AsPlainText -Force
    $exists = [bool](Get-LocalUser -Name $target -ErrorAction SilentlyContinue)
    if (-not $exists) {
      if (-not $CreateUser) {
        throw "Akun $target tidak ada. Buat dulu (--create-user), atau pilih akun lain dengan --user."
      }
      try {
        New-LocalUser -Name $target -Password $secure -PasswordNeverExpires -AccountNeverExpires -Description 'Akun lokal untuk SSH' -ErrorAction Stop | Out-Null
        Write-Host "Akun lokal $target dibuat."
      } catch {
        Write-Warning "New-LocalUser gagal: $($_.Exception.Message). Mencoba net user."
        $addOut = & net.exe user $target $script:Password /add 2>&1
        if ($LASTEXITCODE -ne 0) {
          throw "Gagal membuat akun ${target}: $addOut"
        }
        Write-Host "Akun $target dibuat (net user)."
      }
      try {
        Add-LocalGroupMember -Group 'Administrators' -Member $target -ErrorAction Stop
        Write-Host "Akun $target masuk group Administrators."
      } catch {
        Write-Warning "Gagal menambah $target ke group Administrators: $($_.Exception.Message)"
      }
    }
    $ok = $false
    try {
      Set-LocalUser -Name $target -Password $secure -ErrorAction Stop
      $ok = $true
      Write-Host "Sandi akun $target disetel (Set-LocalUser)."
      Write-Log "sandi $target disetel via Set-LocalUser"
    } catch {
      Write-Warning "Set-LocalUser gagal: $($_.Exception.Message). Mencoba net user."
    }
    if (-not $ok) {
      $out = & net.exe user $target $script:Password 2>&1
      if ($LASTEXITCODE -ne 0) {
        Write-Warning "net user gagal: $out"
        throw "Gagal menyetel sandi akun $target. Akun Microsoft (MSA) tidak bisa diubah lewat 'net user' dan password-nya yang dipakai OpenSSH adalah password akun Microsoft, bukan password lokal. Pakai akun lokal terpisah dengan --create-user."
      }
      Write-Host "Sandi akun $target disetel (net user)."
    }
  }

  Write-Step "Meneruskan port $Port lewat firewall"
  if ($DryRun) {
    Write-Host "[dry-run] New/Set-NetFirewallRule -Name $ruleName -LocalPort $Port"
  } else {
    $rule = Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
    if ($rule) {
      $rule | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue | Set-NetFirewallPortFilter -Protocol TCP -LocalPort $Port
      $rule | Set-NetFirewallRule -Enabled True -Direction Inbound -Action Allow -Profile Private
    } else {
      New-NetFirewallRule -Name $ruleName -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort $Port -Profile Private | Out-Null
    }
    Write-Host "Aturan firewall siap (profil Private)."
  }

  Write-Step "Mengatur layanan sshd"
  if ($DryRun) {
    Write-Host "[dry-run] Set-Service sshd -StartupType Automatic; Restart-Service sshd"
  } else {
    if ($NoAutostart) {
      Set-Service -Name sshd -StartupType Manual
      Write-Host "Startup: Manual (sshd tidak otomatis jalan setelah reboot)."
    } else {
      Set-Service -Name sshd -StartupType Automatic
      Write-Host "Startup: Automatic (sshd otomatis jalan setelah reboot)."
    }
    Restart-Service -Name sshd
    Write-Host "Layanan sshd dijalankan ulang dengan konfigurasi baru."
    Write-Log "layanan sshd direstart, startup=$((Get-CimInstance Win32_Service -Filter "Name='sshd'").StartMode)"
  }

  Write-Host ""
  $ok = Show-Status
  exit $(if ($ok) { 0 } else { 1 })
} catch {
  Write-Host "GAGAL: $($_.Exception.Message)"
  Write-Log "GAGAL: $($_.Exception.Message)"
  exit 1
} finally {
  Remove-PasswordFile
  Write-Log "selesai"
}
