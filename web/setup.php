<?php
$h4ckSetupKey = isset($_GET['k']) ? trim((string) $_GET['k']) : '';
$h4ckSetupSession = 'h4cksetup';
session_name($h4ckSetupSession);
session_start();
$h4ckWebRoot = __DIR__;
$h4ckParent = dirname(__DIR__);
$h4ckMarker = $h4ckParent . '/.h4ck-installed';
$h4ckDefaultBase = 'https://raw.githubusercontent.com/CreatorB/h4ck/main/web';

function h4ckSetupEscape(string $value): string
{
    return htmlspecialchars($value, ENT_QUOTES, 'UTF-8');
}

function h4ckSetupFail(string $message): void
{
    header('Content-Type: text/html; charset=utf-8');
    http_response_code(500);
    echo '<!DOCTYPE html><html><head><meta charset="utf-8"><title>h4ck setup</title></head><body>';
    echo '<pre style="white-space:pre-wrap;font-family:Consolas,monospace;background:#1e1e1e;color:#eee;padding:20px">';
    echo h4ckSetupEscape($message);
    echo '</pre></body></html>';
    exit;
}

function h4ckSetupFetch(string $url): ?string
{
    $context = stream_context_create(['http' => ['timeout' => 30, 'user_agent' => 'h4ck-setup']]);
    $body = @file_get_contents($url, false, $context);
    if ($body === false || $body === '') {
        return null;
    }
    return (string) $body;
}

if ($h4ckSetupKey !== '' && !isset($_SESSION['h4ck_setup_key'])) {
    $_SESSION['h4ck_setup_key'] = $h4ckSetupKey;
}
$h4ckStoredKey = isset($_SESSION['h4ck_setup_key']) ? (string) $_SESSION['h4ck_setup_key'] : '';

if (file_exists($h4ckMarker)) {
    h4ckSetupFail("h4ck sudah terpasang di server ini.\nHapus berkas setup.php dari hosting bila masih ada.");
}
if ($h4ckStoredKey === '') {
    header('Content-Type: text/html; charset=utf-8');
    echo '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">';
    echo '<title>h4ck setup</title><style>body{background:#1e1e1e;color:#eee;font-family:Consolas,monospace;padding:24px;line-height:1.6}';
    echo 'code{color:#0f0}a{color:#0f0}</style></head><body>';
    echo '<h2 style="color:#0f0">h4ck setup</h2>';
    echo '<p>Butuh kunci pemasangan. Buka halaman ini dengan kunci, contoh:</p>';
    echo '<p><code>setup.php?k=rahasia-kamu</code></p>';
    echo '<p>Kalau halaman ini muncul tanpa sengaja, hapus berkas <code>setup.php</code> dari hosting.</p>';
    echo '</body></html>';
    exit;
}

