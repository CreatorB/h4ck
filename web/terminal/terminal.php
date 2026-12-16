<?php
date_default_timezone_set('Asia/Jakarta');

$h4ckPass = $_SERVER['H4CK_WEB_PASS'] ?? getenv('H4CK_WEB_PASS');
if ($h4ckPass === false || $h4ckPass === '') {
    $h4ckPassFile = dirname(__DIR__) . '/.h4ck-web-pass';
    if (is_readable($h4ckPassFile)) {
        $h4ckPass = trim((string) file_get_contents($h4ckPassFile));
    }
}
if ($h4ckPass === false || $h4ckPass === '') {
    $h4ckPass = 'GANTI-SANDI-INI';
}
define('PASS', $h4ckPass);
define('PASS_IS_DEFAULT', $h4ckPass === 'GANTI-SANDI-INI');
define('H4CK_TERMINAL_VERSION', '13.2');
define('H4CK_TERMINAL_SOURCE', 'https://raw.githubusercontent.com/CreatorB/h4ck/main/web/terminal/terminal.php');

function h4ckWebHome(): string
{
    $home = getenv('HOME');
    if ($home === false || $home === '') {
        $user = getenv('USER');
        $home = ($user !== false && $user !== '') ? '/home/' . $user : sys_get_temp_dir();
    }
    return $home;
}


$h4ckGuardThreshold = 5;
$h4ckGuardThresholdIp = 10;
$h4ckGuardWindow = 900;
$h4ckGuardMax = 24;

function h4ckGuardDir(): string
{
    $dir = getenv('H4CK_GUARD_DIR');
    if ($dir === false || $dir === '') {
        $dir = dirname(__DIR__) . '/.h4ck-guard';
    }
    if (!is_dir($dir)) {
        @mkdir($dir, 0700, true);
    }
    if (!is_dir($dir) || !is_writable($dir)) {
        $dir = sys_get_temp_dir() . '/h4ck-guard';
        @mkdir($dir, 0700, true);
    }
    return $dir;
}

function h4ckGuardIp(): string
{
    $ip = trim((string) ($_SERVER['REMOTE_ADDR'] ?? ''));
    $trust = $_SERVER['H4CK_TRUST_PROXY'] ?? getenv('H4CK_TRUST_PROXY');
    if ($ip !== '' && $trust !== false && $trust !== '' && $trust !== '0') {
        foreach (['HTTP_CF_CONNECTING_IP', 'HTTP_X_REAL_IP', 'HTTP_X_FORWARDED_FOR'] as $header) {
            $value = trim((string) ($_SERVER[$header] ?? ''));
            if ($value === '') {
                continue;
            }
            if ($header === 'HTTP_X_FORWARDED_FOR') {
                $value = trim((string) explode(',', $value)[0]);
            }
            if (filter_var($value, FILTER_VALIDATE_IP)) {
                $ip = $value;
                break;
            }
        }
    }
    return $ip !== '' ? $ip : '0.0.0.0';
}

function h4ckGuardAgent(): string
{
    $agent = preg_replace('/[^A-Za-z0-9._\-\/ ]/', '', (string) ($_SERVER['HTTP_USER_AGENT'] ?? ''));
    return substr((string) $agent, 0, 160);
}

function h4ckGuardKey(string $ip): string
{
    return 'k:' . substr(hash('sha256', $ip . '|' . h4ckGuardAgent()), 0, 32);
}

function h4ckGuardIpKey(string $ip): string
{
    return 'ip:' . $ip;
}

function h4ckGuardRead(string $file): array
{
    $handle = @fopen($file, 'rb');
    if ($handle === false) {
        return [];
    }
    @flock($handle, LOCK_SH);
    $raw = (string) stream_get_contents($handle);
    @flock($handle, LOCK_UN);
    fclose($handle);
    $data = json_decode($raw, true);
    return is_array($data) ? $data : [];
}

function h4ckGuardWrite(string $file, array $data): void
{
    $handle = @fopen($file, 'wb');
    if ($handle === false) {
        return;
    }
    @flock($handle, LOCK_EX);
    @fwrite($handle, (string) json_encode($data, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES));
    @flock($handle, LOCK_UN);
    fclose($handle);
}

function h4ckGuardLog(string $dir, string $ip, string $event, string $detail): void
{
    $line = sprintf(
        "%s | %s | %s | %s | %s\n",
        date('Y-m-d H:i:s'),
        $ip,
        $event,
        $detail,
        substr((string) ($_SERVER['HTTP_USER_AGENT'] ?? '-'), 0, 160)
    );
    @file_put_contents($dir . '/login.log', $line, FILE_APPEND | LOCK_EX);
}

session_set_cookie_params([
    'httponly' => true,
    'samesite' => 'Lax',
    'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
]);
session_start();

$h4ckGuardDir = h4ckGuardDir();
$h4ckGuardStateFile = $h4ckGuardDir . '/login-state.json';
$h4ckGuardState = h4ckGuardRead($h4ckGuardStateFile);
$h4ckGuardIp = h4ckGuardIp();
$h4ckGuardKey = h4ckGuardKey($h4ckGuardIp);
$h4ckGuardIpKey = h4ckGuardIpKey($h4ckGuardIp);
$h4ckGuardNow = time();
$h4ckGuardEntry = $h4ckGuardState[$h4ckGuardKey] ?? ['fail' => 0, 'first' => 0, 'locked' => 0, 'ip' => $h4ckGuardIp];
$h4ckGuardIpEntry = $h4ckGuardState[$h4ckGuardIpKey] ?? ['fail' => 0, 'first' => 0, 'locked' => 0, 'ip' => $h4ckGuardIp];
$h4ckGuardRecentFails = 0;
foreach ($h4ckGuardState as $h4ckGuardUnit => $h4ckGuardData) {
    if (strpos((string) $h4ckGuardUnit, 'k:') !== 0 || $h4ckGuardUnit === $h4ckGuardKey) {
        continue;
    }
    if ((int) ($h4ckGuardData['fail'] ?? 0) > 0 && (int) ($h4ckGuardData['first'] ?? 0) + $h4ckGuardWindow > $h4ckGuardNow) {
        $h4ckGuardRecentFails += (int) $h4ckGuardData['fail'];
    }
}

