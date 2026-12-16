<#
.SYNOPSIS
    Build APK release (--split-per-abi: arm64-v8a + armeabi-v7a), copy sang E:\ai_project_apk,
    tinh SHA-256, upload len GitHub Releases va cap nhat manifest.json.

.EXAMPLE
    .\tools\release_app.cmd -AppId quanlychitieu -Bump patch -Changelog "- Sua loi dong bo"
    .\tools\release_app.cmd -AppId quanlychitieu -DryRun
    .\tools\release_app.cmd -AppId quanlychitieu -Bump minor -MinBuild 5 -Changelog "Cap nhat bat buoc"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AppId,

    [ValidateSet("none", "build", "patch", "minor", "major")]
    [string]$Bump = "none",

    [string]$Changelog = "",

    [int]$MinBuild = 0,

    [switch]$SkipTests,

    [switch]$SkipLocalCopy,

    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

function Write-Step($Message) {
    Write-Host "`n==> $Message" -ForegroundColor Cyan
}

function Fail($Message) {
    Write-Host "`n[LOI] $Message" -ForegroundColor Red
    exit 1
}

$WorkspaceRoot = Split-Path -Parent $PSScriptRoot
$RegistryPath = Join-Path $PSScriptRoot "apps_registry.json"

if (-not (Test-Path $RegistryPath)) {
    Fail "Khong tim thay $RegistryPath"
}

$Registry = Get-Content -Path $RegistryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$AppEntry = $Registry.apps.$AppId
if ($null -eq $AppEntry) {
    $ValidIds = ($Registry.apps.PSObject.Properties | Select-Object -ExpandProperty Name) -join ", "
    Fail "AppId '$AppId' khong ton tai trong apps_registry.json. Cac app hop le: $ValidIds"
}

$ReleaseRepo = $Registry.release_repo
$LocalApkDir = $Registry.local_apk_dir
$ApkPrefix = if ($AppEntry.apk_prefix) { $AppEntry.apk_prefix } else { $AppId }
$AppDir = Join-Path $WorkspaceRoot $AppEntry.path
$PubspecPath = Join-Path $AppDir "pubspec.yaml"
$KeyPropsPath = Join-Path $AppDir "android\key.properties"

if (-not (Test-Path $PubspecPath)) {
    Fail "Khong tim thay $PubspecPath"
}

Write-Step "Kiem tra dieu kien phat hanh cho '$AppId' ($($AppEntry.app_name))"

if (-not (Test-Path $KeyPropsPath)) {
    Fail "Thieu file '$KeyPropsPath'. Bat buoc ky APK bang release keystore co dinh de cai de khong mat du lieu!"
}

if (-not $DryRun) {
    $null = Get-Command gh -ErrorAction SilentlyContinue
    if (-not $?) {
        Fail "Khong tim thay GitHub CLI (gh). Hay cai dat va chay 'gh auth login'."
    }
    gh auth status *> $null
    if ($LASTEXITCODE -ne 0) {
        Fail "Chua dang nhap GitHub CLI. Hay chay 'gh auth login'."
    }
}

# Doc version hien tai tu pubspec.yaml
$PubspecContent = Get-Content -Path $PubspecPath -Raw -Encoding UTF8
$VersionRegex = '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$'
$Match = [regex]::Match($PubspecContent, $VersionRegex)
if (-not $Match.Success) {
    Fail "Khong doc duoc dong 'version: X.Y.Z+N' trong $PubspecPath"
}

$Major = [int]$Match.Groups[1].Value
$Minor = [int]$Match.Groups[2].Value
$Patch = [int]$Match.Groups[3].Value
$Build = [int]$Match.Groups[4].Value
$OldVersionStr = "$Major.$Minor.$Patch+$Build"

switch ($Bump) {
    "build" { $Build++ }
    "patch" { $Patch++; $Build++ }
    "minor" { $Minor++; $Patch = 0; $Build++ }
    "major" { $Major++; $Minor = 0; $Patch = 0; $Build++ }
    "none"  { }
}

$VersionName = "$Major.$Minor.$Patch"
$NewVersionStr = "$VersionName+$Build"

