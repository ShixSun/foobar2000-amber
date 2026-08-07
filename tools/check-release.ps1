<#
.SYNOPSIS
    Amber 发布门禁 —— 打 tag 之前本地跑一遍，CI 跑的是同一个脚本。

.DESCRIPTION
    五道检查，任何一道不过就以非零退出码结束：

      1. amber\*.js 保留 UTF-8 BOM      —— 丢 BOM = 面板内中文乱码
      2. *.fth 不含本机绝对路径          —— 会把你的媒体库目录发给所有用户
      3. *.fth 不含 foobox / 第三方残留  —— GPL-3.0 与本仓库 MIT 的许可冲突
      4. 仓库内无第三方二进制            —— 再分发许可未确认
      5. 版本号只有 manifest.json 一个来源 —— 副本会漂

.PARAMETER Root
    仓库根目录。默认为本脚本的上一级。

.EXAMPLE
    .\tools\check-release.ps1
#>
[CmdletBinding()]
param([string]$Root = '')

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

if (-not $Root) {
    $here = $PSScriptRoot
    if (-not $here) { $here = Split-Path -Parent $MyInvocation.MyCommand.Definition }
    $Root = [IO.Path]::GetDirectoryName($here)
}
$Root = (Resolve-Path -LiteralPath $Root).Path

$script:Failed = 0
function Pass ($m) { Write-Host "  PASS  $m" -ForegroundColor Green }
function Fail ($m) { Write-Host "  FAIL  $m" -ForegroundColor Red; $script:Failed++ }
function Note ($m) { Write-Host "        $m" -ForegroundColor DarkGray }

Write-Host ''
Write-Host "Amber 发布门禁 — $Root"
Write-Host '------------------------------------------------------------'

# 反斜杠用 [char]92 构造，避开 YAML/shell/PowerShell/regex 的多层转义
$BS = [string][char]92

function Get-AsciiText ($path) {
    return [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($path))
}

function Get-RepoFiles ($filter) {
    return Get-ChildItem -LiteralPath $Root -Filter $filter -Recurse -File -ErrorAction SilentlyContinue |
           Where-Object { $_.FullName -notlike "*$BS.git$BS*" -and $_.FullName -notlike "*${BS}dist$BS*" }
}

# ------------------------------------------------------------
# 门禁 1 — UTF-8 BOM
# ------------------------------------------------------------
Write-Host ''
Write-Host '[1/5] amber\*.js 的 UTF-8 BOM'
$js = @(Get-RepoFiles '*.js' | Where-Object { $_.FullName -like "*${BS}amber$BS*" })
if ($js.Count -eq 0) {
    Fail 'amber\ 下没找到任何 .js —— 安装包会是空的'
} else {
    $noBom = @()
    foreach ($f in $js) {
        $b = [IO.File]::ReadAllBytes($f.FullName)
        if ($b.Length -lt 3 -or $b[0] -ne 0xEF -or $b[1] -ne 0xBB -or $b[2] -ne 0xBF) {
            $noBom += $f.Name
        }
    }
    if ($noBom.Count -gt 0) {
        Fail ("缺少 BOM：" + ($noBom -join ', '))
        Note '确认 .gitattributes 含 "* -text"，然后重新 checkout'
    } else {
        Pass "$($js.Count) 个脚本 BOM 完好"
    }
}

# ------------------------------------------------------------
# 门禁 2 — 布局文件里的本机绝对路径
# ------------------------------------------------------------
Write-Host ''
Write-Host '[2/5] 布局文件不含本机绝对路径'
# 盘符 + 冒号 + 必须紧跟反斜杠。不加这个强制反斜杠，
# "Search Box: Scope" 之类的属性键会被误判成路径。
$pathRe = '[A-Za-z]:' + [regex]::Escape($BS) + '[A-Za-z0-9_. \-' + [regex]::Escape($BS) + ']{2,}'

