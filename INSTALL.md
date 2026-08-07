# Amber 安装指南 / Installation

foobar2000 独立主题：琥珀暖色 · 封面墙 · 极简播放卡。
所有面板为原创 JSplitter 脚本，零第三方主题依赖。

## 环境要求

- foobar2000 **v2.x 64 位**（v2.24+ 测试通过）
- 必装组件：**JSplitter**（foo_uie_jsplitter，v4.0.4+）

默认布局 `amber-lite` **只依赖 JSplitter**，装上就能跑，不需要任何可选组件。

> 请从组件的官方页面下载，本仓库不分发任何第三方二进制。

## 安装步骤

### 方式一：脚本安装器（推荐）

从 [Releases](https://github.com/ShixSun/foobar2000-amber/releases/latest) 下载
`Amber-v*.zip`，**完整解压**后双击 `install.bat`（或在 PowerShell 里跑 `.\install.ps1`）。
安装器会：

1. 自动探测 profile 目录（`%APPDATA%\foobar2000-v2`、便携版的 `profile\`、注册表安装位置）
2. 校验安装包完整性与脚本的 UTF-8 BOM
3. 检查 foobar2000 是否在运行——**运行中会拒绝安装**（退出时会回写布局，覆盖刚装的文件）
4. 检查 JSplitter 是否就位（缺失只警告，不阻断）
5. **备份现有 `theme.fth` 和 `amber\`** 到 `profile\amber-backup-<时间戳>\`，
   并写入 `manifest.json` 记录安装前状态
6. 写入脚本与布局

装完启动 foobar2000 即可。想还原成安装前的样子：双击 `uninstall.bat`，
它读备份里的 `manifest.json` 精确还原（安装前没有的文件会被删掉，有的会被还原）。

指定 profile 目录或换布局：

    .\install.ps1 -ProfileDir "D:\foobar2000\profile"
    .\install.ps1 -Layout amber-lite -SkipConfirm

### 方式二：手动安装

1. 安装 JSplitter，重启 foobar2000
2. 把 `amber` 整个文件夹放进 foobar2000 的 **profile 目录**
   （便携版 = 安装目录下的 `profile\`；标准版 = `%appdata%\foobar2000-v2\`）
3. 参数选择 → 显示 → 默认用户界面 → **导入主题**，选择 `themes\amber-lite.fth`
4. 配色：参数选择 → 显示 → **颜色和字体** → 深色方案 → 自定义：
   - 背景 `32, 27, 20`（暖炭）
   - 高亮 `235, 165, 70`（琥珀）
5. 启动 foobar2000 完成

## 不用 theme.fth 的手动接线

任何 JSplitter（JS 分离器）面板的「配置」里删光模板、只写一行即可挂载对应面板：

    include(fb.ProfilePath + 'amber\\coverflow.js');   // 封面墙
    include(fb.ProfilePath + 'amber\\albumcard.js');   // 专辑播放卡
    include(fb.ProfilePath + 'amber\\playlists.js');   // 播放列表侧栏
    include(fb.ProfilePath + 'amber\\controls.js');    // 独立播放条(备用)

## 常见问题

- **面板中文乱码** → 脚本文件必须保留 UTF-8 BOM（用支持 BOM 的编辑器保存）
- **「包未找到」报错** → 布局引用的某个组件未安装，装上或在布局编辑模式里替换该面板
- **新建面板报 `redeclaration of let wh`** → 配置框里 JSplitter 自带的模板代码没删干净，删光只留 include 行
- 字号/行高/动画速度等参数都在各脚本头部的「可调参数」区

## 致谢

- 灵感与生态：[foobox](https://github.com/dream7180/foobox-cn)（dream7180）
- 运行时：JSplitter（always_beta）
- 设计与代码：Amber 用户 & Claude，2026-07
