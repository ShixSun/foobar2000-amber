# Amber（存在问题，待修正）

**foobar2000 琥珀主题 / An amber-toned, coverflow-centric theme for foobar2000 v2 (x64)**

[![GitHub release](https://img.shields.io/github/v/release/ShixSun/foobar2000-amber?include_prereleases&label=latest)](https://github.com/ShixSun/foobar2000-amber/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![foobar2000](https://img.shields.io/badge/foobar2000-v2.0%2B%20(x64)-orange)](https://www.foobar2000.org/)

> 墙负责"看"，卡负责"读" —— 封面墙浏览 + 极简播放卡 + 全局琥珀暖色体系。  
> 全部面板为原创 JSplitter 脚本，由 [ShixSun](https://github.com/ShixSun) 与 Claude 共同设计打造。

![预览图](docs/screenshot-main.png)

## 下载安装 / Download

**[→ 最新版下载 / Latest Release](https://github.com/ShixSun/foobar2000-amber/releases/latest)**

- **推荐：PowerShell 安装器** `install.ps1` — 自动探测 foobar2000、检查组件、一键安装
- **手动：** 解压 zip，把 `amber\` 放进 profile 目录，导入 `themes\amber-lite.fth`

详细步骤见 **[INSTALL.md](INSTALL.md)**

## 特性

- **封面墙**：伪 3D 轮播（倒影/缓动动画/高质量插值），滚轮翻页、双击播放，
  手动浏览后自动回到正在播放的专辑；**右键封面 = 原生菜单作用于整张专辑**；
  **左上角 ⊞ = 专辑总览**——本列表专辑网格陈列（自动定位 + "你在这"描边 + 播放圆点），
  **单击专辑弹曲目卡**（大封面 + 全部曲目，点曲目直接播放），双击播放整张
- **专辑播放卡**：正在播放歌名（点击一键回到该专辑）· 居中播放控制 ·
  **顺序/列表循环/单曲循环/随机四键** · 走字时间；曲目行含 序号/标题/编码码率/时长/年份，
  **队列序号角标**，**行内播放进度推进**（琥珀浅层+播放头细线），自动定位播放行；
  **曲目右键 = foobar2000 原生菜单**（移除/队列/标签/转换/属性…）
- **播放列表侧栏**：计数、琥珀高亮、**正在播放标记**、右键管理（新建/重命名/删除带确认）、
  **全局搜索结果面板**——检索所有列表、陈列全部匹配、点击跳转
- **联动协议**：面板间通过 `NotifyOthers("cf_album" / "amber_locate")` 通信，可自行扩展
- **五套内置配色**：琥珀/青瓷/绛紫/松墨/铁蓝，改一行全局换装，对比度均达 WCAG AA。
  底色跟随系统「颜色和字体」设置，强调色由脚本叠加

## 快速开始

见 [INSTALL.md](INSTALL.md)。安装器会自动完成全部步骤；手动安装的核心三步：
装 JSplitter → `amber\` 放进 profile → 导入 `themes\amber-lite.fth`。

## 定制

**换配色**：改 [`amber/amber-lib.js`](amber/amber-lib.js) 里的一行，重启生效。

```js
var AMBER_PALETTE = "celadon";
```

内置 `amber`（琥珀，默认）· `celadon`（青瓷）· `plum`（绛紫）·
`pine`（松墨）· `steel`（铁蓝），五套对比度均达 WCAG AA。
细节和自定义方案见 [amber/README.md](amber/README.md#配色方案amber-libjs)。

**调细节**：每个脚本头部都有「可调参数」区（字号/行高/动画速度/倒影高度…）。

## License

[MIT](LICENSE) · 灵感致谢 [foobox](https://github.com/dream7180/foobox-cn)，运行时依赖 JSplitter（请从官方渠道获取）。
第三方组件说明见 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)。

---

## English

**Amber** is an original, amber-toned theme for foobar2000 v2 (64-bit), built around a
pseudo-3D **coverflow** with reflections, eased animation and an **album-grid overview**
(with a per-album track card), a minimal **album card** (now-playing title, centered
transport, four-mode playback order, in-row playback progress, live time, per-track
codec/bitrate info and queue badges), and a **playlist sidebar** with a global search
results panel. All panels are hand-written JSplitter scripts — no third-party
theme dependencies. Colors follow foobar2000's own "Colors and Fonts" settings
(suggested dark base `32,27,20` + highlight `235,165,70`), with amber accents layered
by the scripts.

**Install:** grab `Amber-v*.zip` from [Releases](https://github.com/ShixSun/foobar2000-amber/releases/latest)
and run `install.ps1`, or see [INSTALL.md](INSTALL.md) for the manual route. Requires foobar2000 v2.0+ (x64)
and [JSplitter](https://foobar2000.ru/forum/viewtopic.php?t=6378).

MIT licensed. Designed by [ShixSun](https://github.com/ShixSun) & Claude, 2026.
