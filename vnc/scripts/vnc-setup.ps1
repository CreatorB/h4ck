param(
  [string]$Password = "",
  [string]$PasswordFile = "",
  [int]$Port = 5900,
  [int]$HttpPort = 5800,
  [string]$Version = "2.8.75",
  [string]$SummaryFile = "",
  [switch]$DryRun,
  [switch]$WithViewer,
  [switch]$NoVerify,
  [switch]$Elevated
)

$ErrorActionPreference = 'Stop'
$serviceName = 'tvnserver'
$registryPath = 'HKLM:\Software\TightVNC\Server'
$downloadBase = 'https://www.tightvnc.com/download'
$defaultPassword = '1345121'
$script:Summary = New-Object System.Collections.Generic.List[string]

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal $id
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Step($message) { Write-Host "==> $message" }
function Write-Warn($message) { Write-Host "PERINGATAN: $message" }

function Read-Secret {
  if ($PasswordFile) {
    if (-not (Test-Path -LiteralPath $PasswordFile)) { throw "Berkas sandi tidak ditemukan: $PasswordFile" }
    $raw = Get-Content -LiteralPath $PasswordFile -Raw
    return ($raw -replace "[\r\n]+$", '')
  }
  if ($Password) { return $Password }
  if ($env:H4CK_VNC_PASSWORD) { return $env:H4CK_VNC_PASSWORD }
  return $defaultPassword
}

function Remove-PasswordFile {
  if (-not $PasswordFile) { return }
  $leaf = Split-Path -Leaf $PasswordFile
  if ($leaf -notlike 'h4ck-pass.*') { return }
  Remove-Item -LiteralPath $PasswordFile -Force -ErrorAction SilentlyContinue
}

function Add-Summary($message) {
  $script:Summary.Add($message)
  Write-Host $message
}

function Get-ReverseBits([byte[]]$data) {
  $out = New-Object byte[] $data.Length
  for ($i = 0; $i -lt $data.Length; $i++) {
    $value = 0
    for ($bit = 0; $bit -lt 8; $bit++) {
      if ($data[$i] -band (1 -shl $bit)) { $value = $value -bor (128 -shr $bit) }
    }
    $out[$i] = [byte]$value
  }
  return $out
}

function Get-PaddedPassword([string]$plain) {
  $bytes = New-Object byte[] 8
  $raw = [System.Text.Encoding]::ASCII.GetBytes($plain)
  $len = [Math]::Min($raw.Length, 8)
  for ($i = 0; $i -lt $len; $i++) { $bytes[$i] = $raw[$i] }
  return $bytes
}

function Get-VncAuthKey([string]$plain) {
  return Get-ReverseBits (Get-PaddedPassword $plain)
}

function Get-VncStoredPassword([string]$plain) {
  $des = [System.Security.Cryptography.DES]::Create()
  try {
    $des.Mode = [System.Security.Cryptography.CipherMode]::ECB
    $des.Padding = [System.Security.Cryptography.PaddingMode]::None
    $des.Key = Get-ReverseBits ([byte[]]@(23, 82, 107, 6, 35, 78, 88, 7))
    $enc = $des.CreateEncryptor()
    $out = $enc.TransformFinalBlock((Get-PaddedPassword $plain), 0, 8)
    return [byte[]]$out
  } finally {
    $des.Dispose()
  }
}

function Read-Exact($stream, [byte[]]$buffer, [int]$count) {
  $offset = 0
  while ($offset -lt $count) {
    $read = $stream.Read($buffer, $offset, $count - $offset)
    if ($read -le 0) { throw 'koneksi ditutup server' }
    $offset += $read
  }
}

