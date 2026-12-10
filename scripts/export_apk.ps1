[CmdletBinding()]
param(
    [string]$FlutterPath,
    [string]$ConfigPath,
    [switch]$Check,
    [switch]$NoPause,
    [switch]$NoOpen,
    [switch]$BatchLauncher,
    [ValidateSet('release', 'debug')][string]$Mode = 'release'
)

$ErrorActionPreference = 'Stop'
$testedVersion = '3.47.9'
$repoRoot = Split-Path $PSScriptRoot -Parent
$projectDir = Join-Path $repoRoot 'app'
$privateDir = Join-Path $projectDir '.local'
$settingsFile = Join-Path $privateDir 'export-settings.json'
$exitCode = 0
$pushed = $false
$logFile = $null

function Resolve-Flutter([string]$Candidate) {
    if ([string]::IsNullOrWhiteSpace($Candidate)) { return $null }
    $path = [Environment]::ExpandEnvironmentVariables($Candidate.Trim().Trim('"'))
    if (Test-Path -LiteralPath $path -PathType Container) { $path = Join-Path $path 'bin\flutter.bat' }
    if (Test-Path -LiteralPath $path -PathType Leaf) { return (Resolve-Path -LiteralPath $path).ProviderPath }
    return $null
}

function Cached-Version([string]$Command) {
    if (-not $Command) { return $null }
    $sdkRoot = Split-Path (Split-Path $Command -Parent) -Parent
    $file = Join-Path $sdkRoot 'bin\cache\flutter.version.json'
    try { return (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).frameworkVersion } catch { return $null }
}

function Run-Flutter([string[]]$Arguments) {
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & $script:flutterCommand @Arguments 2>&1 | ForEach-Object {
            $line = if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message } else { $_.ToString() }
            if ($line -ne 'System.Management.Automation.RemoteException') { $line }
        } | Tee-Object -FilePath $script:logFile -Append
        $result = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($result -ne 0) { throw "Flutter command failed (exit $result). See the build log for the original error." }
}