if ($Bump -ne "none") {
    Write-Step "Cap nhat version: $OldVersionStr -> $NewVersionStr"
    if (-not $DryRun) {
        $UpdatedPubspec = [regex]::Replace($PubspecContent, $VersionRegex, "version: $NewVersionStr", 1)
        [System.IO.File]::WriteAllText($PubspecPath, $UpdatedPubspec, (New-Object System.Text.UTF8Encoding $false))

        # Dong bo kAppVersion trong app_info.dart neu co
        $AppInfoPath = Join-Path $AppDir "lib\core\constants\app_info.dart"
        if (Test-Path $AppInfoPath) {
            $AppInfoContent = Get-Content -Path $AppInfoPath -Raw -Encoding UTF8
            $UpdatedAppInfo = [regex]::Replace($AppInfoContent, "(?m)^const\s+kAppVersion\s*=\s*'[^']+';", "const kAppVersion = '$VersionName';")
            if ($UpdatedAppInfo -ne $AppInfoContent) {
                [System.IO.File]::WriteAllText($AppInfoPath, $UpdatedAppInfo, (New-Object System.Text.UTF8Encoding $false))
                Write-Host "Da dong bo kAppVersion = '$VersionName' trong app_info.dart"
            }
        }
    } else {
        Write-Host "[DryRun] Se doi pubspec.yaml thanh: version: $NewVersionStr" -ForegroundColor Yellow
    }
} else {
    Write-Host "Giu nguyen version hien tai: $NewVersionStr"
}

if ($MinBuild -le 0) {
    $MinBuild = 1
}

if ([string]::IsNullOrWhiteSpace($Changelog)) {
    $Changelog = "Cap nhat phien ban $VersionName (build $Build)."
}

# Chay flutter test (tru khi bo qua)
if (-not $SkipTests) {
    Write-Step "Chay flutter test cho $AppId"
    Push-Location $AppDir
    try {
        flutter test
        if ($LASTEXITCODE -ne 0) {
            Fail "flutter test that bai. Dung phat hanh."
        }
    } finally {
        Pop-Location
    }
}

# Build APK release theo tung ABI (arm64-v8a + armeabi-v7a)
Write-Step "Build APK release (--split-per-abi) cho $AppId ($NewVersionStr)"
Push-Location $AppDir
try {
    flutter build apk --release --split-per-abi
    if ($LASTEXITCODE -ne 0) {
        Fail "flutter build apk --release --split-per-abi that bai."
    }
} finally {
    Pop-Location
}

$ApkOutputDir = Join-Path $AppDir "build\app\outputs\flutter-apk"
$Arm64Source = Join-Path $ApkOutputDir "app-arm64-v8a-release.apk"
$Armv7Source = Join-Path $ApkOutputDir "app-armeabi-v7a-release.apk"

if (-not (Test-Path $Arm64Source) -or -not (Test-Path $Armv7Source)) {
    Fail "Khong tim thay APK split-per-abi trong $ApkOutputDir"
}

# Chuan bi file APK da doi ten theo quy uoc README.md
$OutDir = Join-Path $WorkspaceRoot "build_releases\$AppId"
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$Arm64FileName = "${ApkPrefix}_${VersionName}_arm64-v8a.apk"
$Armv7FileName = "${ApkPrefix}_${VersionName}_armeabi-v7a.apk"
$Arm64Path = Join-Path $OutDir $Arm64FileName
$Armv7Path = Join-Path $OutDir $Armv7FileName

Copy-Item -Path $Arm64Source -Destination $Arm64Path -Force
Copy-Item -Path $Armv7Source -Destination $Armv7Path -Force

$Arm64Sha256 = (Get-FileHash -Path $Arm64Path -Algorithm SHA256).Hash.ToLowerInvariant()
$Arm64Size = (Get-Item $Arm64Path).Length
$Armv7Sha256 = (Get-FileHash -Path $Armv7Path -Algorithm SHA256).Hash.ToLowerInvariant()
$Armv7Size = (Get-Item $Armv7Path).Length

$TagName = "$AppId-v$VersionName-b$Build"
$Arm64Url = "https://github.com/$ReleaseRepo/releases/download/$TagName/$Arm64FileName"
$Armv7Url = "https://github.com/$ReleaseRepo/releases/download/$TagName/$Armv7FileName"
$PublishedAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

Write-Host "arm64-v8a   : $Arm64FileName ($([math]::Round($Arm64Size / 1MB, 2)) MB) | sha256=$Arm64Sha256"
Write-Host "armeabi-v7a : $Armv7FileName ($([math]::Round($Armv7Size / 1MB, 2)) MB) | sha256=$Armv7Sha256"
Write-Host "Release Tag : $TagName"

