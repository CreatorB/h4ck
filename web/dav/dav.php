<?php
$h4ckDavDefaultPass = 'GANTI-SANDI-INI';
$h4ckDavPass = $_SERVER['H4CK_DAV_PASS'] ?? getenv('H4CK_DAV_PASS');
if ($h4ckDavPass === false || $h4ckDavPass === '') {
    $h4ckDavPassFile = dirname(__DIR__) . '/.h4ck-dav-pass';
    if (is_readable($h4ckDavPassFile)) {
        $h4ckDavPass = trim((string) file_get_contents($h4ckDavPassFile));
    }
}
if ($h4ckDavPass === false || $h4ckDavPass === '') {
    $h4ckDavPass = $h4ckDavDefaultPass;
}
$h4ckDavPassUnset = ($h4ckDavPass === 'GANTI-SANDI-INI');
$h4ckDavRootEnv = $_SERVER['H4CK_DAV_ROOT'] ?? getenv('H4CK_DAV_ROOT');
if ($h4ckDavRootEnv === false || $h4ckDavRootEnv === '') {
    $h4ckDavRootFile = dirname(__DIR__) . '/.h4ck-dav-root';
    if (is_readable($h4ckDavRootFile)) {
        $h4ckDavRootEnv = trim((string) file_get_contents($h4ckDavRootFile));
    }
}
if ($h4ckDavRootEnv === false || $h4ckDavRootEnv === '') {
    $h4ckDavRoot = dirname(__DIR__) . '/share';
} else {
    $h4ckDavRoot = rtrim(str_replace('\\', '/', $h4ckDavRootEnv), '/');
}
if (!is_dir($h4ckDavRoot)) {
    @mkdir($h4ckDavRoot, 0775, true);
}
if (!is_dir($h4ckDavRoot)) {
    error_log('h4ck dav: folder share belum ada');
    header('Content-Type: text/plain; charset=utf-8');
    http_response_code(500);
    echo "500 Folder share belum ada. Periksa H4CK_DAV_ROOT atau berkas .h4ck-dav-root.\n";
    exit;
}
$h4ckDavDocRoot = str_replace('\\', '/', (string) ($_SERVER['DOCUMENT_ROOT'] ?? ''));
$h4ckDavRealRoot = realpath($h4ckDavRoot);
if ($h4ckDavDocRoot !== '' && $h4ckDavRealRoot !== false) {
    $h4ckDavRealDoc = rtrim(str_replace('\\', '/', (string) realpath($h4ckDavDocRoot)), '/');
    if ($h4ckDavRealDoc !== '' && strpos(str_replace('\\', '/', $h4ckDavRealRoot), $h4ckDavRealDoc . '/') === 0) {
        error_log('h4ck dav: folder share berada di dalam document root');
        header('Content-Type: text/plain; charset=utf-8');
        http_response_code(500);
        echo "500 Folder share berada di dalam document root. Pindahkan ke luar folder web.\n";
        exit;
    }
}

$h4ckDavMethod = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
$h4ckDavScript = str_replace('\\', '/', (string) ($_SERVER['SCRIPT_NAME'] ?? '/dav.php'));
$h4ckDavUri = (string) ($_SERVER['REQUEST_URI'] ?? '/');
$h4ckDavPath = $h4ckDavUri;
if ($h4ckDavScript !== '' && strpos($h4ckDavPath, $h4ckDavScript) === 0) {
    $h4ckDavPath = substr($h4ckDavPath, strlen($h4ckDavScript));
}
$h4ckDavQueryPos = strpos($h4ckDavPath, '?');
if ($h4ckDavQueryPos !== false) {
    $h4ckDavPath = substr($h4ckDavPath, 0, $h4ckDavQueryPos);
}

function h4ckDavEscape(string $value): string
{
    return htmlspecialchars($value, ENT_QUOTES | ENT_XML1, 'UTF-8');
}

