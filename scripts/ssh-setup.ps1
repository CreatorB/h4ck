param(
  [string]$User = "",
  [int]$Port = 22,
  [string]$Password = "",
  [switch]$RootLogin,
  [switch]$NoAutostart,
  [switch]$DryRun,
  [switch]$Status,
  [switch]$Elevated,
  [switch]$RelaxPasswordPolicy
)

$ErrorActionPreference = 'Stop'
$capName = 'OpenSSH.Server~~~~0.0.1.0'
$cfgPath = Join-Path $env:ProgramData 'ssh\sshd_config'
$ruleName = 'OpenSSH-Server-In-TCP'

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Step($message) { Write-Host "==> $message" }

function Show-Status {
  Write-Step "Status OpenSSH Server"
  $svc = Get-Service -Name sshd -ErrorAction SilentlyContinue
  if ($svc) {
    $startup = (Get-CimInstance Win32_Service -Filter "Name='sshd'" -ErrorAction SilentlyContinue).StartMode
    Write-Host "Layanan sshd   : $($svc.Status), startup: $startup"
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
    Write-Host "Firewall       : $($rule.Enabled), aksi $($rule.Action), port $($filter.LocalPort -join ', ')"
  } else {
    Write-Host "Firewall       : aturan $ruleName belum ada"
  }

  if (Test-Path $cfgPath) {
    $pw = Select-String -Path $cfgPath -Pattern '^PasswordAuthentication' -ErrorAction SilentlyContinue | Select-Object -First 1
    $pr = Select-String -Path $cfgPath -Pattern '^Port' -ErrorAction SilentlyContinue | Select-Object -First 1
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
  if ($Password) { $argList += @('-Password', ('"{0}"' -f $Password)) }
  if ($RootLogin) { $argList += '-RootLogin' }
  if ($NoAutostart) { $argList += '-NoAutostart' }
  if ($DryRun) { $argList += '-DryRun' }
  if ($Status) { $argList += '-Status' }
  if ($RelaxPasswordPolicy) { $argList += '-RelaxPasswordPolicy' }
  $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
  exit $proc.ExitCode
}

if ($Status) {
  Show-Status
  exit 0
}

$target = if ($User) { $User } else { ([Security.Principal.WindowsIdentity]::GetCurrent().Name -split '\\')[-1] }
$permitRoot = if ($RootLogin) { 'yes' } else { 'no' }

Write-Host "Sistem operasi : Windows"
Write-Host "Akun           : $target"
Write-Host "Port           : $Port"
Write-Host "Sandi          : disembunyikan (panjang $($Password.Length) karakter)"
Write-Host ""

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
  Set-Content -Path $cfgPath -Value ($block + $lines) -Encoding ASCII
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

if ($RelaxPasswordPolicy) {
  Write-Step "Melonggarkan kebijakan sandi Windows (minimum panjang 1, kompleksitas 0)"
  if ($DryRun) {
    Write-Host "[dry-run] secedit: atur MinimumPasswordLength=1 dan PasswordComplexity=0"
  } else {
    $pol = Join-Path $env:TEMP 'h4ck-security.pol'
    & secedit /export /cfg $pol | Out-Null
    $content = Get-Content $pol
    $content = $content -replace 'MinimumPasswordLength = \d+', 'MinimumPasswordLength = 1'
    $content = $content -replace 'PasswordComplexity = \d+', 'PasswordComplexity = 0'
    Set-Content -Path $pol -Value $content -Encoding Unicode
    & secedit /configure /cfg $pol /areas securityoptions /quiet | Out-Null
    Remove-Item $pol -Force
    Write-Host "Kebijakan sandi dilonggarkan. Kembalikan lewat: secpol.msc > Account Policies > Security Options."
  }
}

Write-Step "Menyetel sandi akun $target"
if ($DryRun) {
  Write-Host "[dry-run] net user $target ********"
} else {
  $out = & net.exe user $target $Password 2>&1
  if ($LASTEXITCODE -ne 0) {
    Write-Warning "net user gagal: $out"
    Write-Warning "Windows bisa menolak sandi pendek (< 8 karakter) atau tanpa variasi. Opsi: jalankan ulang dengan -RelaxPasswordPolicy, atau pakai sandi lain."
  } else {
    Write-Host "Sandi akun $target disetel."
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
  Write-Host "Aturan firewall siap."
}

Write-Step "Mengatur layanan sshd"
if ($DryRun) {
  Write-Host "[dry-run] Set-Service sshd -StartupType Automatic; Start-Service sshd"
} else {
  if (-not $NoAutostart) {
    Set-Service -Name sshd -StartupType Automatic
    Write-Host "Startup: Automatic (sshd otomatis jalan setelah reboot)."
  }
  Start-Service -Name sshd
  Write-Host "Layanan sshd dijalankan."
}

Write-Host ""
Show-Status
