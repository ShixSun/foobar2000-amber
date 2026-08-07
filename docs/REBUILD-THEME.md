# 重建 theme.fth —— 操作清单

这一步必须在 foobar2000 里手工做，脚本无法代劳（`.fth` 是 DUI 私有二进制格式，
只能由 foobar2000 自己导出）。做完之后 `release.yml` 的三道门禁才会通过。

## 为什么要重建

现有 `theme.fth`（v1.2，321 KB）是从一份 foobox 布局改出来的，里面残留着：

**1. foobox 及其引用脚本的配置键**

```
"foobox.Show.menu.bar": true,
"foobox.background.color.by.cover": true,
"foobox.cover.folder.name": "cover.jpg;folder.jpg",
"_PROPERTY: Lock to Library playlist": true,      ← br3tt 脚本
"Search Box: Scope": 0,                            ← Asion 搜索框
"_PROPERTY.PlaylistManager.ShowTotalItems": true,
```

foobox 是 **GPL-3.0**，本仓库声明 **MIT**，README 里还写着「零第三方主题依赖」。
配置键本身算数据不算代码，未必构成衍生作品，但这个模糊地带不值得带进公开发布物。

**2. 你的本机绝对路径**

```
<盘符>:\<你的 foobar2000 目录>\profile
*$<盘符>:\<你的音乐目录>          ← 媒体库监视目录，会发给每个用户
```

本文刻意不写出实际泄漏的路径值。把它们从 `.fth` 清掉、再抄进文档当
说明，等于换个文件继续泄漏 —— 门禁扫 `*.md`，就是为了拦这种搬运。
自查用 `python tools\inspect-fth.py <你的.fth>`，它会打印真实命中值。

**3. 未声明的可选组件引用**

```
ESLyricW
Spectrum Analyzer
$60BC568B-14CE-4E27-8AE3-65FEBFDF95EF
```

这三条对应 INSTALL.md 里那句「装上或在布局编辑模式里替换该面板」——
默认布局依赖面太宽，是新用户装完就报「包未找到」的根因。

## 目标产物

两个布局，都放进 `themes\`：

| 文件 | 依赖 | 定位 |
|---|---|---|
| `themes/amber-lite.fth` | **只要 JSplitter** | 默认。装完必定能跑 |
| `themes/amber-full.fth` | + ESLyric + Spectrum Analyzer | 完整体验 |

`amber-lite` 做默认是关键决定：它把「装不上」这一整类问题从根上消掉。

---

## 操作步骤

### 0. 准备一个干净的 profile（强烈建议）

不要在日常使用的 profile 里做，否则很容易把媒体库路径、播放列表、
个人配置又带进导出结果。

1. 下载 foobar2000 v2 x64 **便携版**，解压到 `D:\fb2k-clean\`
2. 只装一个组件：JSplitter
3. **不要添加任何媒体库目录**（这是路径泄漏的唯一来源）
4. 把仓库的 `amber\` 复制到 `D:\fb2k-clean\profile\amber\`

如果一定要用现有 profile：先到 参数选择 → 媒体库 里把所有监视目录移除，
导出后再加回来。

### 1. 清空布局

参数选择 → 显示 → 默认用户界面 → 布局 →
选一个最简模板（如 `Simple`），或直接把现有布局全部删成一个空面板。

确认起点是干净的：布局树里不应该剩任何 foobox 相关面板。

### 2. 搭 amber-lite

三栏结构，全部用 **JS 分离器（JSplitter）** 面板：

```
┌──────────┬───────────────────────────┬──────────────┐
│ playlists│        coverflow          │  albumcard   │
│  ~200px  │         (弹性)            │   ~420px     │
└──────────┴───────────────────────────┴──────────────┘
```

每个面板右键 → 配置 → **把 JSplitter 自带的模板代码全部删光**，只留一行：

```javascript
include(fb.ProfilePath + 'amber\\playlists.js');
```

```javascript
include(fb.ProfilePath + 'amber\\coverflow.js');
```

```javascript
include(fb.ProfilePath + 'amber\\albumcard.js');
```

> 模板没删干净会报 `redeclaration of let wh`——这条已经在 INSTALL.md 的 FAQ 里。

顺便给每个面板起个名字（面板属性里），导出后就是 `panelId`：
`amber playlists` / `amber coverflow` / `amber album card`。

### 3. 配色

参数选择 → 显示 → 颜色和字体 → 深色方案 → 自定义：

- 背景 `32, 27, 20`（暖炭）
- 高亮 `235, 165, 70`（琥珀）

**做完这步顺手验证一件事**：DUI 的 `.fth` 通常连颜色和字体一起存
（现有文件里能提到 `Segoe UI`，说明字体确实在里面）。导出后拿到另一台
干净机器上导入，看配色是否自动跟过去：

- 跟过去了 → 删掉 INSTALL.md 第 4 步那段手动配色，少一步手工配置
- 没跟过去 → 保留该步骤，并在 README 里写明

### 4. 导出

参数选择 → 显示 → 默认用户界面 → **导出主题** → 存为 `amber-lite.fth`

放到仓库 `themes/amber-lite.fth`。

### 5. 搭 amber-full 并导出

在 amber-lite 基础上加装 ESLyric、Spectrum Analyzer，补进歌词与频谱面板，
导出为 `themes/amber-full.fth`。

### 6. 本地过一遍门禁

```bash
# 应当无输出（无本机绝对路径）
python -c "
import re,glob
for f in glob.glob('themes/*.fth'):
    d=open(f,'rb').read().decode('ascii','ignore')
    h=set(re.findall(r'[A-Za-z]:\\\\+[A-Za-z0-9_\-\\\\. ]{3,}',d))
    if h: print(f,'PATHS:',h)
"

# 应当无输出（无 foobox 残留）
python -c "
import glob
for f in glob.glob('themes/*.fth'):
    d=open(f,'rb').read().decode('ascii','ignore')
    for n in ['foobox','Search Box:','_PROPERTY:','PlaylistManager']:
        if n in d: print(f,'LEFTOVER:',n)
"
```

两条都静默通过后，删掉仓库根目录的旧 `theme.fth`。

### 7. 收尾改动

- `install.ps1` 的 `-Layout` 默认值从 `theme` 改为 `amber-lite`
- INSTALL.md：把手动接线一节的布局路径更新为 `themes\`
- README.md：删掉或修正「零第三方主题依赖」的措辞（amber-full 确实有可选依赖）
- `amber/controls.js` 标着「备用」且专辑卡已内建控制键 —— 建议移入 `extras/`
  或直接删除，减少用户困惑

---

## 完成判据

- [ ] `themes/amber-lite.fth` 在只装 JSplitter 的干净 profile 上零报错
- [ ] `themes/amber-full.fth` 在装齐可选组件后零报错
- [ ] 两个 `.fth` 都通过步骤 6 的两条检查
- [ ] 根目录旧 `theme.fth` 已删除
- [ ] `git tag v1.3.0 && git push --tags` 后 CI 四道门禁全绿