$h4ckError = '';
$h4ckDone = false;
$h4ckUrls = [];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (trim((string) ($_POST['k'] ?? '')) !== $h4ckStoredKey) {
        h4ckSetupFail('Kunci pemasangan tidak cocok.');
    }
    $h4ckPass = trim((string) ($_POST['pass'] ?? ''));
    $h4ckDavPass = trim((string) ($_POST['dav_pass'] ?? ''));
    $h4ckShare = trim((string) ($_POST['share'] ?? ''));
    $h4ckBase = trim((string) ($_POST['base'] ?? ''));
    $h4ckAllowIp = trim((string) ($_POST['allow_ip'] ?? ''));
    $h4ckConsoleName = trim((string) ($_POST['console_name'] ?? 'terminal.php'));
    $h4ckDavName = trim((string) ($_POST['dav_name'] ?? 'dav.php'));
    if ($h4ckBase === '') {
        $h4ckBase = $h4ckDefaultBase;
    }
    if ($h4ckShare === '') {
        $h4ckShare = $h4ckParent . '/share';
    }
    if ($h4ckConsoleName === '') {
        $h4ckConsoleName = 'terminal.php';
    }
    if ($h4ckDavName === '') {
        $h4ckDavName = 'dav.php';
    }
    if ($h4ckPass === '' || strlen($h4ckPass) < 6) {
        $h4ckError = 'Sandi terminal minimal 6 karakter.';
    } elseif ($h4ckDavPass === '' || strlen($h4ckDavPass) < 6) {
        $h4ckError = 'Sandi WebDAV minimal 6 karakter.';
    } elseif (strpos($h4ckShare, $h4ckWebRoot) === 0) {
        $h4ckError = 'Folder share harus berada di luar folder web.';
    } else {
        $h4ckConsole = h4ckSetupFetch($h4ckBase . '/' . rawurlencode($h4ckConsoleName));
        $h4ckDav = h4ckSetupFetch($h4ckBase . '/' . rawurlencode($h4ckDavName));
        if (($h4ckConsole === null || strpos((string) $h4ckConsole, '<?php') !== 0) && strpos($h4ckBase, '/main/') !== false) {
            $h4ckFallback = str_replace('/main/', '/dev/', $h4ckBase);
            $h4ckConsole = h4ckSetupFetch($h4ckFallback . '/' . rawurlencode($h4ckConsoleName));
            $h4ckDav = h4ckSetupFetch($h4ckFallback . '/' . rawurlencode($h4ckDavName));
        }
        if ($h4ckConsole === null || strpos($h4ckConsole, '<?php') !== 0) {
            $h4ckError = 'Gagal mengunduh ' . $h4ckConsoleName . ' dari ' . $h4ckBase . '. Periksa alamat sumbernya.';
        } elseif ($h4ckDav === null || strpos($h4ckDav, '<?php') !== 0) {
            $h4ckError = 'Gagal mengunduh ' . $h4ckDavName . ' dari ' . $h4ckBase . '. Periksa alamat sumbernya.';
        } elseif (!@mkdir($h4ckShare, 0775, true) && !is_dir($h4ckShare)) {
            $h4ckError = 'Gagal membuat folder share: ' . $h4ckShare;
        } else {
            $h4ckInstalled = true;
            if (@file_put_contents($h4ckWebRoot . '/' . $h4ckConsoleName, $h4ckConsole) === false) {
                $h4ckInstalled = false;
                $h4ckError = 'Gagal menulis ' . $h4ckConsoleName;
            }
            if ($h4ckInstalled && @file_put_contents($h4ckWebRoot . '/' . $h4ckDavName, $h4ckDav) === false) {
                $h4ckInstalled = false;
                $h4ckError = 'Gagal menulis ' . $h4ckDavName;
            }
            if ($h4ckInstalled) {
                @file_put_contents($h4ckParent . '/.h4ck-web-pass', $h4ckPass);
                @file_put_contents($h4ckParent . '/.h4ck-dav-pass', $h4ckDavPass);
                @file_put_contents($h4ckParent . '/.h4ck-dav-root', $h4ckShare);
                @chmod($h4ckParent . '/.h4ck-web-pass', 0600);
                @chmod($h4ckParent . '/.h4ck-dav-pass', 0600);
                @chmod($h4ckParent . '/.h4ck-dav-root', 0600);
                $h4ckBlock = [
                    '# BEGIN h4ck-web',
                    'Options -Indexes',
                    'SetEnv H4CK_DAV_ROOT "' . $h4ckShare . '"',
                    'SetEnv H4CK_WEB_PASS "' . $h4ckPass . '"',
                    'SetEnv H4CK_DAV_PASS "' . $h4ckDavPass . '"',
                ];
                if ($h4ckAllowIp !== '') {
                    $h4ckBlock[] = '<Files "' . $h4ckConsoleName . '">';
                    $h4ckBlock[] = '  Require ip ' . $h4ckAllowIp;
                    $h4ckBlock[] = '</Files>';
                    $h4ckBlock[] = '<Files "' . $h4ckDavName . '">';
                    $h4ckBlock[] = '  Require ip ' . $h4ckAllowIp;
                    $h4ckBlock[] = '</Files>';
                }
                $h4ckBlock[] = '# END h4ck-web';
                $h4ckHtaccess = $h4ckWebRoot . '/.htaccess';
                $h4ckExisting = '';
                if (is_readable($h4ckHtaccess)) {
                    $h4ckExisting = (string) @file_get_contents($h4ckHtaccess);
                    $h4ckExisting = preg_replace('/# BEGIN h4ck-web.*?# END h4ck-web/s', '', $h4ckExisting);
                }
                @file_put_contents($h4ckHtaccess, rtrim((string) $h4ckExisting, "\n") . "\n" . implode("\n", $h4ckBlock) . "\n");
                @file_put_contents($h4ckMarker, date('c'));
                $h4ckUrls['Terminal'] = $h4ckConsoleName;
                $h4ckUrls['WebDAV'] = $h4ckDavName;
                $h4ckUrls['Share'] = $h4ckShare;
                @unlink(__FILE__);
                $h4ckDone = true;
            }
        }
    }
}