function Test-VncPassword([string]$targetHost, [int]$targetPort, [string]$plain) {
  $client = New-Object System.Net.Sockets.TcpClient
  try {
    $client.ReceiveTimeout = 8000
    $client.SendTimeout = 8000
    $client.Connect($targetHost, $targetPort)
    $stream = $client.GetStream()

    $greeting = New-Object byte[] 12
    Read-Exact $stream $greeting 12
    if (-not ([System.Text.Encoding]::ASCII.GetString($greeting)).StartsWith('RFB ')) { return $false }

    $hello = [System.Text.Encoding]::ASCII.GetBytes("RFB 003.008`n")
    $stream.Write($hello, 0, $hello.Length)

    $countBuf = New-Object byte[] 1
    Read-Exact $stream $countBuf 1
    $typeCount = [int]$countBuf[0]
    if ($typeCount -eq 0) { return $false }

    $types = New-Object byte[] $typeCount
    Read-Exact $stream $types $typeCount
    if (-not ($types -contains 2)) { return $false }

    $choose = [byte[]]@(2)
    $stream.Write($choose, 0, 1)

    $challenge = New-Object byte[] 16
    Read-Exact $stream $challenge 16

    $des = [System.Security.Cryptography.DES]::Create()
    try {
      $des.Mode = [System.Security.Cryptography.CipherMode]::ECB
      $des.Padding = [System.Security.Cryptography.PaddingMode]::None
      $des.Key = Get-VncAuthKey $plain
      $enc = $des.CreateEncryptor()
      $response = $enc.TransformFinalBlock($challenge, 0, 16)
    } finally {
      $des.Dispose()
    }

    $stream.Write($response, 0, 16)

    $result = New-Object byte[] 4
    Read-Exact $stream $result 4
    return ([System.BitConverter]::ToUInt32($result, 0) -eq 0)
  } catch {
    return $false
  } finally {
    $client.Close()
  }
}

function Ensure-FirewallRule([int]$targetPort, [string]$ruleName, [string]$display) {
  try {
    $rule = Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
    if (-not $rule) {
      New-NetFirewallRule -Name $ruleName -DisplayName $display -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort $targetPort -Profile Any -ErrorAction Stop | Out-Null
      return $true
    }
    $rule | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue | Set-NetFirewallPortFilter -Protocol TCP -LocalPort $targetPort -ErrorAction SilentlyContinue
    $rule | Set-NetFirewallRule -Enabled True -Direction Inbound -Action Allow -Profile Any -ErrorAction SilentlyContinue
    return $true
  } catch {
    return $false
  }
}

function Get-LocalIPv4 {
  $idx = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
    Sort-Object RouteMetric | Select-Object -First 1).InterfaceIndex
  $ip = (Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $idx -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notlike '169.254*' } | Select-Object -First 1).IPAddress
  if (-not $ip) {
    $ip = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
      Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254*' } |
      Select-Object -ExpandProperty IPAddress) -join ', '
  }
  if (-not $ip) { $ip = 'IP-PERANGKAT' }
  return $ip
}

function Test-PortListening([int]$targetPort) {
  $client = New-Object System.Net.Sockets.TcpClient
  try {
    $client.Connect('127.0.0.1', $targetPort)
    return $true
  } catch {
    return $false
  } finally {
    $client.Close()
  }
}

function Get-MsiUrl([string]$version, [bool]$is64) {
  $arch = if ($is64) { '64bit' } else { '32bit' }
  return "$downloadBase/$version/tightvnc-$version-gpl-setup-$arch.msi"
}

if (-not $Password) { $Password = Read-Secret }
if ($Port -lt 1 -or $Port -gt 65535) { Write-Host "ERROR: Port RFB harus 1-65535"; exit 1 }
if ($HttpPort -lt 1 -or $HttpPort -gt 65535) { Write-Host "ERROR: Port web harus 1-65535"; exit 1 }
if ($Password.Length -gt 8) {
  Write-Host "PERINGATAN: TightVNC hanya memakai 8 karakter pertama dari sandi."
  $Password = $Password.Substring(0, 8)
}