# 组件自身写死的字段（Spectrum Analyzer 存 profile 路径）。经 sanitize-fth.py
# 归一化成这个值后不含用户身份信息，导入方也不读取，故降级为提示。
# 与 tools/inspect-fth.py 的 BENIGN_PATHS 必须保持一致。
$benignPaths = @('C:' + $BS + 'foobar2000' + $BS + 'profile')

# 文档与脚本里刻意写出的示例路径。新增绝对路径时必须在此显式登记，
# 逼一次人工判断：这是示例，还是又漏了一条本机路径？
# 曾经发生过：从 .fth 清掉的路径被抄进 REBUILD-THEME.md 当说明，换个文件继续泄漏。
#
# 逐条 Add，不用跨行的 @(...) 字面量：那种写法里的 'a' + $BS + 'b' 会被
# 当成续行的串联表达式，四个元素静默塌成一个字符串，白名单直接失效。
$allowPaths = New-Object System.Collections.Generic.List[string]
[void]$allowPaths.Add('D:' + $BS + 'foobar2000' + $BS + 'profile')
[void]$allowPaths.Add('D:' + $BS + 'fb2k-clean' + $BS)
[void]$allowPaths.Add('D:' + $BS + 'fb2k-clean' + $BS + 'profile' + $BS + 'amber' + $BS)
[void]$allowPaths.Add('D:' + $BS + 'foobar2000' + $BS + 'profile' + $BS + 'amber-backup-20260807-101500')

# .fth 是导出产物，路径是无意带上的 -> 只放过组件归一化字段
# 文本文件是手写的，示例路径合理 -> 放过白名单
$scan = @(Get-RepoFiles '*.fth') +
        @(Get-RepoFiles '*.md') + @(Get-RepoFiles '*.ps1') +
        @(Get-RepoFiles '*.js') + @(Get-RepoFiles '*.yml')
$fth = @(Get-RepoFiles '*.fth')

if ($fth.Count -eq 0) { Note '仓库内暂无 .fth（重建中属正常）' }

$leaky = 0
foreach ($f in $scan) {
    $txt = Get-AsciiText $f.FullName
    # 注册表键（HKLM: / HKCU: 开头）尾部会长得像盘符路径，先整体中和掉，
    # 否则 install.ps1 里的注册表探测代码会被判成本机路径泄漏。
    $txt = [regex]::Replace($txt, 'HK[A-Za-z_]*:', 'HKREG_')

    # 用 List[string] 显式拼白名单。早先写成 $ok = if (...) {a} else {a+b}，
    # 数组在赋值时会被展平/塌陷，白名单静默失效 —— 门禁于是误报每一条示例路径。
    $ok = New-Object System.Collections.Generic.List[string]
    foreach ($p in $benignPaths) { [void]$ok.Add($p) }
    if ($f.Extension -ne '.fth') {
        foreach ($p in $allowPaths) { [void]$ok.Add($p) }
    }

    $all = @([regex]::Matches($txt, $pathRe) |
             ForEach-Object { $_.Value.Trim() } | Select-Object -Unique)
    $hits = @($all | Where-Object { -not $ok.Contains($_) })

    if ($hits.Count -gt 0) {
        $leaky++
        Fail "$($f.Name) 含本机路径：$($hits -join ' | ')"
        if ($f.Extension -eq '.fth') {
            Note '跑 python tools\sanitize-fth.py 旧.fth 新.fth 抹除，'
            Note '或按 docs\REBUILD-THEME.md 重建（导出前清空媒体库监视目录）'
        } else {
            Note '手写文件里的路径请改成占位符；确属示例则登记进 $allowPaths'
        }
    }
    foreach ($b in @($all | Where-Object { $benignPaths -contains $_ })) {
        Note "$($f.Name)：$b（组件写死字段，已归一化）"
    }
}
if ($leaky -eq 0) { Pass "$($scan.Count) 个文件无本机路径泄漏" }