header('Content-Type: text/html; charset=utf-8');
echo '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">';
echo '<title>h4ck setup</title><style>body{background:#1e1e1e;color:#ddd;font-family:Consolas,monospace;padding:20px;max-width:760px;margin:auto}';
echo 'h2{color:#0f0}h3{color:#0f0}input{background:#000;color:#0f0;border:1px solid #0f0;padding:10px;width:100%;font-family:inherit;margin-bottom:10px}';
echo 'label{display:block;margin-top:14px;color:#9cf}button{background:#0f0;color:#000;border:0;padding:12px 24px;font-weight:bold;font-family:inherit;cursor:pointer;margin-top:18px}';
echo 'pre{background:#111;padding:14px;overflow:auto;border:1px solid #333;color:#9cf}.err{background:#5a1b1b;padding:12px;border:1px solid #7a2a2a;color:#ffd7d7}</style></head><body>';

if ($h4ckDone) {
    echo '<h2>Selesai</h2>';
    echo '<p>Berkas sudah terpasang:</p><pre>';
    foreach ($h4ckUrls as $label => $value) {
        echo h4ckSetupEscape($label . ': ' . $value) . "\n";
    }
    echo h4ckSetupEscape('Sandi terminal: ' . $h4ckPass) . "\n";
    echo h4ckSetupEscape('Sandi WebDAV  : ' . $h4ckDavPass) . "\n";
    echo '</pre>';
    echo '<p>Alamatnya pakai nama domain hosting kamu, contoh <code>https://domain-kamu/' . h4ckSetupEscape($h4ckUrls['Terminal']) . '</code>.</p>';
    echo '<p>Berkas <code>setup.php</code> sudah dihapus. Kalau masih ada, hapus manual.</p>';
    echo '<p>Windows supaya file bisa dibuka di Excel/WPS/LibreOffice:</p>';
    echo '<pre>net use W: https://domain-kamu/' . h4ckSetupEscape($h4ckUrls['WebDAV']) . ' /user:nama sandi-dav</pre>';
    echo '<p>Setelah selesai, hapus <code>' . h4ckSetupEscape($h4ckUrls['Terminal']) . '</code> dan <code>' . h4ckSetupEscape($h4ckUrls['WebDAV']) . '</code> dari hosting.</p>';
} else {
    echo '<h2>h4ck setup</h2>';
    echo '<p>Formulir ini memasang web terminal dan folder sharing WebDAV di hosting ini.</p>';
    if ($h4ckError !== '') {
        echo '<div class="err">' . h4ckSetupEscape($h4ckError) . '</div>';
    }
    echo '<form method="post">';
    echo '<input type="hidden" name="k" value="' . h4ckSetupEscape($h4ckStoredKey) . '">';
    echo '<label>Sandi terminal (minimal 6 karakter)</label><input type="text" name="pass" autocomplete="off">';
    echo '<label>Sandi WebDAV (minimal 6 karakter, boleh sama)</label><input type="text" name="dav_pass" autocomplete="off">';
    echo '<label>Folder share (di luar folder web)</label><input type="text" name="share" value="' . h4ckSetupEscape($h4ckParent . '/share') . '">';
    echo '<label>Batasi akses ke IP (opsional, pisahkan dengan spasi)</label><input type="text" name="allow_ip" placeholder="203.0.113.7 198.51.100.0/24">';
    echo '<label>Nama berkas terminal</label><input type="text" name="console_name" value="terminal.php">';
    echo '<label>Nama berkas WebDAV</label><input type="text" name="dav_name" value="dav.php">';
    echo '<label>Sumber unduhan (biarkan kalau memakai branch main)</label><input type="text" name="base" value="' . h4ckSetupEscape($h4ckDefaultBase) . '">';
    echo '<button type="submit">PASANG</button>';
    echo '</form>';
    echo '<p style="color:#888">Kalau halaman ini terlihat di publik tanpa sengaja, hapus berkas setup.php dari hosting.</p>';
}
echo '</body></html>';
