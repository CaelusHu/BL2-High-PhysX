#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Install','Verify','Restore','Check')][string]$Action='Check',
    [string]$GameRoot,
    [string]$EngineIni,
    [switch]$Force
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$names=@('d3d9.dll','PhysXLoader.dll','physx_par.txt','par_overlay.txt','par_nofps.txt','par_nokeys.txt','par_bl2_cpu.txt')
$ascii=[Text.Encoding]::GetEncoding(28591) # one byte per character, including non-ASCII INI comments
function Read-JsonFile($path) {
    return ([IO.File]::ReadAllText($path,[Text.Encoding]::UTF8) | ConvertFrom-Json)
}
function File-Hash($path) {
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){throw "缺少文件 $path"}
    return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
}
function Check-Hash($path,$hash) {
    if((File-Hash $path) -ne $hash){throw "文件校验失败或已被其他程序更新，请先检查 $path"}
}
function Check-Local($path) {
    if(Test-Path -LiteralPath $path){
        $info=Get-Item -LiteralPath $path -Force
        if($info.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "请检查文件链接 $path"}
    }
}
function Find-Game {
    $steam=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam').SteamPath
    $dirs=@($steam)
    $libraries=Join-Path $steam 'steamapps\libraryfolders.vdf'
    if(Test-Path -LiteralPath $libraries){
        foreach($line in [IO.File]::ReadAllLines($libraries)){
            if($line -match '^\s*"path"\s+"([^"]+)"'){
                $dirs+=$Matches[1].Replace('\\','\')
            }
        }
    }
    $hits=@(foreach($dir in ($dirs | Select-Object -Unique)){
        $folder=Join-Path $dir 'steamapps\common\Borderlands 2'
        if(Test-Path -LiteralPath "$folder\Binaries\Win32\Borderlands2.exe"){
            [IO.Path]::GetFullPath($folder)
        }
    })
    $hits=@($hits | Sort-Object -Unique)
    if($hits.Count -ne 1){throw '无法唯一定位游戏。请把 Steam 中的 Borderlands 2 游戏根目录拖到对应的 cmd 上，或用 -GameRoot 指定。'}
    return $hits[0]
}
function Read-IniText($path) {
    $raw=[IO.File]::ReadAllBytes($path)
    if($raw -contains 0){throw '检测到 UTF-16 或二进制配置，已停止，保持原文件。'}
    return $ascii.GetString($raw)
}
function Change-Settings($text,$target,$expected=$null) {
    $sections=[regex]::Matches($text,'(?ims)^\[SystemSettings\][ \t]*\r?\n.*?(?=^\[|\z)')
    if($sections.Count -ne 1){throw '需要唯一的 [SystemSettings] 区段。请先从 Steam 启动一次游戏并退出。'}
    $part=$sections[0]
    $section=$part.Value
    foreach($kv in $target.PSObject.Properties){
        $key=$kv.Name
        $pattern='(?im)^([ \t]*'+[regex]::Escape($key)+'[ \t]*=[ \t]*)([^;\r\n]*?)([ \t]*(?:;[^\r\n]*)?)\r?$'
        $found=[regex]::Matches($section,$pattern)
        if($found.Count -ne 1){throw "配置缺少或重复 $key，请先检查游戏生成的 INI。"}
        $v=$found[0].Groups[2]
        if($null -ne $expected -and $v.Value -ne $expected.$key){
            Write-Host "保留你后来修改的设置 $key"
            continue
        }
        $section=$section.Remove($v.Index,$v.Length).Insert($v.Index,[string]$kv.Value)
    }
    return $text.Remove($part.Index,$part.Length).Insert($part.Index,$section)
}
function Replace-Bytes($target,[byte[]]$data) {
    $file=Join-Path ([IO.Path]::GetDirectoryName($target)) ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllBytes($file,$data)
        if([IO.File]::Exists($target)){
            [IO.File]::Replace($file,$target,($file+'.prev'))
            [IO.File]::Delete($file+'.prev')
        }else{[IO.File]::Move($file,$target)}
    }finally{if([IO.File]::Exists($file)){[IO.File]::Delete($file)}}
}
function Assert-Idle {
    foreach($proc in @(Get-Process -Name Borderlands2,Launcher -ErrorAction SilentlyContinue)){
        if($proc.Name -eq 'Borderlands2' -or !$proc.Path -or $proc.Path -ieq "$bin\Launcher.exe"){throw '请先退出游戏和启动器。'}
    }
}
function Verify-Installed {
    foreach($item in $names){Check-Hash "$bin\$item" $manifest.files.$item}
    $text=Read-IniText $EngineIni
    if((Change-Settings $text $profile) -cne $text){throw '当前画质与全高预设不同，请检查游戏设置。'}
    Write-Host '安装文件、CPU 选择标记及全高预设校验通过。'
    foreach($log in 'Borderlands2_d3d9.log','physx_loader.log'){
        if(Test-Path -LiteralPath "$bin\$log"){
            Write-Host "最近一次记录 $log $((Get-Item -LiteralPath "$bin\$log").LastWriteTime)"
            Get-Content -LiteralPath "$bin\$log" | Select-String 'DXVK: \d+\.|Buffer size:|PhysX processor: (CPU|GPU) \(|threads total|parallel flushes|calls parallel' | ForEach-Object {$_.Line}
        }else{Write-Host "尚无 $log 。启动游戏进入场景后退出，再运行一次检查。"}
    }
    if(!(Test-Path -LiteralPath "$backup\state.json")){Write-Host '检测到已有同款文件。本工具未在此处建立备份，还原请用原安装记录。'}
}
function Undo-Changes($state) {
    # Validate both backups before touching the live installation.
    # An earlier restore attempt may already have removed some files.
    Check-Hash "$backup\PhysXLoader.dll" $manifest.steam_loader
    Check-Hash "$backup\WillowEngine.ini" $state.before
    $loader="$bin\PhysXLoader.dll"
    foreach($item in $names){
        $f="$bin\$item"
        Check-Local $f
        if(!(Test-Path -LiteralPath $f)){continue}
        $sha=File-Hash $f
        if($item -eq 'PhysXLoader.dll' -and $sha -eq $manifest.steam_loader){continue}
        if($sha -ne $manifest.files.$item){throw "发现第三方或后续修改，停止还原。先另存并移走 $f"}
    }
    # Use the saved path to keep each backup tied to its original INI.
    if($EngineIni -ine $state.ini){throw 'INI 路径与安装记录不一致，请指定安装时的 -EngineIni。'}
    $orig=Read-IniText "$backup\WillowEngine.ini"
    $curr=Read-IniText $EngineIni
    $unpatched=Change-Settings $orig $profile
    # Later edits take precedence over the values in the preset.
    if($curr -ceq $unpatched -or $curr -ceq $orig){$res=$orig}
    else {
        $saved=[ordered]@{}
        $section=[regex]::Match($orig,'(?ims)^\[SystemSettings\][ \t]*\r?\n.*?(?=^\[|\z)').Value
        foreach($key in $profile.PSObject.Properties.Name){
            $v=[regex]::Match($section,'(?im)^[ \t]*'+[regex]::Escape($key)+'[ \t]*=[ \t]*([^;\r\n]*)')
            $saved[$key]=$v.Groups[1].Value.Trim()
        }
        $res=Change-Settings $curr ([PSCustomObject]$saved) $profile
    }
    if($res -cne $curr){
        Copy-Item -LiteralPath $EngineIni -Destination "$backup\at-restore-$([guid]::NewGuid().ToString('N')).ini"
        Replace-Bytes $EngineIni $ascii.GetBytes($res)
    }
    Replace-Bytes $loader ([IO.File]::ReadAllBytes("$backup\PhysXLoader.dll"))
    foreach($item in $names){
        if($item -eq 'PhysXLoader.dll'){continue}
        $f="$bin\$item"
        if(Test-Path -LiteralPath $f){
            Check-Hash $f $manifest.files.$item
            [IO.File]::Delete($f)
        }
    }
    Check-Hash $loader $manifest.steam_loader
    # The original loader must pass its hash check before we archive the backup.
    $history="$backup-restored-$([guid]::NewGuid().ToString('N'))"
    [IO.Directory]::Move($backup,$history)
    Write-Host "已还原。备份保存在 $history"
}
try {
    if(!(Test-Path -LiteralPath "$root\manifest.json")){throw '此处是源码。请先构建，或下载 Releases 的完整 Windows 包并解压。'}
    $manifest=Read-JsonFile "$root\manifest.json"
    if($manifest.version -ne '1.0.0' -or (Compare-Object $names @($manifest.files.PSObject.Properties.Name))){throw '安装清单与版本不匹配。'}
    Check-Hash "$root\profiles\high.json" $manifest.profile
    $profile=Read-JsonFile "$root\profiles\high.json"
    if(!$GameRoot){$GameRoot=Find-Game}
    $GameRoot=(Get-Item -LiteralPath $GameRoot).FullName
    $bin=Join-Path $GameRoot 'Binaries\Win32'
    $backup=Join-Path $GameRoot '.BL2-High-PhysX-backup'
    $loader="$bin\PhysXLoader.dll"
    $cfg="$backup\state.json"
    if(!$EngineIni){$EngineIni=Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\Borderlands 2\WillowGame\Config\WillowEngine.ini'}
    if(!(Test-Path -LiteralPath "$bin\Borderlands2.exe" -PathType Leaf)){throw '找不到 Borderlands2.exe，请选择游戏根目录。'}
    if(!(Test-Path -LiteralPath $EngineIni -PathType Leaf)){throw '请从 Steam 启动到主菜单再退出以生成 WillowEngine.ini。'}
    $EngineIni=(Get-Item -LiteralPath $EngineIni).FullName
    if([IO.Path]::GetFileName($EngineIni) -ine 'WillowEngine.ini'){throw '请指定 WillowEngine.ini。'}
    Write-Host "游戏目录 $GameRoot"
    Write-Host "画质配置 $EngineIni"
    Check-Local $backup
    Check-Local $EngineIni
    if($Action -in 'Check','Install'){
        foreach($file in $loader,$EngineIni){
            if((Get-Item -LiteralPath $file).Attributes -band [IO.FileAttributes]::ReadOnly){throw "文件处于只读状态，请先检查 $file"}
        }
        if($env:PXPAR_PHYSX_PROCESSOR -and $env:PXPAR_PHYSX_PROCESSOR -ine 'cpu'){throw '环境变量 PXPAR_PHYSX_PROCESSOR 会覆盖本地 CPU 标记，已停止。'}
    }
    if($Action -eq 'Verify'){Verify-Installed;return}
    Assert-Idle
    if($Action -eq 'Restore'){
        if(!(Test-Path -LiteralPath $cfg)){throw '本安装器在此处没有备份。请用原安装记录恢复。'}
        foreach($file in 'state.json','WillowEngine.ini','PhysXLoader.dll'){Check-Local "$backup\$file"}
        $state=Read-JsonFile $cfg
        if($state.bin -ine $bin -or $state.version -ne $manifest.version -or $state.release -ne (File-Hash "$root\manifest.json")){throw '备份与当前版本或目录不符。'}
        if(!$Force -and (Read-Host '输入 YES 以还原本次安装') -cne 'YES'){Write-Host '已取消。';return}
        Undo-Changes $state
        return
    }
    foreach($item in $names){Check-Hash "$root\payload\$item" $manifest.files.$item}
    if(Test-Path -LiteralPath $backup){throw '已有本项目备份。请先运行 Verify 或 Restore，避免覆盖旧备份。'}
    foreach($item in $names){
        Check-Local "$bin\$item"
        if($item -ne 'PhysXLoader.dll' -and (Test-Path -LiteralPath "$bin\$item")){throw "已有 $item，停止以保护已有安装。请先用 Verify 检查。"}
    }
    foreach($other in 'dxvk.conf','par_sphsplit.txt','par_nosph.txt','par_nocoll.txt','physx_core.txt','par_control.txt'){
        if(Test-Path -LiteralPath "$bin\$other"){throw "发现其他渲染或物理配置 $other，请先检查。"}
    }
    Check-Hash $loader $manifest.steam_loader
    $old=Read-IniText $EngineIni
    $new=Change-Settings $old $profile
    foreach($line in (Compare-Object ($old -split '\r?\n') ($new -split '\r?\n'))){
        Write-Host "$($line.SideIndicator) $($line.InputObject)"
    }
    if($Action -eq 'Check'){Write-Host '预检完成，未写入文件。';return}
    if(!$Force -and (Read-Host '输入 YES 以备份并安装到上面的游戏目录') -cne 'YES'){Write-Host '已取消。';return}
    Assert-Idle
    $state=[ordered]@{version=$manifest.version;bin=$bin;ini=$EngineIni;before=(File-Hash $EngineIni);release=(File-Hash "$root\manifest.json")}
    if((Read-IniText $EngineIni) -cne $old){throw '配置刚被修改，请重试。'}
    $null=New-Item -Path $backup -ItemType Directory -ErrorAction Stop
    Copy-Item -LiteralPath $loader,$EngineIni -Destination $backup
    Check-Hash "$backup\PhysXLoader.dll" $manifest.steam_loader
    Check-Hash "$backup\WillowEngine.ini" $state.before
    [IO.File]::WriteAllText($cfg,($state | ConvertTo-Json),[Text.UTF8Encoding]::new($false))
    try {
        foreach($item in $names){
            if($item -eq 'PhysXLoader.dll'){continue}
            [IO.File]::Copy("$root\payload\$item","$bin\$item",$false)
        }
        Check-Hash $loader $manifest.steam_loader
        Replace-Bytes $loader ([IO.File]::ReadAllBytes("$root\payload\PhysXLoader.dll"))
        if($new -cne $old){Replace-Bytes $EngineIni $ascii.GetBytes($new)}
        Verify-Installed
    }catch{
        $why=$_.Exception.Message
        Write-Warning '安装中断，尝试按备份回退。'
        Undo-Changes ([pscustomobject]$state)
        throw $why
    }
    Write-Host "安装成功。备份位于 $backup"
} catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
}
