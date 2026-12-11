# Offline Windows setup regression checks; no actual installs or IDE changes.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'windows_setup_lib.ps1')
$repo = Split-Path $PSScriptRoot -Parent
$fixture = Join-Path $repo ('app\.local\setup-tests\project with spaces-'+[Guid]::NewGuid().ToString('N'))
$app = Join-Path $fixture 'app'; $sdk = Join-Path $fixture 'SDK with spaces'; $android = Join-Path $fixture 'Android SDK'; $studio = Join-Path $fixture 'Studio'; $tools = Join-Path $fixture 'Tools'
foreach ($dir in @($app,(Join-Path $fixture 'scripts'),(Join-Path $sdk 'bin\cache'),(Join-Path $studio 'bin'),(Join-Path $studio 'jbr\bin'))) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
foreach ($name in @('windows_setup.ps1','windows_setup_lib.ps1')) { Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $fixture ('scripts\'+$name)) }
Copy-Item -LiteralPath (Join-Path $repo 'START_HERE.bat') -Destination $fixture
Write-Utf8 (Join-Path $app 'pubspec.lock') 'fixture lock'
Write-Utf8 (Join-Path $studio 'bin\studio64.exe') 'fixture'
Add-Type -TypeDefinition 'public class SetupJvmFixture { public static void Main(string[] args) { System.Console.WriteLine("openjdk version 21.0.1"); } }' -OutputAssembly (Join-Path $studio 'jbr\bin\java.exe') -OutputType ConsoleApplication
[IO.Directory]::CreateDirectory((Join-Path $sdk 'bin\cache\dart-sdk\bin')) | Out-Null
Add-Type -TypeDefinition 'public class SetupDartFixture { public static int Main(string[] args) { if (args.Length != 2 || !args[0].EndsWith("verify_supabase_connection.dart")) return 12; if (System.Environment.GetEnvironmentVariable("UNISERVE_SETUP_TEST_AUTH_FAIL") == "1") return 13; System.Console.WriteLine("backend connectivity fixture invoked"); return 0; } }' -OutputAssembly (Join-Path $sdk 'bin\cache\dart-sdk\bin\dart.exe') -OutputType ConsoleApplication
Write-Utf8 (Join-Path $studio 'jbr\release') 'JAVA_VERSION="21.0.1"'
Write-Utf8 (Join-Path $studio 'product-info.json') '{"dataDirectoryName":"AndroidStudioFixture"}'
Write-Utf8 (Join-Path $sdk 'bin\cache\flutter.version.json') '{"frameworkVersion":"3.47.9"}'
$checks = 0
function Assert([bool]$Condition,[string]$Label) { if (-not $Condition) { throw $Label }; $script:checks++; Write-Host "PASS: $Label" }
function Reject([scriptblock]$Action,[string]$Label) { $rejected=$false; try { & $Action | Out-Null } catch { $rejected=$true }; Assert $rejected $Label }
function Run-Setup([string[]]$More=@()) {
    $arguments = @('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $fixture 'scripts\windows_setup.ps1'),'-NoPause','-FlutterPath',$sdk,'-StudioPath',$studio,'-AndroidSdkPath',$android,'-ToolsRoot',$tools)+$More
    $output = & powershell.exe @arguments 2>&1 | Out-String
    return @{ Code=$LASTEXITCODE; Output=$output }
}
$tokens=$null; $errors=$null
foreach ($name in @('windows_setup.ps1','windows_setup_lib.ps1')) { [void][Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot $name),[ref]$tokens,[ref]$errors); Assert ($errors.Count -eq 0) "$name parses in PowerShell" }
$bat=Join-Path $sdk 'bin\flutter.bat'
$flutterStub=('@echo off'+"`r`n"+'if "%~2"=="--version" (echo {"frameworkVersion":"3.47.9"} & exit /b 0)'+"`r`n"+'if "%~2"=="build" (mkdir build\app\outputs\flutter-apk 2>nul & echo fixture>build\app\outputs\flutter-apk\app-debug.apk)'+"`r`n"+'exit /b 0'+"`r`n")
Write-Utf8 $bat $flutterStub
$noisy=Join-Path $fixture 'first-start.bat'
Write-Utf8 $noisy ('@echo off'+"`r`n"+'echo Building flutter tool... {bootstrap} 1>&2'+"`r`n"+'echo {"frameworkVersion":"3.47.9","channel":"stable"}'+"`r`n"+'exit /b 0'+"`r`n")
$machine=Invoke-Tool $noisy @() -Capture
Assert ((Read-FlutterVersion $machine).frameworkVersion -eq '3.47.9') 'first SDK startup stderr does not corrupt machine JSON'
Reject { Read-FlutterVersion 'Building flutter tool... {bootstrap}' } 'startup text alone cannot pass version validation'
Assert ((Resolve-FlutterPath $sdk) -eq $sdk) 'SDK path with spaces resolves'
Write-Utf8 (Join-Path $sdk 'bin\cache\flutter.version.json') '{"frameworkVersion":"3.50.0"}'
Reject { Find-Flutter $sdk $app $tools @{} } 'incompatible Flutter rejected'
Write-Utf8 (Join-Path $sdk 'bin\cache\flutter.version.json') '{"frameworkVersion":"3.47.9"}'
$downloadDirectoriesOriginal=(Get-Command Get-DownloadDirectories).ScriptBlock
$script:existingDownloads=Join-Path $fixture 'existing Downloads'
$existingSdk=Join-Path $script:existingDownloads 'flutter_windows_3.47.9-stable\flutter'
Write-Utf8 (Join-Path $existingSdk 'bin\flutter.bat') 'fixture'
Write-Utf8 (Join-Path $existingSdk 'bin\cache\flutter.version.json') '{"frameworkVersion":"3.47.9"}'
$script:sdkResolverOriginal=(Get-Command Resolve-FlutterPath).ScriptBlock
function Resolve-FlutterPath([string]$Candidate){if($Candidate -and $Candidate.StartsWith($fixture,[StringComparison]::OrdinalIgnoreCase)){& $script:sdkResolverOriginal $Candidate}}
function Get-DownloadDirectories {return $script:existingDownloads}
try {Assert ((Find-Flutter $null $app $tools @{}) -eq $existingSdk) 'compatible SDK extracted under Downloads is discovered without PATH'}
finally {Set-Item Function:Get-DownloadDirectories $downloadDirectoriesOriginal; Set-Item Function:Resolve-FlutterPath $script:sdkResolverOriginal}
Reject { Find-Studio (Join-Path $fixture 'absent') } 'explicit missing IDE does not silently use another install'
$jdk=Get-JdkInfo (Join-Path $studio 'jbr')
Assert ($jdk.Major -eq 21) 'JDK must actually launch successfully'
Write-Utf8 (Join-Path $studio 'jre\release') 'JAVA_VERSION="21.0.1"'
[IO.Directory]::CreateDirectory((Join-Path $studio 'jre\bin')) | Out-Null
Copy-Item -LiteralPath (Join-Path $studio 'jbr\bin\java.exe') -Destination (Join-Path $studio 'jre\bin\java.exe')
Remove-Item -LiteralPath (Join-Path $studio 'jbr\bin\java.exe')
Assert ((Find-Jdk $studio $tools 17 25 -Isolated).Root -eq (Join-Path $studio 'jre')) 'legacy jre layout works without a jbr directory'
$result=Run-Setup @('-Check')
Assert ($result.Output -match 'Runnable build JDK:') 'read-only check reports Java detection'
Copy-Item -LiteralPath (Join-Path $studio 'jre\bin\java.exe') -Destination (Join-Path $studio 'jbr\bin\java.exe')
$broken=Join-Path $fixture 'broken-jdk'
Write-Utf8 (Join-Path $broken 'release') 'JAVA_VERSION="21.0.1"'
Assert (-not (Get-JdkInfo $broken)) 'metadata alone cannot pass as an installed JDK'
$setupSource=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'windows_setup.ps1') -Raw
Assert ($setupSource -match 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json' -and $setupSource -notmatch 'releases/releases/releases_windows') 'first-install Flutter index URL has no duplicated directory'
Assert (@(Get-MissingAndroidPackages $android).Count -eq 4) 'missing SDK packages reported'
foreach ($marker in @('platform-tools\adb.exe','platforms\android-36\android.jar','build-tools\36.0.0\aapt2.exe','ndk\28.2.13676358\source.properties','ndk\28.2.13676358\toolchains\llvm\prebuilt\windows-x86_64\bin\clang.exe','platform-tools\source.properties','platforms\android-36\source.properties','build-tools\36.0.0\apksigner.bat')) { Write-Utf8 (Join-Path $android $marker) 'fixture' }
Assert (@(Get-MissingAndroidPackages $android).Count -eq 0) 'installed pinned SDK packages reused'
$clang=Join-Path $android 'ndk\28.2.13676358\toolchains\llvm\prebuilt\windows-x86_64\bin\clang.exe'
Remove-Item -LiteralPath $clang
Assert (@(Get-MissingAndroidPackages $android) -contains 'ndk;28.2.13676358') 'incomplete NDK metadata alone is not treated as an installed compiler'
Write-Utf8 $clang 'fixture'

$result=Run-Setup @('-Check')
Assert ($result.Code -eq 0 -and $result.Output -match 'Read-only check complete') 'read-only setup handles spaces'
Assert (-not (Test-Path (Join-Path $app '.local'))) 'read-only check does not write settings'
$config=Join-Path $fixture 'backend.json'
Write-Utf8 $config '{"SUPABASE_URL":"https://YOUR_PROJECT_REF.supabase.co","SUPABASE_PUBLISHABLE_KEY":"YOUR_KEY"}'
Reject { Read-BackendConfig $config } 'placeholder config rejected'
Write-Utf8 $config '{"SUPABASE_URL":"https://example.invalid","SUPABASE_PUBLISHABLE_KEY":"sb_secret_TEST_VALUE_ONLY"}'
Reject { Read-BackendConfig $config } 'server secret rejected'
Write-Utf8 $config '{"SUPABASE_URL":"https://example.invalid","SUPABASE_PUBLISHABLE_KEY":"fixture-client"}'
Assert ((Read-BackendConfig $config).SUPABASE_PUBLISHABLE_KEY -eq 'fixture-client') 'own client config accepted'
$manifest=@{releases=@(@{version='3.50.0';channel='stable';archive='stable/windows/wrong.zip';sha256=('b'*64)},@{version='3.47.9';channel='stable';archive='stable/windows/flutter_windows_3.47.9-stable.zip';sha256=('a'*64)})}
Assert ((Get-FlutterArchive $manifest).Url -match '/3.47.9|3.47.9-stable') 'official release selection pins requested version'
$manifest.releases[1].archive='../untrusted.zip'; Reject { Get-FlutterArchive $manifest } 'archive path traversal rejected'
$xml='<repository><remotePackage path="cmdline-tools;22.0"><archives><archive><host-os>windows</host-os><complete><url>commandlinetools-win-123_latest.zip</url><checksum type="sha1">'+('a'*40)+'</checksum></complete></archive></archives></remotePackage></repository>'
Assert ((Get-AndroidToolsArchive ([xml]$xml)).Algorithm -eq 'SHA1') 'Android checksum XML attributes handled'
Reject { Get-VerifiedDownload @{Url='https://untrusted.invalid/x.zip';Algorithm='SHA256';Hash=('a'*64)} (Join-Path $fixture 'download.zip') } 'unexpected executable download origin rejected'
Write-IdeProject $app $sdk $false
$workspace=Join-Path $app '.idea\workspace.xml'
$doc=[xml](Get-Content -LiteralPath $workspace -Raw)
Assert ($doc.project.component.selected -eq 'Flutter.UniServe Ready') 'prepared run configuration selected'
$runFile=Join-Path $app '.idea\runConfigurations\UniServe_Ready.xml'
Assert ((Get-Content $runFile -Raw) -notmatch 'dart-define') 'preview needs no backend file'
[void]$doc.project.AppendChild($doc.CreateElement('unrelated')); Write-Utf8 $workspace $doc.OuterXml
Write-IdeProject $app $sdk $true
Assert (((Get-Content $runFile -Raw) -match 'dart-define') -and ((Get-Content $workspace -Raw) -match 'unrelated')) 'configured mode added without losing unrelated IDE state'
Assert ((Get-StudioProperties $tools).Split("`n").Count -eq 4) 'isolated IDE properties have four separate entries'
foreach ($folder in @('Dart','flutter-intellij')) { Write-Utf8 (Join-Path $tools ('ide\AndroidStudioFixture\plugins\'+$folder+'\lib\fixture.jar')) 'fixture' }
$manager=Join-Path $android 'cmdline-tools\latest\bin\sdkmanager.bat'
Write-Utf8 $manager ('@echo off'+"`r`n"+'echo first=%~1'+"`r`n"+'echo second=%~2'+"`r`n"+'exit /b 0'+"`r`n")
$result=Run-Setup @('-Preview','-NoOpen')
Assert ($result.Code -eq 0 -and $result.Output -match 'Debug build passed') 'complete preview preparation runs with simulated tools'
Assert ($setupSource -match '\+ \$missing\) -Interactive' -and $setupSource -notmatch "'--licenses'") 'required-package licenses retain a direct interactive console'
Assert (-not (Test-Path (Join-Path $app 'config\app_config.local.json'))) 'preview does not fabricate backend credentials'
$result=Run-Setup @('-ConfigPath',$config,'-NoOpen')
Assert ($result.Code -eq 0 -and (Test-Path (Join-Path $app 'config\app_config.local.json'))) 'client config import and repeat setup succeed'
Assert ($result.Output -match 'backend connectivity fixture invoked') 'configured setup performs backend connectivity check'
$previousFailure=$env:UNISERVE_SETUP_TEST_AUTH_FAIL
try {
    $env:UNISERVE_SETUP_TEST_AUTH_FAIL='1'
    $failedBackend=Run-Setup @('-ConfigPath',$config,'-NoOpen')
    Assert ($failedBackend.Code -ne 0 -and $failedBackend.Output -match 'exit 13' -and $failedBackend.Output -notmatch 'Debug build passed') 'failed backend check prevents a misleading ready result'
} finally { $env:UNISERVE_SETUP_TEST_AUTH_FAIL=$previousFailure }
$slowArguments=Get-DownloadCurlArguments 'https://dl.google.com/android/repository/fixture.zip' (Join-Path $fixture 'slow.part') 4096
Assert ($slowArguments[[Array]::IndexOf($slowArguments,'--speed-limit')+1] -eq '1' -and $slowArguments[[Array]::IndexOf($slowArguments,'--speed-time')+1] -eq '180' -and $slowArguments -contains '--continue-at') 'slow but progressing connections are allowed for resumable downloads'
$originalTool=(Get-Command Invoke-Tool).ScriptBlock
$script:pluginFixture=Join-Path $fixture 'fresh-profile'
$script:pluginArguments=$null
[IO.Directory]::CreateDirectory((Join-Path $script:pluginFixture 'plugins\Dart')) | Out-Null
function Invoke-Tool([string]$Command,[string[]]$Arguments,[switch]$Capture) {
    $script:pluginArguments=$Arguments
    foreach ($folder in @('Dart','flutter-intellij')) { Write-Utf8 (Join-Path $script:pluginFixture ('plugins\'+$folder+'\lib\fixture.jar')) 'fixture' }
}
try { Ensure-IdePlugins $studio $script:pluginFixture } finally { Set-Item Function:Invoke-Tool $originalTool }
Assert (($script:pluginArguments -join ',') -eq 'installPlugins,Dart,io.flutter') 'missing or partial plugins retry the official IDE installer with both plugin IDs'
# Exercise downloader state transitions without network or executable installs.
$script:DownloadCache=Join-Path $fixture 'offline-cache'
$script:downloadBody='verified installer fixture'
$payload=Join-Path $fixture 'payload.zip'; Write-Utf8 $payload $script:downloadBody
$script:downloadArchive=@{Url='https://dl.google.com/android/repository/fixture.zip';Algorithm='SHA256';Hash=(Get-FileHash $payload -Algorithm SHA256).Hash}
$script:downloadCalls=@(); $script:downloadMode='ok'
function Invoke-Tool([string]$Command,[string[]]$Arguments,[switch]$Capture,[switch]$Interactive){
    $script:downloadCalls+=,@($Arguments)
    $outputFile=$Arguments[[Array]::IndexOf($Arguments,'--output')+1]
    if($script:downloadMode -in @('timeout','range','http','http-range') -and $script:downloadCalls.Count -eq 1){
        if($script:downloadMode -eq 'timeout'){Write-Utf8 $outputFile 'verified'}
        $failure=[Exception]::new('fixture transfer interrupted')
        if($script:downloadMode -in @('http','http-range')){Write-Utf8 ($outputFile+'.headers') $(if($script:downloadMode -eq 'http'){'HTTP/2 503 Service Unavailable'}else{'HTTP/2 416 Range Not Satisfiable'})}
        $failure.Data['ExitCode']=if($script:downloadMode -eq 'range'){33}elseif($script:downloadMode -in @('http','http-range')){22}else{28}
        throw $failure
    }
    Write-Utf8 $outputFile $script:downloadBody
}
try {
    $destination=Join-Path $fixture 'cache-copy.zip'
    Write-Utf8 (Join-Path $script:DownloadCache 'fixture.zip') $script:downloadBody
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls.Count -eq 0 -and (Test-DownloadHash $destination $script:downloadArchive)) 'official-name offline archive skips network after hash verification'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls.Count -eq 0) 'completed verified archive skips repeat download'
    Reject {Get-VerifiedDownload @{Url='https://untrusted.invalid/fixture.zip';Algorithm='SHA256';Hash=$script:downloadArchive.Hash} $destination} 'cached file does not bypass approved-origin validation'
    $script:DownloadCache=$null
    $script:DownloadSearchDirectories=@(Join-Path $fixture 'downloaded-before')
    Write-Utf8 (Join-Path $script:DownloadSearchDirectories[0] 'fixture.zip') $script:downloadBody
    Get-VerifiedDownload $script:downloadArchive (Join-Path $fixture 'automatic-downloads.zip')
    Assert ($script:downloadCalls.Count -eq 0) 'existing installer in discovered Downloads folder is reused without network'
    $script:DownloadSearchDirectories=@()
    $destination=Join-Path $fixture 'complete-part.zip' ; Copy-Item $payload ($destination+'.part')
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls.Count -eq 0 -and (Test-DownloadHash $destination $script:downloadArchive)) 'complete interrupted archive is promoted without redownloading'
    $destination=Join-Path $fixture 'resume.zip'; Write-Utf8 ($destination+'.part') 'verified'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls[0] -contains '--continue-at' -and $script:downloadCalls[0] -contains '--speed-limit' -and (Test-DownloadHash $destination $script:downloadArchive)) 'legacy partial download resumes and retains slow-transfer protection'
    $script:downloadCalls=@(); $script:downloadMode='timeout'; $destination=Join-Path $fixture 'timeout.zip'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls.Count -eq 2 -and $script:downloadCalls[1] -contains '--continue-at') 'slow or interrupted transfer reconnects using saved bytes'
    $script:downloadCalls=@(); $script:downloadMode='range'; $destination=Join-Path $fixture 'no-range.zip'; Write-Utf8 ($destination+'.part') 'verified'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls.Count -eq 2 -and $script:downloadCalls[1] -notcontains '--continue-at') 'server without range support retries cleanly'
    $script:downloadCalls=@(); $script:downloadMode='http'; $destination=Join-Path $fixture 'http503.zip'; Write-Utf8 ($destination+'.part') 'verified'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls.Count -eq 2 -and $script:downloadCalls[1] -contains '--continue-at') 'temporary server errors retain previously downloaded bytes'
    $script:downloadCalls=@(); $script:downloadMode='http-range'; $destination=Join-Path $fixture 'http416.zip'; Write-Utf8 ($destination+'.part') 'verified'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls.Count -eq 2 -and $script:downloadCalls[1] -notcontains '--continue-at') 'HTTP416 restarts an unusable range without installing bad bytes'
    $script:downloadCalls=@(); $script:downloadMode='ok'; $destination=Join-Path $fixture 'old-version.zip'; Write-Utf8 ($destination+'.part') 'old version'
    Write-Utf8 ($destination+'.part.json') '{"identity":"old-archive"}'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ($script:downloadCalls[0] -notcontains '--continue-at') 'changed official checksum discards an incompatible partial archive'
} finally {Set-Item Function:Invoke-Tool $originalTool; $script:DownloadCache=$null}
# Real native-process failures must follow the same retry path as simulated failures.
$nativeBin=Join-Path $fixture 'native-curl'; [IO.Directory]::CreateDirectory($nativeBin)|Out-Null
Add-Type -TypeDefinition 'using System; using System.IO; using System.Text; public class SetupNativeCurlFixture { public static int Main(string[] args) { int p=Array.IndexOf(args,"--output"); if(p<0)return 12; string output=args[p+1]; string marker=output+".calls"; int calls=File.Exists(marker)?Int32.Parse(File.ReadAllText(marker)):0; File.WriteAllText(marker,(calls+1).ToString()); if(calls==0 || Environment.GetEnvironmentVariable("UNISERVE_SETUP_NATIVE_ALWAYS_FAIL")=="1") { File.AppendAllText(output,"verified",new UTF8Encoding(false)); Console.Error.WriteLine("fixture native curl timeout"); return 28; } if(Array.IndexOf(args,"--continue-at")<0)return 13; File.WriteAllText(output,"verified installer fixture",new UTF8Encoding(false)); return 0; } }' -OutputAssembly (Join-Path $nativeBin 'curl.exe') -OutputType ConsoleApplication
$originalPath=$env:PATH
$originalAlwaysFail=$env:UNISERVE_SETUP_NATIVE_ALWAYS_FAIL
try {
    $env:PATH=$nativeBin+';'+$env:PATH
    $destination=Join-Path $fixture 'native-resume.zip'
    Get-VerifiedDownload $script:downloadArchive $destination
    Assert ((Get-Content ($destination+'.part.calls')) -eq '2' -and (Test-DownloadHash $destination $script:downloadArchive)) 'real native exit28 propagates and retries saved bytes successfully'
    $env:UNISERVE_SETUP_NATIVE_ALWAYS_FAIL='1'
    $destination=Join-Path $fixture 'native-exhausted.zip'
    Reject {Get-VerifiedDownload $script:downloadArchive $destination} 'repeated real native timeouts remain bounded'
    Assert ((Get-Content ($destination+'.part.calls')) -eq '4' -and (Get-Item ($destination+'.part')).Length -gt 0 -and -not(Test-Path $destination)) 'all failed attempts preserve partial bytes without promoting an invalid archive'
} finally {$env:PATH=$originalPath; $env:UNISERVE_SETUP_NATIVE_ALWAYS_FAIL=$originalAlwaysFail}
$script:badPart=Join-Path $fixture 'broken.zip.part'
function Invoke-Tool([string]$Command,[string[]]$Arguments,[switch]$Capture) { Write-Utf8 $script:badPart 'tampered download' }
try { Reject { Get-VerifiedDownload @{Url='https://dl.google.com/android/repository/example.zip';Hash=('a'*64);Algorithm='SHA256'} (Join-Path $fixture 'broken.zip') } 'incorrect downloaded checksum stops preparation' } finally { Set-Item Function:Invoke-Tool $originalTool }
Assert (-not (Test-Path (Join-Path $fixture 'broken.zip'))) 'failed checksum is never promoted to an installable archive'
Write-Utf8 $bat ('@echo off'+"`r`n"+'exit /b 7'+"`r`n")
$result=Run-Setup @('-Preview','-NoOpen')
Assert ($result.Code -ne 0 -and $result.Output -match 'exit 7' -and $result.Output -notmatch 'Debug build passed') 'failed native tools stop before a success result'
# A no-op GUI executable exercises the actual IDE launch branch without a window.
Write-Utf8 $bat $flutterStub
$studioExecutable=Join-Path $studio 'bin\studio64.exe'
Remove-Item -LiteralPath $studioExecutable
Add-Type -TypeDefinition 'public class SetupTestIde { public static void Main(string[] args) {} }' -OutputAssembly $studioExecutable -OutputType WindowsApplication
$launcher=Join-Path $fixture 'START_HERE.bat'
$output=('' | & $launcher 2>&1 | Out-String)
Assert ($LASTEXITCODE -eq 0 -and $output -match 'Debug build passed' -and $output -match 'Press any key to close') 'zero-argument success reaches IDE launch and retains the result'
Remove-Item -LiteralPath (Join-Path $app 'pubspec.lock')
$launcher=Join-Path $fixture 'START_HERE.bat'
$output=('' | & $launcher 2>&1 | Out-String)
Assert ($LASTEXITCODE -ne 0 -and $output -match 'Extract the entire' -and $output -match 'Press any key to close') 'zero-argument launcher retains failures instead of flashing closed'
Write-Host "All $checks setup checks passed. Fixtures stay in ignored .local."
