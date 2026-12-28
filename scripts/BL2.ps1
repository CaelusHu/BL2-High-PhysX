#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Install','Verify','Restore','Check')][string]$Action='Check',
    [string]$GameRoot,
    [switch]$Force
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$fixedFiles=@('d3d9.dll','PhysXLoader.dll','par_overlay.txt','par_nofps.txt','par_nokeys.txt','par_bl2_cpu.txt')
$threadFile='physx_par.txt'
$names=$fixedFiles+$threadFile
function Get-PhysXThreads([int]$available) {
    if($available -ge 12){return 8}
    if($available -ge 7){return 6}
    if($available -ge 5){return 4}
    if($available -ge 2){return 2}
    return 0
}
function Get-AvailableProcessors {
    $mask=[Diagnostics.Process]::GetCurrentProcess().ProcessorAffinity.ToInt64()
    $allowed=([Convert]::ToString($mask,2) -replace '0','').Length
    return [Math]::Min([Environment]::ProcessorCount,$allowed)
}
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
    Write-Host 'DXVK 和 PhysX 组件校验通过。'
    foreach($log in 'Borderlands2_d3d9.log','physx_loader.log'){
        if(Test-Path -LiteralPath "$bin\$log"){
            Write-Host "最近一次记录 $log $((Get-Item -LiteralPath "$bin\$log").LastWriteTime)"
            Get-Content -LiteralPath "$bin\$log" | Select-String 'DXVK: \d+\.|Buffer size:|PhysX processor: (CPU|GPU) \(|threads total|parallel flushes|calls parallel' | ForEach-Object {$_.Line}
        }else{Write-Host "尚无 $log 。启动游戏进入场景后退出，再运行一次检查。"}
    }
    if(!(Test-Path -LiteralPath "$backup\state.json")){Write-Host '检测到已有同款文件。本工具未在此处建立备份，还原请用原安装记录。'}
}
function Undo-Changes {
    # Validate the original loader before touching the live installation.
    # An earlier restore attempt may already have removed some files.
    Check-Hash "$backup\PhysXLoader.dll" $manifest.steam_loader
    $needsLoader=$true
    # User changes to any managed file must be detected before the first write.
    foreach($item in $names){
        $f="$bin\$item"
        Check-Local $f
        if(!(Test-Path -LiteralPath $f)){continue}
        $sha=File-Hash $f
        if($item -eq 'PhysXLoader.dll' -and $sha -eq $manifest.steam_loader){
            $needsLoader=$false
            continue
        }
        if($sha -ne $manifest.files.$item){throw "发现第三方或后续修改，停止还原。先另存并移走 $f"}
    }
    # Leave a pristine loader in place when a sharing violation blocked installation.
    if($needsLoader){
        Replace-Bytes $loader ([IO.File]::ReadAllBytes("$backup\PhysXLoader.dll"))
    }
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
    if($manifest.version -ne '1.1.0' -or (Compare-Object $fixedFiles @($manifest.files.PSObject.Properties.Name))){throw '安装清单与版本不匹配。'}
    if(!$GameRoot){$GameRoot=Find-Game}
    $GameRoot=(Get-Item -LiteralPath $GameRoot).FullName
    $bin=Join-Path $GameRoot 'Binaries\Win32'
    $backup=Join-Path $GameRoot '.BL2-High-PhysX-backup'
    $loader="$bin\PhysXLoader.dll"
    $cfg="$backup\state.json"
    if(!(Test-Path -LiteralPath "$bin\Borderlands2.exe" -PathType Leaf)){throw '找不到 Borderlands2.exe，请选择游戏根目录。'}
    Write-Host "游戏目录 $GameRoot"
    Check-Local $backup
    if($Action -in 'Check','Install'){
        $available=Get-AvailableProcessors
        $threads=Get-PhysXThreads $available
        if($threads -eq 0){
            Write-Host "可用逻辑处理器 $available，关闭 PhysX 并行计算。"
        }else{
            Write-Host "可用逻辑处理器 $available，PhysX 总线程数 $threads。"
        }
        if($env:PXPAR -or $env:PXPAR_NOHOOK){Write-Warning 'PXPAR 或 PXPAR_NOHOOK 环境变量可能覆盖本次 PhysX 并行设置。'}
        if((Get-Item -LiteralPath $loader).Attributes -band [IO.FileAttributes]::ReadOnly){throw "文件处于只读状态，请先检查 $loader"}
        if($env:PXPAR_PHYSX_PROCESSOR -and $env:PXPAR_PHYSX_PROCESSOR -ine 'cpu'){throw '环境变量 PXPAR_PHYSX_PROCESSOR 会覆盖本地 CPU 标记，已停止。'}
    }elseif(Test-Path -LiteralPath $cfg){
        foreach($file in 'state.json','PhysXLoader.dll'){Check-Local "$backup\$file"}
        $state=Read-JsonFile $cfg
        if($state.bin -ine $bin -or $state.version -ne $manifest.version -or $state.release -ne (File-Hash "$root\manifest.json")){throw '备份与当前版本或目录不符。'}
        $threads=$state.threads
    }elseif($Action -eq 'Restore'){
        throw '本安装器在此处没有备份。请用原安装记录恢复。'
    }else{
        # Existing manual installations have no installer record.
        $threads=([IO.File]::ReadAllText("$bin\$threadFile") -split ' ')[0]
    }
    if("$threads" -notmatch '^(0|2|4|6|8)$'){throw 'PhysX 线程配置无效。'}
    $threadBytes=[Text.Encoding]::ASCII.GetBytes("$threads 0")
    $stream=[IO.MemoryStream]::new($threadBytes)
    try {
        $threadHash=(Get-FileHash -InputStream $stream -Algorithm SHA256).Hash
    }finally{$stream.Dispose()}
    $manifest.files | Add-Member -NotePropertyName $threadFile -NotePropertyValue $threadHash
    if($Action -eq 'Verify'){Verify-Installed;return}
    Assert-Idle
    if($Action -eq 'Restore'){
        if(!$Force -and (Read-Host '输入 YES 以还原本次安装') -cne 'YES'){Write-Host '已取消。';return}
        Undo-Changes
        return
    }
    foreach($item in $fixedFiles){Check-Hash "$root\payload\$item" $manifest.files.$item}
    if(Test-Path -LiteralPath $backup){throw '已有本项目备份。请先运行 Verify 或 Restore，避免覆盖旧备份。'}
    foreach($item in $names){
        Check-Local "$bin\$item"
        if($item -ne 'PhysXLoader.dll' -and (Test-Path -LiteralPath "$bin\$item")){throw "已有 $item，停止以保护已有安装。请先用 Verify 检查。"}
    }
    foreach($other in 'dxvk.conf','par_sphsplit.txt','par_nosph.txt','par_nocoll.txt','physx_core.txt','par_control.txt'){
        if(Test-Path -LiteralPath "$bin\$other"){throw "发现其他渲染或物理配置 $other，请先检查。"}
    }
    Check-Hash $loader $manifest.steam_loader
    if($Action -eq 'Check'){Write-Host '预检完成，未写入文件。';return}
    if(!$Force -and (Read-Host '输入 YES 以备份并安装到上面的游戏目录') -cne 'YES'){Write-Host '已取消。';return}
    Assert-Idle
    $state=[ordered]@{version=$manifest.version;bin=$bin;threads=$threads;release=(File-Hash "$root\manifest.json")}
    $null=New-Item -Path $backup -ItemType Directory -ErrorAction Stop
    Copy-Item -LiteralPath $loader -Destination $backup
    Check-Hash "$backup\PhysXLoader.dll" $manifest.steam_loader
    [IO.File]::WriteAllText($cfg,($state | ConvertTo-Json),[Text.UTF8Encoding]::new($false))
    try {
        foreach($item in $fixedFiles){
            if($item -eq 'PhysXLoader.dll'){continue}
            [IO.File]::Copy("$root\payload\$item","$bin\$item",$false)
        }
        $outputFile=[IO.File]::Open("$bin\$threadFile",[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        try {$outputFile.Write($threadBytes,0,$threadBytes.Length)} finally {$outputFile.Dispose()}
        Check-Hash $loader $manifest.steam_loader
        Replace-Bytes $loader ([IO.File]::ReadAllBytes("$root\payload\PhysXLoader.dll"))
        Verify-Installed
    }catch{
        $why=$_.Exception.Message
        Write-Warning '安装中断，尝试按备份回退。'
        Undo-Changes
        throw $why
    }
    Write-Host "安装成功。备份位于 $backup"
} catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
}