if ((-not (Test-Admin)) -and (-not $DryRun)) {
  if ($Elevated) {
    Write-Host "Proses ini bukan Administrator. Jalankan dari PowerShell sebagai Administrator."
    exit 1
  }
  Write-Host "==> Membuka PowerShell sebagai Administrator (terima prompt UAC)"
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-Elevated')
  if ($PasswordFile) {
    $argList += @('-PasswordFile', ('"{0}"' -f $PasswordFile))
  } else {
    $argList += @('-Password', ('"{0}"' -f $Password))
  }
  $argList += @('-Port', "$Port")
  $argList += @('-HttpPort', "$HttpPort")
  $argList += @('-Version', ('"{0}"' -f $Version))
  if ($SummaryFile) { $argList += @('-SummaryFile', ('"{0}"' -f $SummaryFile)) }
  if ($WithViewer) { $argList += '-WithViewer' }
  if ($NoVerify) { $argList += '-NoVerify' }
  if ($DryRun) { $argList += '-DryRun' }
  try {
    $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
    exit $proc.ExitCode
  } catch {
    Write-Host "Elevation dibatalkan atau gagal: $($_.Exception.Message)"
    exit 1
  }
}

$is64 = [Environment]::Is64BitOperatingSystem
$msiUrl = Get-MsiUrl $Version $is64

Write-Host "Versi TightVNC : $Version ($($(if ($is64) { '64-bit' } else { '32-bit' })))"
Write-Host "Port RFB        : $Port"
Write-Host "Port web        : $HttpPort"
Write-Host "Sandi           : $Password"
Write-Host "Sumber MSI      : $msiUrl"
Write-Host ""

if ($DryRun) {
  Write-Step "Rencana pemasangan"
  Write-Host "[dry-run] unduh MSI ke folder sementara"
  Write-Host "[dry-run] msiexec /i <msi> /qn /norestart ADDLOCAL=Server SET_PASSWORD=1 VALUE_OF_PASSWORD=<sandi> ..."
  Write-Host "[dry-run] pastikan registry $registryPath\Password berisi 8 byte"
  Write-Host "[dry-run] pastikan service $serviceName berjalan dan autostart"
  Write-Host "[dry-run] uji login VNC ke alamat IP LAN perangkat port $Port dengan sandi di atas"
  Write-Host ""
  Write-Host '=== RENCANA SELESAI (tidak ada yang diubah) ==='
  exit 0
}

$workDir = Join-Path $env:TEMP 'h4ck-vnc'
if (-not (Test-Path $workDir)) { New-Item -ItemType Directory -Path $workDir | Out-Null }
$msiPath = Join-Path $workDir ("tightvnc-{0}-gpl-setup-{1}.msi" -f $Version, $(if ($is64) { '64bit' } else { '32bit' }))
$msiLog = Join-Path $workDir 'msiexec.log'

try {
  Write-Step "Mengunduh TightVNC $Version"
  Write-Host $msiUrl
  $old = $ProgressPreference
  $ProgressPreference = 'SilentlyContinue'
  try {
    Invoke-WebRequest -Uri $msiUrl -OutFile $msiPath -UseBasicParsing -TimeoutSec 300
  } finally {
    $ProgressPreference = $old
  }
  $size = (Get-Item $msiPath).Length
  Write-Host ("Berkas MSI : {0} ({1:N0} byte)" -f $msiPath, $size)
  if ($size -lt 1000000) { throw "Unduhan MSI tidak lengkap (hanya $size byte)." }
} catch {
  Write-Host "GAGAL mengunduh MSI: $($_.Exception.Message)"
  exit 1
}

