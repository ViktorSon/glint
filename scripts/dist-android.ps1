param(
    [string]$Abi = "",
    [string]$Keystore = $env:RUNE_ANDROID_KEYSTORE,
    [string]$KeyAlias = $(if ($env:RUNE_ANDROID_KEY_ALIAS) { $env:RUNE_ANDROID_KEY_ALIAS } else { "glint" }),
    [string]$StorePass = $env:RUNE_ANDROID_STORE_PASS,
    [string]$KeyPass = $env:RUNE_ANDROID_KEY_PASS,
    [switch]$CreateKeystore
)

$ErrorActionPreference = "Stop"

function Read-Password([string]$Prompt) {
    while ($true) {
        $sec = Read-Host "$Prompt (hidden while typing, min 6 chars)" -AsSecureString
        $plain = [System.Net.NetworkCredential]::new("", $sec).Password
        if ($plain.Length -ge 6) {
            return $plain
        }
        Write-Warning "Password must be at least 6 characters."
    }
}

if (-not $Keystore) {
    $Keystore = Join-Path (Resolve-Path (Join-Path $PSScriptRoot "..")).Path "glint-release.jks"
}

if ($CreateKeystore) {
    if (Test-Path $Keystore) {
        Write-Error "Keystore already exists at $Keystore. Remove it first if you want to recreate it."
    }
    if (-not $StorePass -or $StorePass.Length -lt 6) {
        $StorePass = Read-Password "Enter new keystore password"
    }
    Write-Host "Creating release keystore at $Keystore (alias: $KeyAlias)..."
    & keytool -genkeypair -v `
        -keystore $Keystore `
        -alias $KeyAlias `
        -keyalg RSA `
        -keysize 2048 `
        -validity 10000 `
        -storepass $StorePass `
        -keypass $StorePass `
        -dname "CN=Glint,O=Glint,C=RU"
    if ($LASTEXITCODE -ne 0) {
        throw "keytool failed with exit code $LASTEXITCODE"
    }
    Write-Host "Keystore created. Back it up safely and never commit it to git!" -ForegroundColor Yellow
}

$argsList = @("android", "build", "--manifest-path", ".\crates\glint\Cargo.toml", "--release")
if ($Abi) {
    $argsList += @("--abi", $Abi)
}

if (Test-Path $Keystore) {
    if (-not $StorePass) {
        $StorePass = Read-Password "Enter keystore password for $Keystore"
    }
    $env:RUNE_ANDROID_KEYSTORE = (Resolve-Path $Keystore).Path
    $env:RUNE_ANDROID_KEY_ALIAS = $KeyAlias
    $env:RUNE_ANDROID_STORE_PASS = $StorePass
    $env:RUNE_ANDROID_KEY_PASS = $(if ($KeyPass) { $KeyPass } else { $StorePass })
    Write-Host "Building signed release APK using $Keystore (alias: $KeyAlias)..."
} else {
    Write-Warning "Keystore not found at $Keystore - building with debug keystore. Pass -CreateKeystore to generate a release key."
}

& rune @argsList
if ($LASTEXITCODE -ne 0) {
    throw "rune android build failed with exit code $LASTEXITCODE"
}

$filter = if ($Abi) { "glint-$Abi.apk" } else { "*.apk" }
$apks = Get-ChildItem -Path (Join-Path $PSScriptRoot "..\target") -Recurse -Filter $filter -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending
if ($apks) {
    $latest = $apks[0]
    $mb = [Math]::Round($latest.Length / 1MB, 2)
    Write-Host ""
    Write-Host "Built signed APK: $($latest.FullName) ($mb MB)" -ForegroundColor Green
}
