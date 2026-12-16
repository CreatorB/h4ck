param(
  [string]$User = "",
  [int]$Port = 0,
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

if ($Port -eq 0) {
  $envPort = $env:H4CK_SSH_PORT
  if ($envPort -and ([int]$envPort -gt 0)) { $Port = [int]$envPort } else { $Port = 22 }
}
if (-not $User -and $env:H4CK_SSH_USER) { $User = $env:H4CK_SSH_USER }
if (-not $PasswordFile -and $env:H4CK_SSH_PASSWORD_FILE) { $PasswordFile = $env:H4CK_SSH_PASSWORD_FILE }
if ($env:H4CK_SSH_CREATE_USER -eq '1') { $CreateUser = $true }
if ($env:H4CK_SSH_NO_AUTOSTART -eq '1') { $NoAutostart = $true }
if ($env:H4CK_SSH_RELAX_POLICY -eq '1') { $RelaxPasswordPolicy = $true }

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Step($message) { Write-Host "==> $message" }

function Write-Log($message) {
  try {
    Add-Content -LiteralPath 'C:\Windows\Temp\h4ck-ssh-install.log' -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $message) -Encoding UTF8 -ErrorAction SilentlyContinue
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

function Set-AccountPassword {
  param([string]$Name, [string]$Plain)
  $errors = @()
  try {
    if (-not (Get-Command ConvertTo-SecureString -ErrorAction SilentlyContinue)) {
      throw 'ConvertTo-SecureString tidak tersedia di sesi ini'
    }
    $secure = ConvertTo-SecureString -String $Plain -AsPlainText -Force
    Set-LocalUser -Name $Name -Password $secure -ErrorAction Stop
    return 'Set-LocalUser'
  } catch {
    $errors += "Set-LocalUser: $($_.Exception.Message)"
  }
  try {
    ([ADSI]"WinNT://./$Name,user").SetPassword($Plain)
    return 'ADSI WinNT'
  } catch {
    $errors += "ADSI WinNT: $($_.Exception.Message)"
  }
  try {
    $out = & net.exe user $Name $Plain 2>&1
    if ($LASTEXITCODE -eq 0) { return 'net user' }
    $errors += "net user: $out"
  } catch {
    $errors += "net user: $($_.Exception.Message)"
  }
  throw ("Gagal menyetel sandi akun $Name. " + ($errors -join ' | '))
}

function New-Account {
  param([string]$Name, [string]$Plain)
  $errors = @()
  try {
    if (-not (Get-Command ConvertTo-SecureString -ErrorAction SilentlyContinue)) {
      throw 'ConvertTo-SecureString tidak tersedia di sesi ini'
    }
    $secure = ConvertTo-SecureString -String $Plain -AsPlainText -Force
    New-LocalUser -Name $Name -Password $secure -PasswordNeverExpires -AccountNeverExpires -Description 'Akun lokal untuk SSH' -ErrorAction Stop | Out-Null
    return 'New-LocalUser'
  } catch {
    $errors += "New-LocalUser: $($_.Exception.Message)"
  }
  try {
    $out = & net.exe user $Name $Plain /add 2>&1
    if ($LASTEXITCODE -eq 0) { return 'net user /add' }
    $errors += "net user /add: $out"
  } catch {
    $errors += "net user /add: $($_.Exception.Message)"
  }
  throw ("Gagal membuat akun $Name. " + ($errors -join ' | '))
}

function Get-PublicKeyText {
  if ($env:H4CK_SSH_PUBKEY_URL) {
    $u = $env:H4CK_SSH_PUBKEY_URL
    return (Invoke-WebRequest -Uri $u -UseBasicParsing -TimeoutSec 30).Content.Trim()
  }
  if ($env:H4CK_SSH_PUBKEY) {
    return ($env:H4CK_SSH_PUBKEY -replace "[\r\n]+$", '').Trim()
  }
  return ''
}

function Install-PublicKey {
  param([string]$Name, [string]$KeyText)
  if (-not $KeyText) { return '' }
  $key = ($KeyText -replace "[\r\n]+$", '').Trim()
  if ($key -notmatch '^(ssh-|ecdsa-|sk-)') {
    throw "Format public key tidak dikenali: $key"
  }
  $isAdmin = [bool](Get-LocalGroupMember -Group 'Administrators' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match "\\$Name$" })
  if ($isAdmin) {
    $path = 'C:\ProgramData\ssh\administrators_authorized_keys'
    $lines = @()
    if (Test-Path $path) { $lines = @(Get-Content -LiteralPath $path -ErrorAction SilentlyContinue) }
    if ($lines -notcontains $key) { $lines += $key }
    Set-Content -LiteralPath $path -Value $lines -Encoding ASCII
    & icacls $path /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
    Write-Host "Public key ditulis ke $path (ACL ketat: Administrators + SYSTEM)."
    return $path
  }
  $profile = (Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue |
    Where-Object { $_.LocalPath -like "*\$Name" } | Select-Object -First 1).LocalPath
  if (-not $profile) { $profile = "C:\Users\$Name" }
  $dir = Join-Path $profile '.ssh'
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
  $path = Join-Path $dir 'authorized_keys'
  $lines = @()
  if (Test-Path $path) { $lines = @(Get-Content -LiteralPath $path -ErrorAction SilentlyContinue) }
  if ($lines -notcontains $key) { $lines += $key }
  Set-Content -LiteralPath $path -Value $lines -Encoding ASCII
  & icacls $dir /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
  & icacls $path /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
  Write-Host "Public key ditulis ke $path."
  return $path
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

  Write-Step "Mendaftarkan autostart layanan sshd"
  if ($DryRun) {
    Write-Host "[dry-run] Set-Service sshd -StartupType Automatic; Start-Service sshd"
  } else {
    try {
      Set-Service -Name sshd -StartupType Automatic -ErrorAction Stop
      $svcNow = Get-Service -Name sshd -ErrorAction Stop
      if ($svcNow.Status -ne 'Running') { Start-Service -Name sshd -ErrorAction Stop }
      Write-Host "Startup sshd: Automatic (hidup lagi sendiri setelah reboot)."
    } catch {
      Write-Warning "Gagal mendaftarkan autostart sshd: $($_.Exception.Message)"
    }
  }

  Write-Step "Mengatur $cfgPath"
  $lines = @()
  $isNew = -not (Test-Path $cfgPath)
  if (-not $isNew) {
    if (-not $DryRun) {
      Copy-Item $cfgPath ("{0}.bak-h4ck-{1}" -f $cfgPath, (Get-Date -Format 'yyyyMMddHHmmss'))
    }
    $kept = New-Object System.Collections.Generic.List[string]
    $insideBlock = $false
    foreach ($line in (Get-Content $cfgPath)) {
      if ($line -match '^\s*#\s*BEGIN\s+h4ck-ssh') { $insideBlock = $true; continue }
      if ($line -match '^\s*#\s*END\s+h4ck-ssh') { $insideBlock = $false; continue }
      if (-not $insideBlock) { $kept.Add($line) }
    }
    $lines = @($kept | Where-Object { $_ -notmatch '^\s*(Port|PasswordAuthentication|PubkeyAuthentication|PermitRootLogin)\s' })
  }
  $block = @(
    '# BEGIN h4ck-ssh',
    "Port $Port",
    'PasswordAuthentication yes',
    'PubkeyAuthentication yes',
    "PermitRootLogin $permitRoot",
    '# END h4ck-ssh'
  )
  if ($isNew) {
    $lines = @(
      'AuthorizedKeysFile .ssh/authorized_keys',
      'Subsystem sftp sftp-server.exe',
      '',
      'Match Group administrators',
      '       AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys'
    )
  }
  if ($DryRun) {
    Write-Host "[dry-run] tulis blok terkelola ke $cfgPath"
  } else {
    $all = @($block + $lines)
    $text = ($all -join "`r`n")
    if ($text -notmatch '(?im)^\s*Match\s+Group\s+administrators') {
      $text += "`r`n`r`nMatch Group administrators`r`n       AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys`r`n"
    }
    if ($text -notmatch '(?im)^\s*AuthorizedKeysFile\s') {
      $text = $text -replace '(?m)^# END h4ck-ssh', "# END h4ck-ssh`r`nAuthorizedKeysFile .ssh/authorized_keys"
    }
    [System.IO.File]::WriteAllText($cfgPath, $text, (New-Object System.Text.UTF8Encoding($false)))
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
    Write-Host "[dry-run] Set-LocalUser / ADSI / net user untuk $target"
  } else {
    if (-not $script:Password) {
      throw "Sandi kosong. Berikan --password, variabel H4CK_SSH_PASSWORD, atau berkas sandi."
    }
    $exists = [bool](Get-LocalUser -Name $target -ErrorAction SilentlyContinue)
    if (-not $exists) {
      if (-not $CreateUser) {
        throw "Akun $target tidak ada. Buat dulu (--create-user), atau pilih akun lain dengan --user."
      }
      $made = New-Account -Name $target -Plain $script:Password
      Write-Host "Akun lokal $target dibuat ($made)."
      try {
        Add-LocalGroupMember -Group 'Administrators' -Member $target -ErrorAction Stop
        Write-Host "Akun $target masuk group Administrators."
      } catch {
        Write-Warning "Gagal menambah $target ke group Administrators: $($_.Exception.Message)"
      }
    }
    $how = Set-AccountPassword -Name $target -Plain $script:Password
    Write-Host "Sandi akun $target disetel ($how)."
    Write-Log "sandi $target disetel via $how"
    try {
      $pubkeyPath = Install-PublicKey -Name $target -KeyText (Get-PublicKeyText)
      if ($pubkeyPath) { Write-Log "public key -> $pubkeyPath" }
    } catch {
      Write-Warning "Gagal memasang public key: $($_.Exception.Message)"
    }
  }

  Write-Step "Meneruskan port $Port lewat firewall"
  if ($DryRun) {
    Write-Host "[dry-run] New/Set-NetFirewallRule -Name $ruleName -LocalPort $Port"
  } else {
    $rule = Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
    if ($rule) {
      $rule | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue | Set-NetFirewallPortFilter -Protocol TCP -LocalPort $Port
      $rule | Set-NetFirewallRule -Enabled True -Direction Inbound -Action Allow -Profile Any
    } else {
      New-NetFirewallRule -Name $ruleName -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort $Port -Profile Any | Out-Null
    }
    Write-Host "Aturan firewall siap (profil Any)."
    Write-Warning "Port $Port terbuka untuk semua profil jaringan. Persempit ke Private bila PC hanya di jaringan tepercaya."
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
  if ($ok) {
    Write-Log 'HASIL: SUKSES'
    exit 0
  }
  Write-Log 'HASIL: GAGAL (layanan tidak running)'
  exit 1
} catch {
  Write-Host "GAGAL: $($_.Exception.Message)"
  Write-Log "GAGAL: $($_.Exception.Message)"
  Write-Log 'HASIL: GAGAL'
  exit 1
} finally {
  Remove-PasswordFile
}
