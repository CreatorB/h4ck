param(
  [string]$Dir = "",
  [string]$Share = "",
  [string]$Password = "",
  [string]$DavName = "dav.php",
  [string[]]$AllowIp = @(),
  [string]$BaseUrl = "",
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
if (-not $BaseUrl) { $BaseUrl = if ($env:H4CK_BASE_URL) { $env:H4CK_BASE_URL } else { 'https://raw.githubusercontent.com/CreatorB/h4ck/main/web/dav' } }

function Write-Step($message) { Write-Host "==> $message" }
function Die($message) { Write-Host "ERROR: $message"; exit 1 }

if (-not $Dir) {
  $Dir = (Get-Location).Path
  $leaf = Split-Path -Leaf $Dir
  if ($leaf -notin @('public_html', 'www', 'htdocs', 'web')) {
    foreach ($candidate in @((Join-Path $Dir 'public_html'), (Join-Path $Dir 'www'), (Join-Path (Split-Path -Parent $Dir) 'public_html'))) {
      if (Test-Path -LiteralPath $candidate) { $Dir = $candidate; break }
    }
  }
}
$webRoot = $Dir.TrimEnd('\', '/')
if (-not $Share) { $Share = (Split-Path -Parent $webRoot) + '\share' }
$shareRoot = $Share.TrimEnd('\', '/')
$parentDir = Split-Path -Parent $webRoot

if ($DryRun) {
  Write-Step 'Rencana (dry-run, tidak ada yang diubah)'
  Write-Host "  sumber unduhan : $BaseUrl"
  Write-Host "  web root        : $webRoot"
  Write-Host "  folder share    : $shareRoot"
  Write-Host "  berkas WebDAV   : $webRoot\$DavName"
  Write-Host "  aturan .htaccess: $webRoot\.htaccess (blok h4ck-web-dav)"
  Write-Host "  berkas sandi    : $parentDir\.h4ck-dav-pass"
  Write-Host "  berkas root     : $parentDir\.h4ck-dav-root"
  if ($AllowIp.Count -gt 0) { Write-Host ('  IP diizinkan    : ' + ($AllowIp -join ', ')) }
  exit 0
}

if ($shareRoot -eq $webRoot -or $shareRoot.StartsWith($webRoot + [System.IO.Path]::DirectorySeparatorChar) -or $shareRoot.StartsWith($webRoot + '/')) {
  Die "folder share harus berada di luar web root ($webRoot)"
}

New-Item -ItemType Directory -Path $webRoot -Force | Out-Null
New-Item -ItemType Directory -Path $shareRoot -Force | Out-Null

$work = Join-Path $env:TEMP ('h4ck-dav-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work -Force | Out-Null
$installed = New-Object System.Collections.Generic.List[string]

try {
  Write-Step "Mengunduh berkas dari $BaseUrl"
  $tmp = Join-Path $work 'dav.php'
  Invoke-WebRequest -Uri "$BaseUrl/$DavName" -OutFile $tmp -UseBasicParsing -TimeoutSec 60
  $head = Get-Content -LiteralPath $tmp -TotalCount 1
  if (-not $head.StartsWith('<?php')) { Die "berkas yang diunduh bukan PHP yang valid" }

  Write-Step "Memasang $DavName ke $webRoot"
  Copy-Item -LiteralPath $tmp -Destination (Join-Path $webRoot $DavName) -Force
  $installed.Add((Join-Path $webRoot $DavName))

  if ($Password) {
    [System.IO.File]::WriteAllText((Join-Path $parentDir '.h4ck-dav-pass'), $Password)
    Write-Step "Sandi ditulis ke $(Join-Path $parentDir '.h4ck-dav-pass')"
  } else {
    Write-Step 'Sandi belum diatur'
    Write-Host '  WebDAV akan menolak semua permintaan sampai sandi diisi.'
    Write-Host "  Buat berkas $(Join-Path $parentDir '.h4ck-dav-pass') berisi satu baris sandi, atau"
    Write-Host "  tambahkan SetEnv H4CK_DAV_PASS `"sandi-anda`" di blok .htaccess di bawah"
  }

  [System.IO.File]::WriteAllText((Join-Path $parentDir '.h4ck-dav-root'), $shareRoot)
  Write-Step "Folder share dicatat di $(Join-Path $parentDir '.h4ck-dav-root')"

  $htaccess = Join-Path $webRoot '.htaccess'
  $blockStart = '# BEGIN h4ck-web-dav'
  $blockEnd = '# END h4ck-web-dav'
  $existing = @()
  if (Test-Path -LiteralPath $htaccess) {
    Copy-Item -LiteralPath $htaccess -Destination "$htaccess.bak-h4ck-$(Get-Date -Format 'yyyyMMddHHmmss')" -Force
    $inside = $false
    foreach ($line in @(Get-Content -LiteralPath $htaccess)) {
      if ($line -eq $blockStart) { $inside = $true; continue }
      if ($line -eq $blockEnd) { $inside = $false; continue }
      if (-not $inside) { $existing += $line }
    }
  }
  $block = @($blockStart, 'Options -Indexes', 'SetEnv H4CK_DAV_ROOT "' + $shareRoot + '"')
  if ($Password) { $block += 'SetEnv H4CK_DAV_PASS "' + $Password + '"' }
  if ($AllowIp.Count -gt 0) {
    $block += @('<Files "' + $DavName + '">', '  Require ip ' + ($AllowIp -join ' '), '</Files>')
  }
  $block += $blockEnd
  $htaccessTmp = Join-Path $webRoot '.htaccess.h4ck.tmp'
  Set-Content -LiteralPath $htaccessTmp -Value ($existing + $block) -Encoding ASCII
  Move-Item -LiteralPath $htaccessTmp -Destination $htaccess -Force
  Write-Step "Aturan .htaccess ditulis di $htaccess"

  $installed.Clear()

  Write-Host ''
  Write-Host '=== SIAP ==='
  Write-Host "WebDAV   : $webRoot\$DavName"
  Write-Host "Share    : $shareRoot"
  Write-Host "Alamat   : https://domain-kamu/$DavName"
  Write-Host ''
  Write-Host 'Windows supaya file bisa dibuka di Excel/WPS/LibreOffice:'
  Write-Host '  1. File Explorer > kanan klik This PC > Map network drive > Connect to a website'
  Write-Host "  2. Isi https://domain-kamu/$DavName (user: nama bebas, password: sandi WebDAV)"
  Write-Host '  3. Buka drive itu dari Excel/WPS/LibreOffice seperti folder biasa'
  Write-Host ''
  Write-Host 'PERINGATAN:'
  Write-Host '  1. Ganti sandi sebelum dipakai, jangan dibiarkan bawaan'
  Write-Host '  2. Hapus berkas ini dari hosting setelah selesai, atau batasi IP'
} catch {
  foreach ($f in $installed) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
  Write-Host "ERROR: $($_.Exception.Message)"
  exit 1
} finally {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