# Copy ban moi nhat sang E:\ai_project_apk (chi giu 1 ban moi nhat moi app/ABI)
if (-not $SkipLocalCopy -and -not [string]::IsNullOrWhiteSpace($LocalApkDir) -and (Test-Path $LocalApkDir)) {
    Write-Step "Copy ban moi nhat sang $LocalApkDir"
    $LocalArm64Dir = Join-Path $LocalApkDir "arm64-v8a"
    $LocalArmv7Dir = Join-Path $LocalApkDir "armeabi-v7a"
    New-Item -ItemType Directory -Path $LocalArm64Dir -Force | Out-Null
    New-Item -ItemType Directory -Path $LocalArmv7Dir -Force | Out-Null

    if (-not $DryRun) {
        Remove-Item -Path (Join-Path $LocalArm64Dir "${ApkPrefix}_*.apk") -Force -ErrorAction SilentlyContinue
        Remove-Item -Path (Join-Path $LocalArmv7Dir "${ApkPrefix}_*.apk") -Force -ErrorAction SilentlyContinue
        Copy-Item -Path $Arm64Path -Destination (Join-Path $LocalArm64Dir $Arm64FileName) -Force
        Copy-Item -Path $Armv7Path -Destination (Join-Path $LocalArmv7Dir $Armv7FileName) -Force
        Write-Host "Da luu: $(Join-Path $LocalArm64Dir $Arm64FileName)"
        Write-Host "Da luu: $(Join-Path $LocalArmv7Dir $Armv7FileName)"
    } else {
        Write-Host "[DryRun] Se copy sang $LocalArm64Dir va $LocalArmv7Dir" -ForegroundColor Yellow
    }
}

if ($DryRun) {
    Write-Step "[DryRun] Hoan tat kiem tra. Khong upload len GitHub."
    exit 0
}

# Tao GitHub Release va upload ca 2 ban ARM
Write-Step "Upload APK len GitHub Releases ($ReleaseRepo / $TagName)"
gh release create $TagName $Arm64Path $Armv7Path `
    --repo $ReleaseRepo `
    --title "$($AppEntry.app_name) v$VersionName (build $Build)" `
    --notes $Changelog

if ($LASTEXITCODE -ne 0) {
    Fail "Tao GitHub Release that bai (co the tag '$TagName' da ton tai)."
}

# Cap nhat manifest.json trong repo release
Write-Step "Cap nhat manifest.json tren $ReleaseRepo"
$TempClone = Join-Path ([System.IO.Path]::GetTempPath()) ("ai_project_releases_" + [guid]::NewGuid().ToString("N"))
try {
    gh repo clone $ReleaseRepo $TempClone -- --depth 1
    if ($LASTEXITCODE -ne 0) {
        Fail "Khong clone duoc repo $ReleaseRepo"
    }

    $ManifestFile = Join-Path $TempClone "manifest.json"
    if (Test-Path $ManifestFile) {
        $ManifestObj = Get-Content -Path $ManifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
    } else {
        $ManifestObj = [PSCustomObject]@{
            schema_version = 1
            updated_at     = $PublishedAt
            apps           = [PSCustomObject]@{}
        }
    }

    $ManifestObj.updated_at = $PublishedAt
    if ($null -eq $ManifestObj.apps) {
        $ManifestObj | Add-Member -NotePropertyName "apps" -NotePropertyValue ([PSCustomObject]@{}) -Force
    }

    $AbisObj = [PSCustomObject]@{
        "arm64-v8a" = [PSCustomObject]@{
            url        = $Arm64Url
            sha256     = $Arm64Sha256
            size_bytes = $Arm64Size
        }
        "armeabi-v7a" = [PSCustomObject]@{
            url        = $Armv7Url
            sha256     = $Armv7Sha256
            size_bytes = $Armv7Size
        }
    }

    $AppManifestEntry = [PSCustomObject]@{
        app_name         = $AppEntry.app_name
        latest_version   = $VersionName
        build_number     = $Build
        min_build_number = $MinBuild
        changelog        = $Changelog
        published_at     = $PublishedAt
        android          = [PSCustomObject]@{
            url        = $Arm64Url
            sha256     = $Arm64Sha256
            size_bytes = $Arm64Size
            abis       = $AbisObj
        }
    }

    $ManifestObj.apps | Add-Member -NotePropertyName $AppId -NotePropertyValue $AppManifestEntry -Force

    $JsonText = $ManifestObj | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($ManifestFile, ($JsonText + "`n"), (New-Object System.Text.UTF8Encoding $false))

    Push-Location $TempClone
    try {
        git add manifest.json
        git commit -m "release($AppId): v$VersionName+$Build"
        git push origin main
        if ($LASTEXITCODE -ne 0) {
            Fail "Push manifest.json len $ReleaseRepo that bai."
        }
    } finally {
        Pop-Location
    }
} finally {
    if (Test-Path $TempClone) {
        Remove-Item -Path $TempClone -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Step "PHAT HANH THANH CONG!"
Write-Host "App      : $($AppEntry.app_name) ($AppId)" -ForegroundColor Green
Write-Host "Version  : $VersionName+$Build (minBuild: $MinBuild)" -ForegroundColor Green
Write-Host "Manifest : $($Registry.manifest_url)" -ForegroundColor Green
Write-Host "Release  : https://github.com/$ReleaseRepo/releases/tag/$TagName" -ForegroundColor Green
