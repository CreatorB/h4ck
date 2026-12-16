param(
  [string]$Dir = "",
  [string]$Share = "",
  [string]$Password = "",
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

if (-not $Dir) { $Dir = (Get-Location).Path }
$Dir = $Dir.TrimEnd('\', '/')
if (-not $Share) { $Share = (Split-Path -Parent $Dir) + '\share' }
$Share = $Share.TrimEnd('\', '/')

$webRoot = $Dir
$shareRoot = $Share

if ($DryRun) {
  Write-Step 'Rencana (dry-run, tidak ada yang diubah)'
  Write-Host "  sumber unduhan : $BaseUrl"
  Write-Host "  web root        : $webRoot"
  Write-Host "  folder share    : $shareRoot"
  Write-Host "  berkas terminal : $webRoot\$ConsoleName"
  Write-Host "  berkas WebDAV   : $webRoot\$DavName"
  Write-Host "  aturan .htaccess: $webRoot\.htaccess (blok h4ck)"
  if ($AllowIp.Count -gt 0) { Write-Host ("  IP diizinkan    : " + ($AllowIp -join ', ')) }
  if ($Password) { Write-Host "  berkas sandi    : $((Split-Path -Parent $webRoot))\.h4ck-web-pass" }
  else { Write-Host '  berkas sandi    : belum diatur (pengguna wajib diganti sendiri)' }
  exit 0
}

New-Item -ItemType Directory -Path $webRoot -Force | Out-Null
New-Item -ItemType Directory -Path $shareRoot -Force | Out-Null

$temp = Join-Path $env:TEMP ('h4ck-web-' + [guid]::NewGuid().ToString('N') + '.tmp')
try {
  Write-Step "Mengunduh berkas dari $BaseUrl"
  Invoke-WebRequest -Uri "$BaseUrl/terminal.php" -OutFile (Join-Path $webRoot $ConsoleName) -UseBasicParsing -TimeoutSec 60
  Invoke-WebRequest -Uri "$BaseUrl/dav.php" -OutFile (Join-Path $webRoot $DavName) -UseBasicParsing -TimeoutSec 60

  if ($Password) {
    $passFile = Join-Path (Split-Path -Parent $webRoot) '.h4ck-web-pass'
    Set-Content -LiteralPath $passFile -Value $Password -Encoding ASCII -NoNewline
    Write-Step "Sandi ditulis ke $passFile"
  } else {
    Write-Step 'Sandi belum diatur'
    Write-Host "  Ganti sandi lewat salah satu cara ini:"
    Write-Host "  1. Buat berkas $((Split-Path -Parent $webRoot))\.h4ck-web-pass berisi satu baris sandi"
    Write-Host "  2. Tambahkan 'SetEnv H4CK_WEB_PASS \"sandi-anda\"' di blok .htaccess di bawah"
    Write-Host "  3. Edit $webRoot\$ConsoleName, ganti nilai GANTI-SANDI-INI"
  }

  $htaccess = Join-Path $webRoot '.htaccess'
  $blockStart = '# BEGIN h4ck-web'
  $blockEnd = '# END h4ck-web'
  $existing = @()
  if (Test-Path -LiteralPath $htaccess) {
    $backup = "$htaccess.bak-h4ck-$(Get-Date -Format 'yyyyMMddHHmmss')"
    Copy-Item -LiteralPath $htaccess -Destination $backup -Force
    $lines = @(Get-Content -LiteralPath $htaccess)
    $inside = $false
    foreach ($line in $lines) {
      if ($line -eq $blockStart) { $inside = $true; continue }
      if ($line -eq $blockEnd) { $inside = $false; continue }
      if (-not $inside) { $existing += $line }
    }
  }
  $block = @($blockStart, 'Options -Indexes')
  if ($AllowIp.Count -gt 0) {
    $block += @('<Files "' + $ConsoleName + '">', '  Require ip ' + ($AllowIp -join ' '), '</Files>')
    $block += @('<Files "' + $DavName + '">', '  Require ip ' + ($AllowIp -join ' '), '</Files>')
  }
  $block += $blockEnd
  Set-Content -LiteralPath $htaccess -Value ($existing + $block) -Encoding ASCII
  Write-Step "Aturan .htaccess ditulis di $htaccess"
  if ($AllowIp.Count -gt 0) { Write-Host ('  Akses dibatasi ke: ' + ($AllowIp -join ', ')) }
  else { Write-Host '  Akses dibebas dari IP mana pun (tambahkan -AllowIp untuk membatasi)' }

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
  Write-Host '  1. Ganti sandi sebelum dipakai, jangan dibiarkan bawaan'
  Write-Host '  2. Scanner internet mencari terminal.php; ganti nama berkasnya kalau perlu'
  Write-Host '  3. Hapus berkas ini dari hosting setelah selesai, atau batasi IP'
} catch {
  Die $_.Exception.Message
} finally {
  Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
}