function h4ckDavFail(int $code, string $message): void
{
    header('Content-Type: text/plain; charset=utf-8');
    http_response_code($code);
    echo $code . ' ' . $message . "\n";
    exit;
}

function h4ckDavAuthenticate(string $expected, bool $unset): void
{
    if ($unset) {
        error_log('h4ck dav: sandi belum diatur, permintaan ditolak');
        header('Content-Type: text/plain; charset=utf-8');
        header('Warning: 199 h4ck "Sandi WebDAV belum diatur"');
        http_response_code(500);
        echo "500 Sandi WebDAV belum diatur. Isi berkas .h4ck-dav-pass di luar folder web, atau set H4CK_DAV_PASS.\n";
        exit;
    }
    $header = '';
    if (isset($_SERVER['HTTP_AUTHORIZATION'])) {
        $header = (string) $_SERVER['HTTP_AUTHORIZATION'];
    } elseif (isset($_SERVER['REDIRECT_HTTP_AUTHORIZATION'])) {
        $header = (string) $_SERVER['REDIRECT_HTTP_AUTHORIZATION'];
    } elseif (function_exists('getallheaders')) {
        $headers = getallheaders();
        foreach ($headers as $key => $value) {
            if (strcasecmp((string) $key, 'Authorization') === 0) {
                $header = (string) $value;
            }
        }
    }
    if (stripos($header, 'basic ') === 0) {
        $decoded = base64_decode(trim(substr($header, 6)), true);
        if ($decoded !== false) {
            $split = strpos($decoded, ':');
            if ($split !== false) {
                $password = substr($decoded, $split + 1);
                if (hash_equals($expected, $password)) {
                    return;
                }
            }
        }
    }
    header('WWW-Authenticate: Basic realm="h4ck-share", charset="UTF-8"');
    h4ckDavFail(401, 'Unauthorized');
}

function h4ckDavResolve(string $root, string $uriPath): ?array
{
    $decoded = rawurldecode($uriPath);
    $decoded = str_replace('\\', '/', $decoded);
    $segments = [];
    foreach (explode('/', $decoded) as $segment) {
        if ($segment === '' || $segment === '.') {
            continue;
        }
        if ($segment === '..') {
            return null;
        }
        if (strpos($segment, "\0") !== false) {
            return null;
        }
        $segments[] = $segment;
    }
    $path = rtrim(str_replace('\\', '/', $root), '/');
    foreach ($segments as $segment) {
        $path .= '/' . $segment;
    }
    return [$path, $segments];
}

function h4ckDavInside(string $root, string $path): bool
{
    $realRoot = realpath($root);
    if ($realRoot === false) {
        return false;
    }
    $realRoot = rtrim(str_replace('\\', '/', $realRoot), '/');
    $real = realpath($path);
    if ($real === false) {
        $parent = realpath(dirname($path));
        if ($parent === false) {
            return false;
        }
        $real = $parent . '/' . basename($path);
    }
    $real = rtrim(str_replace('\\', '/', $real), '/');
    if ($real === $realRoot) {
        return true;
    }
    return strpos($real, $realRoot . '/') === 0;
}

function h4ckDavContentType(string $path): string
{
    $map = [
        'php' => 'application/x-httpd-php',
        'html' => 'text/html; charset=utf-8',
        'htm' => 'text/html; charset=utf-8',
        'txt' => 'text/plain; charset=utf-8',
        'md' => 'text/markdown; charset=utf-8',
        'csv' => 'text/csv; charset=utf-8',
        'json' => 'application/json',
        'xml' => 'application/xml',
        'pdf' => 'application/pdf',
        'zip' => 'application/zip',
        'doc' => 'application/msword',
        'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xls' => 'application/vnd.ms-excel',
        'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'ppt' => 'application/vnd.ms-powerpoint',
        'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'png' => 'image/png',
        'jpg' => 'image/jpeg',
        'jpeg' => 'image/jpeg',
        'gif' => 'image/gif',
        'svg' => 'image/svg+xml',
        'webp' => 'image/webp',
        'mp4' => 'video/mp4',
        'mp3' => 'audio/mpeg',
    ];
    $ext = strtolower((string) pathinfo($path, PATHINFO_EXTENSION));
    if (isset($map[$ext])) {
        return $map[$ext];
    }
    if (function_exists('finfo_open')) {
        $finfo = finfo_open(FILEINFO_MIME_TYPE);
        if ($finfo !== false) {
            $type = finfo_file($finfo, $path);
            finfo_close($finfo);
            if ($type) {
                return (string) $type;
            }
        }
    }
    return 'application/octet-stream';
}

