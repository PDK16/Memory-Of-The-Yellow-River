param(
  [string]$TestClass = "",
  [string]$Device = "127.0.0.1:5555"
)

$ErrorActionPreference = "Stop"
$SdkHome = "D:\DevEco Studio\sdk"
$Hvigorw = "D:\DevEco Studio\tools\hvigor\bin\hvigorw.bat"
$Hdc = Join-Path $SdkHome "default\openharmony\toolchains\hdc.exe"
$HapMain = "D:\MemoryOfTheYellowRiver\entry\build\default\outputs\default\entry-default-signed.hap"
$Hap = "D:\MemoryOfTheYellowRiver\entry\build\default\outputs\ohosTest\entry-ohosTest-signed.hap"
$Bundle = "com.example.memoryoftheyellowriver"

$env:DEVECO_SDK_HOME = $SdkHome

Write-Host "[1/3] Building HAPs (main + ohosTest)..." -ForegroundColor Cyan
& $Hvigorw assembleHap 2>&1 | Out-Null
& $Hvigorw --mode module -p module=entry@ohosTest assembleHap 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host "BUILD FAILED" -ForegroundColor Red; exit 1 }
if (-not ((Test-Path $HapMain) -and (Test-Path $Hap))) { Write-Host "HAP not found" -ForegroundColor Red; exit 1 }

Write-Host "[2/3] Installing to $Device..." -ForegroundColor Cyan
& $Hdc -t $Device install -r $HapMain | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host "INSTALL MAIN FAILED" -ForegroundColor Red; exit 1 }
& $Hdc -t $Device install -r $Hap | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host "INSTALL TEST FAILED" -ForegroundColor Red; exit 1 }

Write-Host "[3/3] Running tests..." -ForegroundColor Cyan
$cmd = "aa test -b $Bundle -m entry_test -s unittest /ets/testrunner/OpenHarmonyTestRunner -s timeout 15000"
if ($TestClass -ne "") { $cmd += " -s class $TestClass" }
$raw = & $Hdc -t $Device shell $cmd 2>&1 | Out-String
Write-Output $raw

if ($raw -match "Tests run: (\d+), Failure: (\d+), Error: (\d+), Pass: (\d+)") {
  $pass = [int]$Matches[4]; $fail = [int]$Matches[2] + [int]$Matches[3]
  if ($fail -eq 0 -and $pass -gt 0) {
    Write-Host "RESULT: PASS ($pass tests)" -ForegroundColor Green; exit 0
  } else {
    Write-Host "RESULT: FAIL (pass=$pass fail=$fail)" -ForegroundColor Red; exit 1
  }
} else {
  Write-Host "RESULT: NO TEST OUTPUT (check device/build)" -ForegroundColor Red; exit 1
}