# ------------------------------------------------------------
# 门禁 3 — foobox / 第三方脚本配置残留
# ------------------------------------------------------------
Write-Host ''
Write-Host '[3/5] 布局文件无 foobox 残留'
$needles = @('foobox', 'Search Box:', '_PROPERTY:', 'PlaylistManager')
if ($fth.Count -eq 0) {
    Note '跳过（无 .fth）'
} else {
    foreach ($f in $fth) {
        $txt = Get-AsciiText $f.FullName
        $found = @($needles | Where-Object { $txt.Contains($_) })
        if ($found.Count -gt 0) {
            Fail "$($f.Name) 残留第三方配置键：$($found -join ', ')"
            Note 'foobox 为 GPL-3.0，本仓库为 MIT；且 README 声明「零第三方主题依赖」'
            Note '按 docs/REBUILD-THEME.md 从空白布局重建'
        } else {
            Pass "$($f.Name) 纯净"
        }
    }
}

# ------------------------------------------------------------
# 门禁 4 — 第三方二进制
# ------------------------------------------------------------
Write-Host ''
Write-Host '[4/5] 无第三方二进制'
$bin = @()
foreach ($pat in '*.dll', '*.exe', '*.fb2k-component') { $bin += @(Get-RepoFiles $pat) }
if ($bin.Count -gt 0) {
    Fail ("存在二进制：" + (($bin | ForEach-Object { $_.Name }) -join ', '))
    Note '组件请引导用户从官方渠道下载，不要随包分发（再分发许可未确认）'
} else {
    Pass '无二进制文件'
}

# ------------------------------------------------------------
# 门禁 5 — 版本号只有一个来源
# manifest.json 是唯一来源。凡是把版本号又抄一遍的文件都会漂，
# v1.4.0 发布时 amber\README.md 就已经落后到 v1.2 而无人察觉。
# ------------------------------------------------------------
Write-Host ''
Write-Host '[5/5] 版本号一致性'
$manifestPath = Join-Path $Root 'manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath)) {
    Fail 'manifest.json 不存在 —— 它是版本号的唯一来源'
} else {
    $version = ([IO.File]::ReadAllText($manifestPath, [Text.Encoding]::UTF8) |
                ConvertFrom-Json).version
    if (-not $version) {
        Fail 'manifest.json 里没有 version 字段'
    } else {
        Note "manifest.json 声明 $version"
        # 副本处只写主次版本（v1.4），补丁号变动不必跟着改文档
        $short  = ($version -split '\.')[0..1] -join '.'
        $copies = @(
            @{ Path = 'amber/README.md'; Pattern = '(?m)^#\s+.*?v(\d+\.\d+)' }
        )
        $drift = 0
        foreach ($c in $copies) {
            $p = Join-Path $Root $c.Path
            if (-not (Test-Path -LiteralPath $p)) { continue }
            $m = [regex]::Match([IO.File]::ReadAllText($p, [Text.Encoding]::UTF8), $c.Pattern)
            if (-not $m.Success) {
                Fail "$($c.Path) 找不到版本号标题 —— 门禁失效，请更新此处的 Pattern"
                $drift++
            } elseif ($m.Groups[1].Value -ne $short) {
                Fail "$($c.Path) 写的是 v$($m.Groups[1].Value)，应为 v$short"
                $drift++
            }
        }
        if ($drift -eq 0) { Pass "副本与 manifest 一致（v$short）" }
    }
}

# ------------------------------------------------------------
Write-Host ''
Write-Host '------------------------------------------------------------'
if ($script:Failed -gt 0) {
    Write-Host "  $script:Failed 项未通过 —— 尚不可发布" -ForegroundColor Red
    Write-Host ''
    exit 1
}
Write-Host '  全部通过 —— 可以打 tag 发布' -ForegroundColor Green
Write-Host ''
exit 0
