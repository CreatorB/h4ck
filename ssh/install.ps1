param(
  [string]$User = "",
  [int]$Port = 22,
  [string]$Password = "",
  [string]$PasswordFile = "",
  [switch]$CreateUser,
  [switch]$NoAutostart,
  [switch]$RelaxPasswordPolicy,
  [string]$Branch = "main"
)

$ErrorActionPreference = 'Stop'
$base = "https://raw.githubusercontent.com/CreatorB/h4ck/$Branch/ssh"
$defaultPassword = "12345678"

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Step($message) { Write-Host "==> $message" }

function Read-Secret {
  if ($PasswordFile) {
    if (-not (Test-Path -LiteralPath $PasswordFile)) { throw "Berkas sandi tidak ditemukan: $PasswordFile" }
    $raw = Get-Content -LiteralPath $PasswordFile -Raw
    return ($raw -replace "[\r\n]+$", '')
  }
  if ($Password) { return $Password }
  return $defaultPassword
}

$script:Secret = Read-Secret

function New-SecretFile {
  $path = Join-Path $env:TEMP ("h4ck-pass.{0}.tmp" -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
  Set-Content -LiteralPath $path -Value $script:Secret -NoNewline -Encoding UTF8
  return $path
}

if (-not (Test-Admin)) {
  Write-Step "Elevasi ke Administrator (terima prompt UAC)"
  $self = Join-Path $env:TEMP 'h4ck-ssh-install.ps1'
  Invoke-WebRequest -Uri "$base/install.ps1" -OutFile $self -UseBasicParsing
  try { Unblock-File -LiteralPath $self -ErrorAction SilentlyContinue } catch { }
  $secretFile = New-SecretFile
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $self))
  $argList += @('-Port', "$Port")
  $argList += @('-PasswordFile', ('"{0}"' -f $secretFile))
  if ($User) { $argList += @('-User', ('"{0}"' -f $User)) }
  if ($CreateUser) { $argList += '-CreateUser' }
  if ($NoAutostart) { $argList += '-NoAutostart' }
  if ($RelaxPasswordPolicy) { $argList += '-RelaxPasswordPolicy' }
  try {
    $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
    exit $proc.ExitCode
  } catch {
    Write-Host "Elevation dibatalkan atau gagal: $($_.Exception.Message)"
    exit 1
  } finally {
    if (Test-Path $secretFile) { Remove-Item -LiteralPath $secretFile -Force -ErrorAction SilentlyContinue }
  }
}

Write-Step "Mengunduh skrip pemasangan dari $base"
$setup = Join-Path $env:TEMP 'h4ck-ssh-setup.ps1'
Invoke-WebRequest -Uri "$base/scripts/ssh-setup.ps1" -OutFile $setup -UseBasicParsing
try { Unblock-File -LiteralPath $setup -ErrorAction SilentlyContinue } catch { }
try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction SilentlyContinue } catch { }
$secretFile = New-SecretFile
$argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $setup))
$argList += @('-Port', "$Port")
$argList += @('-PasswordFile', ('"{0}"' -f $secretFile))
if ($User) { $argList += @('-User', ('"{0}"' -f $User)) }
if ($CreateUser) { $argList += '-CreateUser' }
if ($NoAutostart) { $argList += '-NoAutostart' }
if ($RelaxPasswordPolicy) { $argList += '-RelaxPasswordPolicy' }
try {
  & $setup @argList
  $code = $LASTEXITCODE
} finally {
  if (Test-Path $secretFile) { Remove-Item -LiteralPath $secretFile -Force -ErrorAction SilentlyContinue }
  if (Test-Path $setup) { Remove-Item -LiteralPath $setup -Force -ErrorAction SilentlyContinue }
}

if ($code -ne 0) {
  Write-Host "Pemasangan gagal (kode $code)."
  exit $code
}

$acct = if ($User) { $User } else { ([Security.Principal.WindowsIdentity]::GetCurrent().Name -split '\\')[-1] }
$idx = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
  Sort-Object RouteMetric | Select-Object -First 1).InterfaceIndex
$ip = (Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $idx -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -notlike '169.254*' } | Select-Object -First 1).IPAddress
if (-not $ip) { $ip = 'IP-PERANGKAT' }

Write-Host ""
Write-Host "=== SIAP ==="
Write-Host "Perintah : ssh $acct@$ip -p $Port"
Write-Host "Sandi    : $script:Secret"
Write-Host "Catatan  : pakai -o StrictHostKeyChecking=accept-new saat pertama kali"
exit 0
