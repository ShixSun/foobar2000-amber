<#
.SYNOPSIS
    Amber 主题卸载器 —— 依据 install.ps1 留下的备份精确还原安装前状态。

.DESCRIPTION
    默认使用最新的 profile\amber-backup-*\ 备份。备份里的 manifest.json 记录了
    安装前 theme.fth / amber\ 是否存在，因此还原是精确的：
      安装前有   -> 用备份覆盖回去
      安装前没有 -> 删除 Amber 装进去的那一份

.PARAMETER ProfileDir
    显式指定 profile 目录。省略时自动探测（与 install.ps1 同一套逻辑）。

.PARAMETER BackupDir
    显式指定要还原的备份目录。省略时取最新一个。

.PARAMETER KeepBackup
    还原后保留备份目录（默认还原成功后询问是否删除）。

.EXAMPLE
    .\uninstall.ps1
    .\uninstall.ps1 -BackupDir "D:\foobar2000\profile\amber-backup-20260807-101500"
#>
[CmdletBinding()]
param(
    [string]$ProfileDir,
    [string]$BackupDir,
    [switch]$KeepBackup
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

# 面向普通用户：只给一行人话，不甩 PowerShell 堆栈
trap {
    Write-Host ''
    Write-Host "  ×  $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ''
    Write-Host '  备份目录未被删除，可随时重试或手动还原。' -ForegroundColor DarkGray
    Write-Host ''
    exit 1
}

$SrcDir = $PSScriptRoot
if (-not $SrcDir) { $SrcDir = Split-Path -Parent $MyInvocation.MyCommand.Definition }

function Write-Step  ($m) { Write-Host "  ->  $m" }
function Write-Ok    ($m) { Write-Host "  OK  $m" -ForegroundColor Green }
function Write-Warn2 ($m) { Write-Host "  !!  $m" -ForegroundColor Yellow }

Write-Host ''
Write-Host '=========================================='
Write-Host '  Amber — 卸载 / 还原'
Write-Host '=========================================='
Write-Host ''

function Test-Fb2kProfile {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    foreach ($marker in @('configuration', 'user-components-x64', 'user-components',
                          'theme.fth', 'config.sqlite', 'playlists-v2')) {
        if (Test-Path -LiteralPath (Join-Path $Path $marker)) { return $true }
    }
    return $false
}

# ------------------------------------------------------------
# 1. 找到备份（备份目录本身就能反推 profile 目录）
# ------------------------------------------------------------
if ($BackupDir) {
    if (-not (Test-Path -LiteralPath $BackupDir -PathType Container)) {
        throw "指定的备份目录不存在：$BackupDir"
    }
    $backup = (Resolve-Path -LiteralPath $BackupDir).Path
    $target = [IO.Path]::GetDirectoryName($backup)
} else {
    # 定位 profile
    if ($ProfileDir) {
        if (-not (Test-Fb2kProfile -Path $ProfileDir)) {
            throw "指定的 -ProfileDir 不像 foobar2000 profile 目录：$ProfileDir"
        }
        $target = (Resolve-Path -LiteralPath $ProfileDir).Path
    } else {
        $cands = New-Object System.Collections.Generic.List[string]
        if ($env:APPDATA) { [void]$cands.Add((Join-Path $env:APPDATA 'foobar2000-v2')) }
        $d = $SrcDir
        for ($i = 0; $i -lt 4 -and $d; $i++) {
            [void]$cands.Add((Join-Path $d 'profile'))
            $p = [IO.Path]::GetDirectoryName($d)
            if ($p -eq $d) { break }
            $d = $p
        }
        foreach ($key in @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\foobar2000',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\foobar2000',
            'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\foobar2000'
        )) {
            try {
                $loc = (Get-ItemProperty -LiteralPath $key -ErrorAction Stop).InstallLocation
                if ($loc) { [void]$cands.Add((Join-Path $loc 'profile')) }
            } catch { }
        }

        $target = $null
        foreach ($c in $cands) {
            if (Test-Fb2kProfile -Path $c) { $target = (Resolve-Path -LiteralPath $c).Path; break }
        }
        if (-not $target) {
            $manual = Read-Host '  未能自动定位 profile 目录，请粘贴完整路径（回车取消）'
            if (-not $manual) { throw '已取消。' }
            if (-not (Test-Fb2kProfile -Path $manual)) { throw "该目录不像 foobar2000 profile：$manual" }
            $target = (Resolve-Path -LiteralPath $manual).Path
        }
    }

    $found = Get-ChildItem -LiteralPath $target -Directory -Filter 'amber-backup-*' `
                           -ErrorAction SilentlyContinue | Sort-Object Name -Descending
    if (-not $found) {
        throw "在 $target 下找不到任何 amber-backup-* 备份，无法自动还原。`n" +
              "若要手动清理：删除 profile\amber\ 目录，并自行恢复 theme.fth。"
    }
    $backup = $found[0].FullName
    if ($found.Count -gt 1) {
        Write-Step "找到 $($found.Count) 个备份，使用最新的（其余保留不动）"
    }
}