try {
    Write-Host 'UniServe APK Export'
    Write-Host "Project-tested Flutter SDK: $testedVersion"
    if (-not (Test-Path -LiteralPath (Join-Path $projectDir 'pubspec.yaml'))) { throw 'The app folder is missing. Keep this launcher, scripts and app together.' }
    if (-not $ConfigPath) { $ConfigPath = Join-Path $projectDir 'config\app_config.local.json' }
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        throw 'Backend configuration is missing. Copy app/config/app_config.example.json to app_config.local.json and enter your own project settings.'
    }
    $ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
    try { $config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json } catch { throw 'Backend configuration is not valid JSON.' }
    $uri = $null
    if (-not [Uri]::TryCreate([string]$config.SUPABASE_URL, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -ne 'https' -or
        $uri.Host -match 'YOUR_PROJECT' -or [string]::IsNullOrWhiteSpace([string]$config.SUPABASE_PUBLISHABLE_KEY) -or
        $config.SUPABASE_PUBLISHABLE_KEY -match '^YOUR_') { throw 'Replace the backend configuration placeholders with your own HTTPS project URL and client publishable key.' }
    if ($config.SUPABASE_PUBLISHABLE_KEY -like 'sb_secret_*') { throw 'A server secret key must never be included in a mobile APK. Use the client publishable key.' }
    if ($config.SUPABASE_PUBLISHABLE_KEY -match '^eyJ[^.]+\.([^.]+)\.') {
        try {
            $payload = $Matches[1].Replace('-', '+').Replace('_', '/')
            $payload = $payload.PadRight($payload.Length + ((4 - $payload.Length % 4) % 4), '=')
            $role = ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json).role
        } catch { throw 'The client key is malformed. Check your Supabase project settings.' }
        if ($role -eq 'service_role') { throw 'A service-role key must never be included in a mobile APK.' }
    }
    $explicit = $FlutterPath
    if (-not $explicit) { $explicit = $env:UNISERVE_FLUTTER_BAT }
    $candidates = New-Object 'System.Collections.Generic.List[string]'
    if ($explicit) {
        $flutterCommand = Resolve-Flutter $explicit
        if (-not $flutterCommand) { throw 'The explicitly selected Flutter path does not exist. Select the Flutter SDK folder or its bin/flutter.bat.' }
    } else {
        if (Test-Path -LiteralPath $settingsFile) {
            try { $candidates.Add([string](Get-Content -LiteralPath $settingsFile -Raw | ConvertFrom-Json).flutterPath) } catch {}
        }
        $candidates.Add((Join-Path $projectDir '.fvm\flutter_sdk\bin\flutter.bat'))
        $properties = Join-Path $projectDir 'android\local.properties'
        if (Test-Path -LiteralPath $properties) {
            $line = Get-Content -LiteralPath $properties | Where-Object { $_ -match '^flutter\.sdk=' } | Select-Object -First 1
            if ($line) { $candidates.Add(($line.Substring('flutter.sdk='.Length).Replace('\\', '\').Replace('\:', ':'))) }
        }
        if ($env:FLUTTER_ROOT) { $candidates.Add($env:FLUTTER_ROOT) }
        Get-Command flutter.bat -CommandType Application -All -ErrorAction SilentlyContinue | ForEach-Object { $candidates.Add($_.Source) }
        # Search only sibling Flutter installations next to already known SDKs.
        # No username, drive or developer-machine SDK path is embedded here.
        $known = @($candidates.ToArray())
        foreach ($candidate in $known) {
            $resolved = Resolve-Flutter $candidate
            if (-not $resolved) { continue }
            $parent = Split-Path (Split-Path (Split-Path $resolved -Parent) -Parent) -Parent
            if (-not $parent) { continue }
            Get-ChildItem -LiteralPath $parent -Directory -Filter 'flutter*' -ErrorAction SilentlyContinue | ForEach-Object {
                $candidates.Add((Join-Path $_.FullName 'bin\flutter.bat'))
                $candidates.Add((Join-Path $_.FullName 'flutter\bin\flutter.bat'))
            }
        }
        $flutterCommand = $null
        $seen = @{}
        foreach ($candidate in $candidates) {
            $resolved = Resolve-Flutter $candidate
            if (-not $resolved -or $seen.ContainsKey($resolved)) { continue }
            $seen[$resolved] = $true
            if ((Cached-Version $resolved) -eq $testedVersion) { $flutterCommand = $resolved; break }
        }
        if (-not $flutterCommand) {
            if ($NoPause -or $Check) { throw "Flutter $testedVersion was not found. Install that version, then use -FlutterPath SDK_FOLDER or UNISERVE_FLUTTER_BAT. A newer PATH SDK is not automatically compatible with this project's Android plugins." }
            $picked = Read-Host "Enter the Flutter $testedVersion SDK folder (or bin/flutter.bat)"
            $flutterCommand = Resolve-Flutter $picked
            if (-not $flutterCommand) { throw 'Flutter was not found at the selected location.' }
        }
    }
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $versionText = (& $flutterCommand --version --machine 2>&1 | Out-String)
        $versionExit = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($versionExit -ne 0) { throw 'Flutter could not start. Open a terminal and check the selected SDK installation.' }
    try { $version = $versionText.Substring($versionText.IndexOf('{')) | ConvertFrom-Json } catch { throw 'Flutter did not return valid version information.' }
    if ($version.frameworkVersion -ne $testedVersion) {
        throw "Selected Flutter $($version.frameworkVersion); this project currently exports with Flutter $testedVersion. Choose the tested SDK using -FlutterPath. No Gradle validation checks have been bypassed."
    }
    Write-Host "Flutter: $($version.frameworkVersion) / Dart $($version.dartSdkVersion)"
    Write-Host "SDK: $flutterCommand"
    Write-Host 'Backend configuration: valid (values are not printed).'
    if ($Check) { Write-Host 'Preflight passed. No packages or APK were built.' } else {
        $logDir = Join-Path $privateDir 'export-logs'
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        $logFile = Join-Path $logDir ('export-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
        @{ flutterPath = $flutterCommand } | ConvertTo-Json | Set-Content -LiteralPath $settingsFile -Encoding UTF8
        if (-not $env:GRADLE_USER_HOME -and $env:LOCALAPPDATA) { $env:GRADLE_USER_HOME = Join-Path $env:LOCALAPPDATA 'UniServe\gradle' }
        Push-Location -LiteralPath $projectDir; $pushed = $true
        Write-Host '[1/2] Restoring locked dependencies...'
        Run-Flutter -Arguments @('pub', 'get', '--enforce-lockfile')
        Write-Host "[2/2] Building $Mode APK..."
        Run-Flutter -Arguments @('build', 'apk', "--$Mode", "--dart-define-from-file=$ConfigPath")
        $apk = Join-Path $projectDir "build\app\outputs\flutter-apk\app-$Mode.apk"
        if (-not (Test-Path -LiteralPath $apk -PathType Leaf)) { throw 'The build returned without the expected APK.' }
        Write-Host "APK export completed: $apk"
        Write-Host "Build log: $logFile"
        if (-not $NoOpen -and -not $NoPause) { Start-Process explorer.exe -ArgumentList @('/select,', ('"' + $apk + '"')) }
    }
} catch {
    Write-Host ''
    Write-Host ('[ERROR] ' + $_.Exception.Message) -ForegroundColor Red
    if ($logFile) { Write-Host "Build log: $logFile" }
    $exitCode = 1
} finally {
    if ($pushed) { Pop-Location }
    if (-not $NoPause -and -not $BatchLauncher) { [void](Read-Host 'Press Enter to close') }
}
exit $exitCode
