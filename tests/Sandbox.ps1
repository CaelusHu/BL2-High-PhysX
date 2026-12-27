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
$settings=Get-Content "$packageRoot\profiles\high.json" -Raw | ConvertFrom-Json
$defaults=foreach($n in $settings.PSObject.Properties.Name){"$n=1"}
$original=(@('[Info]','ResX=777','[SystemSettings]','; 测试世界','ResX=1920','ResY=1080','Unrelated=True')+$defaults+@('[SystemSettingsMobile]','PhysXLevel=0')) -join [Environment]::NewLine
[IO.File]::WriteAllText($ini,$original,[Text.UTF8Encoding]::new($true))
$iniHash=Hash $ini
function Run-Step($action,[bool]$expected=$true){
    $global:LASTEXITCODE=0
    $ErrorActionPreference="Continue"
    $log=& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy RemoteSigned -File $entry -Action $action -GameRoot $game -EngineIni $ini -Force 2>&1
    $ErrorActionPreference="Stop"
    if(($LASTEXITCODE -eq 0) -ne $expected){throw "$action expected $expected. $log"}
    Write-Output "PASS $action (success=$expected)"
}
function Assert-Stock {
    Assert-That ((Hash "$bin\PhysXLoader.dll") -eq $manifest.steam_loader) 'original loader'
    Assert-That ((Hash $ini) -eq $iniHash) 'INI was not restored exactly'
    Assert-That (!(Test-Path -LiteralPath "$bin\d3d9.dll")) 'leftover d3d9'
    Assert-That ([IO.File]::ReadAllText("$bin\ddraw.dll") -eq 'SDK sentinel') 'SDK changed'
    Assert-That (!(Test-Path -LiteralPath $backup)) 'unexpected active backup'
}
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
# A duplicate section makes the destination ambiguous.
[IO.File]::AppendAllText($ini,"$([Environment]::NewLine)[SystemSettings]$([Environment]::NewLine)ResX=2000")
Run-Step Install $false
[IO.File]::WriteAllText($ini,$original,[Text.UTF8Encoding]::new($true))
Assert-Stock
# Provoke a sharing violation after the binary replacements to exercise rollback.
$hold=[IO.File]::Open($ini,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
try {Run-Step Install $false} finally {$hold.Dispose()}
Assert-Stock
Assert-That (@(Get-ChildItem -LiteralPath $game -Directory -Force | Where-Object {$_.Name -like '*restored-*'}).Count -eq 1) 'expected a rolled-back install'
Write-Output 'PASS rollback on sharing violation'
Run-Step Install
Run-Step Verify
$patched=[IO.File]::ReadAllText($ini)
Assert-That ($patched.Contains('ResX=1920') -and $patched.Contains('PhysXLevel=2') -and $patched.EndsWith("PhysXLevel=0") -and $patched.Contains('; 测试世界')) 'section or encoding'
Run-Step Install $false
[IO.File]::WriteAllText("$bin\par_overlay.txt",'third-party')
Run-Step Restore $false
Assert-That ([IO.File]::ReadAllText("$bin\par_overlay.txt") -eq 'third-party') 'changed file lost'
Copy-Item -LiteralPath "$packageRoot\payload\par_overlay.txt" -Destination "$bin\par_overlay.txt" -Force
Run-Step Restore
Assert-Stock
Run-Step Install
[IO.File]::WriteAllText($ini,$patched.Replace('ResX=1920','ResX=1921').Replace('PhysXLevel=2','PhysXLevel=0'),[Text.UTF8Encoding]::new($true))
Run-Step Verify $false
Run-Step Restore
$restored=[IO.File]::ReadAllText($ini)
Assert-That ($restored -ceq $original.Replace('ResX=1920','ResX=1921').Replace('PhysXLevel=1','PhysXLevel=0')) 'later user edits lost'
Write-Output 'PASS preserved later edits, SDK and other sections.'
# Remove only the fixture generated here, never a supplied path.
if((Get-Item -LiteralPath $base).Parent.FullName -ne ([IO.Path]::GetFullPath([IO.Path]::GetTempPath())).TrimEnd('\') -or (Split-Path $base -Leaf) -notmatch '^BL2 sandbox [a-f0-9]{32}$' -or (Get-ChildItem -LiteralPath $base -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1)){throw 'Unexpected fixture path'}
[IO.Directory]::Delete($base,$true)
