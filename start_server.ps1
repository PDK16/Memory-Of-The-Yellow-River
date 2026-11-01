# ============================================================
# 黄河记忆服务器一键启动脚本
# 电脑重启后，右键"使用 PowerShell 运行"（会自动申请管理员权限）
#
# 做三件事：
#   1. 启动 MySQL80 服务
#   2. 后台启动 FastAPI 服务器 (uvicorn, 端口 8000)
#   3. 检查 cpolar 隧道，如公网地址变化则自动更新 Constants.ets
# ============================================================

# --- 自动提权（启动 MySQL 服务需要管理员）---
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell -Verb RunAs -ArgumentList "-ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

$Root = $PSScriptRoot
$ConstantsFile = "$Root\entry\src\main\ets\common\constants\Constants.ets"

# --- 1. MySQL80 ---
Write-Host ''
$mysql = Get-Service MySQL80 -ErrorAction SilentlyContinue
if ($null -eq $mysql) {
    Write-Host '[1/3] MySQL80 服务不存在！请检查 MySQL 安装' -ForegroundColor Red
} elseif ($mysql.Status -ne 'Running') {
    Write-Host '[1/3] 正在启动 MySQL80 ...' -ForegroundColor Cyan
    Start-Service MySQL80
    Write-Host '      MySQL80 已启动' -ForegroundColor Green
} else {
    Write-Host '[1/3] MySQL80 已在运行' -ForegroundColor Green
}

# --- 2. FastAPI (uvicorn) ---
$uvicornRunning = Get-CimInstance Win32_Process -Filter "Name='python.exe'" |
    Where-Object { $_.CommandLine -like '*uvicorn*main:app*' }
if ($null -eq $uvicornRunning) {
    $venvPython = "$Root\server\app\.venv\Scripts\python.exe"
    if (-not (Test-Path $venvPython)) {
        Write-Host '[2/3] 未找到虚拟环境，无法启动 FastAPI！请先执行:' -ForegroundColor Red
        Write-Host "      cd $Root\server\app" -ForegroundColor Yellow
        Write-Host '      python -m venv .venv' -ForegroundColor Yellow
        Write-Host '      .venv\Scripts\pip install -r requirements.txt' -ForegroundColor Yellow
    } else {
        Write-Host '[2/3] 正在启动 FastAPI 服务器 (端口 8000) ...' -ForegroundColor Cyan
        $outLog = "$env:TEMP\hhjy_server_out.log"
        $errLog = "$env:TEMP\hhjy_server_err.log"
        Start-Process -FilePath $venvPython `
            -ArgumentList '-m', 'uvicorn', 'main:app', '--host', '0.0.0.0', '--port', '8000' `
            -WorkingDirectory "$Root\server\app" `
            -WindowStyle Hidden `
            -RedirectStandardOutput $outLog -RedirectStandardError $errLog
        Start-Sleep -Seconds 4
        try {
            $resp = Invoke-WebRequest -Uri 'http://127.0.0.1:8000/announcements' -UseBasicParsing -TimeoutSec 5
            Write-Host "      服务器已就绪 (HTTP $($resp.StatusCode))" -ForegroundColor Green
        } catch {
            Write-Host "      服务器可能还在启动，日志: $errLog" -ForegroundColor Yellow
        }
    }
} else {
    Write-Host '[2/3] FastAPI 服务器已在运行' -ForegroundColor Green
}

# --- 3. cpolar 隧道 ---
$cpolar = Get-Service cpolar -ErrorAction SilentlyContinue
if ($null -eq $cpolar) {
    Write-Host '[3/3] cpolar 服务不存在！' -ForegroundColor Red
} else {
    if ($cpolar.Status -ne 'Running') {
        Write-Host '[3/3] 正在启动 cpolar ...' -ForegroundColor Cyan
        Start-Service cpolar
        Start-Sleep -Seconds 6
    } else {
        Write-Host '[3/3] cpolar 已在运行' -ForegroundColor Green
    }

    # 从日志提取 yellowriver 隧道当前公网地址
    $logFile = Get-ChildItem "$env:USERPROFILE\.cpolar\logs\cpolar_service.log*" |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    $yellowLine = Select-String -Path $logFile.FullName -Pattern 'yellowriver' |
        Where-Object { $_.Line -match 'http://[a-z0-9]+\.r[0-9]+\.cpolar\.top' } |
        Select-Object -Last 1
    if ($null -eq $yellowLine) {
        Write-Host '      未找到隧道地址，请打开 http://localhost:9200 查看' -ForegroundColor Yellow
    } else {
        $tunnelUrl = [regex]::Match($yellowLine.Line, 'http://[a-z0-9]+\.r[0-9]+\.cpolar\.top').Value
        Write-Host "      当前隧道地址: $tunnelUrl" -ForegroundColor Green

        # 与应用内 SERVER_BASE 比对，不一致则自动更新
        $constants = Get-Content $ConstantsFile -Raw -Encoding UTF8
        $appUrl = [regex]::Match($constants, 'http://[a-z0-9]+\.r[0-9]+\.cpolar\.top').Value
        if ($appUrl -and ($appUrl -ne $tunnelUrl)) {
            $newConstants = $constants.Replace($appUrl, $tunnelUrl)
            Set-Content -Path $ConstantsFile -Value $newConstants -Encoding UTF8
            Write-Host "      隧道地址已变化！已自动更新 Constants.ets：" -ForegroundColor Yellow
            Write-Host "        旧: $appUrl" -ForegroundColor Yellow
            Write-Host "        新: $tunnelUrl" -ForegroundColor Yellow
            Write-Host '      请重新编译安装应用: devecocli build && devecocli run' -ForegroundColor Yellow
        } elseif ($appUrl) {
            Write-Host '      应用内地址一致，无需重新编译' -ForegroundColor Green
        }
    }
}

Write-Host ''
Write-Host '完成。测试前记得：' -ForegroundColor Cyan
Write-Host '  - 启动模拟器 (DevEco Studio > Device Manager)'
Write-Host '  - 若 Constants.ets 被更新，需 devecocli build + devecocli run 重新安装'
Write-Host ''
Read-Host '按回车键退出'
