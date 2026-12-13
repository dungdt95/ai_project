<#
.SYNOPSIS
    Chay flutter pub get, analyze, test, build --release --split-per-abi va copy ban ARM nhe sang E:\ai_project_apk.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$AppIds,

    [switch]$SkipTests
)

$ErrorActionPreference = "Stop"
$WorkspaceRoot = Split-Path -Parent $PSScriptRoot
$Registry = Get-Content (Join-Path $PSScriptRoot "apps_registry.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$LocalApkDir = $Registry.local_apk_dir

$Results = @()
$AppList = $AppIds | ForEach-Object { $_ -split ',' } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

foreach ($AppId in $AppList) {
    $Entry = $Registry.apps.$AppId
    if ($null -eq $Entry) {
        Write-Host "[SKIP] Khong tim thay $AppId" -ForegroundColor Red
        continue
    }

    $AppDir = Join-Path $WorkspaceRoot $Entry.path
    $Prefix = $Entry.apk_prefix
    $Pub = Get-Content (Join-Path $AppDir "pubspec.yaml") -Raw -Encoding UTF8
    $Ver = if ($Pub -match '(?m)^version:\s*(\d+\.\d+\.\d+)\+\d+') { $Matches[1] } else { '1.0.0' }

    Write-Host "`n================ $AppId ($Ver) ================" -ForegroundColor Cyan
    Push-Location $AppDir
    $status = "OK"
    try {
        flutter pub get
        if ($LASTEXITCODE -ne 0) { $status = "PUB_GET_FAIL"; throw "pub get failed" }

        flutter analyze --no-fatal-infos
        if ($LASTEXITCODE -ne 0) { $status = "ANALYZE_FAIL"; throw "analyze failed" }

        if (-not $SkipTests -and (Test-Path (Join-Path $AppDir "test"))) {
            flutter test
            if ($LASTEXITCODE -ne 0) { $status = "TEST_FAIL"; throw "test failed" }
        }

        flutter build apk --release --split-per-abi
        if ($LASTEXITCODE -ne 0) { $status = "BUILD_FAIL"; throw "build failed" }

        $out = Join-Path $AppDir "build\app\outputs\flutter-apk"
        $arm64 = Join-Path $out "app-arm64-v8a-release.apk"
        $armv7 = Join-Path $out "app-armeabi-v7a-release.apk"

        $dst64Dir = Join-Path $LocalApkDir "arm64-v8a"
        $dst7Dir  = Join-Path $LocalApkDir "armeabi-v7a"
        New-Item -ItemType Directory -Path $dst64Dir, $dst7Dir -Force | Out-Null

        Remove-Item (Join-Path $dst64Dir "${Prefix}_*.apk") -Force -ErrorAction SilentlyContinue
        Remove-Item (Join-Path $dst7Dir "${Prefix}_*.apk") -Force -ErrorAction SilentlyContinue

        $dst64 = Join-Path $dst64Dir "${Prefix}_${Ver}_arm64-v8a.apk"
        $dst7  = Join-Path $dst7Dir  "${Prefix}_${Ver}_armeabi-v7a.apk"
        Copy-Item $arm64 $dst64 -Force
        Copy-Item $armv7 $dst7  -Force

        $mb64 = [math]::Round((Get-Item $dst64).Length / 1MB, 1)
        $mb7  = [math]::Round((Get-Item $dst7).Length / 1MB, 1)
        Write-Host "[OK] $AppId -> arm64=${mb64}MB, armv7=${mb7}MB" -ForegroundColor Green
    } catch {
        Write-Host "[FAIL] $AppId ($status): $_" -ForegroundColor Red
    } finally {
        Pop-Location
    }

    $Results += [PSCustomObject]@{ AppId = $AppId; Version = $Ver; Status = $status }
}

Write-Host "`n================ SUMMARY ================" -ForegroundColor Yellow
$Results | Format-Table -AutoSize
$Failed = @($Results | Where-Object { $_.Status -ne "OK" })
if ($Failed.Count -gt 0) {
    exit 1
}
