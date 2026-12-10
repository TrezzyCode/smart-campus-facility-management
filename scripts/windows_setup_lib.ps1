# Windows PowerShell 5.1 helpers; no personal endpoints or credentials.
$script:FlutterVersion = '3.47.9'
$script:AndroidPackages = @('platform-tools','platforms;android-36','build-tools;36.0.0','ndk;28.2.13676358')
function Write-Utf8([string]$Path, [string]$Text) {
    [IO.Directory]::CreateDirectory((Split-Path $Path -Parent)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Invoke-Tool([string]$Command, [string[]]$Arguments, [switch]$Capture) {
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if ($Capture) { $output = (& $Command @Arguments 2>&1 | Out-String) }
        else { & $Command @Arguments 2>&1 | ForEach-Object {
            $line = if ($_ -is [Management.Automation.ErrorRecord]) { $_.Exception.Message } else { $_.ToString() }
            if ($line -ne 'System.Management.Automation.RemoteException') { Write-Host $line }
        } }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($code -ne 0 -and $Capture) { Write-Host $output }
    if ($code -ne 0) { throw "Tool failed (exit $code): $([IO.Path]::GetFileName($Command)). Review output and rerun START_HERE.bat." }
    if ($Capture) { return $output }
}
function Resolve-FlutterPath([string]$Candidate) {
    if (-not $Candidate) { return $null }
    $p = [Environment]::ExpandEnvironmentVariables($Candidate.Trim('"'))
    if (Test-Path -LiteralPath $p -PathType Leaf) { $p = Split-Path (Split-Path $p -Parent) -Parent }
    if (-not (Test-Path -LiteralPath (Join-Path $p 'bin\flutter.bat'))) { return $null }
    try {
        $version = Get-Content -LiteralPath (Join-Path $p 'bin\cache\flutter.version.json') -Raw | ConvertFrom-Json
        if ($version.frameworkVersion -eq $script:FlutterVersion) { return [IO.Path]::GetFullPath($p) }
    } catch {}
    return $null
}
function Find-Flutter([string]$Explicit, [string]$App, [string]$Tools, $Saved) {
    if ($Explicit) {
        $result = Resolve-FlutterPath $Explicit
        if (-not $result) { throw "Selected SDK is missing or not Flutter $script:FlutterVersion." }
        return $result
    }
    $candidates = @($Saved.flutter, (Join-Path $Tools 'flutter-3.47.9\flutter'), (Join-Path $App '.fvm\flutter_sdk'), $env:FLUTTER_ROOT)
    $properties = Join-Path $App 'android\local.properties'
    if (Test-Path -LiteralPath $properties) {
        $line = Get-Content -LiteralPath $properties | Where-Object { $_ -match '^flutter\.sdk=' } | Select-Object -First 1
        if ($line) { $candidates += $line.Substring(12).Replace('\\','\').Replace('\:',':') }
    }
    $candidates += @(Get-Command flutter.bat -All -ErrorAction SilentlyContinue | ForEach-Object { $_.Source })
    foreach ($candidate in @($candidates)) {
        if (-not $candidate) { continue }
        $p = if (Test-Path -LiteralPath $candidate -PathType Leaf) { Split-Path (Split-Path $candidate -Parent) -Parent } else { $candidate }
        $parent = Split-Path $p -Parent
        if ($parent -and (Test-Path -LiteralPath $parent)) {
            Get-ChildItem -LiteralPath $parent -Directory -Filter 'flutter*' -ErrorAction SilentlyContinue | ForEach-Object {
                $candidates += $_.FullName; $candidates += Join-Path $_.FullName 'flutter'
            }
        }
    }
    foreach ($candidate in $candidates) { $found = Resolve-FlutterPath $candidate; if ($found) { return $found } }
    return $null
}
function Find-Studio([string]$Explicit) {
    if ($Explicit -and -not (Test-Path -LiteralPath (Join-Path $Explicit 'bin\studio64.exe'))) { throw 'Selected Android Studio folder has no bin/studio64.exe.' }
    $candidates = @($Explicit,$env:STUDIO_HOME)
    foreach ($base in @($env:ProgramFiles,${env:ProgramFiles(x86)},$env:LOCALAPPDATA)) {
        if ($base) { $candidates += Join-Path $base 'Android\Android Studio'; $candidates += Join-Path $base 'Programs\Android Studio' }
    }
    foreach ($reg in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')) {
        Get-ChildItem $reg -ErrorAction SilentlyContinue | Get-ItemProperty -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like 'Android Studio*' } | ForEach-Object { $candidates += $_.InstallLocation }
    }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath (Join-Path $candidate 'bin\studio64.exe'))) { return [IO.Path]::GetFullPath($candidate) }
    }
    if ($Explicit) { throw 'Selected Android Studio folder has no bin/studio64.exe.' }
    return $null
}
function Find-Git {
    $command = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    foreach ($base in @($env:ProgramFiles,$env:LOCALAPPDATA)) {
        if (-not $base) { continue }
        foreach ($suffix in @('Git\cmd\git.exe','Programs\Git\cmd\git.exe')) {
            $file = Join-Path $base $suffix
            if (Test-Path -LiteralPath $file) { return $file }
        }
    }
    return $null
}
function Install-WinGetPackage([string]$Id) {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) { throw 'Windows App Installer (WinGet) is missing. Install/update App Installer from Microsoft Store, then rerun: https://aka.ms/getwinget' }
    Write-Host "Installing $Id using Windows Package Manager. Confirm installer/UAC/terms prompts if shown."
    Invoke-Tool $winget.Source @('install','--id',$Id,'--exact','--source','winget','--no-upgrade','--silent')
}

