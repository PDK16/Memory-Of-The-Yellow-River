# 从各遗址官方网站下载遗址照片，打包进应用 rawfile（离线可用）。
# 用法：powershell -ExecutionPolicy Bypass -File scripts\fetch-site-images.ps1
# 清单：scripts\site-image-urls.json  键=遗址ID(1-35)，值=图片URL数组（来自官网，来源需同步登记 credits.json）
# 输出：entry\src\main\resources\rawfile\site_images\<siteId>_<n>.<ext>
# 说明：已存在的同名文件跳过；URL 需为官网页面确认过的真实图片地址，禁止猜测。

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root = Split-Path -Parent $PSScriptRoot
$manifestPath = Join-Path $PSScriptRoot 'site-image-urls.json'
$outDir = Join-Path $root 'entry\src\main\resources\rawfile\site_images'

if (-not (Test-Path -LiteralPath $manifestPath)) {
    Write-Host "未找到清单文件 $manifestPath" -ForegroundColor Red
    exit 1
}
if (-not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir | Out-Null
}

$manifest = Get-Content -Raw -Encoding UTF8 $manifestPath | ConvertFrom-Json
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36'
$downloaded = 0
$skipped = 0
$failed = 0

foreach ($prop in $manifest.PSObject.Properties) {
    $siteId = $prop.Name
    if ($siteId.StartsWith('_')) { continue }
    $urls = $prop.Value
    $n = 0
    foreach ($entry in $urls) {
        $url = if ($entry -is [string]) { $entry } else { $entry.url }
        $n++
        $ext = [System.IO.Path]::GetExtension(([Uri]$url).AbsolutePath)
        if ($ext -notin '.jpg', '.jpeg', '.png', '.webp') { $ext = '.jpg' }
        $fileName = "${siteId}_${n}${ext}"
        $outPath = Join-Path $outDir $fileName
        $exists = $false
        foreach ($e2 in '.jpg', '.jpeg', '.png', '.webp') {
            if (Test-Path -LiteralPath (Join-Path $outDir "${siteId}_${n}$e2")) { $exists = $true; break }
        }
        if ($exists) {
            Write-Host "跳过(已存在): $fileName"
            $skipped++
            continue
        }
        try {
            $headers = @{ 'User-Agent' = $ua; 'Referer' = "https://$( ([Uri]$url).Host )/" }
            Invoke-WebRequest -Uri $url -OutFile $outPath -Headers $headers -TimeoutSec 30 | Out-Null
            $size = (Get-Item -LiteralPath $outPath).Length
            if ($size -lt 10240) {
                Write-Host "失败(文件过小 ${size}B,疑似防盗链页): $url" -ForegroundColor Yellow
                Remove-Item -LiteralPath $outPath
                $failed++
            } else {
                Write-Host "下载: $fileName ($([math]::Round($size/1KB)) KB)"
                $downloaded++
            }
        } catch {
            Write-Host "失败: $url -> $($_.Exception.Message)" -ForegroundColor Yellow
            if (Test-Path -LiteralPath $outPath) { Remove-Item -LiteralPath $outPath }
            $failed++
        }
    }
}

Write-Host ""
Write-Host "完成: 新下载 $downloaded, 跳过 $skipped, 失败 $failed"
if ($downloaded -gt 0) {
    Write-Host "提醒: 新增照片请登记 credits.json, 并重新构建应用"
}
