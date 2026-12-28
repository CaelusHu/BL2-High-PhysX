#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Package,[Parameter(Mandatory)][string]$CleanLoader)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
function Assert-That($ok,$reason){if(!$ok){throw $reason}}
function Hash($path){(Get-FileHash -LiteralPath $path).Hash}
$packageRoot=(Get-Item -LiteralPath $Package).FullName
$entry=Join-Path $packageRoot 'scripts\BL2.ps1'
$manifest=Get-Content -LiteralPath "$packageRoot\manifest.json" -Raw | ConvertFrom-Json
Assert-That ((Hash $CleanLoader) -eq $manifest.steam_loader) 'Need the pristine local Steam PhysXLoader.dll'
$base=Join-Path ([IO.Path]::GetTempPath()) ('BL2 sandbox '+[guid]::NewGuid().ToString('N'))
$game="$base\测试 game [A]"
$bin="$game\Binaries\Win32"
$ini="$base\WillowEngine.ini"
$backup="$game\.BL2-High-PhysX-backup"
$null=New-Item -ItemType Directory -Path $bin
Copy-Item -LiteralPath $CleanLoader -Destination "$bin\PhysXLoader.dll"
[IO.File]::WriteAllText("$bin\Borderlands2.exe",'placeholder')
[IO.File]::WriteAllText("$bin\ddraw.dll",'SDK sentinel')
[IO.File]::WriteAllText("$bin\other.txt",'do not change')
Assert-That (!(Test-Path -LiteralPath "$packageRoot\profiles")) 'unexpected settings profile'
Assert-That (!(Test-Path -LiteralPath "$packageRoot\benchmarks")) 'unexpected benchmark data'
Assert-That ($manifest.PSObject.Properties.Name -notcontains 'profile') 'unexpected profile hash'
Assert-That ($manifest.files.PSObject.Properties.Name.Count -eq 6) 'unexpected payload'
Assert-That ([IO.File]::ReadAllText($entry) -notmatch 'EngineIni|WillowEngine|\.ini\b|MyDocuments|SystemSettings|My Games') 'installer accesses game preferences'
$iniHash=$null
function Run-Step($action,[bool]$expected=$true){
    $global:LASTEXITCODE=0
    $ErrorActionPreference="Continue"
    $log=& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy RemoteSigned -File $entry -Action $action -GameRoot $game -Force 2>&1
    $ErrorActionPreference="Stop"
    if($iniHash){
        Assert-That ((Hash $ini) -eq $iniHash) "settings changed during $action"
    }else{
        Assert-That (!(Test-Path -LiteralPath $ini)) "settings created during $action"
    }
    if(($LASTEXITCODE -eq 0) -ne $expected){throw "$action expected $expected. $log"}
    Write-Output "PASS $action (success=$expected)"
}
function Assert-Stock {
    Assert-That ((Hash "$bin\PhysXLoader.dll") -eq $manifest.steam_loader) 'original loader'
    foreach($item in @($manifest.files.PSObject.Properties.Name)+'physx_par.txt'){
        if($item -ne 'PhysXLoader.dll'){Assert-That (!(Test-Path -LiteralPath "$bin\$item")) "leftover $item"}
    }
    Assert-That ([IO.File]::ReadAllText("$bin\ddraw.dll") -eq 'SDK sentinel') 'SDK changed'
    Assert-That ([IO.File]::ReadAllText("$bin\other.txt") -ceq 'do not change') 'unrelated file changed'
    Assert-That (!(Test-Path -LiteralPath $backup)) 'unexpected active backup'
}
$tokens=$null
$errors=$null
$tree=[Management.Automation.Language.Parser]::ParseFile($entry,[ref]$tokens,[ref]$errors)
Assert-That (!$errors) 'installer parse error'
$selector=$tree.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-PhysXThreads'},$true)
. ([scriptblock]::Create($selector.Extent.Text))
foreach($case in @(@(1,0),@(2,2),@(4,2),@(5,4),@(6,4),@(7,6),@(11,6),@(12,8),@(64,8))){
    Assert-That ((Get-PhysXThreads $case[0]) -eq $case[1]) "unexpected preset for $($case[0]) processors"
}
Write-Output 'PASS all processor-count boundaries'
Write-Output "Fixture $base"
# Test the read-only path before exercising installation.
Run-Step Check
Assert-Stock
[IO.File]::WriteAllText("$bin\d3d9.dll",'conflict')
Run-Step Install $false
Assert-That ([IO.File]::ReadAllText("$bin\d3d9.dll") -eq 'conflict') 'existing d3d9 overwritten'
# Restore a clean D3D9 path before testing a foreign physics loader.
[IO.File]::Move("$bin\d3d9.dll","$base\prior-d3d9.dll")
[IO.File]::WriteAllText("$bin\PhysXLoader.dll",'foreign')
Run-Step Install $false
Assert-That ([IO.File]::ReadAllText("$bin\PhysXLoader.dll") -eq 'foreign') 'foreign loader lost'
Copy-Item -LiteralPath $CleanLoader -Destination "$bin\PhysXLoader.dll" -Force
# A first installation must work before the game creates any settings.
Assert-Stock
Run-Step Install
$mask=[Diagnostics.Process]::GetCurrentProcess().ProcessorAffinity.ToInt64()
$installedThreads=Get-PhysXThreads ([Math]::Min([Environment]::ProcessorCount,([Convert]::ToString($mask,2) -replace '0','').Length))
$threadPath="$bin\physx_par.txt"
Assert-That ([IO.File]::ReadAllText($threadPath) -ceq "$installedThreads 0") 'wrong processor preset'
Run-Step Verify
$otherPreset=if($installedThreads -eq 8){'6 0'}else{'8 0'}
[IO.File]::WriteAllText($threadPath,$otherPreset)
Run-Step Verify $false
Run-Step Restore $false
Assert-That ([IO.File]::ReadAllText($threadPath) -ceq $otherPreset) 'modified preset lost'
[IO.File]::WriteAllText($threadPath,"$installedThreads 0")
Run-Step Restore
Assert-Stock
$original="[SystemSettings]`r`nResX=1366`r`nResY=768`r`nPhysXLevel=0`r`n; 测试世界"
[IO.File]::WriteAllText($ini,$original,[Text.Encoding]::Unicode)
$iniHash=Hash $ini
# Provoke a sharing violation on the loader after staging the other six files.
$hold=[IO.File]::Open("$bin\PhysXLoader.dll",[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
try {Run-Step Install $false} finally {$hold.Dispose()}
Assert-Stock
Assert-That (@(Get-ChildItem -LiteralPath $game -Directory -Force | Where-Object {$_.Name -like '*restored-*'}).Count -eq 2) 'expected a rolled-back install'
Write-Output 'PASS rollback on sharing violation'
(Get-Item -LiteralPath $ini).IsReadOnly=$true
try {
    Run-Step Check
    Run-Step Install
    Run-Step Verify
    $saved=@(Get-ChildItem -LiteralPath $backup -Force -Name)
    Assert-That (!(Compare-Object @('state.json','PhysXLoader.dll') $saved)) 'unexpected backup contents'
    $record=Get-Content -LiteralPath "$backup\state.json" -Raw | ConvertFrom-Json
    Assert-That (!(Compare-Object @('bin','version','release','threads') @($record.PSObject.Properties.Name))) 'unexpected installation record'
}finally{(Get-Item -LiteralPath $ini).IsReadOnly=$false}
Run-Step Install $false
[IO.File]::WriteAllText("$bin\par_overlay.txt",'third-party')
Run-Step Verify $false
Run-Step Restore $false
Assert-That ([IO.File]::ReadAllText("$bin\par_overlay.txt") -eq 'third-party') 'changed file lost'
Copy-Item -LiteralPath "$packageRoot\payload\par_overlay.txt" -Destination "$bin\par_overlay.txt" -Force
Run-Step Restore
Assert-Stock
Run-Step Install
[IO.File]::WriteAllText($ini,$original.Replace('1366','1920').Replace('768','1080').Replace('PhysXLevel=0','PhysXLevel=1'))
$iniHash=Hash $ini
Run-Step Verify
Run-Step Restore
Assert-Stock
Write-Output 'PASS preserved user settings and SDK throughout.'
# Remove only the fixture generated here, never a supplied path.
if((Get-Item -LiteralPath $base).Parent.FullName -ne ([IO.Path]::GetFullPath([IO.Path]::GetTempPath())).TrimEnd('\') -or (Split-Path $base -Leaf) -notmatch '^BL2 sandbox [a-f0-9]{32}$' -or (Get-ChildItem -LiteralPath $base -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1)){throw 'Unexpected fixture path'}
[IO.Directory]::Delete($base,$true)