function Get-FlutterArchive($Manifest) {
    $release = $Manifest.releases | Where-Object { $_.version -eq $script:FlutterVersion -and $_.channel -eq 'stable' -and $_.archive -notmatch 'arm64' } | Select-Object -First 1
    if (-not $release -or $release.sha256 -notmatch '^[0-9a-fA-F]{64}$' -or $release.archive -notmatch '^stable/windows/[^/]+\.zip$') { throw 'Official Flutter manifest has no valid pinned Windows release.' }
    return @{ Url = 'https://storage.googleapis.com/flutter_infra_release/releases/' + $release.archive; Hash = $release.sha256; Algorithm = 'SHA256' }
}
function Get-AndroidToolsArchive([xml]$Manifest) {
    $complete = $Manifest.SelectSingleNode("//*[local-name()='remotePackage' and @path='cmdline-tools;22.0']/*[local-name()='archives']/*[local-name()='archive'][*[local-name()='host-os']='windows']/*[local-name()='complete']")
    if (-not $complete -or $complete.url -notmatch '^commandlinetools-win-[0-9]+_latest\.zip$') { throw 'Official Android manifest has no command-line tools 22.0 Windows package.' }
    $hash = $complete.SelectSingleNode("*[local-name()='checksum']").InnerText
    $algorithm = if ($hash -match '^[0-9a-fA-F]{40}$') { 'SHA1' } elseif ($hash -match '^[0-9a-fA-F]{64}$') { 'SHA256' } else { throw 'Android archive checksum is invalid.' }
    return @{ Url = 'https://dl.google.com/android/repository/' + $complete.url; Hash = $hash; Algorithm = $algorithm }
}
function Get-VerifiedDownload($Archive, [string]$Destination) {
    if (Test-Path -LiteralPath $Destination) {
        if ((Get-FileHash -LiteralPath $Destination -Algorithm $Archive.Algorithm).Hash -eq $Archive.Hash) { return }
    }
    if ($Archive.Url -notmatch '^https://(storage\.googleapis\.com/flutter_infra_release/releases/|dl\.google\.com/android/repository/)') { throw 'Unexpected tool download source.' }
    [IO.Directory]::CreateDirectory((Split-Path $Destination -Parent)) | Out-Null
    $part = $Destination + '.part'
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) { Invoke-Tool $curl.Source @('--fail','--location','--proto','=https','--proto-redir','=https','--retry','3','--connect-timeout','30','--output',$part,$Archive.Url) }
    else { Invoke-WebRequest -Uri $Archive.Url -OutFile $part -UseBasicParsing -TimeoutSec 1800 }
    if ((Get-FileHash -LiteralPath $part -Algorithm $Archive.Algorithm).Hash -ne $Archive.Hash) { throw 'Downloaded tool checksum did not match official metadata. Rerun to download again.' }
    Move-Item -LiteralPath $part -Destination $Destination -Force
}
function Read-BackendConfig([string]$Path) {
    try { $data = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json } catch { throw 'Backend JSON is missing or invalid. Select your own client configuration file.' }
    $uri = $null
    if (-not [Uri]::TryCreate([string]$data.SUPABASE_URL,[UriKind]::Absolute,[ref]$uri) -or $uri.Scheme -ne 'https' -or $uri.Host -match 'YOUR_PROJECT' -or [string]::IsNullOrWhiteSpace($data.SUPABASE_PUBLISHABLE_KEY) -or $data.SUPABASE_PUBLISHABLE_KEY -match '^YOUR_') { throw 'Replace backend placeholders with your own HTTPS URL and client publishable key, or select Preview mode.' }
    if ($data.SUPABASE_PUBLISHABLE_KEY -like 'sb_secret_*') { throw 'A server secret cannot be used as mobile client configuration.' }
    if ($data.SUPABASE_PUBLISHABLE_KEY -match '^eyJ[^.]+\.([^.]+)\.') {
        try {
            $payload = $Matches[1].Replace('-','+').Replace('_','/')
            $payload = $payload.PadRight($payload.Length + ((4-$payload.Length%4)%4),'=')
            if (([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json).role -eq 'service_role') { throw 'server-role' }
        } catch { throw 'The supplied client key is invalid or has a server role.' }
    }
    return $data
}
function Get-MissingAndroidPackages([string]$Sdk) {
    $markers = @{'platform-tools'='platform-tools\adb.exe';'platforms;android-36'='platforms\android-36\android.jar';'build-tools;36.0.0'='build-tools\36.0.0\aapt2.exe';'ndk;28.2.13676358'='ndk\28.2.13676358\source.properties'}
    foreach ($name in $script:AndroidPackages) { if (-not (Test-Path -LiteralPath (Join-Path $Sdk $markers[$name]))) { $name } }
}
function Set-XmlComponent([xml]$Document, [string]$Name, [string]$OuterXml) {
    $existing = $Document.project.SelectSingleNode("component[@name='$Name']")
    $replacement = $Document.ImportNode(([xml]$OuterXml).DocumentElement,$true)
    if ($existing) { [void]$Document.project.ReplaceChild($replacement,$existing) } else { [void]$Document.project.AppendChild($replacement) }
}
function Write-IdeProject([string]$App, [string]$Flutter, [bool]$Configured) {
    $idea = Join-Path $App '.idea'
    $sdk = [Security.SecurityElement]::Escape(($Flutter.Replace('\','/') + '/bin/cache/dart-sdk/lib'))
    $roots = @('async','collection','convert','core','developer','io','isolate','math','typed_data') | ForEach-Object { '<root url="file://' + $sdk + '/' + $_ + '" />' }
    Write-Utf8 (Join-Path $idea 'libraries\Dart_SDK.xml') ('<component name="libraryTable"><library name="Dart SDK"><CLASSES>' + ($roots -join '') + '</CLASSES><JAVADOC/><SOURCES/></library></component>')
    $modulesFile = Join-Path $idea 'modules.xml'
    if (-not (Test-Path -LiteralPath $modulesFile)) {
        Write-Utf8 $modulesFile '<project version="4"><component name="ProjectModuleManager"><modules><module fileurl="file://$PROJECT_DIR$/uniserve_app.iml" filepath="$PROJECT_DIR$/uniserve_app.iml" /></modules></component></project>'
        Write-Utf8 (Join-Path $App 'uniserve_app.iml') '<module type="JAVA_MODULE" version="4"><component name="NewModuleRootManager" inherit-compiler-output="true"><exclude-output/><content url="file://$MODULE_DIR$"><sourceFolder url="file://$MODULE_DIR$/lib" isTestSource="false"/><sourceFolder url="file://$MODULE_DIR$/test" isTestSource="true"/><excludeFolder url="file://$MODULE_DIR$/build"/><excludeFolder url="file://$MODULE_DIR$/.dart_tool"/><excludeFolder url="file://$MODULE_DIR$/.local"/></content><orderEntry type="sourceFolder" forTests="false"/><orderEntry type="library" name="Dart SDK" level="project"/></component></module>'
    }
    $argsXml = if ($Configured) { '<option name="additionalArgs" value="--dart-define-from-file=config/app_config.local.json" />' } else { '' }
    Write-Utf8 (Join-Path $idea 'runConfigurations\UniServe_Ready.xml') ('<component name="ProjectRunConfigurationManager"><configuration default="false" name="UniServe Ready" type="FlutterRunConfigurationType" factoryName="Flutter">' + $argsXml + '<option name="filePath" value="$PROJECT_DIR$/lib/main.dart"/><method v="2"/></configuration></component>')
    $workspace = Join-Path $idea 'workspace.xml'
    $doc = if (Test-Path -LiteralPath $workspace) { [xml](Get-Content -LiteralPath $workspace -Raw) } else { [xml]'<project version="4"/>' }
    $runManager = $doc.project.SelectSingleNode("component[@name='RunManager']")
    if (-not $runManager) { Set-XmlComponent $doc 'RunManager' '<component name="RunManager" />'; $runManager = $doc.project.SelectSingleNode("component[@name='RunManager']") }
    $runManager.SetAttribute('selected','Flutter.UniServe Ready')
    Write-Utf8 $workspace $doc.OuterXml
}
function Get-StudioProperties([string]$Profile) {
    return @(('idea.config.path='+(Join-Path $Profile 'config').Replace('\','/')),('idea.system.path='+(Join-Path $Profile 'system').Replace('\','/')),('idea.plugins.path='+(Join-Path $Profile 'plugins').Replace('\','/')),('idea.log.path='+(Join-Path $Profile 'log').Replace('\','/'))) -join "`n"
}
function Test-IdePlugin([string]$Folder) {
    return [bool](Get-ChildItem -LiteralPath $Folder -Recurse -Filter '*.jar' -ErrorAction SilentlyContinue | Select-Object -First 1)
}
function Ensure-IdePlugins([string]$Studio, [string]$Profile) {
    $target = Join-Path $Profile 'plugins'
    $info = Get-Content -LiteralPath (Join-Path $Studio 'product-info.json') -Raw | ConvertFrom-Json
    $existing = Join-Path $env:APPDATA ('Google\'+$info.dataDirectoryName+'\plugins')
    foreach ($folder in @('Dart','flutter-intellij')) {
        $destination = Join-Path $target $folder
        if (-not (Test-IdePlugin $destination) -and (Test-IdePlugin (Join-Path $existing $folder))) {
            [IO.Directory]::CreateDirectory($destination) | Out-Null
            Get-ChildItem -LiteralPath (Join-Path $existing $folder) -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $destination -Recurse -Force }
        }
    }
    if (-not (Test-IdePlugin (Join-Path $target 'Dart')) -or -not (Test-IdePlugin (Join-Path $target 'flutter-intellij'))) {
        Write-Host 'Installing Dart and Flutter into the UniServe IDE profile...'
        Invoke-Tool (Join-Path $Studio 'bin\studio.bat') @('installPlugins','Dart','io.flutter')
    }
    foreach ($folder in @('Dart','flutter-intellij')) {
        if (-not (Test-IdePlugin (Join-Path $target $folder))) { throw 'IDE plugin installation is incomplete. Close the UniServe IDE window and rerun this setup.' }
    }
}