function h4ckDavEtag(string $path): string
{
    $mtime = @filemtime($path);
    $size = @filesize($path);
    return '"' . md5($path . '|' . (int) $mtime . '|' . (int) $size) . '"';
}

function h4ckDavHref(array $segments): string
{
    global $h4ckDavScript;
    $href = '/' . implode('/', array_map('rawurlencode', $segments));
    $href = rtrim($href, '/');
    $prefix = rtrim((string) $h4ckDavScript, '/');
    if ($href === '') {
        return $prefix . '/';
    }
    return $prefix . $href;
}

function h4ckDavCollection(string $path, array $segments): string
{
    $entries = @scandir($path);
    if ($entries === false) {
        return '';
    }
    sort($entries);
    $xml = '';
    foreach ($entries as $entry) {
        if ($entry === '.' || $entry === '..' || $entry[0] === '.') {
            continue;
        }
        $child = $path . '/' . $entry;
        $childSegments = $segments;
        $childSegments[] = $entry;
        $xml .= h4ckDavResponse($child, $childSegments, is_dir($child));
    }
    return $xml;
}

function h4ckDavResponse(string $path, array $segments, bool $isDir): string
{
    $props = '<D:displayname>' . h4ckDavEscape($isDir ? basename($path) : basename($path)) . '</D:displayname>';
    if ($isDir) {
        $props .= '<D:resourcetype><D:collection/></D:resourcetype>';
        $props .= '<D:getlastmodified>' . gmdate('D, d M Y H:i:s', (int) @filemtime($path)) . ' GMT</D:getlastmodified>';
    } else {
        $props .= '<D:resourcetype/>';
        $props .= '<D:getcontentlength>' . (string) @filesize($path) . '</D:getcontentlength>';
        $props .= '<D:getcontenttype>' . h4ckDavEscape(h4ckDavContentType($path)) . '</D:getcontenttype>';
        $props .= '<D:getlastmodified>' . gmdate('D, d M Y H:i:s', (int) @filemtime($path)) . ' GMT</D:getlastmodified>';
        $props .= '<D:creationdate>' . gmdate('Y-m-d\TH:i:s\Z', (int) @filectime($path)) . '</D:creationdate>';
        $props .= '<D:getetag>' . h4ckDavEtag($path) . '</D:getetag>';
    }
    $props .= '<D:supportedlock><D:lockentry><D:lockscope><D:exclusive/></D:lockscope><D:locktype><D:write/></D:locktype></D:lockentry></D:supportedlock>';
    $props .= '<D:displaytype>' . ($isDir ? 'http://desktopfolder.com/' : '') . '</D:displaytype>';
    return '<D:response>'
        . '<D:href>' . h4ckDavEscape(h4ckDavHref($segments)) . '</D:href>'
        . '<D:propstat><D:prop>' . $props . '</D:prop>'
        . '<D:status>HTTP/1.1 200 OK</D:status></D:propstat>'
        . '</D:response>';
}