Write-Ok "profile 目录：$target"
Write-Ok "还原自：$backup"

# ------------------------------------------------------------
# 2. 读 manifest（缺失则退化为保守策略）
# ------------------------------------------------------------
$hadTheme = $null
$hadAmber = $null
$scriptsOnly = $false
$mfPath = Join-Path $backup 'manifest.json'
if (Test-Path -LiteralPath $mfPath) {
    try {
        $mf = Get-Content -LiteralPath $mfPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $hadTheme = [bool]$mf.hadThemeFth
        $hadAmber = [bool]$mf.hadAmberDir
        $scriptsOnly = [bool]$mf.scriptsOnly
        if ($mf.version) { Write-Step "该备份来自 Amber $($mf.version)" }
        if ($scriptsOnly) { Write-Step '该备份是脚本升级（-ScriptsOnly），未动过 theme.fth' }
    } catch {
        Write-Warn2 'manifest.json 无法解析，改用备份目录内容推断。'
    }
}
if ($null -eq $hadTheme) { $hadTheme = Test-Path -LiteralPath (Join-Path $backup 'theme.fth') }
if ($null -eq $hadAmber) { $hadAmber = Test-Path -LiteralPath (Join-Path $backup 'amber') }

# ------------------------------------------------------------
# 3. 前置检查
# ------------------------------------------------------------
if (Get-Process -Name 'foobar2000' -ErrorAction SilentlyContinue) {
    throw 'foobar2000 正在运行。请完全退出（含托盘图标）后重新运行卸载器。'
}

Write-Host ''
Write-Host '  将要执行：'
if ($scriptsOnly) {
    Write-Host '    - amber\     <- 用备份覆盖还原（theme.fth 从未被该次安装改动）'
} else {
    if ($hadTheme) { Write-Host '    - theme.fth  <- 用备份覆盖还原' }
    else           { Write-Host '    - theme.fth  <- 删除（安装前不存在）' }
    if ($hadAmber) { Write-Host '    - amber\     <- 用备份覆盖还原' }
    else           { Write-Host '    - amber\     <- 删除（安装前不存在）' }
}
Write-Host ''
$go = Read-Host '  确认继续？(y/N)'
if ($go -notmatch '^[Yy]') { throw '已取消，未做任何改动。' }

# ------------------------------------------------------------
# 4. 还原
# ------------------------------------------------------------
$dstTheme = Join-Path $target 'theme.fth'
$dstAmber = Join-Path $target 'amber'

if ($hadAmber) {
    if (Test-Path -LiteralPath $dstAmber) { Remove-Item -LiteralPath $dstAmber -Recurse -Force }
    Copy-Item -LiteralPath (Join-Path $backup 'amber') -Destination $dstAmber -Recurse -Force
    Write-Step '已还原 amber\'
} elseif (Test-Path -LiteralPath $dstAmber) {
    Remove-Item -LiteralPath $dstAmber -Recurse -Force
    Write-Step '已删除 amber\'
}

if (-not $scriptsOnly) {
    if ($hadTheme) {
        Copy-Item -LiteralPath (Join-Path $backup 'theme.fth') -Destination $dstTheme -Force
        Write-Step '已还原 theme.fth'
    } elseif (Test-Path -LiteralPath $dstTheme) {
        Remove-Item -LiteralPath $dstTheme -Force
        Write-Step '已删除 theme.fth'
    }
}

Write-Host ''
Write-Ok '还原完成。'

# ------------------------------------------------------------
# 5. 备份目录去留
# ------------------------------------------------------------
if (-not $KeepBackup) {
    $rm = Read-Host '  是否删除该备份目录？(y/N)'
    if ($rm -match '^[Yy]') {
        Remove-Item -LiteralPath $backup -Recurse -Force
        Write-Step '备份已删除'
    } else {
        Write-Step "备份保留在 $backup"
    }
} else {
    Write-Step "备份保留在 $backup"
}

Write-Host ''
Write-Host '  启动 foobar2000 即恢复原界面。'
Write-Host ''
