# Windows-only export preflight regression checks. No real credentials/builds.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$fixture = Join-Path $repo ('app\.local\export-tests\fixture with spaces-' + [Guid]::NewGuid().ToString('N'))
$fixtureScripts = Join-Path $fixture 'scripts'
$fixtureApp = Join-Path $fixture 'app'
$sdk = Join-Path $fixture 'SDK with spaces'
New-Item -ItemType Directory -Path $fixtureScripts,(Join-Path $fixtureApp 'config'),(Join-Path $sdk 'bin\cache') -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'export_apk.ps1') (Join-Path $fixtureScripts 'export_apk.ps1')
Copy-Item (Join-Path $repo 'export_apk.bat') (Join-Path $fixture 'export_apk.bat')
Set-Content (Join-Path $fixtureApp 'pubspec.yaml') 'name: export_test' -Encoding ASCII
$config = Join-Path $fixtureApp 'config\app_config.local.json'
function Set-Config([string]$Key = 'test-client-value') {
    @{ SUPABASE_URL = 'https://example.supabase.co'; SUPABASE_PUBLISHABLE_KEY = $Key } | ConvertTo-Json | Set-Content $config -Encoding UTF8
}
function Set-Version([string]$Version) {
    $json = @{ frameworkVersion = $Version; dartSdkVersion = '3.13.7' } | ConvertTo-Json -Compress
    Set-Content (Join-Path $sdk 'bin\cache\flutter.version.json') $json -Encoding ASCII
    Set-Content (Join-Path $sdk 'bin\flutter.bat') "@echo off`r`necho $json`r`nexit /b 0`r`n" -Encoding ASCII
}
$checks = 0
function Assert([bool]$Condition, [string]$Label) {
    if (-not $Condition) { throw $Label }
    $script:checks++
    Write-Host "PASS: $Label"
}
function Preflight([string[]]$More = @()) {
    $argsList = @('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $fixtureScripts 'export_apk.ps1'),'-NoPause','-Check','-FlutterPath',$sdk) + $More
    $output = (& powershell.exe @argsList 2>&1 | Out-String)
    return @{ Code = $LASTEXITCODE; Output = $output }
}
$tokens=$null; $parseErrors=$null
[void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'export_apk.ps1'),[ref]$tokens,[ref]$parseErrors)
Assert ($parseErrors.Count -eq 0) 'PowerShell script parses'
Set-Config; Set-Version '3.47.9'
$result=Preflight
Assert ($result.Code -eq 0 -and $result.Output -match 'Preflight passed') 'matching SDK and paths with spaces work'
Assert (-not (Test-Path (Join-Path $fixtureApp 'build'))) 'preflight does not build or mutate packages'
Set-Version '3.50.0'; $result=Preflight
Assert ($result.Code -ne 0 -and $result.Output -match 'Selected Flutter 3.50.0') 'newer incompatible SDK rejected before package restore'
Set-Version '3.47.9'; Set-Config 'YOUR_SUPABASE_PUBLISHABLE_KEY'; $result=Preflight
Assert ($result.Code -ne 0 -and $result.Output -match 'placeholders') 'placeholder backend settings rejected'
Set-Config 'sb_secret_TEST_VALUE_ONLY'; $result=Preflight
Assert ($result.Code -ne 0 -and $result.Output -notmatch 'sb_secret_TEST_VALUE_ONLY') 'server keys rejected without printing their values'
Set-Config; $result=Preflight @('-ConfigPath',(Join-Path $fixture 'missing.json'))
Assert ($result.Code -ne 0 -and $result.Output -match 'configuration is missing') 'missing config explains recovery'
$batch=Join-Path $fixture 'export_apk.bat'
$output=(& $batch --no-pause -Check -FlutterPath $sdk 2>&1 | Out-String)
Assert ($LASTEXITCODE -eq 0 -and $output -match 'Preflight passed') 'double-click launcher path and legacy no-pause flag work'
# No arguments used to expand an undefined CMD variable into a bogus option.
Set-Config 'YOUR_SUPABASE_PUBLISHABLE_KEY'
$output=('' | & $batch 2>&1 | Out-String)
Assert ($LASTEXITCODE -ne 0 -and $output -match 'placeholders' -and $output -notmatch 'NamedParameterNotFound' -and $output -match 'Press any key to close') 'zero-argument double-click reaches validation and keeps its window'
$previous=$ErrorActionPreference; $ErrorActionPreference='Continue'
$output=('' | & $batch -UnknownOption 2>&1 | Out-String)
Assert ($LASTEXITCODE -ne 0 -and $output -match 'Press any key to close') 'launcher pauses even when PowerShell parameter binding fails'
$output=(& $batch -UnknownOption -NoPause 2>&1 | Out-String)
Assert ($LASTEXITCODE -ne 0 -and $output -notmatch 'Press any key to close') 'automation failure returns nonzero without pausing'
$ErrorActionPreference=$previous
Write-Host "All $checks export preflight checks passed. Fixture remains only in ignored .local."