function h4ckDavListing(string $path, array $segments): string
{
    $entries = @scandir($path);
    if ($entries === false) {
        h4ckDavFail(403, 'Forbidden');
    }
    sort($entries);
    $rows = '';
    foreach ($entries as $entry) {
        if ($entry === '.' || $entry === '..' || $entry[0] === '.') {
            continue;
        }
        $child = $path . '/' . $entry;
        $href = h4ckDavHref(array_merge($segments, [$entry]));
        $rows .= '<tr><td><a href="' . h4ckDavEscape($href) . '">' . h4ckDavEscape($entry) . '</a></td>'
            . '<td>' . (is_dir($child) ? 'folder' : (string) @filesize($child)) . '</td>'
            . '<td>' . gmdate('Y-m-d H:i:s', (int) @filemtime($child)) . ' GMT</td></tr>';
    }
    $title = h4ckDavEscape(implode('/', $segments));
    return '<!DOCTYPE html><html><head><meta charset="utf-8">'
        . '<meta name="viewport" content="width=device-width,initial-scale=1">'
        . '<title>h4ck share</title><style>'
        . 'body{background:#1e1e1e;color:#ccc;font-family:Consolas,monospace;padding:16px}'
        . 'a{color:#0f0}h1{font-size:16px}table{border-collapse:collapse;width:100%}'
        . 'td,th{border:1px solid #333;padding:6px 8px;text-align:left;font-size:13px}'
        . '</style></head><body><h1>' . ($title === '' ? 'h4ck share' : $title) . '</h1>'
        . '<table><tr><th>Nama</th><th>Ukuran</th><th>Diubah</th></tr>' . $rows . '</table></body></html>';
}

h4ckDavAuthenticate($h4ckDavPass, $h4ckDavPassUnset);

header('DAV: 1,2');
header('MS-Author-Via: DAV');
header('Accept-Ranges: bytes');

$resolved = h4ckDavResolve($h4ckDavRoot, $h4ckDavPath);
if ($resolved === null) {
    h4ckDavFail(403, 'Forbidden');
}
list($h4ckDavTarget, $h4ckDavSegments) = $resolved;
if (!h4ckDavInside($h4ckDavRoot, $h4ckDavTarget)) {
    h4ckDavFail(403, 'Forbidden');
}

