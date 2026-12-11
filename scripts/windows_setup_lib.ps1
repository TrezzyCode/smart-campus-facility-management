# Windows PowerShell 5.1 helpers; no personal endpoints or credentials.
$script:FlutterVersion = '3.47.9'
$script:AndroidPackages = @('platform-tools','platforms;android-36','build-tools;36.0.0','ndk;28.2.13676358')
function Write-Utf8([string]$Path, [string]$Text) {
    [IO.Directory]::CreateDirectory((Split-Path $Path -Parent)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Invoke-Tool([string]$Command, [string[]]$Arguments, [switch]$Capture, [switch]$Interactive) {
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if ($Interactive) { & $Command @Arguments }
        elseif ($Capture) { $output = (& $Command @Arguments 2>&1 | ForEach-Object {
            $line=if($_ -is [Management.Automation.ErrorRecord]){$_.Exception.Message}else{$_.ToString()}
            if($line -ne 'System.Management.Automation.RemoteException'){$line}
        } | Out-String) }
        else { & $Command @Arguments 2>&1 | ForEach-Object {
            $line = if ($_ -is [Management.Automation.ErrorRecord]) { $_.Exception.Message } else { $_.ToString() }
            if ($line -ne 'System.Management.Automation.RemoteException') { Write-Host $line }
        } }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($code -ne 0 -and $Capture) { Write-Host $output }
    if ($code -ne 0) {
        $failure=[Exception]::new("Tool failed (exit $code): $([IO.Path]::GetFileName($Command)). Review output and rerun START_HERE.bat.")
        $failure.Data['ExitCode']=$code
        throw $failure
    }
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
function Get-DownloadDirectories {
    $directories=@(Join-Path $env:USERPROFILE 'Downloads')
    try {
        $known=Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -Name '{374DE290-123F-4565-9164-39C4925E467B}' -ErrorAction Stop
        if($known){$directories+=[Environment]::ExpandEnvironmentVariables($known)}
    } catch {}
    return $directories | Select-Object -Unique
}
function Find-Flutter([string]$Explicit, [string]$App, [string]$Tools, $Saved) {
    if ($Explicit) {
        $result = Resolve-FlutterPath $Explicit
        if (-not $result) { throw "Selected SDK is missing or not Flutter $script:FlutterVersion." }
        return $result
    }
    $candidates = @($Saved.flutter, (Join-Path $Tools 'flutter-3.47.9\flutter'), (Join-Path $App '.fvm\flutter_sdk'), $env:FLUTTER_ROOT)
    foreach($base in @('develop','development','dev')){$candidates+=Join-Path $env:USERPROFILE ($base+'\flutter')}
    foreach($base in @('src','dev','tools')){$candidates+=Join-Path ($env:SystemDrive+'\') ($base+'\flutter')}
    foreach($directory in @(Get-DownloadDirectories)){$candidates+=Join-Path $directory 'flutter'}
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
function Test-DownloadHash([string]$Path,$Archive) {
    return (Test-Path -LiteralPath $Path -PathType Leaf) -and ((Get-FileHash -LiteralPath $Path -Algorithm $Archive.Algorithm).Hash -ieq $Archive.Hash)
}
function Get-DownloadCurlArguments([string]$Url,[string]$Part,[long]$Offset) {
    # A slow connection is useful progress; reconnect only after a prolonged stall.
    $arguments=@('--fail','--location','--proto','=https','--proto-redir','=https','--connect-timeout','30','--speed-limit','1','--speed-time','180','--dump-header',($Part+'.headers'),'--output',$Part)
    if($Offset -gt 0){$arguments+=@('--continue-at','-')}
    return $arguments+@($Url)
}
function Get-VerifiedDownload($Archive, [string]$Destination) {
    if ($Archive.Url -notmatch '^https://(storage\.googleapis\.com/flutter_infra_release/releases/|dl\.google\.com/android/|edgedl\.me\.gvt1\.com/android/|redirector\.gvt1\.com/android/|github\.com/(git-for-windows/git|adoptium/temurin[0-9]+-binaries)/releases/download/)') { throw 'Unexpected tool download source.' }
    if ($Archive.Algorithm -notin @('SHA1','SHA256') -or $Archive.Hash -notmatch '^[a-fA-F0-9]+$' -or $Archive.Hash.Length -ne $(if($Archive.Algorithm -eq 'SHA1'){40}else{64})) { throw 'Invalid official archive checksum.' }
    if (Test-DownloadHash $Destination $Archive) { Write-Host ('Reusing verified archive: '+[IO.Path]::GetFileName($Destination)); return }
    [IO.Directory]::CreateDirectory((Split-Path $Destination -Parent)) | Out-Null
    $searchDirectories=@($script:DownloadCache)+@($script:DownloadSearchDirectories) | Where-Object {$_} | Select-Object -Unique
    if ($searchDirectories) {
        $names=@([IO.Path]::GetFileName($Destination),[Uri]::UnescapeDataString(([Uri]$Archive.Url).Segments[-1])) | Select-Object -Unique
        foreach($directory in $searchDirectories){foreach($name in $names){
            if($name -match '[/\\]' -or [IO.Path]::GetFileName($name) -ne $name){continue}
            $cached=Join-Path $directory $name
            if(Test-DownloadHash $cached $Archive){
                Write-Host ('Using verified local tool cache: '+$name)
                Copy-Item -LiteralPath $cached -Destination $Destination -Force
                return
            }
        }}
    }
    $part=$Destination+'.part'; $identityPath=$part+'.json'
    $identity=$Archive.Algorithm+':'+$Archive.Hash.ToLowerInvariant()
    if(Test-Path -LiteralPath $identityPath){
        try{$previous=Get-Content -LiteralPath $identityPath -Raw | ConvertFrom-Json}catch{$previous=$null}
        if($previous.identity -ne $identity -and (Test-Path -LiteralPath $part)){Remove-Item -LiteralPath $part -Force}
    }
    Write-Utf8 $identityPath (@{identity=$identity} | ConvertTo-Json -Compress)
    # Recover a complete file if the last run stopped before promotion.
    if(Test-DownloadHash $part $Archive){Move-Item -LiteralPath $part -Destination $Destination -Force; Remove-Item -LiteralPath $identityPath -Force; return}
    $curl=Get-Command curl.exe -ErrorAction SilentlyContinue
    if($curl){
        Write-Host 'Slow connections are allowed. Only a 3-minute transfer stall triggers a reconnect.'
        for($attempt=1;$attempt -le 4;$attempt++){
            $offset=if(Test-Path -LiteralPath $part){(Get-Item -LiteralPath $part).Length}else{0}
            Write-Host ('Downloading {0} (attempt {1}/4, saved {2:N1} MB)' -f [IO.Path]::GetFileName($Destination),$attempt,($offset/1MB))
            $arguments=Get-DownloadCurlArguments $Archive.Url $part $offset
            try {Invoke-Tool $curl.Source $arguments; break}
            catch {
                $code=$_.Exception.Data['ExitCode']
                $httpStatus=0
                if(Test-Path -LiteralPath ($part+'.headers')){
                    $statuses=[regex]::Matches((Get-Content -LiteralPath ($part+'.headers') -Raw),'(?m)^HTTP/\S+\s+(\d+)')
                    if($statuses.Count){$httpStatus=[int]$statuses[$statuses.Count-1].Groups[1].Value}
                }
                if($code -eq 33 -or ($code -eq 22 -and $httpStatus -eq 416 -and $offset -gt 0)){
                    # Range unsupported/stale offset: retry the same approved URL cleanly.
                    if(Test-Path -LiteralPath $part){Remove-Item -LiteralPath $part -Force}
                    Write-Host 'Server could not resume this archive; retrying from the beginning.'
                } elseif($code -notin @(5,6,7,18,28,35,52,55,56,92) -and -not($code -eq 22 -and $httpStatus -in @(408,429,500,502,503,504))){throw}
                if($attempt -eq 4){Write-Host ('Retries exhausted; partial download kept at: '+$part); throw}
                Write-Host 'Connection interrupted or stalled; reconnecting with saved progress.'
            }
        }
    } else {
        Write-Host 'Windows curl is unavailable; downloading without resume support.'
        Invoke-WebRequest -Uri $Archive.Url -OutFile $part -UseBasicParsing -TimeoutSec 1800
    }
    if(-not(Test-DownloadHash $part $Archive)){
        if(Test-Path -LiteralPath $part){Remove-Item -LiteralPath $part -Force}
        Remove-Item -LiteralPath $identityPath -Force
        throw 'Downloaded tool checksum did not match official metadata. The invalid file was discarded; rerun to download again.'
    }
    Move-Item -LiteralPath $part -Destination $Destination -Force
    Remove-Item -LiteralPath $identityPath -Force
    if(Test-Path -LiteralPath ($part+'.headers')){Remove-Item -LiteralPath ($part+'.headers') -Force}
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
    $markers=@{
        'platform-tools'=@('platform-tools\adb.exe','platform-tools\source.properties')
        'platforms;android-36'=@('platforms\android-36\android.jar','platforms\android-36\source.properties')
        'build-tools;36.0.0'=@('build-tools\36.0.0\aapt2.exe','build-tools\36.0.0\apksigner.bat')
        'ndk;28.2.13676358'=@('ndk\28.2.13676358\source.properties','ndk\28.2.13676358\toolchains\llvm\prebuilt\windows-x86_64\bin\clang.exe')
    }
    foreach($name in $script:AndroidPackages){
        if(@($markers[$name] | Where-Object {-not(Test-Path -LiteralPath (Join-Path $Sdk $_) -PathType Leaf)}).Count){$name}
    }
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
function Ensure-IdePlugins([string]$Studio, [string]$Profile, [switch]$Fresh) {
    $target = Join-Path $Profile 'plugins'
    $info = Get-Content -LiteralPath (Join-Path $Studio 'product-info.json') -Raw | ConvertFrom-Json
    $existing = Join-Path $env:APPDATA ('Google\'+$info.dataDirectoryName+'\plugins')
    foreach ($folder in @('Dart','flutter-intellij')) {
        $destination = Join-Path $target $folder
        if (-not $Fresh -and -not (Test-IdePlugin $destination) -and (Test-IdePlugin (Join-Path $existing $folder))) {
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

# Probe launchable JDKs instead of assuming every Studio installation has jbr/.
function Get-JdkInfo([string]$Root, [int]$Minimum=17, [int]$Maximum=25) {
    if (-not $Root) { return $null }
    if (Test-Path -LiteralPath $Root -PathType Leaf) { $Root = Split-Path (Split-Path $Root -Parent) -Parent }
    $java = Join-Path $Root 'bin\java.exe'; $release = Join-Path $Root 'release'
    if (-not (Test-Path -LiteralPath $java) -or -not (Test-Path -LiteralPath $release)) { return $null }
    $line = Get-Content -LiteralPath $release | Where-Object { $_ -match '^JAVA_VERSION=' } | Select-Object -First 1
    if ($line -notmatch 'JAVA_VERSION="(\d+)' -or [int]$Matches[1] -lt $Minimum -or [int]$Matches[1] -gt $Maximum) { return $null }
    $major = [int]$Matches[1]
    try {
        $output = Invoke-Tool $java @('-version') -Capture
        $actual=[regex]::Match($output,'(?im)(?:openjdk|java)\s+version\s+"?(\d+)')
        if(-not $actual.Success -or [int]$actual.Groups[1].Value -ne $major){return $null}
    } catch { return $null }
    return @{ Root=[IO.Path]::GetFullPath($Root); Major=$major }
}
function Find-Jdk([string]$Studio, [string]$Tools, [int]$Minimum=17, [int]$Maximum=25, [switch]$Isolated, [string]$Explicit) {
    $candidates = @($Explicit,(Join-Path $Studio 'jbr'),(Join-Path $Studio 'jre'))
    $info = Join-Path $Studio 'product-info.json'
    if (Test-Path -LiteralPath $info) {
        try {
            $product = Get-Content -LiteralPath $info -Raw | ConvertFrom-Json
            foreach ($launch in @($product.launch | Where-Object {$_.os -eq 'Windows'})) {
                if ($launch.javaExecutablePath) { $candidates += Split-Path (Split-Path (Join-Path $Studio $launch.javaExecutablePath) -Parent) -Parent }
            }
        } catch {}
    }
    $candidates += @(Get-ChildItem -LiteralPath $Tools -Directory -Filter 'jdk-*' -ErrorAction SilentlyContinue | ForEach-Object {$_.FullName})
    if (-not $Isolated) {
        $candidates += @($env:STUDIO_JDK,$env:JDK_HOME,$env:JAVA_HOME)
        $java = Get-Command java.exe -ErrorAction SilentlyContinue
        if ($java) { $candidates += $java.Source }
    }
    if ($Explicit) { $found=Get-JdkInfo $Explicit $Minimum $Maximum; if(-not $found){throw "Selected JDK is not runnable or outside Java $Minimum through $Maximum."}; return $found }
    foreach ($candidate in $candidates) { $found=Get-JdkInfo $candidate $Minimum $Maximum; if($found){return $found} }
    return $null
}
function Get-JdkArchive($Assets) {
    $asset=@($Assets | Where-Object {$_.binary.os -eq 'windows' -and $_.binary.architecture -eq 'x64' -and $_.binary.image_type -eq 'jdk'}) | Select-Object -First 1
    $package=$asset.binary.package
    if ($package.link -notmatch '^https://github\.com/adoptium/temurin[0-9]+-binaries/releases/download/.+\.zip$' -or $package.checksum -notmatch '^[a-fA-F0-9]{64}$') { throw 'Official Java manifest has no valid Windows x64 JDK.' }
    return @{Url=$package.link;Hash=$package.checksum;Algorithm='SHA256'}
}
function Install-ManagedJdk([string]$Tools,[int]$Major) {
    Write-Host "Installing a verified Java $Major runtime because no suitable Java installation was found."
    $assets=Invoke-RestMethod "https://api.adoptium.net/v3/assets/latest/$Major/hotspot?architecture=x64&image_type=jdk&os=windows&vendor=eclipse" -TimeoutSec 90
    $zip=Join-Path $Tools "downloads\jdk-$Major.zip"
    Get-VerifiedDownload (Get-JdkArchive $assets) $zip
    Expand-Archive -LiteralPath $zip -DestinationPath $Tools -Force
    $found=Get-ChildItem -LiteralPath $Tools -Directory -Filter "jdk-$Major*" | ForEach-Object {Get-JdkInfo $_.FullName $Major $Major} | Select-Object -First 1
    if(-not $found){throw 'Java archive extraction did not produce a runnable JDK.'}
    return $found
}
function Get-GitArchive($Release) {
    $asset=$Release.assets | Where-Object {$_.name -match '^MinGit-.*-64-bit\.zip$' -and $_.name -notmatch 'busybox'} | Select-Object -First 1
    if ($asset.browser_download_url -notmatch '^https://github\.com/git-for-windows/git/releases/download/[^/]+/MinGit-[^/]+\.zip$' -or $asset.digest -notmatch '^sha256:([a-fA-F0-9]{64})$') { throw 'Official Git release has no checksum-verified x64 archive.' }
    return @{Url=$asset.browser_download_url;Hash=$asset.digest.Substring(7);Algorithm='SHA256'}
}
function Install-ManagedGit([string]$Tools) {
    $release=Invoke-RestMethod 'https://api.github.com/repos/git-for-windows/git/releases/latest' -TimeoutSec 90
    $zip=Join-Path $Tools 'downloads\git.zip'; Get-VerifiedDownload (Get-GitArchive $release) $zip
    $target=Join-Path $Tools 'git'; Expand-Archive -LiteralPath $zip -DestinationPath $target -Force
    $command=Join-Path $target 'cmd\git.exe'
    if(-not(Test-Path -LiteralPath $command)){throw 'Git archive extraction is incomplete.'}
    Invoke-Tool $command @('--version')
    return $command
}
function Get-StudioArchive([string]$Html) {
    $row=[regex]::Matches($Html,'<tr\b[^>]*>[\s\S]*?</tr>') | Where-Object {$_.Value -match 'android-studio[^\s<>]+-windows\.zip'} | Select-Object -First 1
    if(-not $row){throw 'Official Studio download page has no Windows ZIP row.'}
    $name=[regex]::Match($row.Value,'android-studio[^\s<>]+-windows\.zip').Value
    $hash=[regex]::Match($row.Value,'\b[a-f0-9]{64}\b').Value
    $link=[regex]::Match($Html,'href="(https://[^\"]*/'+[regex]::Escape($name)+')"').Groups[1].Value
    if($hash.Length -ne 64 -or $link -notmatch '^https://(dl\.google\.com|edgedl\.me\.gvt1\.com|redirector\.gvt1\.com)/.+/android-studio[^/]+-windows\.zip$'){throw 'Studio download URL/checksum is invalid.'}
    return @{Url=[Net.WebUtility]::HtmlDecode($link);Hash=$hash;Algorithm='SHA256'}
}
function Install-ManagedStudio([string]$Tools,[switch]$AcceptTerms) {
    if(-not $AcceptTerms){if((Read-Host 'Review https://developer.android.com/studio/terms ; type YES to install Android Studio') -cne 'YES'){throw 'Studio terms were not accepted. No IDE was installed.'}}
    $html=(Invoke-WebRequest 'https://developer.android.com/studio' -UseBasicParsing -TimeoutSec 90).Content
    $zip=Join-Path $Tools 'downloads\studio.zip'; Get-VerifiedDownload (Get-StudioArchive $html) $zip
    $target=Join-Path $Tools 'studio'; Expand-Archive -LiteralPath $zip -DestinationPath $target -Force
    $root=Join-Path $target 'android-studio'
    if(-not(Test-Path -LiteralPath (Join-Path $root 'bin\studio64.exe'))){throw 'Studio ZIP extraction is incomplete.'}
    return $root
}

function Read-FlutterVersion([string]$Output) {
    $json=[regex]::Match($Output,'(?ms)^\s*(\{\s*"frameworkVersion".*\})\s*$')
    if(-not $json.Success){throw 'Flutter did not return valid machine version information.'}
    return $json.Groups[1].Value | ConvertFrom-Json
}
