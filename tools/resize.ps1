# Resize images for the web.
# Usage: powershell -ExecutionPolicy Bypass -File tools\resize.ps1 -List list.tsv -OutDir redesign\img [-MaxSize 1400]
# list.tsv: one line per image: <source path relative to repo root><TAB><output file name>
param([string]$List, [string]$OutDir, [int]$MaxSize = 1400, [int]$Quality = 82)
Add-Type -AssemblyName System.Drawing
$repo = Resolve-Path (Join-Path $PSScriptRoot '..')
New-Item -ItemType Directory -Force $OutDir | Out-Null
$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$params = New-Object Drawing.Imaging.EncoderParameters 1
$params.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]$Quality)
foreach ($line in Get-Content -Encoding UTF8 $List) {
  if (-not $line.Trim()) { continue }
  $src, $name = $line -split "`t"
  $out = Join-Path $OutDir $name
  if (Test-Path $out) { continue }
  New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
  $img = [Drawing.Image]::FromFile((Join-Path $repo $src))
  # honour EXIF orientation
  if ($img.PropertyIdList -contains 0x0112) {
    switch ([BitConverter]::ToUInt16($img.GetPropertyItem(0x0112).Value, 0)) {
      3 { $img.RotateFlip('Rotate180FlipNone') } 6 { $img.RotateFlip('Rotate90FlipNone') } 8 { $img.RotateFlip('Rotate270FlipNone') }
    }
  }
  $scale = [Math]::Min(1.0, [double]$MaxSize / [Math]::Max($img.Width, $img.Height))
  $w = [int]($img.Width * $scale); $h = [int]($img.Height * $scale)
  $bmp = New-Object Drawing.Bitmap $w, $h
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.Clear([Drawing.Color]::White)
  $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'HighQuality'; $g.PixelOffsetMode = 'HighQuality'
  $g.DrawImage($img, 0, 0, $w, $h)
  $bmp.Save($out, $codec, $params)
  $g.Dispose(); $bmp.Dispose(); $img.Dispose()
  Write-Output "$name ${w}x$h"
}
