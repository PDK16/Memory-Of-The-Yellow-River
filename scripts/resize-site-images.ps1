# 将 site_images 目录下的照片统一压缩：最大宽 800px、JPEG 质量 82、扩展名统一 .jpg。
# 用法：powershell -ExecutionPolicy Bypass -File scripts\resize-site-images.ps1
# 规则：
#   - 已处理过的站点（1/5/12 的 .jpg）跳过；这些站点若出现重复下载的 .png/.jpeg 直接删除
#   - 宽度 < 500px 的图视为缩略图，删除（详情页会退回占位卡或剩余照片）
#   - 输出文件名保持 <siteId>_<n>.jpg

param([string]$OnlyPrefix = '')

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$dir = Join-Path (Split-Path -Parent $PSScriptRoot) 'entry\src\main\resources\rawfile\site_images'
$codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$ep = New-Object System.Drawing.Imaging.EncoderParameters 1
$ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality, [long]82)

foreach ($f in @(Get-ChildItem -LiteralPath $dir -File | Sort-Object Name)) {
  if (-not (Test-Path -LiteralPath $f.FullName)) { continue }
  if ($OnlyPrefix -and ($f.BaseName -notmatch "^($OnlyPrefix)_")) { continue }
  $isDone = ($f.BaseName -match '^(1|5|12)_') -and ($f.Extension -eq '.jpg')
  if ($isDone) {
    $dup = Join-Path $dir ($f.BaseName + '.png')
    if (Test-Path -LiteralPath $dup) { Remove-Item -LiteralPath $dup; Write-Host "删除重复下载: $(Split-Path -Leaf $dup)" }
    continue
  }
  try {
    $img = [System.Drawing.Image]::FromFile($f.FullName)
  } catch {
    Write-Host "无法解析(删除): $($f.Name)" -ForegroundColor Yellow
    if (Test-Path -LiteralPath $f.FullName) { Remove-Item -LiteralPath $f.FullName }
    continue
  }
  $w = $img.Width; $h = $img.Height
  if ($w -lt 400) {
    $img.Dispose(); Remove-Item -LiteralPath $f.FullName
    Write-Host "删除(过小 ${w}x${h}): $($f.Name)" -ForegroundColor Yellow
    continue
  }
  $targetW = [Math]::Min(800, $w)
  $targetH = [int][Math]::Round($h * $targetW / $w)
  $bmp = New-Object System.Drawing.Bitmap $targetW, $targetH
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.DrawImage($img, (New-Object System.Drawing.Rectangle 0, 0, $targetW, $targetH))
  $g.Dispose()
  $img.Dispose()
  $newName = [IO.Path]::ChangeExtension($f.Name, '.jpg')
  $newPath = Join-Path $dir $newName
  $bmp.Save($newPath, $codec, $ep)
  $bmp.Dispose()
  if ($newName -ne $f.Name) { Remove-Item -LiteralPath $f.FullName }
  Write-Host ("{0}: {1}x{2} -> {3}x{4} ({5} KB)" -f $newName, $w, $h, $targetW, $targetH, [math]::Round((Get-Item -LiteralPath $newPath).Length / 1KB))
}

$total = (Get-ChildItem -LiteralPath $dir -File | Measure-Object Length -Sum).Sum
Write-Host ""
Write-Host ("共 {0} 张, 合计 {1} MB" -f (Get-ChildItem -LiteralPath $dir -File).Count, [math]::Round($total / 1MB, 2))