switch ($h4ckDavMethod) {
    case 'OPTIONS':
        header('Allow: OPTIONS, GET, HEAD, POST, PUT, DELETE, PROPFIND, PROPPATCH, MKCOL, COPY, MOVE, LOCK, UNLOCK');
        header('Content-Length: 0');
        http_response_code(200);
        exit;

    case 'PROPFIND':
        $depth = strtolower((string) ($_SERVER['HTTP_DEPTH'] ?? '1'));
        if ($depth === 'infinity') {
            $depth = '1';
        }
        if (!file_exists($h4ckDavTarget)) {
            h4ckDavFail(404, 'Not Found');
        }
        $isCollection = is_dir($h4ckDavTarget);
        $body = '<D:multistatus xmlns:D="DAV:">';
        $body .= h4ckDavResponse($h4ckDavTarget, $h4ckDavSegments, $isCollection);
        if ($depth === '1' && $isCollection) {
            $body .= h4ckDavCollection($h4ckDavTarget, $h4ckDavSegments);
        }
        $body .= '</D:multistatus>';
        header('Content-Type: application/xml; charset="utf-8"');
        header('Content-Length: ' . strlen($body));
        http_response_code(207);
        echo $body;
        exit;

    case 'GET':
    case 'HEAD':
        if (is_dir($h4ckDavTarget)) {
            header('Content-Type: text/html; charset=utf-8');
            $html = h4ckDavListing($h4ckDavTarget, $h4ckDavSegments);
            header('Content-Length: ' . strlen($html));
            http_response_code(200);
            if ($h4ckDavMethod === 'GET') {
                echo $html;
            }
            exit;
        }
        if (!is_file($h4ckDavTarget)) {
            h4ckDavFail(404, 'Not Found');
        }
        $size = (int) filesize($h4ckDavTarget);
        $start = 0;
        $end = $size - 1;
        $status = 200;
        $range = (string) ($_SERVER['HTTP_RANGE'] ?? '');
        if ($range !== '' && preg_match('/bytes=(\d*)-(\d*)/', $range, $matches)) {
            $from = $matches[1] === '' ? '' : (int) $matches[1];
            $to = $matches[2] === '' ? '' : (int) $matches[2];
            if ($from === '' && $to !== '') {
                $start = max(0, $size - (int) $to);
                $end = $size - 1;
            } elseif ($from !== '') {
                $start = (int) $from;
                $end = $to === '' ? $size - 1 : min((int) $to, $size - 1);
            }
            if ($start > $end || $start >= $size) {
                header('Content-Range: bytes */' . $size);
                h4ckDavFail(416, 'Requested Range Not Satisfiable');
            }
            $status = 206;
        }
        $length = $end - $start + 1;
        header('Content-Type: ' . h4ckDavContentType($h4ckDavTarget));
        header('Content-Length: ' . $length);
        header('ETag: ' . h4ckDavEtag($h4ckDavTarget));
        header('Last-Modified: ' . gmdate('D, d M Y H:i:s', (int) filemtime($h4ckDavTarget)) . ' GMT');
        if ($status === 206) {
            header('Content-Range: bytes ' . $start . '-' . $end . '/' . $size);
        }
        http_response_code($status);
        if ($h4ckDavMethod === 'HEAD') {
            exit;
        }
        $handle = fopen($h4ckDavTarget, 'rb');
        if ($handle === false) {
            h4ckDavFail(500, 'Cannot read file');
        }
        fseek($handle, $start);
        $remaining = $length;
        while ($remaining > 0 && !feof($handle)) {
            $chunk = fread($handle, (int) min(262144, $remaining));
            if ($chunk === false) {
                break;
            }
            echo $chunk;
            $remaining -= strlen($chunk);
            flush();
        }
        fclose($handle);
        exit;

    case 'PUT':
        if (is_dir($h4ckDavTarget)) {
            h4ckDavFail(405, 'Cannot write to a collection');
        }
        $parent = dirname($h4ckDavTarget);
        if (!is_dir($parent)) {
            h4ckDavFail(409, 'Conflict: parent collection missing');
        }
        if (!h4ckDavInside($h4ckDavRoot, $parent)) {
            h4ckDavFail(403, 'Forbidden');
        }
        $h4ckDavExisted = file_exists($h4ckDavTarget);
        $input = fopen('php://input', 'rb');
        if ($input === false) {
            h4ckDavFail(500, 'Cannot read request body');
        }
        $temp = $h4ckDavTarget . '.h4ckpart' . bin2hex(random_bytes(4));
        $out = fopen($temp, 'wb');
        if ($out === false) {
            fclose($input);
            h4ckDavFail(500, 'Cannot write file');
        }
        while (!feof($input)) {
            $chunk = fread($input, 262144);
            if ($chunk === false) {
                break;
            }
            fwrite($out, $chunk);
        }
        fclose($input);
        fclose($out);
        if (!@rename($temp, $h4ckDavTarget)) {
            @unlink($temp);
            h4ckDavFail(500, 'Cannot store file');
        }
        $existed = $h4ckDavExisted;
        header('ETag: ' . h4ckDavEtag($h4ckDavTarget));
        http_response_code($existed ? 204 : 201);
        exit;

    case 'DELETE':
        if (!file_exists($h4ckDavTarget)) {
            h4ckDavFail(404, 'Not Found');
        }
        if (is_dir($h4ckDavTarget)) {
            $items = @scandir($h4ckDavTarget);
            if (is_array($items) && count($items) > 2) {
                h4ckDavFail(409, 'Conflict: collection not empty');
            }
            if (!@rmdir($h4ckDavTarget)) {
                h4ckDavFail(500, 'Cannot remove collection');
            }
        } elseif (!@unlink($h4ckDavTarget)) {
            h4ckDavFail(500, 'Cannot remove file');
        }
        http_response_code(204);
        exit;

    case 'MKCOL':
        if (file_exists($h4ckDavTarget)) {
            h4ckDavFail(405, 'Already exists');
        }
        $h4ckDavBody = '';
        $h4ckDavStream = fopen('php://input', 'rb');
        if ($h4ckDavStream !== false) {
            $h4ckDavBody = (string) fread($h4ckDavStream, 4097);
            fclose($h4ckDavStream);
        }
        if (strlen($h4ckDavBody) > 4096) {
            h4ckDavFail(413, 'Payload Too Large');
        }
        if (trim($h4ckDavBody) !== '') {
            h4ckDavFail(415, 'Unsupported Media Type');
        }
        if (!@mkdir($h4ckDavTarget, 0775)) {
            h4ckDavFail(409, 'Conflict');
        }
        http_response_code(201);
        exit;

    case 'COPY':
    case 'MOVE':
        $destination = (string) ($_SERVER['HTTP_DESTINATION'] ?? '');
        if ($destination === '') {
            h4ckDavFail(400, 'Bad Request: Destination missing');
        }
        $destPath = parse_url($destination, PHP_URL_PATH);
        if (!is_string($destPath) || $destPath === '') {
            h4ckDavFail(400, 'Bad Request: Destination invalid');
        }
        if (strpos($destPath, $h4ckDavScript) === 0) {
            $destPath = substr($destPath, strlen($h4ckDavScript));
        }
        $destResolved = h4ckDavResolve($h4ckDavRoot, $destPath);
        if ($destResolved === null) {
            h4ckDavFail(403, 'Forbidden');
        }
        list($destTarget) = $destResolved;
        if (!h4ckDavInside($h4ckDavRoot, $destTarget)) {
            h4ckDavFail(403, 'Forbidden');
        }
        if (!file_exists($h4ckDavTarget)) {
            h4ckDavFail(404, 'Not Found');
        }
        $overwrite = strtoupper((string) ($_SERVER['HTTP_OVERWRITE'] ?? 'T')) !== 'F';
        if (file_exists($destTarget)) {
            if (!$overwrite) {
                h4ckDavFail(412, 'Precondition Failed');
            }
            if (is_dir($destTarget)) {
                $items = @scandir($destTarget);
                if (is_array($items) && count($items) > 2) {
                    h4ckDavFail(409, 'Conflict: destination not empty');
                }
                @rmdir($destTarget);
            } else {
                @unlink($destTarget);
            }
        }
        if (!@copy($h4ckDavTarget, $destTarget) && $h4ckDavMethod === 'COPY') {
            h4ckDavFail(500, 'Cannot copy');
        }
        if ($h4ckDavMethod === 'MOVE') {
            if (!@rename($h4ckDavTarget, $destTarget)) {
                h4ckDavFail(500, 'Cannot move');
            }
        }
        http_response_code(201);
        exit;

    case 'LOCK':
        $token = 'opaquelocktoken:' . bin2hex(random_bytes(16));
        $body = '<?xml version="1.0" encoding="utf-8"?>'
            . '<D:prop xmlns:D="DAV:"><D:lockdiscovery><D:activelock>'
            . '<D:locktype><D:write/></D:locktype>'
            . '<D:lockscope><D:exclusive/></D:lockscope>'
            . '<D:depth>infinity</D:depth>'
            . '<D:timeout>Second-3600</D:timeout>'
            . '<D:locktoken><D:href>' . $token . '</D:href></D:locktoken>'
            . '<D:lockroot><D:href>' . h4ckDavEscape(h4ckDavHref($h4ckDavSegments)) . '</D:href></D:lockroot>'
            . '</D:activelock></D:lockdiscovery></D:prop>';
        header('Content-Type: application/xml; charset="utf-8"');
        header('Lock-Token: <' . $token . '>');
        header('Content-Length: ' . strlen($body));
        http_response_code(200);
        echo $body;
        exit;

    case 'UNLOCK':
        header('Content-Length: 0');
        http_response_code(204);
        exit;

    case 'PROPPATCH':
        h4ckDavFail(403, 'Forbidden');
        break;

    default:
        h4ckDavFail(405, 'Method Not Allowed');
}

h4ckDavFail(405, 'Method Not Allowed');
