// ============================================================
//  amber-lib.js — Amber 主题公共库 (独立, 不依赖 foobox)
//  被 amber 目录下所有面板引用
// ============================================================

// ---------- 基础工具 ----------
function RGBA(r, g, b, a) { return ((a << 24) | (r << 16) | (g << 8) | (b)); }
function RGB(r, g, b) { return (0xff000000 | (r << 16) | (g << 8) | (b)); }
var c_black = RGB(0, 0, 0);
var c_white = RGB(255, 255, 255);

ColorTypeDUI = { text: 0, background: 1, highlight: 2, selection: 3 };

function toRGB(c) { return [(c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff]; }

function blendColors(c1, c2, factor) {
	var a = toRGB(c1), b = toRGB(c2);
	var r = Math.round(a[0] + factor * (b[0] - a[0]));
	var g = Math.round(a[1] + factor * (b[1] - a[1]));
	var bl = Math.round(a[2] + factor * (b[2] - a[2]));
	return (0xff000000 | (r << 16) | (g << 8) | (bl));
}

var zdpi = 1;
function z(value) { return Math.round(value * zdpi); }

// ---------- 配色方案 ----------
// 换一行 AMBER_PALETTE 即可全局换装 —— 所有面板都 include 本文件。
// 想自定义又不想被升级覆盖：用 amber\palette-user.js，做法见下方 AMBER_PALETTES 之后。
var AMBER_PALETTE = "amber";

var AMBER_PALETTES = {
	// 琥珀 —— 默认。暖炭底 + 琥珀金
	amber: {
		accent: 0xFFEBA546,   // 强调色 RGB(235,165,70)
		row:    0xFF8A6228,   // 选中行/当前项背景
		sel:    0xFF41341F,   // 次级选中
		txtOn:  0xFFFFF3DC,   // 强调色底上的文字
		bg:     0             // 0 = 跟随系统背景色
	},
	// 青瓷 —— 冷调，配深蓝灰底
	celadon: {
		accent: 0xFF6FC2B0,
		row:    0xFF2F6A61,
		sel:    0xFF1E3A36,
		txtOn:  0xFFEAFBF7,
		bg:     0
	},
	// 绛紫 —— 偏冷的紫红，配深紫底
	plum: {
		accent: 0xFFC77DBB,
		row:    0xFF6B3B64,
		sel:    0xFF3A2137,
		txtOn:  0xFFFBEEF8,
		bg:     0
	},
	// 松墨 —— 低饱和绿，接近单色，适合长时间阅读列表
	pine: {
		accent: 0xFF8FB573,
		row:    0xFF4A5F3C,
		sel:    0xFF2A3324,
		txtOn:  0xFFF2F7EC,
		bg:     0
	},
	// 铁蓝 —— 中性偏冷，配纯黑或深灰底
	steel: {
		accent: 0xFF7BA7D4,
		row:    0xFF3A5771,
		sel:    0xFF21303D,
		txtOn:  0xFFEDF4FB,
		bg:     0
	}
};

// 用户覆盖（可选）：想自定义又不想被升级冲掉，就在 amber\ 下新建
// palette-user.js，然后把下面这一行的注释去掉。文件里可以改
// AMBER_PALETTE，也可以往 AMBER_PALETTES 里塞自己的方案。
//
// 默认注释掉而不是用 try/catch 包住：JSplitter 的 include 失败是组件级
// 报错，未确认能否被 JS 的 catch 拦下。万一拦不下，没建这个文件的用户
// （也就是绝大多数人）每个面板都会直接崩。让想用的人手动开，代价只是
// 多一步；反过来赌错的代价是所有人开箱即坏。
//
// include(fb.ProfilePath + 'amber\\palette-user.js');

var _amber_p = AMBER_PALETTES[AMBER_PALETTE] || AMBER_PALETTES.amber;

// ---------- Amber 调色板 ----------
// 这五个变量是各面板实际读取的量。直接改这里也行，但换整套配色
// 请改上面的 AMBER_PALETTE —— 五个值会一起变，不会调出不协调的组合。
var AMBER_ACCENT = _amber_p.accent;  // 强调色, 0 = 跟随系统高亮
var AMBER_ROW    = _amber_p.row;     // 选中行/当前项背景
var AMBER_SEL    = _amber_p.sel;     // 次级选中
var AMBER_TXT_ON = _amber_p.txtOn;   // 强调色底上的文字
var AMBER_BG     = _amber_p.bg;      // 面板背景, 0 = 跟随系统背景色(推荐)
