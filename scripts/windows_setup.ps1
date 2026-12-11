[CmdletBinding()]
param(
    [switch]$Check, [switch]$Preview, [switch]$WithEmulator,
    [switch]$NoOpen, [switch]$NoPause, [switch]$Isolated, [switch]$AcceptStudioTerms,
    [string]$ConfigPath, [string]$FlutterPath, [string]$StudioPath,
    [string]$AndroidSdkPath, [string]$ToolsRoot, [string]$JdkPath, [string]$DownloadCache
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# Load OS-bundled modules before an isolated user profile changes discovery paths.
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Archive\Microsoft.PowerShell.Archive.psd1') -ErrorAction Stop
. (Join-Path $PSScriptRoot 'windows_setup_lib.ps1')
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = Split-Path $PSScriptRoot -Parent
$app = Join-Path $repo 'app'
$script:DownloadCache=if($DownloadCache){[IO.Path]::GetFullPath($DownloadCache)}else{Join-Path $repo 'tool-cache'}
$script:DownloadSearchDirectories=if($Isolated){@()}else{@(Get-DownloadDirectories)}
$local = Join-Path $app '.local\setup'
$statePath = Join-Path $local 'state.json'
$saved = @{}
if (Test-Path -LiteralPath $statePath) { try { $saved = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json } catch {} }
$exitCode = 0; $transcript = $false; $pushed = $false
try {
    if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { throw 'This installer supports Windows 10/11 x64. Use the manual guide on other architectures.' }
    if (-not (Test-Path -LiteralPath (Join-Path $app 'pubspec.lock'))) { throw 'Extract the entire GitHub ZIP first, keeping START_HERE.bat, scripts and app together.' }
    if (-not $ToolsRoot) {
        $ToolsRoot = if ($Isolated) { Join-Path $env:LOCALAPPDATA 'UniServe\isolated' } elseif ($saved.tools) { $saved.tools } else { Join-Path $env:LOCALAPPDATA 'UniServe\dev' }
        if (-not $saved.tools -and $ToolsRoot -match '[^\x00-\x7F]|\s') { $ToolsRoot = Join-Path ($env:SystemDrive+'\') 'UniServeTools' }
    }
    $ToolsRoot = [IO.Path]::GetFullPath($ToolsRoot)
    if ($Isolated) {
        $isolatedUser=Join-Path $ToolsRoot 'user'
        $env:USERPROFILE=$isolatedUser
        $env:APPDATA=Join-Path $isolatedUser 'AppData\Roaming'
        $env:LOCALAPPDATA=Join-Path $isolatedUser 'AppData\Local'
        $env:PUB_CACHE=Join-Path $ToolsRoot 'pub-cache'
        $env:GRADLE_USER_HOME=Join-Path $ToolsRoot 'gradle'
        # Deprecated parent-folder overrides conflict with ANDROID_USER_HOME.
        $env:ANDROID_PREFS_ROOT=$null
        $env:ANDROID_SDK_HOME=$null
        $env:ANDROID_USER_HOME=Join-Path $isolatedUser '.android'
        $env:ANDROID_AVD_HOME=Join-Path $env:ANDROID_USER_HOME 'avd'
        $env:JAVA_TOOL_OPTIONS='-Duser.home="'+$isolatedUser+'"'
        if(-not $AndroidSdkPath){$AndroidSdkPath=Join-Path $ToolsRoot 'android-sdk'}
        $flutter=Resolve-FlutterPath (Join-Path $ToolsRoot 'flutter-3.47.9\flutter')
        $studio=if(Test-Path (Join-Path $ToolsRoot 'studio\android-studio\bin\studio64.exe')){Join-Path $ToolsRoot 'studio\android-studio'}else{$null}
        $git=if(Test-Path (Join-Path $ToolsRoot 'git\cmd\git.exe')){Join-Path $ToolsRoot 'git\cmd\git.exe'}else{$null}
    } else {
        if (-not $AndroidSdkPath) { $AndroidSdkPath = if ($saved.android) { $saved.android } elseif ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { Join-Path $env:LOCALAPPDATA 'Android\sdk' } }
        $flutter = Find-Flutter $FlutterPath $app $ToolsRoot $saved
        $studio = Find-Studio $(if ($StudioPath) { $StudioPath } else { $saved.studio })
        $git = if(Test-Path (Join-Path $ToolsRoot 'git\cmd\git.exe')){Join-Path $ToolsRoot 'git\cmd\git.exe'}else{Find-Git}
        if(-not $studio -and (Test-Path (Join-Path $ToolsRoot 'studio\android-studio\bin\studio64.exe'))){$studio=Join-Path $ToolsRoot 'studio\android-studio'}
    }
    $AndroidSdkPath = [IO.Path]::GetFullPath($AndroidSdkPath)
    Write-Host 'UniServe - prepare and open in Android Studio'
    if ($Check) {
        Write-Host "Git: $git"; Write-Host "Flutter 3.47.9: $flutter"; Write-Host "Android Studio: $studio"; Write-Host "Android SDK: $AndroidSdkPath"
        $checkJdk=if($studio){Find-Jdk $studio $ToolsRoot 17 25 -Isolated:$Isolated -Explicit $JdkPath}else{$null}
        Write-Host ('Runnable build JDK: '+$checkJdk.Root)
        $checkInfo=if($studio -and (Test-Path (Join-Path $studio 'product-info.json'))){Get-Content (Join-Path $studio 'product-info.json') -Raw | ConvertFrom-Json}else{$null}
        $checkMin=if($checkInfo.minRequiredJavaVersion){[int]$checkInfo.minRequiredJavaVersion}else{17}
        $checkIdeJdk=if($studio){Find-Jdk $studio $ToolsRoot $checkMin 99 -Isolated:$Isolated}else{$null}
        Write-Host ('Runnable IDE JDK: '+$checkIdeJdk.Root)
        $missing = @(Get-MissingAndroidPackages $AndroidSdkPath)
        Write-Host ('Missing Android packages: '+($missing -join ', '))
        if ($ConfigPath) { [void](Read-BackendConfig $ConfigPath) }
        Write-Host 'Read-only check complete. No downloads, installs, config writes or IDE launch performed.'
        if (-not $git -or -not $flutter -or -not $studio -or -not $checkJdk -or -not $checkIdeJdk -or $missing.Count) { $exitCode = 2 }
    } else {
        [IO.Directory]::CreateDirectory($local) | Out-Null
        $log = Join-Path $local ('setup-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.log')
        Start-Transcript -LiteralPath $log | Out-Null; $transcript = $true
        Write-Host 'Missing tools will be installed. Downloads may take a while; installers and licenses may require confirmation.'
        $configTarget = Join-Path $app 'config\app_config.local.json'
        if (-not $Preview -and -not $ConfigPath -and -not (Test-Path -LiteralPath $configTarget)) {
            $choice = Read-Host 'Press Enter for UI preview, or type I to import your own backend JSON'
            if ($choice -ieq 'I') {
                Add-Type -AssemblyName System.Windows.Forms
                $picker = [Windows.Forms.OpenFileDialog]::new(); $picker.Filter = 'Client configuration (*.json)|*.json'
                if ($picker.ShowDialog() -ne 'OK') { throw 'Import cancelled. Rerun and press Enter for preview.' }
                $ConfigPath = $picker.FileName; $picker.Dispose()
            } else { $Preview = $true }
        }
        if ($ConfigPath) {
            [void](Read-BackendConfig $ConfigPath)
            [IO.Directory]::CreateDirectory((Split-Path $configTarget -Parent)) | Out-Null
            if ([IO.Path]::GetFullPath($ConfigPath) -ne $configTarget) {
                if (Test-Path -LiteralPath $configTarget) { Copy-Item -LiteralPath $configTarget -Destination (Join-Path $local 'config.previous.json') -Force }
                Copy-Item -LiteralPath $ConfigPath -Destination $configTarget -Force
            }
        }
        $configured = -not $Preview -and (Test-Path -LiteralPath $configTarget)
        if ($configured) { [void](Read-BackendConfig $configTarget) }
        if($Isolated){foreach($directory in @($env:USERPROFILE,$env:APPDATA,$env:LOCALAPPDATA,$env:ANDROID_USER_HOME,$env:ANDROID_AVD_HOME)){[IO.Directory]::CreateDirectory($directory)|Out-Null}}
        if (-not $git) { $git=Install-ManagedGit $ToolsRoot } else { Write-Host ('Reusing installed Git: '+$git) }
        $env:PATH = (Split-Path $git -Parent)+';'+$env:PATH
        if (-not $studio) { $studio=Install-ManagedStudio $ToolsRoot -AcceptTerms:$AcceptStudioTerms }
        if(-not (Test-Path -LiteralPath (Join-Path $studio 'product-info.json'))){
            Write-Host 'Detected IDE is incomplete/too old; preparing a separate complete Studio installation.'
            $studio=Install-ManagedStudio $ToolsRoot -AcceptTerms:$AcceptStudioTerms
        }
        Write-Host "Android Studio selected: $studio"
        $info=Get-Content -LiteralPath (Join-Path $studio 'product-info.json') -Raw | ConvertFrom-Json
        $ideMinimum=if($info.minRequiredJavaVersion){[int]$info.minRequiredJavaVersion}else{17}
        $buildJava=Find-Jdk $studio $ToolsRoot 17 25 -Isolated:$Isolated -Explicit $JdkPath
        if(-not $buildJava){$buildJava=Install-ManagedJdk $ToolsRoot 25}
        $ideJava=Find-Jdk $studio $ToolsRoot $ideMinimum 99 -Isolated:$Isolated
        if(-not $ideJava){$ideJava=Install-ManagedJdk $ToolsRoot ([Math]::Max(21,$ideMinimum))}
        $jdk=$buildJava.Root
        Write-Host "Build Java: $jdk (Java $($buildJava.Major))"
        Write-Host "IDE Java: $($ideJava.Root) (Java $($ideJava.Major))"
        $env:STUDIO_JDK=$ideJava.Root
        $env:JAVA_HOME=$jdk; $env:ANDROID_HOME=$AndroidSdkPath; $env:ANDROID_SDK_ROOT=$AndroidSdkPath
        if ($flutter) { Write-Host ('Reusing Flutter '+$script:FlutterVersion+': '+$flutter) }
        if (-not $flutter) {
            if ($ToolsRoot -match '[^\x00-\x7F]|\s') { throw 'Flutter needs an ASCII SDK folder without spaces. Rerun with -ToolsRoot C:\UniServeTools (or another writable folder).' }
            [IO.Directory]::CreateDirectory($ToolsRoot) | Out-Null
            $manifest = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json' -TimeoutSec 90
            $zip = Join-Path $ToolsRoot 'downloads\flutter-3.47.9.zip'
            Get-VerifiedDownload (Get-FlutterArchive $manifest) $zip
            $destination = Join-Path $ToolsRoot 'flutter-3.47.9'
            Expand-Archive -LiteralPath $zip -DestinationPath $destination -Force
            $flutter = Resolve-FlutterPath (Join-Path $destination 'flutter')
            if (-not $flutter) { throw 'Flutter extraction is incomplete. Check antivirus quarantine and rerun.' }
        }
        $flutterCommand = Join-Path $flutter 'bin\flutter.bat'
        $env:PATH = (Join-Path $flutter 'bin')+';'+(Join-Path $AndroidSdkPath 'platform-tools')+';'+$env:PATH
        $versionText = Invoke-Tool $flutterCommand @('--suppress-analytics','--version','--machine') -Capture
        $version = Read-FlutterVersion $versionText
        if ($version.frameworkVersion -ne $script:FlutterVersion) { throw 'Flutter version mismatch. The project requires exactly 3.47.9.' }
        if ($configured) {
            Write-Host 'Checking imported Supabase project connection (no credentials are printed)...'
            $dartCommand=Join-Path $flutter 'bin\cache\dart-sdk\bin\dart.exe'
            Invoke-Tool $dartCommand @((Join-Path $app 'tools\verify_supabase_connection.dart'),$configTarget)
        }
        $userSettings = Join-Path $env:USERPROFILE '.flutter_settings'
        $settingsBackup = Join-Path $local 'flutter-settings.previous.json'
        if ((Test-Path -LiteralPath $userSettings) -and -not (Test-Path -LiteralPath $settingsBackup)) { Copy-Item -LiteralPath $userSettings -Destination $settingsBackup }
        Invoke-Tool $flutterCommand @('--suppress-analytics','config','--android-sdk',$AndroidSdkPath,'--jdk-dir',$jdk,'--android-studio-dir',$studio)
        $sdkManager = Join-Path $AndroidSdkPath 'cmdline-tools\latest\bin\sdkmanager.bat'
        if (-not (Test-Path -LiteralPath $sdkManager)) {
            [IO.Directory]::CreateDirectory($ToolsRoot) | Out-Null
            $manifest = [xml](Invoke-WebRequest 'https://dl.google.com/android/repository/repository2-1.xml' -UseBasicParsing -TimeoutSec 90).Content
            $zip = Join-Path $ToolsRoot 'downloads\android-cli-22.zip'
            Get-VerifiedDownload (Get-AndroidToolsArchive $manifest) $zip
            $stage = Join-Path $ToolsRoot ('android-cli-'+[Guid]::NewGuid().ToString('N'))
            Expand-Archive -LiteralPath $zip -DestinationPath $stage
            $target = Join-Path $AndroidSdkPath 'cmdline-tools\latest'
            [IO.Directory]::CreateDirectory($target) | Out-Null
            Get-ChildItem -LiteralPath (Join-Path $stage 'cmdline-tools') -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force }
        }
        $missing = @(Get-MissingAndroidPackages $AndroidSdkPath)
        if ($missing.Count) {
            Write-Host ('Installing missing Android packages: '+($missing -join ', '))
            Write-Host 'Review licenses for the required Android packages below and answer prompts yourself.'
            Invoke-Tool $sdkManager (@(('--sdk_root='+$AndroidSdkPath),'--install') + $missing) -Interactive
        } else { Write-Host 'Required Android SDK packages are present; skipping SDK downloads.' }
        if (@(Get-MissingAndroidPackages $AndroidSdkPath).Count) { throw 'Some Android packages are still missing. Check license/download output and rerun.' }
        $info = Get-Content -LiteralPath (Join-Path $studio 'product-info.json') -Raw | ConvertFrom-Json
        $profile = Join-Path $ToolsRoot ('ide\'+$info.dataDirectoryName)
        $properties = Join-Path $local 'studio.properties'
        Write-Utf8 $properties (Get-StudioProperties $profile)
        $env:STUDIO_PROPERTIES = $properties
        Ensure-IdePlugins $studio $profile -Fresh:$Isolated
        Write-IdeProject $app $flutter $configured
        $sdkProp = $AndroidSdkPath.Replace('\','\\').Replace(':','\:')
        $flutterProp = $flutter.Replace('\','\\').Replace(':','\:')
        $localProperties = Join-Path $app 'android\local.properties'
        $lines = if (Test-Path -LiteralPath $localProperties) { @(Get-Content -LiteralPath $localProperties | Where-Object { $_ -notmatch '^(sdk\.dir|flutter\.sdk)=' }) } else { @() }
        Write-Utf8 $localProperties (($lines + @(('sdk.dir='+$sdkProp),('flutter.sdk='+$flutterProp))) -join "`n")
        Write-Utf8 $statePath (@{flutter=$flutter;android=$AndroidSdkPath;studio=$studio;tools=$ToolsRoot;profile=$profile;buildJdk=$jdk;ideJdk=$ideJava.Root;isolated=[bool]$Isolated} | ConvertTo-Json)
        Push-Location -LiteralPath $app; $pushed = $true
        Invoke-Tool $flutterCommand @('--suppress-analytics','pub','get','--enforce-lockfile')
        $buildArgs = @('--suppress-analytics','build','apk','--debug')
        if ($configured) { $buildArgs += '--dart-define-from-file=config/app_config.local.json' }
        Invoke-Tool $flutterCommand $buildArgs
        if (-not (Test-Path -LiteralPath (Join-Path $app 'build\app\outputs\flutter-apk\app-debug.apk'))) { throw 'Debug APK was not produced.' }
        if ($WithEmulator) {
            Invoke-Tool $sdkManager @(('--sdk_root='+$AndroidSdkPath),'--install','emulator')
            $emulator = Join-Path $AndroidSdkPath 'emulator\emulator.exe'
            $previous = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
            try { $acceleration = & $emulator -accel-check 2>&1 | Out-String; $accelExit = $LASTEXITCODE } finally { $ErrorActionPreference = $previous }
            if ($accelExit -ne 0) { Write-Warning 'Emulator hardware acceleration is unavailable. Configure supported virtualization or connect an Android phone; project preparation completed.' }
            else {
                $image = 'system-images;android-36;google_apis;x86_64'
                Invoke-Tool $sdkManager @(('--sdk_root='+$AndroidSdkPath),'--install',$image)
                $avd = Join-Path $AndroidSdkPath 'cmdline-tools\latest\bin\avdmanager.bat'
                $existing = Invoke-Tool $emulator @('-list-avds') -Capture
                if ($existing -notmatch '(?m)^UniServe_API_36\s*$') {
                    $previous = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
                    try { 'no' | & $avd create avd -n UniServe_API_36 -k $image --device pixel_7; $avdExit = $LASTEXITCODE } finally { $ErrorActionPreference = $previous }
                    if ($avdExit -ne 0) { throw 'Emulator creation failed. Check SDK output and retry.' }
                }
                if (-not $NoOpen) { Start-Process -FilePath $emulator -ArgumentList @('-avd','UniServe_API_36') -WindowStyle Normal }
            }
        }
        Write-Host ''; Write-Host 'Debug build passed. In Android Studio select UniServe Ready, choose a device and press Run.'
        if (-not $configured) { Write-Host 'UI preview mode: sign-in needs your own backend config. Import it with -ConfigPath and rerun.' }
        Write-Host 'Connect an Android phone with USB debugging, or rerun START_HERE.bat -WithEmulator to prepare an emulator.'
        Write-Host "Local setup log: $log"
        if (-not $NoOpen) { Start-Process -FilePath (Join-Path $studio 'bin\studio64.exe') -ArgumentList @('"'+$app+'"') -WindowStyle Normal }
    }
} catch {
    Write-Host ('[ERROR] '+$_.Exception.Message) -ForegroundColor Red
    Write-Host 'Fix the reported step and run START_HERE.bat again. Completed downloads/tools are reused.'
    $exitCode = 1
} finally {
    if ($pushed) { Pop-Location }
    if ($transcript) { Stop-Transcript | Out-Null }
}
exit $exitCode
