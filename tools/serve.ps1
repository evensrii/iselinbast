# Local preview of a site folder (default docs/), served the way GitHub Pages serves it.
# Usage:  powershell -ExecutionPolicy Bypass -File tools\serve.ps1 [-Root redesign] [-Port 8001]   then open http://localhost:8000
param([int]$Port = 8000, [string]$Root = "docs")

$root = (Resolve-Path (Join-Path (Join-Path $PSScriptRoot "..") $Root)).Path
$types = @{
  '.html'='text/html; charset=utf-8'; '.css'='text/css'; '.js'='application/javascript'
  '.json'='application/json'; '.xml'='application/xml'; '.svg'='image/svg+xml'
  '.jpg'='image/jpeg'; '.jpeg'='image/jpeg'; '.png'='image/png'; '.gif'='image/gif'
  '.webp'='image/webp'; '.ico'='image/x-icon'; '.woff2'='font/woff2'; '.woff'='font/woff'
  '.mp4'='video/mp4'; '.pdf'='application/pdf'; '.txt'='text/plain'
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Serving $root at http://localhost:$Port  (Ctrl+C to stop)"

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $res = $ctx.Response
  try {
    $rel = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath).TrimStart('/') -replace '/', '\'
    $path = Join-Path $root $rel
    # Same lookup order as GitHub Pages: exact file, then name.html, then folder/index.html
    $candidates = @($path, "$path.html", (Join-Path $path 'index.html'))
    $file = $candidates | Where-Object { (Test-Path -LiteralPath $_ -PathType Leaf) -and
      ([IO.Path]::GetFullPath($_)).StartsWith($root) } | Select-Object -First 1
    if ($file) {
      $ext = [IO.Path]::GetExtension($file).ToLower()
      $res.ContentType = if ($types[$ext]) { $types[$ext] } else { 'application/octet-stream' }
      $bytes = [IO.File]::ReadAllBytes($file)
    } else {
      $res.StatusCode = 404
      $bytes = [Text.Encoding]::UTF8.GetBytes('404 Not Found')
    }
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
  } catch {
    $res.StatusCode = 500
  } finally {
    $res.Close()
  }
}
