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

$env:H4CK_SSH_PASSWORD = $script:Secret
$env:H4CK_SSH_PORT = "$Port"
if ($User) { $env:H4CK_SSH_USER = $User } else { $env:H4CK_SSH_USER = '' }
if ($CreateUser) { $env:H4CK_SSH_CREATE_USER = '1' } else { $env:H4CK_SSH_CREATE_USER = '' }
if ($NoAutostart) { $env:H4CK_SSH_NO_AUTOSTART = '1' } else { $env:H4CK_SSH_NO_AUTOSTART = '' }
if ($RelaxPasswordPolicy) { $env:H4CK_SSH_RELAX_POLICY = '1' } else { $env:H4CK_SSH_RELAX_POLICY = '' }

$secretFile = Join-Path $env:TEMP ("h4ck-pass.{0}.tmp" -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
Set-Content -LiteralPath $secretFile -Value $script:Secret -NoNewline -Encoding UTF8
$env:H4CK_SSH_PASSWORD_FILE = $secretFile

if (-not (Test-Admin)) {
  Write-Step "Elevasi ke Administrator (terima prompt UAC)"
  $payload = "irm $base/install.ps1 | iex"
  try {
    $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $payload) -Wait -PassThru
    exit $proc.ExitCode
  } catch {
    Write-Host "Elevation dibatalkan atau gagal: $($_.Exception.Message)"
    exit 1
  } finally {
    if (Test-Path $secretFile) { Remove-Item -LiteralPath $secretFile -Force -ErrorAction SilentlyContinue }
  }
}

Write-Step "Mengunduh skrip pemasangan dari $base"
$setupCode = (Invoke-WebRequest -Uri "$base/scripts/ssh-setup.ps1" -UseBasicParsing).Content

try {
  Invoke-Expression $setupCode
  $code = $LASTEXITCODE
} catch {
  Write-Host "GAGAL: $($_.Exception.Message)"
  $code = 1
} finally {
  if (Test-Path $secretFile) { Remove-Item -LiteralPath $secretFile -Force -ErrorAction SilentlyContinue }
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
