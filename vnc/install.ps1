param(
  [string]$Password = "",
  [int]$Port = 5900,
  [int]$HttpPort = 5800,
  [string]$Version = "2.8.75",
  [switch]$WithViewer,
  [switch]$NoVerify,
  [switch]$DryRun,
  [string]$Branch = "main"
)

$ErrorActionPreference = 'Stop'
if ($env:H4CK_VNC_BRANCH) { $Branch = $env:H4CK_VNC_BRANCH }
if (-not $Password) { $Password = $env:H4CK_VNC_PASSWORD }

function Get-CurrentSha {
  param([string]$Ref)
  try {
    $api = "https://api.github.com/repos/CreatorB/h4ck/commits/$Ref"
    $r = Invoke-RestMethod -Uri $api -Headers @{ 'User-Agent' = 'h4ck-vnc-installer' } -TimeoutSec 20
    if ($r.sha) { return $r.sha }
  } catch {
  }
  return $Ref
}

function Write-Step($message) { Write-Host "==> $message" }

$Ref = Get-CurrentSha -Ref $Branch
$base = "https://raw.githubusercontent.com/CreatorB/h4ck/$Ref/vnc"

$workDir = Join-Path $env:TEMP 'h4ck-vnc'
if (-not (Test-Path $workDir)) { New-Item -ItemType Directory -Path $workDir | Out-Null }
$setupPath = Join-Path $workDir 'vnc-setup.ps1'
$summaryPath = Join-Path $workDir 'summary.txt'

Write-Step "Mengunduh skrip pemasangan dari $base"
try {
  $old = $ProgressPreference
  $ProgressPreference = 'SilentlyContinue'
  try {
    Invoke-WebRequest -Uri "$base/scripts/vnc-setup.ps1" -OutFile $setupPath -UseBasicParsing -TimeoutSec 120
  } finally {
    $ProgressPreference = $old
  }
} catch {
  Write-Host "GAGAL mengunduh skrip: $($_.Exception.Message)"
  Write-Host "Cek dulu apakah branch '$Branch' sudah berisi folder vnc/ di repo."
  exit 1
}

Remove-Item -LiteralPath $summaryPath -Force -ErrorAction SilentlyContinue

Write-Step "Menjalankan pemasangan TightVNC $Version"
$passFile = ''
if ($Password) {
  $passFile = Join-Path $env:TEMP ("h4ck-pass-{0}.txt" -f ([guid]::NewGuid().ToString('N')))
  Set-Content -LiteralPath $passFile -Value $Password -Encoding UTF8
}

try {
  $setupArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $setupPath))
  if ($passFile) { $setupArgs += @('-PasswordFile', ('"{0}"' -f $passFile)) }
  $setupArgs += @('-Port', "$Port")
  $setupArgs += @('-HttpPort', "$HttpPort")
  $setupArgs += @('-Version', ('"{0}"' -f $Version))
  $setupArgs += @('-SummaryFile', ('"{0}"' -f $summaryPath))
  if ($WithViewer) { $setupArgs += '-WithViewer' }
  if ($NoVerify) { $setupArgs += '-NoVerify' }
  if ($DryRun) { $setupArgs += '-DryRun' }

  $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $setupArgs -Wait -PassThru -NoNewWindow
  $code = $proc.ExitCode
} finally {
  if ($passFile) { Remove-Item -LiteralPath $passFile -Force -ErrorAction SilentlyContinue }
}

if (Test-Path $summaryPath) {
  Write-Host ''
  Get-Content -LiteralPath $summaryPath | ForEach-Object { Write-Host $_ }
  Remove-Item -LiteralPath $summaryPath -Force -ErrorAction SilentlyContinue
}

if ($code -ne 0) {
  Write-Host ''
  Write-Host "Pemasangan selesai dengan kode $code."
}
exit $code
