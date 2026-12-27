$ErrorActionPreference = "Continue"
$env:DEVECO_SDK_HOME = "D:\harmony\DevEcoStudio\sdk"
$env:JAVA_HOME = "D:\harmony\DevEcoStudio\jbr"
$env:PATH = "D:\harmony\DevEcoStudio\tools\node;D:\harmony\DevEcoStudio\tools\ohpm\bin;D:\harmony\DevEcoStudio\tools\hvigor\bin;D:\harmony\DevEcoStudio\sdk\default\openharmony\toolchains;" + $env:PATH

Set-Location "D:\harmony\ClipLink"
Copy-Item "build-profile.ci.json5" "build-profile.json5" -Force

Write-Host "[1/2] Building unsigned HAP..." -ForegroundColor Cyan
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug -p requiredDeviceType=default --no-daemon
if ($LASTEXITCODE -ne 0) {
  throw "hvigorw build failed with exit code $LASTEXITCODE"
}

$unsignedHap = "entry\build\default\outputs\default\entry-default-unsigned.hap"
if (-not (Test-Path $unsignedHap)) {
  throw "Unsigned HAP not found at $unsignedHap"
}

New-Item -ItemType Directory -Force -Path "dist" | Out-Null
$outHap = "dist\syncharmony-unsigned.hap"
Copy-Item $unsignedHap $outHap -Force

Write-Host "[2/2] Done! Output: D:\harmony\ClipLink\$outHap" -ForegroundColor Green
Get-Item $outHap | Select-Object FullName, Length, LastWriteTime | Format-Table -AutoSize
