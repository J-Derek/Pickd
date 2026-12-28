# Makes the permanent key that signs Pickd releases. Run it once, yourself.
# It asks for a password, and refuses to replace a key that is already there.
param(
    [string]$KeyDir = "$env:USERPROFILE\pickd-signing",
    [string]$PropertiesFile = "$PSScriptRoot\..\android\key.properties",
    [SecureString]$Password
)
$ErrorActionPreference = 'Stop'
$key = Join-Path $KeyDir 'pickd-release.jks'
if ((Test-Path $key) -or (Test-Path $PropertiesFile)) {
    Write-Host "A signing key is already set up. Nothing was changed." -ForegroundColor Yellow
    exit 1
}
$keytool = @(
    "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe"
    (Get-Command keytool -ErrorAction SilentlyContinue).Source
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $keytool) { throw 'keytool was not found. Install Android Studio first.' }

function ConvertTo-Plain([SecureString]$s) { (New-Object Net.NetworkCredential('', $s)).Password }
if ($Password) {
    $plain = ConvertTo-Plain $Password
} else {
    $plain = ConvertTo-Plain (Read-Host 'Choose a password (12 or more characters)' -AsSecureString)
    if ($plain -cne (ConvertTo-Plain (Read-Host 'Type it again' -AsSecureString))) { throw 'The passwords do not match. Run it again.' }
}
if ($plain -notmatch '^[!-~]{12,}$') { throw 'Use 12 or more plain letters, numbers and symbols, without spaces.' }

New-Item -ItemType Directory -Force $KeyDir | Out-Null
$env:PICKD_KEY_PASSWORD = $plain
try {
    # keytool reports progress as errors, which must not stop the script.
    $ErrorActionPreference = 'Continue'
    & $keytool -genkeypair -keystore $key -storetype PKCS12 -alias pickd -keyalg RSA -keysize 4096 -validity 10950 -dname 'CN=Pickd' -storepass:env PICKD_KEY_PASSWORD
    $failed = $LASTEXITCODE -ne 0
    $ErrorActionPreference = 'Stop'
} finally { Remove-Item Env:PICKD_KEY_PASSWORD }
if ($failed -or -not (Test-Path $key)) { throw 'The key was not made.' }

$escaped = $plain.Replace('\', '\\')
$text = "storeFile=$($key.Replace('\', '/'))`nkeyAlias=pickd`nstorePassword=$escaped`nkeyPassword=$escaped`n"
[IO.File]::WriteAllText($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PropertiesFile), $text, [Text.Encoding]::ASCII)

Write-Host "`nDone. Your key is $key" -ForegroundColor Green
Write-Host 'Back up that file and the password in two safe places. Without both, nobody can update the app again.'
