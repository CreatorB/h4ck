param(
  [string]$Dir = "",
  [string]$Share = "",
  [string]$Password = "",
  [string]$DavPassword = "",
  [string]$ConsoleName = "terminal.php",
  [string]$DavName = "dav.php",
  [string[]]$AllowIp = @(),
  [string]$BaseUrl = "",
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
if (-not $BaseUrl) { $BaseUrl = if ($env:H4CK_BASE_URL) { $env:H4CK_BASE_URL } else { 'https://raw.githubusercontent.com/CreatorB/h4ck/main/web' } }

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
  Write-Host "  berkas terminal : $webRoot\$ConsoleName"
  Write-Host "  berkas WebDAV   : $webRoot\$DavName"
  Write-Host "  aturan .htaccess: $webRoot\.htaccess (blok h4ck-web)"
  Write-Host "  berkas sandi    : $parentDir\.h4ck-web-pass dan $parentDir\.h4ck-dav-pass"
  Write-Host "  berkas root     : $parentDir\.h4ck-dav-root"
  if ($AllowIp.Count -gt 0) { Write-Host ('  IP diizinkan    : ' + ($AllowIp -join ', ')) }
  exit 0
}

if ($shareRoot -eq $webRoot -or $shareRoot.StartsWith($webRoot + [System.IO.Path]::DirectorySeparatorChar) -or $shareRoot.StartsWith($webRoot + '/')) {
  Die "folder share harus berada di luar web root ($webRoot)"
}

New-Item -ItemType Directory -Path $webRoot -Force | Out-Null
New-Item -ItemType Directory -Path $shareRoot -Force | Out-Null

$work = Join-Path $env:TEMP ('h4ck-web-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work -Force | Out-Null
$installed = New-Object System.Collections.Generic.List[string]

function Remove-Installed {
  foreach ($f in $installed) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}

try {
  Write-Step "Mengunduh berkas dari $BaseUrl"
  $consoleTmp = Join-Path $work 'terminal.php'
  $davTmp = Join-Path $work 'dav.php'
  Invoke-WebRequest -Uri "$BaseUrl/terminal.php" -OutFile $consoleTmp -UseBasicParsing -TimeoutSec 60
  Invoke-WebRequest -Uri "$BaseUrl/dav.php" -OutFile $davTmp -UseBasicParsing -TimeoutSec 60
  foreach ($f in @($consoleTmp, $davTmp)) {
    $head = (Get-Content -LiteralPath $f -TotalCount 1 -ErrorAction Stop)
    if (-not $head.StartsWith('<?php')) { Die "berkas yang diunduh bukan PHP yang valid: $f" }
  }

  Write-Step "Memasang berkas ke $webRoot"
  Copy-Item -LiteralPath $consoleTmp -Destination (Join-Path $webRoot $ConsoleName) -Force
  $installed.Add((Join-Path $webRoot $ConsoleName))
  Copy-Item -LiteralPath $davTmp -Destination (Join-Path $webRoot $DavName) -Force
  $installed.Add((Join-Path $webRoot $DavName))

  if ($Password) {
    [System.IO.File]::WriteAllText((Join-Path $parentDir '.h4ck-web-pass'), $Password)
    Write-Step "Sandi terminal ditulis ke $(Join-Path $parentDir '.h4ck-web-pass')"
  } else {
    Write-Step 'Sandi terminal belum diatur'
    Write-Host "  Buat berkas $(Join-Path $parentDir '.h4ck-web-pass') berisi satu baris sandi, atau"
    Write-Host "  tambahkan SetEnv H4CK_WEB_PASS `"sandi-anda`" di blok .htaccess di bawah"
  }

  if ($DavPassword) {
    [System.IO.File]::WriteAllText((Join-Path $parentDir '.h4ck-dav-pass'), $DavPassword)
    Write-Step "Sandi WebDAV ditulis ke $(Join-Path $parentDir '.h4ck-dav-pass')"
  } else {
    Write-Step 'Sandi WebDAV belum diatur'
    Write-Host '  WebDAV akan menolak semua permintaan sampai sandi diisi.'
    Write-Host "  Buat berkas $(Join-Path $parentDir '.h4ck-dav-pass') berisi satu baris sandi, atau"
    Write-Host "  tambahkan SetEnv H4CK_DAV_PASS `"sandi-anda`" di blok .htaccess di bawah"
  }

  [System.IO.File]::WriteAllText((Join-Path $parentDir '.h4ck-dav-root'), $shareRoot)
  Write-Step "Folder share dicatat di $(Join-Path $parentDir '.h4ck-dav-root')"

  $htaccess = Join-Path $webRoot '.htaccess'
  $blockStart = '# BEGIN h4ck-web'
  $blockEnd = '# END h4ck-web'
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
  if ($Password) { $block += 'SetEnv H4CK_WEB_PASS "' + $Password + '"' }
  if ($DavPassword) { $block += 'SetEnv H4CK_DAV_PASS "' + $DavPassword + '"' }
  if ($AllowIp.Count -gt 0) {
    $block += @('<Files "' + $ConsoleName + '">', '  Require ip ' + ($AllowIp -join ' '), '</Files>')
    $block += @('<Files "' + $DavName + '">', '  Require ip ' + ($AllowIp -join ' '), '</Files>')
  }
  $block += $blockEnd
  $htaccessTmp = Join-Path $webRoot '.htaccess.h4ck.tmp'
  Set-Content -LiteralPath $htaccessTmp -Value ($existing + $block) -Encoding ASCII
  Move-Item -LiteralPath $htaccessTmp -Destination $htaccess -Force
  Write-Step "Aturan .htaccess ditulis di $htaccess"
  if ($AllowIp.Count -gt 0) { Write-Host ('  Akses dibatasi ke: ' + ($AllowIp -join ', ')) }
  else { Write-Host '  Akses dibebas dari IP mana pun (tambahkan -AllowIp untuk membatasi)' }

  $installed.Clear()

  Write-Host ''
  Write-Host '=== SIAP ==='
  Write-Host "Terminal : $webRoot\$ConsoleName"
  Write-Host "WebDAV   : $webRoot\$DavName"
  Write-Host "Share    : $shareRoot"
  Write-Host ''
  Write-Host 'Upload isi folder web root ke public_html lewat cPanel File Manager atau FTP.'
  Write-Host 'Folder share harus berada satu level di luar public_html.'
  Write-Host ''
  Write-Host 'PERINGATAN:'
  Write-Host '  1. Ganti sandi terminal dan sandi WebDAV sebelum dipakai'
  Write-Host '  2. Scanner internet mencari terminal.php; ganti nama berkasnya kalau perlu'
  Write-Host '  3. Hapus berkas ini dari hosting setelah selesai, atau batasi IP'
  Write-Host ''
  Write-Host 'Hosting tanpa shell (cPanel File Manager atau FTP):'
  Write-Host '  unggah satu berkas setup.php ke public_html, lalu buka:'
  Write-Host '  https://domain-kamu/setup.php?k=kunci-kamu'
  Write-Host '  Formulirnya memasang terminal, WebDAV, sandi, dan aturan .htaccess'
} catch {
  Remove-Installed
  Write-Host "ERROR: $($_.Exception.Message)"
  exit 1
} finally {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