$features = if ($WithViewer) { 'Server,Viewer' } else { 'Server' }
$props = @(
  "ADDLOCAL=$features",
  'SERVER_REGISTER_AS_SERVICE=1',
  'SERVER_ADD_FIREWALL_EXCEPTION=1',
  'SERVER_ALLOW_SAS=0',
  'SET_USEVNCAUTHENTICATION=1',
  'VALUE_OF_USEVNCAUTHENTICATION=1',
  'SET_PASSWORD=1',
  "VALUE_OF_PASSWORD=$Password",
  'SET_ACCEPTRFBCONNECTIONS=1',
  'VALUE_OF_ACCEPTRFBCONNECTIONS=1',
  'SET_ACCEPTHTTPCONNECTIONS=1',
  'VALUE_OF_ACCEPTHTTPCONNECTIONS=1',
  'SET_RFBPORT=1',
  "VALUE_OF_RFBPORT=$Port",
  'SET_HTTPPORT=1',
  "VALUE_OF_HTTPPORT=$HttpPort",
  'SET_ALLOWLOOPBACK=1',
  'VALUE_OF_ALLOWLOOPBACK=0',
  'SET_BLOCKREMOTEINPUT=1',
  'VALUE_OF_BLOCKREMOTEINPUT=0',
  'SET_BLOCKLOCALINPUT=1',
  'VALUE_OF_BLOCKLOCALINPUT=0',
  'SET_LOCALINPUTPRIORITYTIMEOUT=1',
  'VALUE_OF_LOCALINPUTPRIORITYTIMEOUT=3',
  'SET_REMOVEWALLPAPER=1',
  'VALUE_OF_REMOVEWALLPAPER=1',
  'SET_USEMIRRORDRIVER=1',
  'VALUE_OF_USEMIRRORDRIVER=1',
  'SET_USED3D=1',
  'VALUE_OF_USED3D=1',
  'SET_POLLINGINTERVAL=1',
  'VALUE_OF_POLLINGINTERVAL=1000',
  'SET_RUNCONTROLINTERFACE=1',
  'VALUE_OF_RUNCONTROLINTERFACE=1',
  'SET_ENABLEFILETRANSFERS=1',
  'VALUE_OF_ENABLEFILETRANSFERS=1',
  'SET_SAVELOGTOALLUSERSPATH=1',
  'VALUE_OF_SAVELOGTOALLUSERSPATH=1'
)

Write-Step "Memasang TightVNC (diam, tanpa restart)"
$msiArgs = @('/i', ('"{0}"' -f $msiPath), '/qn', '/norestart', '/l*v', ('"{0}"' -f $msiLog)) + $props
$proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList $msiArgs -Wait -PassThru
$code = $proc.ExitCode
Write-Host "msiexec selesai dengan kode $code"
if ($code -ne 0 -and $code -ne 3010) {
  Write-Host "GAGAL memasang TightVNC. Log: $msiLog"
  exit 1
}
if ($code -eq 3010) { Write-Warn 'Instalasi meminta restart sistem.' }

Write-Step "Memastikan sandi tersimpan di registry"
$expected = Get-VncStoredPassword $Password
$hasPassword = $false
try {
  $stored = Get-ItemProperty -Path $registryPath -Name 'Password' -ErrorAction Stop
  if ($stored.Password -and $stored.Password.Length -eq 8) {
    $same = $true
    for ($i = 0; $i -lt 8; $i++) {
      if ($stored.Password[$i] -ne $expected[$i]) { $same = $false; break }
    }
    $hasPassword = $same
    if (-not $same) { Write-Warn "Nilai sandi di registry berbeda dari sandi yang diminta ($Password)." }
  }
} catch {
  $hasPassword = $false
}

if (-not $hasPassword) {
  Write-Warn 'Properti MSI tidak menulis sandi yang diminta; menulis registry secara langsung.'
  try {
    $svc = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq 'Running') {
      Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
      Start-Sleep -Seconds 2
    }
    if (-not (Test-Path $registryPath)) { New-Item -Path $registryPath -Force | Out-Null }
    New-ItemProperty -Path $registryPath -Name 'Password' -Value $expected -PropertyType Binary -Force | Out-Null
    Write-Host "Registry $registryPath\Password ditulis ($($expected.Length) byte)."
    $hasPassword = $true
  } catch {
    Write-Host "GAGAL menulis sandi ke registry: $($_.Exception.Message)"
    exit 1
  }
} else {
  Write-Host "Sandi sudah ada dan cocok di $registryPath\Password."
}

