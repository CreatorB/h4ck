param(
  [switch]$DryRun,
  [switch]$SkipNetworkReset,
  [switch]$Elevated
)

$ErrorActionPreference = 'Continue'
$guestKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters'
$guestName = 'AllowInsecureGuestAccess'
$logPath = Join-Path $env:TEMP 'h4ck-smb-fix.log'
$failures = New-Object System.Collections.Generic.List[string]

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
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-Elevated')
  if ($DryRun) { $argList += '-DryRun' }
  if ($SkipNetworkReset) { $argList += '-SkipNetworkReset' }
  try {
    $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
    exit $proc.ExitCode
  } catch {
    Write-Host "Elevation dibatalkan atau gagal: $($_.Exception.Message)"
    exit 1
  }
}

Write-Host "Sistem operasi : Windows"
Write-Host "Tujuan         : perbaiki akses folder berbagi Windows (SMB)"
Write-Host ""

Invoke-Step "Mengizinkan akses guest tanpa kredensial (AllowInsecureGuestAccess)" {
  if (-not (Test-Path $guestKey)) { New-Item -Path $guestKey -Force | Out-Null }
  New-ItemProperty -Path $guestKey -Name $guestName -Value 1 -PropertyType DWord -Force | Out-Null
} | Out-Null

Invoke-Step "Mematikan kewajiban tanda tangan SMB pada sisi klien" {
  Set-SmbClientConfiguration -RequireSecuritySignature $false -EnableSecuritySignature $false -Confirm:$false | Out-Null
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
    $cfg = Get-SmbClientConfiguration
    Write-Host "RequireSecuritySignature : $($cfg.RequireSecuritySignature)"
    Write-Host "EnableSecuritySignature  : $($cfg.EnableSecuritySignature)"
  } catch {
    Write-Warn "Gagal membaca konfigurasi SMB: $($_.Exception.Message)"
  }
  try {
    $value = (Get-ItemProperty -Path $guestKey -Name $guestName -ErrorAction Stop).$guestName
    Write-Host "$guestName : $value"
  } catch {
    Write-Warn "Nilai $guestName tidak terbaca: $($_.Exception.Message)"
  }
}

Write-Host ""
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