if (!isset($_SESSION['auth'])) {
    $h4ckGuardPosted = (string) ($_POST['p'] ?? '');
    $h4ckGuardLockedUntil = max((int) ($h4ckGuardEntry['locked'] ?? 0), (int) ($h4ckGuardIpEntry['locked'] ?? 0));
    if ($h4ckGuardPosted !== '' && hash_equals(PASS, $h4ckGuardPosted)) {
        session_regenerate_id(true);
        $_SESSION['auth'] = 1;
        unset($h4ckGuardState[$h4ckGuardKey], $h4ckGuardState[$h4ckGuardIpKey]);
        h4ckGuardWrite($h4ckGuardStateFile, $h4ckGuardState);
        h4ckGuardLog($h4ckGuardDir, $h4ckGuardIp, 'SUKSES', $h4ckGuardLockedUntil > $h4ckGuardNow ? 'login berhasil saat kunci aktif' : 'login berhasil');
    } elseif ($h4ckGuardLockedUntil > $h4ckGuardNow) {
        $h4ckGuardLeft = $h4ckGuardLockedUntil - $h4ckGuardNow;
        h4ckGuardLog($h4ckGuardDir, $h4ckGuardIp, 'TERKUNCI', 'percobaan lagi dalam ' . $h4ckGuardLeft . ' detik');
        $h4ckGuardMessage = 'Terlalu banyak percobaan login gagal. Coba lagi dalam ' . ceil($h4ckGuardLeft / 60) . ' menit.';
        sleep(5);
    } elseif ($h4ckGuardPosted !== '') {
        $h4ckGuardFail = (int) ($h4ckGuardEntry['fail'] ?? 0);
        $h4ckGuardFirst = (int) ($h4ckGuardEntry['first'] ?? 0);
        if ($h4ckGuardFirst + $h4ckGuardWindow < $h4ckGuardNow) {
            $h4ckGuardFail = 0;
            $h4ckGuardFirst = $h4ckGuardNow;
        }
        $h4ckGuardFail++;
        $h4ckGuardMessage = 'Sandi salah. Percobaan gagal: ' . $h4ckGuardFail . ' dari ' . $h4ckGuardThreshold . '.';
        if ($h4ckGuardFail >= $h4ckGuardThreshold) {
            $h4ckGuardEntry['locked'] = $h4ckGuardNow + $h4ckGuardWindow;
            $h4ckGuardMessage = 'Terlalu banyak percobaan gagal untuk klien ini. Login dikunci ' . ceil($h4ckGuardWindow / 60) . ' menit.';
            h4ckGuardLog($h4ckGuardDir, $h4ckGuardIp, 'KUNCI', 'klien dikunci ' . ceil($h4ckGuardWindow / 60) . ' menit setelah ' . $h4ckGuardFail . ' kali gagal');
            $h4ckGuardFail = 0;
            $h4ckGuardFirst = $h4ckGuardNow;
        } else {
            h4ckGuardLog($h4ckGuardDir, $h4ckGuardIp, 'GAGAL', 'percobaan ' . $h4ckGuardFail . ' dari ' . $h4ckGuardThreshold);
            sleep(min(5, $h4ckGuardFail));
        }
        $h4ckGuardEntry['fail'] = $h4ckGuardFail;
        $h4ckGuardEntry['first'] = $h4ckGuardFirst;
        $h4ckGuardEntry['ip'] = $h4ckGuardIp;
        $h4ckGuardState[$h4ckGuardKey] = $h4ckGuardEntry;

        $h4ckGuardIpFail = (int) ($h4ckGuardIpEntry['fail'] ?? 0);
        $h4ckGuardIpFirst = (int) ($h4ckGuardIpEntry['first'] ?? 0);
        if ($h4ckGuardIpFirst + $h4ckGuardWindow < $h4ckGuardNow) {
            $h4ckGuardIpFail = 0;
            $h4ckGuardIpFirst = $h4ckGuardNow;
        }
        $h4ckGuardIpFail++;
        if ($h4ckGuardIpFail >= $h4ckGuardThresholdIp) {
            $h4ckGuardIpEntry['locked'] = $h4ckGuardNow + $h4ckGuardWindow;
            h4ckGuardLog($h4ckGuardDir, $h4ckGuardIp, 'KUNCI-IP', 'seluruh klien di alamat ini dikunci ' . ceil($h4ckGuardWindow / 60) . ' menit setelah ' . $h4ckGuardIpFail . ' kali gagal');
            $h4ckGuardMessage = 'Terlalu banyak percobaan gagal dari alamat ini. Semua klien dari alamat tersebut dikunci ' . ceil($h4ckGuardWindow / 60) . ' menit.';
            $h4ckGuardIpFail = 0;
            $h4ckGuardIpFirst = $h4ckGuardNow;
        }
        $h4ckGuardIpEntry['fail'] = $h4ckGuardIpFail;
        $h4ckGuardIpEntry['first'] = $h4ckGuardIpFirst;
        $h4ckGuardIpEntry['ip'] = $h4ckGuardIp;
        $h4ckGuardState[$h4ckGuardIpKey] = $h4ckGuardIpEntry;

        foreach ($h4ckGuardState as $h4ckGuardUnit => $h4ckGuardData) {
            if ((int) ($h4ckGuardData['first'] ?? 0) + $h4ckGuardWindow < $h4ckGuardNow && (int) ($h4ckGuardData['locked'] ?? 0) < $h4ckGuardNow) {
                unset($h4ckGuardState[$h4ckGuardUnit]);
            }
        }
        if (count($h4ckGuardState) > $h4ckGuardMax) {
            $h4ckGuardState = array_slice($h4ckGuardState, -$h4ckGuardMax, null, true);
        }
        h4ckGuardWrite($h4ckGuardStateFile, $h4ckGuardState);
    } else {
        $h4ckGuardMessage = '';
    }
    if (!isset($_SESSION['auth'])) { ?>
    if (!isset($_SESSION['auth'])) { ?>
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Terminal Login</title>
<style>
*{margin:0;padding:0;box-sizing:border-box}
body{background:#1e1e1e;display:flex;justify-content:center;align-items:center;height:100vh;font-family:'Courier New',monospace}
.box{border:2px solid #0f0;padding:40px;text-align:center;color:#0f0;width:min(92vw,520px)}
h2{margin-bottom:24px;font-size:24px}
input[type=password]{background:#000;color:#0f0;border:1px solid #0f0;padding:15px 20px;font-size:16px;font-family:inherit;width:100%;outline:none}
input[type=submit]{background:#0f0;color:#000;border:none;padding:15px 30px;font-size:16px;font-weight:bold;cursor:pointer;margin-top:15px;width:100%}
.alert{border:1px solid #7a2a2a;background:#5a1b1b;color:#ffd7d7;padding:10px 12px;font-size:13px;line-height:1.5;margin-bottom:14px;text-align:left}
.warn{border:1px solid #7a5a1b;background:#5a441b;color:#ffe9c7;padding:10px 12px;font-size:13px;line-height:1.5;margin-bottom:14px;text-align:left}
</style>
</head>
<body>
<div class="box">
  <h2>⚡ Terminal v<?= h(H4CK_TERMINAL_VERSION) ?></h2>
  <?php if (($h4ckGuardMessage ?? '') !== ''): ?>
  <div class="alert"><?= h($h4ckGuardMessage) ?></div>
  <?php endif; ?>
  <?php if (($h4ckGuardRecentFails ?? 0) > 0): ?>
  <div class="warn">PERINGATAN: ada <?= (int) $h4ckGuardRecentFails ?> percobaan login gagal dari klien lain dalam <?= (int) ceil($h4ckGuardWindow / 60) ?> menit terakhir. Log tersimpan di folder guard di luar folder web.</div>
  <?php endif; ?>
  <form method="post">
    <input type="password" name="p" autofocus placeholder="password">
    <input type="submit" value="LOGIN">
  </form>
</div>
</body>
</html>
<?php exit; }
}

if (isset($_GET['logout'])) {
    session_destroy();
    header('Location: ' . basename((string) $_SERVER['SCRIPT_NAME']));
    exit;
}

if (!isset($_SESSION['cwd'])) $_SESSION['cwd'] = getcwd();

function h($s): string {
    return htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8');
}

function findNodeVersions(): array {
    $base = '/opt/alt';
    $found = [];
    if (is_dir($base)) {
        foreach (glob($base . '/alt-nodejs*/root/usr/bin/node') as $nodePath) {
            if (preg_match('~/alt-nodejs(\d+)/root/usr/bin/node$~', $nodePath, $m)) {
                $ver = $m[1];
                $binDir = dirname($nodePath);
                $found[$ver] = [
                    'version' => $ver,
                    'bin'     => $binDir,
                    'node'    => $binDir . '/node',
                    'npm'     => $binDir . '/npm',
                    'npx'     => $binDir . '/npx',
                ];
            }
        }
    }
    krsort($found, SORT_NATURAL);
    return $found;
}

function getSelectedNodeVersion(array $versions): ?string {
    $selected = $_SESSION['node_version'] ?? null;
    if ($selected && isset($versions[$selected])) return $selected;
    foreach (['22','20','18','16','14'] as $prefer) {
        if (isset($versions[$prefer])) {
            $_SESSION['node_version'] = $prefer;
            return $prefer;
        }
    }
    $keys = array_keys($versions);
    if ($keys) {
        $_SESSION['node_version'] = $keys[0];
        return $keys[0];
    }
    return null;
}

function buildNodeEnv(): array {
    $versions = findNodeVersions();
    $selected = getSelectedNodeVersion($versions);
    $home = h4ckWebHome();

    $basePath = '/usr/local/cpanel/3rdparty/lib/path-bin:/usr/share/Modules/bin:/usr/local/bin:/bin:/usr/bin:/usr/local/sbin:/usr/sbin';
    $nodeBin = ($selected && isset($versions[$selected])) ? $versions[$selected]['bin'] : null;
    $fullPath = $nodeBin ? ($nodeBin . ':' . $basePath) : $basePath;

    return [
        'versions' => $versions,
        'selected' => $selected,
        'home'     => $home,
        'env'      => array_merge($_ENV, [
            'HOME' => $home,
            'USER' => get_current_user(),
            'PATH' => $fullPath,
            'LANG' => 'en_US.UTF-8',
            'LC_ALL' => 'en_US.UTF-8',
            'NODEJS_HOME' => $nodeBin ?: '',
            'npm_config_scripts_prepend_node_path' => 'true',
            'npm_config_loglevel' => 'warn',
            'npm_config_update_notifier' => 'false',
            'npm_config_fund' => 'false',
            'npm_config_audit' => 'false',
            'CI' => '1',
            'NEXT_TELEMETRY_DISABLED' => '1',
            'PRISMA_HIDE_UPDATE_MESSAGE' => '1',
            'NODE_OPTIONS' => '--max-old-space-size=1536',
        ])
    ];
}

function getPromptNodeInfo(): string {
    $ctx = buildNodeEnv();
    if (!$ctx['selected']) return 'Node: not found';
    return 'Node: alt-nodejs' . $ctx['selected'];
}

function githubKnownHostsBlock(): string {
    return trim(<<<'TXT'
github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk=
TXT);
}

function ensureGithubKnownHosts(string $home): array {
    $sshDir = rtrim($home, '/') . '/.ssh';
    $knownHosts = $sshDir . '/known_hosts';

    if (!is_dir($sshDir)) @mkdir($sshDir, 0700, true);
    @chmod($sshDir, 0700);

    $current = is_file($knownHosts) ? (string)@file_get_contents($knownHosts) : '';
    $block = githubKnownHostsBlock();

    if (strpos($current, 'github.com ssh-ed25519') === false) {
        $append = ($current !== '' && substr($current, -1) !== "\n") ? "\n" : '';
        @file_put_contents($knownHosts, $append . $block . "\n", FILE_APPEND);
    }
    @chmod($knownHosts, 0600);

    return ['sshDir' => $sshDir, 'knownHosts' => $knownHosts];
}

function convertGithubSshToHttps(string $cmd): string {
    return preg_replace_callback(
        '#git@github\.com:([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?(?=(\s|$))#i',
        function ($m) {
            return 'https://github.com/' . $m[1] . '.git';
        },
        $cmd
    );
}

function detectProjectRoot(string $cwd): ?string {
    $dir = $cwd;
    for ($i = 0; $i < 8; $i++) {
        if (is_file($dir . '/package.json')) return $dir;
        if (is_file($dir . '/apps/mahadaly/package.json')) return $dir . '/apps/mahadaly';
        $parent = dirname($dir);
        if ($parent === $dir) break;
        $dir = $parent;
    }
    return null;
}

function detectAppDir(string $cwd): string {
    if (is_file($cwd . '/package.json')) return $cwd;
    if (is_file($cwd . '/apps/mahadaly/package.json')) return $cwd . '/apps/mahadaly';
    $root = detectProjectRoot($cwd);
    return $root ?: $cwd;
}

function commandExists(string $bin, array $env, string $cwd): bool {
    $desc = [0 => ['pipe','r'], 1 => ['pipe','w'], 2 => ['pipe','w']];
    $p = @proc_open(['/bin/sh', '-lc', 'command -v ' . escapeshellarg($bin) . ' >/dev/null 2>&1'], $desc, $pipes, $cwd, $env);
    if (!is_resource($p)) return false;
    fclose($pipes[0]);
    if (isset($pipes[1])) fclose($pipes[1]);
    if (isset($pipes[2])) fclose($pipes[2]);
    $code = proc_close($p);
    return $code === 0;
}

function appNameFromPath(string $appDir): string {
    $base = basename($appDir);
    $base = preg_replace('/[^A-Za-z0-9._-]+/', '-', $base);
    return $base ?: 'next-app';
}

function createServerJs(string $appDir): string {
    $file = rtrim($appDir, '/') . '/server.js';
    $content = <<<'JS'
const { createServer } = require('http');
const next = require('next');

const port = parseInt(process.env.PORT || '3000', 10);
const hostname = '0.0.0.0';
const dev = false;

const app = next({ dev, hostname, port });
const handle = app.getRequestHandler();

app.prepare().then(() => {
  createServer((req, res) => handle(req, res)).listen(port, hostname, () => {
    console.log(`> Ready on http://${hostname}:${port}`);
  });
}).catch((err) => {
  console.error(err);
  process.exit(1);
});
JS;
    @file_put_contents($file, $content);
    return $file;
}

function installProdCommand(string $appDir): string {
    return implode(' && ', [
        'cd ' . escapeshellarg($appDir),
        'echo "[STEP] Install production dependencies..."',
        'npm install --omit=dev --omit=optional --no-audit --no-fund',
        'echo "[OK] Install selesai"'
    ]);
}

function prismaProdCommand(string $appDir): string {
    return implode(' && ', [
        'cd ' . escapeshellarg($appDir),
        'echo "[STEP] Prisma generate..."',
        'npx prisma generate',
        'echo "[STEP] Prisma migrate deploy..."',
        'npx prisma migrate deploy',
        'echo "[OK] Prisma production step selesai"'
    ]);
}

function seedProdCommand(string $appDir): string {
    return implode(' && ', [
        'cd ' . escapeshellarg($appDir),
        'echo "[STEP] Menjalankan seed..."',
        'npm run db:seed',
        'echo "[OK] Seed selesai"'
    ]);
}

function buildProdCommand(string $appDir): string {
    return implode(' && ', [
        'cd ' . escapeshellarg($appDir),
        'mkdir -p uploads',
        'chmod 755 uploads || true',
        'echo "[STEP] Build Next.js..."',
        'npm run build',
        'echo "[OK] Build selesai"'
    ]);
}

function deployFirstLiteCommand(string $appDir): string {
    return implode(' && ', [
        'cd ' . escapeshellarg($appDir),
        'echo "[STEP] App dir: ' . addslashes($appDir) . '"',
        'if [ -f .env ]; then echo "[STEP] .env ditemukan"; else echo "[ERROR] File .env belum ada"; exit 1; fi',
        'npm install --omit=dev --omit=optional --no-audit --no-fund',
        'mkdir -p uploads',
        'chmod 755 uploads || true',
        'npx prisma generate',
        'npx prisma migrate deploy',
        'npm run db:seed',
        'npm run build',
        'echo "[OK] deploy-first-lite selesai"'
    ]);
}

function deployUpdateLiteCommand(string $appDir): string {
    return implode(' && ', [
        'cd ' . escapeshellarg($appDir),
        'echo "[STEP] App dir: ' . addslashes($appDir) . '"',
        'if [ -f .env ]; then echo "[STEP] .env ditemukan"; else echo "[ERROR] File .env belum ada"; exit 1; fi',
        'npm install --omit=dev --omit=optional --no-audit --no-fund',
        'mkdir -p uploads',
        'chmod 755 uploads || true',
        'npx prisma generate',
        'npx prisma migrate deploy',
        'npm run build',
        'echo "[OK] deploy-update-lite selesai"'
    ]);
}

function packageScriptsHint(string $appDir): string {
    $pkg = $appDir . '/package.json';
    if (!is_file($pkg)) return 'package.json tidak ditemukan';
    $json = @json_decode((string)@file_get_contents($pkg), true);
    if (!is_array($json)) return 'package.json tidak valid';
    $scripts = $json['scripts'] ?? [];
    $start = $scripts['start'] ?? '(tidak ada)';
    $build = $scripts['build'] ?? '(tidak ada)';
    $seed = $scripts['db:seed'] ?? '(tidak ada)';
    return "start={$start} | build={$build} | db:seed={$seed}";
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['h4ck_update'])) {
    $h4ckRepoDir = getenv('H4CK_REPO_DIR');
    if ($h4ckRepoDir === false || $h4ckRepoDir === '') {
        $h4ckRepoDir = h4ckWebHome() . '/h4ck';
    }
    $h4ckRepoBranch = getenv('H4CK_REPO_BRANCH');
    if ($h4ckRepoBranch === false || $h4ckRepoBranch === '') {
        $h4ckRepoBranch = '';
        @exec('git -C ' . escapeshellarg($h4ckRepoDir) . ' rev-parse --abbrev-ref HEAD 2>/dev/null', $h4ckBranchOut, $h4ckBranchCode);
        if ($h4ckBranchCode === 0 && isset($h4ckBranchOut[0]) && $h4ckBranchOut[0] !== '') {
            $h4ckRepoBranch = trim($h4ckBranchOut[0]);
        } else {
            $h4ckRepoBranch = 'main';
        }
    }
    $h4ckLines = [];
    if (!is_dir($h4ckRepoDir . '/.git')) {
        $h4ckLines[] = 'Repo h4ck belum ada di ' . $h4ckRepoDir;
        $h4ckLines[] = 'Clone dulu di terminal: git clone https://github.com/CreatorB/h4ck.git ' . $h4ckRepoDir;
    } else {
        $h4ckPull = [];
        @exec('git -C ' . escapeshellarg($h4ckRepoDir) . ' pull --ff-only origin ' . escapeshellarg($h4ckRepoBranch) . ' 2>&1', $h4ckPull);
        foreach ($h4ckPull as $h4ckLine) {
            $h4ckLines[] = $h4ckLine;
        }
        $h4ckSource = $h4ckRepoDir . '/web/terminal/terminal.php';
        $h4ckTarget = (string) ($_SERVER['SCRIPT_FILENAME'] ?? '');
        $h4ckEnvPass = $_SERVER['H4CK_WEB_PASS'] ?? getenv('H4CK_WEB_PASS');
        $h4ckKeepPass = '';
        if (($h4ckEnvPass === false || $h4ckEnvPass === '') && $h4ckTarget !== '' && is_file($h4ckTarget)) {
            $h4ckCurrent = (string) @file_get_contents($h4ckTarget);
            if (preg_match('/\\$h4ckPass\\s*=\\s*\'([^\']*)\';/', $h4ckCurrent, $h4ckMatch)
                && $h4ckMatch[1] !== '' && $h4ckMatch[1] !== 'GANTI-SANDI-INI') {
                $h4ckKeepPass = $h4ckMatch[1];
            }
        }
        if (!is_file($h4ckSource)) {
            $h4ckLines[] = 'Berkas sumber tidak ada: ' . $h4ckSource;
        } elseif ($h4ckTarget === '') {
            $h4ckLines[] = 'Tidak tahu lokasi berkas ini di server.';
        } elseif (is_link($h4ckTarget)) {
            $h4ckLines[] = 'Berkas ini tertaut ke repo, jadi git pull sudah memperbarui isinya.';
        } else {
            $h4ckContent = @file_get_contents($h4ckSource);
            if ($h4ckContent === false) {
                $h4ckLines[] = 'Gagal membaca ' . $h4ckSource;
            } else {
                if ($h4ckKeepPass !== '') {
                    $h4ckContent = preg_replace(
                        '/\\$h4ckPass\\s*=\\s*\'GANTI-SANDI-INI\';/',
                        '$h4ckPass = ' . var_export($h4ckKeepPass, true) . ';',
                        $h4ckContent,
                        1
                    );
                    $h4ckLines[] = 'Sandi dari berkas lama dibawa ke berkas baru.';
                }
                if (@file_put_contents($h4ckTarget, $h4ckContent) === false) {
                    $h4ckLines[] = 'Gagal menulis ' . $h4ckTarget . ' (cek hak tulis folder web).';
                } else {
                    $h4ckLines[] = 'Berkas terminal diperbarui dari ' . $h4ckSource;
                }
            }
        }
    }
    header('Content-Type: text/plain; charset=utf-8');
    echo implode("\n", $h4ckLines);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['save_git_auth'])) {
    $_SESSION['git_username'] = trim($_POST['git_username'] ?? '');
    $_SESSION['git_token'] = trim($_POST['git_token'] ?? '');
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(['ok' => true, 'message' => 'GitHub HTTPS credentials tersimpan di session.']);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['clear_git_auth'])) {
    unset($_SESSION['git_username'], $_SESSION['git_token']);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(['ok' => true, 'message' => 'GitHub HTTPS credentials dihapus dari session.']);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['cmd']) && isset($_GET['stream'])) {
    @set_time_limit(0);
    @ini_set('output_buffering', 'off');
    @ini_set('zlib.output_compression', 0);
    @ini_set('implicit_flush', 1);

    while (ob_get_level() > 0) { @ob_end_flush(); }
    ob_implicit_flush(true);

    header('Content-Type: text/plain; charset=utf-8');
    header('Cache-Control: no-cache, no-store, must-revalidate');
    header('Pragma: no-cache');
    header('Expires: 0');
    header('X-Accel-Buffering: no');

    $cmd = trim($_POST['cmd']);
    $cwd = $_SESSION['cwd'] ?? getcwd();

    if (!@chdir($cwd)) {
        echo "Cannot access working directory: $cwd\n";
        flush();
        exit;
    }

    if (preg_match('/^cd(?:\s+(.*))?$/', $cmd, $m)) {
        $target = isset($m[1]) ? trim($m[1]) : '';
        if ($target === '') {
            $target = h4ckWebHome();
        }
        if (@chdir($target)) {
            $_SESSION['cwd'] = getcwd();
            echo "__CWD__:" . getcwd() . "\n";
        } else {
            echo "cd: no such file or directory: $target\n";
        }
        flush();
        exit;
    }

    if ($cmd === 'pwd') {
        echo getcwd() . "\n";
        echo "[EXIT CODE] 0\n";
        flush();
        exit;
    }

    if ($cmd === 'node-versions') {
        $ctx = buildNodeEnv();
        if (!$ctx['versions']) {
            echo "No Alt Node.js ditemukan.\n";
            echo "[EXIT CODE] 1\n";
            flush();
            exit;
        }
        foreach ($ctx['versions'] as $ver => $info) {
            $mark = ($ctx['selected'] === $ver) ? '*' : ' ';
            echo "{$mark} node{$ver} => {$info['bin']}\n";
        }
        echo "[EXIT CODE] 0\n";
        flush();
        exit;
    }

    if (preg_match('/^use\s+node(\d+)$/i', $cmd, $m)) {
        $want = $m[1];
        $ctx = buildNodeEnv();
        if (isset($ctx['versions'][$want])) {
            $_SESSION['node_version'] = $want;
            echo "Switched to alt-nodejs{$want}\n";
            echo "__NODEINFO__:alt-nodejs{$want}\n";
            echo "[EXIT CODE] 0\n";
        } else {
            echo "Node version {$want} tidak tersedia.\n";
            echo "[EXIT CODE] 1\n";
        }
        flush();
        exit;
    }

    $ctx = buildNodeEnv();
    $env = $ctx['env'];
    $home = $ctx['home'];
    $appDir = detectAppDir($cwd);

    if ($cmd === 'git-fix') {
        $info = ensureGithubKnownHosts($home);
        echo "[OK] GitHub known_hosts siap: {$info['knownHosts']}\n";
        echo "[EXIT CODE] 0\n";
        flush();
        exit;
    }

    if ($cmd === 'node-check') {
        echo "Working dir: " . getcwd() . "\n";
        echo "Prompt Node: " . getPromptNodeInfo() . "\n";
        echo "App dir: " . $appDir . "\n";
        echo "node: " . (commandExists('node', $env, $cwd) ? 'OK' : 'NOT FOUND') . "\n";
        echo "npm: " . (commandExists('npm', $env, $cwd) ? 'OK' : 'NOT FOUND') . "\n";
        echo "npx: " . (commandExists('npx', $env, $cwd) ? 'OK' : 'NOT FOUND') . "\n";
        echo "git: " . (commandExists('git', $env, $cwd) ? 'OK' : 'NOT FOUND') . "\n";
        echo "scripts: " . packageScriptsHint($appDir) . "\n";
        echo "[EXIT CODE] 0\n";
        flush();
        exit;
    }

    if ($cmd === 'where-app') {
        echo $appDir . "\n";
        echo "[EXIT CODE] 0\n";
        flush();
        exit;
    }

    if ($cmd === 'make-serverjs') {
        $file = createServerJs($appDir);
        echo "[OK] server.js dibuat: {$file}\n";
        echo "[INFO] Untuk cPanel Node.js App, startup file sering diisi: server.js\n";
        echo "[EXIT CODE] 0\n";
        flush();
        exit;
    }

    if ($cmd === 'install-prod') {
        $cmd = installProdCommand($appDir);
    }

    if ($cmd === 'prisma-prod') {
        $cmd = prismaProdCommand($appDir);
    }

    if ($cmd === 'seed-prod') {
        $cmd = seedProdCommand($appDir);
    }

    if ($cmd === 'build-prod') {
        $cmd = buildProdCommand($appDir);
    }

    if ($cmd === 'deploy-first-lite') {
        $cmd = deployFirstLiteCommand($appDir);
    }

    if ($cmd === 'deploy-update-lite') {
        $cmd = deployUpdateLiteCommand($appDir);
    }

    if ($cmd === 'start-hint') {
        echo "[INFO] Shared hosting cPanel: biasanya jalankan app via Node.js Selector / Restart App.\n";
        echo "[INFO] Jika Next.js tidak mau start langsung, buat server.js lalu set startup file = server.js.\n";
        echo "[INFO] Urutan aman: install-prod -> prisma-prod -> seed-prod (sekali) -> build-prod -> Restart App.\n";
        echo "[EXIT CODE] 0\n";
        flush();
        exit;
    }

    $gitUser = trim($_SESSION['git_username'] ?? '');
    $gitToken = trim($_SESSION['git_token'] ?? '');
    $askpassFile = null;
    $isGitCommand = preg_match('/(^|\s)git(\s|$)/i', $cmd) === 1;

    if ($isGitCommand) {
        ensureGithubKnownHosts($home);

        $askpassFile = sys_get_temp_dir() . '/git-askpass-' . session_id() . '.sh';
        $script = "#!/bin/sh\n"
                . "case \"\$1\" in\n"
                . "  *Username* ) printf '%s\\n' \"\$GIT_HTTP_USER\" ;;\n"
                . "  *Password* ) printf '%s\\n' \"\$GIT_HTTP_TOKEN\" ;;\n"
                . "  * ) printf '\\n' ;;\n"
                . "esac\n";
        file_put_contents($askpassFile, $script);
        @chmod($askpassFile, 0700);

        $env['GIT_ASKPASS'] = $askpassFile;
        $env['GIT_TERMINAL_PROMPT'] = '0';
        $env['GIT_HTTP_USER'] = $gitUser;
        $env['GIT_HTTP_TOKEN'] = $gitToken;

        if ($gitUser !== '' && $gitToken !== '' && str_contains($cmd, 'git@github.com:')) {
            $old = $cmd;
            $cmd = convertGithubSshToHttps($cmd);
            echo "[INFO] GitHub SSH URL dikonversi ke HTTPS agar token bisa dipakai.\n";
            echo "[FROM] $old\n";
            echo "[TO]   $cmd\n";
            flush();
        }

        if (preg_match('/^\s*git\s+(pull|fetch|push|clone)\b/i', $cmd) && stripos($cmd, '--progress') === false) {
            $cmd .= ' --progress';
        }
    }

    if (preg_match('/\bprisma\s+migrate\s+dev\b/i', $cmd)) {
        echo "[WARNING] Terdeteksi prisma migrate dev. Untuk production gunakan: npx prisma migrate deploy\n";
        flush();
    }

    $bootstrap = '';
    if (!empty($env['NODEJS_HOME'])) {
        $bootstrap .= 'export PATH="' . addslashes($env['NODEJS_HOME']) . ':$PATH"; ';
        $bootstrap .= 'export npm_config_scripts_prepend_node_path=true; ';
        $bootstrap .= 'export NEXT_TELEMETRY_DISABLED=1; ';
        $bootstrap .= 'export PRISMA_HIDE_UPDATE_MESSAGE=1; ';
        $bootstrap .= 'export CI=1; ';
        $bootstrap .= 'export NODE_ENV=production; ';
    }

    $finalCmd = $bootstrap . $cmd;

    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open(['/bin/sh', '-lc', $finalCmd], $descriptors, $pipes, $cwd, $env);

    if (!is_resource($process)) {
        if ($askpassFile && is_file($askpassFile)) @unlink($askpassFile);
        echo "Failed to start process.\n";
        flush();
        exit;
    }

    fclose($pipes[0]);
    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    $stdoutBuf = '';
    $stderrBuf = '';
    $lastStatus = null;

    echo "[RUNNING] $cmd\n";
    if (!empty($env['NODEJS_HOME'])) {
        echo "[NODE] " . $env['NODEJS_HOME'] . "\n";
    }
    flush();

    while (true) {
        $status = proc_get_status($process);
        $lastStatus = $status;
        $running = $status['running'];

        $read = [];
        if (isset($pipes[1]) && is_resource($pipes[1]) && !feof($pipes[1])) $read[] = $pipes[1];
        if (isset($pipes[2]) && is_resource($pipes[2]) && !feof($pipes[2])) $read[] = $pipes[2];

        if (!$running && empty($read)) break;

        if (!empty($read)) {
            $write = null;
            $except = null;
            @stream_select($read, $write, $except, 0, 200000);

            foreach ($read as $r) {
                $chunk = fread($r, 8192);
                if ($chunk === false || $chunk === '') continue;

                if ($r === $pipes[1]) {
                    $stdoutBuf .= $chunk;
                    while (($pos = strpos($stdoutBuf, "\n")) !== false) {
                        $line = substr($stdoutBuf, 0, $pos + 1);
                        $stdoutBuf = substr($stdoutBuf, $pos + 1);
                        echo $line;
                        flush();
                    }
                } else {
                    $stderrBuf .= str_replace("\r", "\n", $chunk);
                    while (($pos = strpos($stderrBuf, "\n")) !== false) {
                        $line = substr($stderrBuf, 0, $pos + 1);
                        $stderrBuf = substr($stderrBuf, $pos + 1);
                        echo $line;
                        flush();
                    }
                }
            }
        } else {
            usleep(100000);
        }

        if (connection_aborted()) {
            @proc_terminate($process);
            break;
        }
    }

    if ($stdoutBuf !== '') {
        echo $stdoutBuf;
        flush();
    }
    if ($stderrBuf !== '') {
        echo str_replace("\r", "\n", $stderrBuf);
        flush();
    }

    if (isset($pipes[1]) && is_resource($pipes[1])) fclose($pipes[1]);
    if (isset($pipes[2]) && is_resource($pipes[2])) fclose($pipes[2]);

    $exitCode = proc_close($process);

    if ($exitCode === -1 && is_array($lastStatus) && isset($lastStatus['running']) && $lastStatus['running'] === false && isset($lastStatus['exitcode']) && $lastStatus['exitcode'] !== -1) {
        $exitCode = $lastStatus['exitcode'];
    }

    if ($askpassFile && is_file($askpassFile)) {
        @unlink($askpassFile);
    }

    if ($exitCode !== 0) {
        echo "\n[TIPS]\n";
        echo "- Shared hosting: jalankan bertahap, jangan langsung semua.\n";
        echo "- Coba urutan: install-prod -> prisma-prod -> seed-prod -> build-prod\n";
        echo "- Jika build/start bermasalah di cPanel, jalankan make-serverjs lalu set startup file ke server.js\n";
        echo "- Production Prisma: gunakan migrate deploy, bukan migrate dev\n";
    }

    echo "\n[EXIT CODE] {$exitCode}\n";
    flush();
    exit;
}
?>
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Terminal</title>
<style>
*{margin:0;padding:0;box-sizing:border-box}
body{background:#1a1a1a;color:#ccc;font:15px/1.5 'Courier New',monospace;height:100vh;display:flex;flex-direction:column;overflow:hidden}
#topbar{background:#2d2d2d;padding:10px 20px;display:flex;justify-content:space-between;align-items:center;border-bottom:1px solid #444;flex-shrink:0;gap:10px;flex-wrap:wrap}
#topbar .left{display:flex;flex-direction:column;gap:4px}
#topbar span{color:#0f0;font-weight:bold}
#node-info{color:#7CFC00;font-size:13px}
#topbar a{color:#ff6666;font-size:13px;text-decoration:none}
#gitbar{background:#202020;border-bottom:1px solid #333;padding:12px 20px;display:grid;grid-template-columns:1fr 1fr auto auto;gap:10px;align-items:center;flex-shrink:0}
#gitbar input{background:#000;color:#0f0;border:1px solid #0f0;padding:10px 12px;font:inherit;outline:none;width:100%}
#gitbar button{border:none;padding:10px 16px;font-weight:bold;cursor:pointer;border-radius:3px}
#saveGit{background:#0f0;color:#000}
#clearGit{background:#ff6666;color:#000}
#gitStatus{grid-column:1/-1;color:#888;font-size:13px;white-space:pre-wrap}
#output{flex:1;overflow-y:auto;padding:20px;background:#1a1a1a;scroll-behavior:smooth}
.line-block{margin-bottom:2px}
.prompt-line{color:#0f0;font-weight:bold}
.output-text{color:#ccc;white-space:pre-wrap;word-break:break-word}
.error-text{color:#ff6666;white-space:pre-wrap;word-break:break-word}
.sys-text{color:#666;font-size:13px}
#inputbar{background:#2d2d2d;border-top:1px solid #444;padding:12px 20px;display:flex;align-items:center;flex-shrink:0;gap:10px}
#current-dir{color:#0f0;font-weight:bold;white-space:nowrap;flex-shrink:0}
#cmd{flex:1;background:transparent;color:#fff;border:none;outline:none;font:inherit;font-size:15px;caret-color:#0f0}
#run-btn{background:#0f0;color:#000;border:none;padding:10px 25px;font-weight:bold;font-size:14px;cursor:pointer;border-radius:3px;white-space:nowrap}
#run-btn:hover{background:#00cc33}
@media (max-width:860px){
  #gitbar{grid-template-columns:1fr}
  #inputbar{flex-wrap:wrap}
  #current-dir{width:100%}
}
#passwarn{background:#5a1b1b;color:#ffd7d7;padding:10px 20px;font-size:13px;line-height:1.5;border-bottom:1px solid #7a2a2a}
#version-msg{margin:0 20px 10px;padding:8px 12px;font-size:13px;border:1px solid #444;background:#202020;color:#9cf;display:none}
#passwarn code{color:#fff}
</style>
</head>
<body>
<?php if (PASS_IS_DEFAULT): ?>
<div id="passwarn">PERINGATAN: sandhi masih bawaan repo. Ganti lewat environment <code>H4CK_WEB_PASS</code> atau berkas <code>.h4ck-web-pass</code> di luar folder web sebelum dipakai.</div>
<?php endif; ?>
<div id="topbar">
  <div class="left">
    <span id="dir-title"><?= h($_SESSION['cwd']) ?>$</span>
    <div id="node-info"><?= h(getPromptNodeInfo()) ?></div>
  </div>
  <a href="#" id="update-link" onclick="return false;">⟳ Update</a>
  <a href="#" id="version-link" onclick="return false;">⟳ Cek versi</a>
  <a href="?logout=1">❌ Logout</a>
</div>
<div id="version-msg"></div>

<div id="gitbar">
  <input id="git_username" type="text" placeholder="GitHub Username" value="<?= h($_SESSION['git_username'] ?? '') ?>">
  <input id="git_token" type="password" placeholder="GitHub Token" value="<?= h($_SESSION['git_token'] ?? '') ?>">
  <button id="saveGit" type="button">SAVE GIT AUTH</button>
  <button id="clearGit" type="button">CLEAR</button>
  <div id="gitStatus">Ketik: use node20, node-check, where-app, install-prod, prisma-prod, seed-prod, build-prod, deploy-first-lite, deploy-update-lite, make-serverjs, start-hint</div>
</div>

<div id="output">
  <div class="line-block"><span class="sys-text">Terminal v<?= h(H4CK_TERMINAL_VERSION) ?> | <?= date('d/m/Y H:i:s') ?> | PHP <?= h(PHP_VERSION) ?> | <?= h(get_current_user()) ?></span></div>
  <div class="line-block"><span class="sys-text"><?= h(getPromptNodeInfo()) ?> | PATH Node diinject otomatis ke shell command.</span></div>
  <div class="line-block"><span class="sys-text">Built-in: cd, pwd, node-versions, use node20, node-check, where-app, install-prod, prisma-prod, seed-prod, build-prod, deploy-first-lite, deploy-update-lite, make-serverjs, start-hint</span></div>
  <div class="line-block sys-text">──────────────────────────────────────────────────────────────</div>
</div>

<div id="inputbar">
  <span id="current-dir"><?= h($_SESSION['cwd']) ?>$</span>
  <input id="cmd" type="text" autocomplete="off" autofocus placeholder="ketik command...">
  <button id="run-btn">ENTER</button>
</div>

<script>
let cwd = <?= json_encode($_SESSION['cwd']) ?>;
const output = document.getElementById('output');
const cmdInput = document.getElementById('cmd');
const dirTitle = document.getElementById('dir-title');
const currentDir = document.getElementById('current-dir');
const gitStatus = document.getElementById('gitStatus');
const nodeInfo = document.getElementById('node-info');
let history = [], hIdx = -1;
document.addEventListener('DOMContentLoaded', function(){
  const link = document.getElementById('version-link');
  if(link) link.addEventListener('click', checkVersion);
  const updateLink = document.getElementById('update-link');
  if(updateLink) updateLink.addEventListener('click', runUpdate);
});

function scrollBottom(){ output.scrollTop = output.scrollHeight; }
function appendLine(html){
  const d = document.createElement('div');
  d.className = 'line-block';
  d.innerHTML = html;
  output.appendChild(d);
  scrollBottom();
}
function escapeHtml(s){
  return String(s)
    .replace(/&/g,'&amp;')
    .replace(/</g,'&lt;')
    .replace(/>/g,'&gt;')
    .replace(/"/g,'&quot;');
}
async function runUpdate(){
  const box = document.getElementById('version-msg');
  const link = document.getElementById('update-link');
  if(!box) return;
  box.style.display = 'block';
  box.textContent = 'Menjalankan git pull...';
  link.textContent = 'Memperbarui...';
  try{
    const res = await fetch(location.pathname, {
      method:'POST',
      headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body:'h4ck_update=1'
    });
    const text = await res.text();
    box.textContent = text;
  }catch(err){
    box.textContent = 'Gagal update: ' + err.message;
  }
  link.textContent = '⟳ Update';
}

async function checkVersion(){
  const box = document.getElementById('version-msg');
  const link = document.getElementById('version-link');
  if(!box) return;
  box.style.display = 'block';
  box.textContent = 'Mengecek versi terbaru di GitHub...';
  link.textContent = 'Mengecek...';
  try{
    const base = '<?= H4CK_TERMINAL_SOURCE ?>';
    let url = base + '?t=' + Date.now();
    let res = await fetch(url, {cache:'no-store'});
    if(!res.ok && base.includes('/main/')){
      url = base.replace('/main/', '/dev/') + '?t=' + Date.now();
      res = await fetch(url, {cache:'no-store'});
    }
    if(!res.ok) throw new Error('HTTP ' + res.status);
    const text = await res.text();
    const match = text.match(/H4CK_TERMINAL_VERSION'\s*,\s*'([^']+)'/);
    const latest = match ? match[1] : 'tidak diketahui';
    const current = '<?= H4CK_TERMINAL_VERSION ?>';
    if(latest !== current){
      box.innerHTML = 'Versi di hosting: v' + current + ' | terbaru di GitHub: v' + latest
        + '<br>Unduh berkas baru ini, lalu unggah ke hosting untuk menggantikan yang lama: '
        + '<a href="' + url + '" target="_blank">unduh terminal.php</a>'
        + '<br><span style="color:#888">Sandi tidak ikut berubah kalau dipasang lewat .htaccess (SetEnv) atau berkas .h4ck-web-pass.</span>';
    } else {
      box.textContent = 'Sudah versi terbaru: v' + current;
    }
  }catch(err){
    box.textContent = 'Gagal cek versi: ' + err.message + ' (browser kamu harus bisa diakses ke raw.githubusercontent.com)';
  }
  link.textContent = '⟳ Cek versi';
}

function updateDir(){
  dirTitle.textContent = cwd + '$';
  currentDir.textContent = cwd + '$';
}
async function runCmd(){
  const cmd = cmdInput.value.trim();
  if(!cmd) return;

  history.unshift(cmd);
  if(history.length > 100) history.pop();
  hIdx = -1;

  appendLine('<span class="prompt-line">' + escapeHtml(cwd) + '$ ' + escapeHtml(cmd) + '</span>');
  cmdInput.value = '';

  const response = await fetch(location.pathname + '?stream=1', {
    method:'POST',
    headers:{'Content-Type':'application/x-www-form-urlencoded'},
    body:'cmd=' + encodeURIComponent(cmd)
  });

  if(!response.body){
    const txt = await response.text();
    appendLine('<span class="output-text">' + escapeHtml(txt || '(no output)') + '</span>');
    return;
  }

  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let buffer = '';

  while(true){
    const {value, done} = await reader.read();
    if(done) break;

    buffer += decoder.decode(value, {stream:true});
    let parts = buffer.split('\n');
    buffer = parts.pop();

    for(const line of parts){
      const trimmed = line.replace(/\r/g, '');
      if(trimmed.startsWith('__CWD__:')){
        cwd = trimmed.replace('__CWD__:', '').trim();
        updateDir();
        appendLine('<span class="output-text">➜ ' + escapeHtml(cwd) + '</span>');
      } else if(trimmed.startsWith('__NODEINFO__:')){
        nodeInfo.textContent = 'Node: ' + trimmed.replace('__NODEINFO__:', '').trim();
        appendLine('<span class="sys-text">' + escapeHtml(nodeInfo.textContent) + '</span>');
      } else if(trimmed.startsWith('[ERROR]') || trimmed.includes('fatal:') || trimmed.includes('npm ERR!') || trimmed.includes('Error:')){
        appendLine('<span class="error-text">' + escapeHtml(trimmed) + '</span>');
      } else if(trimmed.startsWith('[INFO]') || trimmed.startsWith('[STEP]') || trimmed.startsWith('[OK]') || trimmed.startsWith('[WARNING]') || trimmed.startsWith('[TIPS]') || trimmed.startsWith('[FROM]') || trimmed.startsWith('[TO]')){
        appendLine('<span class="sys-text">' + escapeHtml(trimmed) + '</span>');
      } else {
        appendLine('<span class="output-text">' + escapeHtml(trimmed) + '</span>');
      }
    }
  }

  if(buffer.trim() !== ''){
    const trimmed = buffer.replace(/\r/g, '');
    if(trimmed.startsWith('__CWD__:')){
      cwd = trimmed.replace('__CWD__:', '').trim();
      updateDir();
      appendLine('<span class="output-text">➜ ' + escapeHtml(cwd) + '</span>');
    } else if(trimmed.startsWith('__NODEINFO__:')){
      nodeInfo.textContent = 'Node: ' + trimmed.replace('__NODEINFO__:', '').trim();
      appendLine('<span class="sys-text">' + escapeHtml(nodeInfo.textContent) + '</span>');
    } else if(trimmed.startsWith('[ERROR]') || trimmed.includes('fatal:') || trimmed.includes('npm ERR!') || trimmed.includes('Error:')){
      appendLine('<span class="error-text">' + escapeHtml(trimmed) + '</span>');
    } else if(trimmed.startsWith('[INFO]') || trimmed.startsWith('[STEP]') || trimmed.startsWith('[OK]') || trimmed.startsWith('[WARNING]') || trimmed.startsWith('[TIPS]') || trimmed.startsWith('[FROM]') || trimmed.startsWith('[TO]')){
      appendLine('<span class="sys-text">' + escapeHtml(trimmed) + '</span>');
    } else {
      appendLine('<span class="output-text">' + escapeHtml(trimmed) + '</span>');
    }
  }
}

function saveGitAuth(){
  const user = document.getElementById('git_username').value.trim();
  const token = document.getElementById('git_token').value.trim();

  fetch(location.href, {
    method:'POST',
    headers:{'Content-Type':'application/x-www-form-urlencoded'},
    body:'save_git_auth=1&git_username=' + encodeURIComponent(user) + '&git_token=' + encodeURIComponent(token)
  })
  .then(r => r.json())
  .then(res => {
    gitStatus.textContent = res.message || 'Saved.';
    appendLine('<span class="sys-text">' + escapeHtml(gitStatus.textContent) + '</span>');
  })
  .catch(e => {
    gitStatus.textContent = 'Gagal simpan Git auth: ' + e.message;
    appendLine('<span class="error-text">' + escapeHtml(gitStatus.textContent) + '</span>');
  });
}

function clearGitAuth(){
  document.getElementById('git_username').value = '';
  document.getElementById('git_token').value = '';

  fetch(location.href, {
    method:'POST',
    headers:{'Content-Type':'application/x-www-form-urlencoded'},
    body:'clear_git_auth=1'
  })
  .then(r => r.json())
  .then(res => {
    gitStatus.textContent = res.message || 'Cleared.';
    appendLine('<span class="sys-text">' + escapeHtml(gitStatus.textContent) + '</span>');
  })
  .catch(e => {
    gitStatus.textContent = 'Gagal hapus Git auth: ' + e.message;
    appendLine('<span class="error-text">' + escapeHtml(gitStatus.textContent) + '</span>');
  });
}

cmdInput.addEventListener('keydown', e => {
  if(e.key === 'Enter'){ runCmd(); return; }
  if(e.key === 'ArrowUp'){
    e.preventDefault();
    if(hIdx < history.length - 1){
      hIdx++;
      cmdInput.value = history[hIdx] || '';
    }
    return;
  }
  if(e.key === 'ArrowDown'){
    e.preventDefault();
    if(hIdx > 0){
      hIdx--;
      cmdInput.value = history[hIdx];
    } else {
      hIdx = -1;
      cmdInput.value = '';
    }
  }
});

document.getElementById('run-btn').onclick = runCmd;
document.getElementById('saveGit').onclick = saveGitAuth;
document.getElementById('clearGit').onclick = clearGitAuth;

cmdInput.focus();
scrollBottom();
</script>
</body>
</html>