Write-Step "Menjalankan service $serviceName"
try {
  Set-Service -Name $serviceName -StartupType Automatic -ErrorAction SilentlyContinue
} catch {
}
try {
  $svc = Get-Service -Name $serviceName -ErrorAction Stop
  if ($svc.Status -ne 'Running') {
    Start-Service -Name $serviceName -ErrorAction Stop
    Start-Sleep -Seconds 3
  }
  Write-Host "Service $serviceName berjalan."
} catch {
  Write-Host "GAGAL menjalankan service: $($_.Exception.Message)"
  exit 1
}

Write-Step "Memeriksa port $Port"
$listening = $false
for ($i = 0; $i -lt 20; $i++) {
  if (Test-PortListening $Port) { $listening = $true; break }
  Start-Sleep -Seconds 1
}
if (-not $listening) {
  Write-Warn "Port $Port belum menerima koneksi lokal."
}

Write-Step "Menguji login VNC dengan sandi"
$ip = Get-LocalIPv4
$verified = $false
if ($NoVerify) {
  Write-Warn 'Verifikasi sandi dilewati (--no-verify).'
} elseif (-not $listening) {
  Write-Warn 'Verifikasi sandi dilewati karena port tidak terbuka.'
} else {
  $target = if ($ip -ne 'IP-PERANGKAT') { $ip } else { '127.0.0.1' }
  $verified = Test-VncPassword $target $Port $Password
  if ($verified) {
    Write-Host "Sandi terverifikasi: server menerima autentikasi VNC dari $target."
  } elseif ($target -ne '127.0.0.1') {
    $verified = Test-VncPassword '127.0.0.1' $Port $Password
    if ($verified) {
      Write-Host 'Sandi terverifikasi: server menerima autentikasi VNC dari 127.0.0.1.'
    } else {
      Write-Warn 'Sandi belum bisa diverifikasi lewat koneksi VNC.'
      Write-Warn 'Bila AllowLoopback dimatikan, koneksi dari 127.0.0.1 memang ditolak server.'
    }
  } else {
    Write-Warn 'Sandi belum bisa diverifikasi lewat koneksi VNC.'
  }
}

$firewallOk = Ensure-FirewallRule $Port 'h4ck-vnc-rfb-in' 'TightVNC Server (RFB, h4ck)'
$httpOk = Ensure-FirewallRule $HttpPort 'h4ck-vnc-http-in' 'TightVNC Server (Web, h4ck)'
if (-not $firewallOk) { Write-Warn "Aturan firewall untuk port $Port tidak bisa dibuat atau diubah." }
$firewallText = if ($firewallOk) { "port $Port terbuka di firewall" } else { "aturan firewall port $Port belum terverifikasi" }
if ($httpOk) { $firewallText += ", port $HttpPort terbuka" }

Write-Host ''
Add-Summary '=== SIAP ==='
Add-Summary "Alamat VNC    : $ip`:$Port"
Add-Summary "Sandi          : $Password"
Add-Summary "Port web       : http://$ip`:$HttpPort"
Add-Summary "Service        : $serviceName (port $Port)"
Add-Summary "Firewall       : $firewallText"
if ($verified) {
  Add-Summary 'Status sandi   : terverifikasi (login VNC berhasil)'
} else {
  Add-Summary 'Status sandi   : belum terverifikasi (cek manual lewat TightVNC Viewer)'
}
Add-Summary "Catatan        : pakai viewer TightVNC/RealVNC, isi alamat $ip dan port $Port"

if ($SummaryFile) {
  try {
    Set-Content -LiteralPath $SummaryFile -Value $script:Summary -Encoding UTF8
  } catch {
  }
}

Remove-PasswordFile
if (-not $verified -and -not $NoVerify) { exit 2 }
exit 0
