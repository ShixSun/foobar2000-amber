// ============================================================
//  amber coverflow — 伪3D封面轮播 (为琥珀主题定制)
//  用法: 面板脚本只保留一行
//    include(fb.ProfilePath + 'amber\\coverflow.js');
//  滚轮/←→ 切换 · 单击侧面封面居中 · 双击中心/回车 播放该专辑
//  左上角⊞: 专辑总览 — 本列表网格陈列; 单击专辑=曲目卡, 双击=播放整张, Esc 返回
//  数据源: 当前激活的播放列表, 按专辑分组
// ============================================================
window.DefinePanel('amber coverflow', {author: 'amber'});
include(fb.ProfilePath + 'amber\\amber-lib.js');
var zdpi = 1, dark_mode = 0;

// ---------- 可调参数 ----------
var CF_CACHE_PX   = 500;   // 封面缓存分辨率
var CF_SIZE_W     = 0.30;  // 中心封面宽占面板宽比例
var CF_SIZE_H     = 0.62;  // 中心封面高占面板高比例
var CF_STEP       = 0.34;  // 相邻封面间距(相对中心封面)
var CF_CENTER_GAP = 0.24;  // 中心封面两侧额外留白
var CF_SCALE_K    = 0.42;  // 侧面缩小速率
var CF_DIM_K      = 95;    // 侧面压暗速率
var CF_REFL       = 0.32;  // 倒影高度比例
var CF_RANGE      = 4;     // 单侧绘制数量
// ------------------------------

var cfW = 0, cfH = 0;
var cf_albums = [];
var cf_pos = 0, cf_target = 0, cf_animTimer = null;
var cf_srcPl = -1;
var cf_hits = [];
var cf_artCache = {};
var CF_HAS_FLIP = true;

// ---------- 专辑总览 (overlay, 当前列表) ----------
var OV_CELL = 200, OV_GAPX = 24, OV_GAPY = 22, OV_LABELH = 50, OV_HEADH = 48;
var ov_on = false, ov_scroll = 0, ov_totalH = 0;
var ov_hits = [], ov_hover = -1, ov_btnHover = false;
var ov_swallowDbl = 0, ov_swallowUp = false;   // swallowDbl: 时间戳, 500ms 内有效
// 曲目卡 (总览里单击专辑弹出)
var ovd_alb = -1, ovd_tracks = [], ovd_scroll = 0, ovd_hover = -1, ovd_total = "";
var ovd_hits = [], ovd_rect = null, ovd_coverRect = null, ovd_pendTimer = null;

var cf_colBg, cf_colTxt, cf_colSub, cf_colAcc;
var cf_fontTitle = gdi.Font("Microsoft YaHei UI", 32, 1);
var cf_fontSub   = gdi.Font("Microsoft YaHei UI", 18, 0);
var cf_fontNote  = gdi.Font("Segoe UI Symbol", 40, 0);
var cf_fontHead  = gdi.Font("Microsoft YaHei UI", 20, 1);
var cf_fontCell  = gdi.Font("Microsoft YaHei UI", 17, 0);
var cf_fontCsub  = gdi.Font("Microsoft YaHei UI", 14, 0);

var CF_FMT = 0x1 | 0x4 | 0x20 | 0x800 | 0x8000; // center|vcenter|single|noprefix|ellipsis
var CF_FMT_R = 0x2 | 0x4 | 0x20 | 0x800;        // right|vcenter|single|noprefix
var CF_FMT_L = 0x4 | 0x20 | 0x800 | 0x8000;     // left|vcenter|single|noprefix|ellipsis

var CF_TF_KEY  = fb.TitleFormat("[%album artist%]|$if2(%album%,'(单曲)')|[%date%]");
var CF_TF_ALB  = fb.TitleFormat("$if2(%album%,'(单曲)')");
var CF_TF_ART  = fb.TitleFormat("$if2(%album artist%,$if2(%artist%,'未知艺术家'))");
var CF_TF_DATE = fb.TitleFormat("[%date%]");
var CF_TF_NUM   = fb.TitleFormat("$if2($num(%tracknumber%,2),'--')");
var CF_TF_TITLE = fb.TitleFormat("$if2(%title%,%filename%)");
var CF_TF_LEN   = fb.TitleFormat("[%length%]");
var CF_TF_SECS  = fb.TitleFormat("[%length_seconds%]");

function cf_getColors() {
	cf_colBg  = (typeof AMBER_BG != "undefined" && AMBER_BG) ? AMBER_BG : window.GetColourDUI(ColorTypeDUI.background);
	cf_colTxt = window.GetColourDUI(ColorTypeDUI.text);
	cf_colAcc = (typeof AMBER_ACCENT != "undefined" && AMBER_ACCENT) ? AMBER_ACCENT : window.GetColourDUI(ColorTypeDUI.highlight);
	cf_colSub = blendColors(cf_colBg, cf_colTxt, 0.55);
}

function cf_bgParts() {
	return [(cf_colBg >> 16) & 0xFF, (cf_colBg >> 8) & 0xFF, cf_colBg & 0xFF];
}

function cf_clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }

// ---------- 数据 ----------
function cf_build(keepPos) {
	cf_srcPl = plman.ActivePlaylist;
	cf_albums = [];
	ovd_alb = -1; ovd_tracks = [];
	if (cf_srcPl < 0) { window.Repaint(); return; }
	var list = plman.GetPlaylistItems(cf_srcPl);
	var total = list.Count;
	var idx = {};
	for (var i = 0; i < total; i++) {
		var hnd = list[i];
		var key = CF_TF_KEY.EvalWithMetadb(hnd);
		if (idx[key] === undefined) {
			idx[key] = cf_albums.length;
			cf_albums.push({
				key: key,
				name: CF_TF_ALB.EvalWithMetadb(hnd),
				artist: CF_TF_ART.EvalWithMetadb(hnd),
				year: String(CF_TF_DATE.EvalWithMetadb(hnd)).substring(0, 4),
				metadb: hnd,
				firstIdx: i,
				count: 1,
				img: undefined, refl: null, pending: false,
				isPlaying: false
			});
		} else {
			cf_albums[idx[key]].count++;
		}
	}
	cf_markPlaying();
	var n = cf_albums.length;
	if (!keepPos) {
		var start = 0;
		for (var j = 0; j < n; j++) if (cf_albums[j].isPlaying) { start = j; break; }
		cf_pos = cf_target = n ? cf_clamp(start, 0, n - 1) : 0;
		ov_scroll = 0;
		cf_notifyFocus();
	} else {
		cf_pos = cf_clamp(cf_pos, 0, Math.max(0, n - 1));
		cf_target = cf_clamp(Math.round(cf_target), 0, Math.max(0, n - 1));
	}
	window.Repaint();
}

function cf_markPlaying() {
	var npKey = null;
	if (fb.IsPlaying) {
		var np = fb.GetNowPlaying();
		if (np) npKey = CF_TF_KEY.EvalWithMetadb(np);
	}
	for (var i = 0; i < cf_albums.length; i++) cf_albums[i].isPlaying = (npKey !== null && cf_albums[i].key === npKey);
}

// ---------- 封面加载 ----------
function cf_makeRefl(img) {
	if (!img || !CF_HAS_FLIP) return null;
	try {
		var r = img.Clone(0, 0, img.Width, img.Height);
		r.RotateFlip(6); // RotateNoneFlipY
		return r;
	} catch (e) { CF_HAS_FLIP = false; return null; }
}

function cf_ensureArt(i) {
	var a = cf_albums[i];
	if (!a || a.img !== undefined || a.pending) return;
	var c = cf_artCache[a.key];
	if (c) { a.img = c.img; a.refl = c.refl; return; }
	a.pending = true;
	(async function() {
		var img = null;
		try {
			var r = await utils.GetAlbumArtAsyncV2(0, a.metadb, 0, false);
			img = r ? r.image : null;
		} catch (e) { img = null; }
		try {
			if (img) {
				var s = Math.min(CF_CACHE_PX / img.Width, CF_CACHE_PX / img.Height);
				if (s < 1) img = img.Resize(Math.max(1, Math.floor(img.Width * s)), Math.max(1, Math.floor(img.Height * s)), 2);
			}
		} catch (e2) { img = null; }
		a.img = img || null;
		a.refl = cf_makeRefl(a.img);
		a.pending = false;
		cf_artCache[a.key] = { img: a.img, refl: a.refl };
		window.Repaint();
	})();
}

// ---------- 动画 ----------
function cf_animate() {
	if (cf_animTimer) return;
	var last = Date.now();
	cf_animTimer = setInterval(function() {
		var now = Date.now();
		var dt = Math.min(100, now - last);
		last = now;
		var diff = cf_target - cf_pos;
		if (Math.abs(diff) < 0.002) {
			cf_pos = cf_target;
			clearInterval(cf_animTimer);
			cf_animTimer = null;
			cf_notifyFocus();
		} else {
			var k = 1 - Math.exp(-dt / 110);
			cf_pos += diff * k;
		}
		window.Repaint();
	}, 16);
}

// 通知下方播放列表滚动到当前居中的专辑
function cf_notifyFocus() {
	if (!cf_albums.length) return;
	var i = cf_clamp(Math.round(cf_pos), 0, cf_albums.length - 1);
	var a = cf_albums[i];
	if (a && cf_srcPl === plman.ActivePlaylist) {
		window.NotifyOthers("cf_focus", a.firstIdx);
		window.NotifyOthers("cf_album", [cf_srcPl, a.firstIdx]);
	}
}

// ---------- 自动回到正在播放的专辑 ----------
var CF_RETURN_SEC = 8;   // 手动浏览停止 N 秒后回到正在播放的专辑
var cf_returnTimer = null, cf_lastUser = 0;
function cf_touchUser() {
	cf_lastUser = Date.now();
	if (cf_returnTimer) { clearTimeout(cf_returnTimer); cf_returnTimer = null; }
	cf_returnTimer = setTimeout(cf_returnToPlaying, CF_RETURN_SEC * 1000);
}
function cf_returnToPlaying() {
	cf_returnTimer = null;
	for (var i = 0; i < cf_albums.length; i++) {
		if (cf_albums[i].isPlaying) {
			if (cf_target !== i) { cf_target = i; cf_animate(); }
			return;
		}
	}
}

function cf_play(i) {
	var a = cf_albums[i];
	if (!a || cf_srcPl < 0) return;
	plman.ActivePlaylist = cf_srcPl;
	plman.ExecutePlaylistDefaultAction(cf_srcPl, a.firstIdx);
}

// ============================================================
//  专辑总览 — 当前列表网格 (左上角⊞ 开关)
//  数据直接复用 cf_albums 与封面缓存
// ============================================================
function ov_geom() {
	var M = z(28), cell = z(OV_CELL), gx = z(OV_GAPX), gy = z(OV_GAPY), labH = z(OV_LABELH);
	var innerW = Math.max(cell, cfW - M * 2);
	var cols = Math.max(1, Math.floor((innerW + gx) / (cell + gx)));
	var startX = M + Math.round((innerW - (cols * (cell + gx) - gx)) / 2);
	var top = z(6);
	ov_totalH = top + Math.ceil(cf_albums.length / cols) * (cell + labH + gy) + z(4);
	return { M: M, cell: cell, labH: labH, gx: gx, gy: gy, cols: cols, startX: startX, top: top };
}

function ov_cellPos(g, i) {
	return {
		x: g.startX + (i % g.cols) * (g.cell + g.gx),
		y: g.top + Math.floor(i / g.cols) * (g.cell + g.labH + g.gy)
	};
}

function ov_toggle() {
	if (ov_on) {
		ov_on = false; ov_hover = -1; ovd_alb = -1; ovd_hover = -1;
		if (ovd_pendTimer) { clearTimeout(ovd_pendTimer); ovd_pendTimer = null; }
		window.Repaint();
		return;
	}
	ov_on = true;
	ov_hover = -1;
	// 打开时定位到当前居中的专辑
	ov_scroll = 0;
	if (cf_albums.length) {
		var g = ov_geom();
		var p = ov_cellPos(g, cf_clamp(Math.round(cf_pos), 0, cf_albums.length - 1));
		ov_scroll = p.y - Math.round((cfH - z(OV_HEADH)) / 2) + Math.round(g.cell / 2);
	}
	window.Repaint();
}

function ov_jump(i, andPlay) {
	ov_on = false;
	ov_hover = -1;
	ovd_alb = -1; ovd_hover = -1;
	if (i < 0 || i >= cf_albums.length) { window.Repaint(); return; }
	cf_touchUser();
	if (cf_target !== i) { cf_target = i; cf_animate(); }
	if (andPlay) cf_play(i);
	window.Repaint();
}

function ov_hitAt(x, y) {
	if (y < z(OV_HEADH)) return -1;
	for (var k = ov_hits.length - 1; k >= 0; k--) {
		var r = ov_hits[k];
		if (x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h) return r.i;
	}
	return -1;
}

// ---------- 曲目卡: 总览里单击专辑, 浮层陈列整张曲目 ----------
function ov_fmtSec(sec) {
	sec = Math.max(0, Math.round(sec));
	var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60;
	function p2(v) { return (v < 10 ? "0" : "") + v; }
	return h > 0 ? h + ":" + p2(m) + ":" + p2(s) : m + ":" + p2(s);
}

function ovd_playingIdx() {
	if (fb.IsPlaying && plman.PlayingPlaylist === cf_srcPl) return plman.GetPlayingItemLocation().PlaylistItemIndex;
	return -1;
}

function ovd_open(i) {
	var a = cf_albums[i];
	if (!a || cf_srcPl < 0) return;
	ovd_alb = i; ovd_tracks = []; ovd_scroll = 0; ovd_hover = -1;
	var pIdx = ovd_playingIdx();
	var list = plman.GetPlaylistItems(cf_srcPl);
	var secs = 0;
	for (var k = 0; k < list.Count; k++) {
		var hnd = list[k];
		if (CF_TF_KEY.EvalWithMetadb(hnd) !== a.key) continue;
		secs += parseFloat(CF_TF_SECS.EvalWithMetadb(hnd)) || 0;
		ovd_tracks.push({ idx: k, num: CF_TF_NUM.EvalWithMetadb(hnd), title: CF_TF_TITLE.EvalWithMetadb(hnd), len: CF_TF_LEN.EvalWithMetadb(hnd), isPlaying: (k === pIdx) });
	}
	ovd_total = ov_fmtSec(secs);
	window.Repaint();
}

function ovd_refreshPlaying() {
	var pIdx = ovd_playingIdx();
	for (var i = 0; i < ovd_tracks.length; i++) ovd_tracks[i].isPlaying = (ovd_tracks[i].idx === pIdx);
}

function ovd_close() {
	ovd_alb = -1; ovd_hover = -1;
	window.Repaint();
}

function ovd_playTrack(ti) {
	var t = ovd_tracks[ti];
	if (!t || cf_srcPl < 0) return;
	var alb = ovd_alb;
	plman.ActivePlaylist = cf_srcPl;
	plman.ExecutePlaylistDefaultAction(cf_srcPl, t.idx);
	ov_on = false; ovd_alb = -1; ov_hover = -1; ovd_hover = -1;
	ov_swallowDbl = Date.now();
	cf_touchUser();
	if (cf_target !== alb) { cf_target = alb; cf_animate(); }
	window.Repaint();
}

function ovd_hitAt(x, y) {
	if (ovd_coverRect && x >= ovd_coverRect.x && x <= ovd_coverRect.x + ovd_coverRect.w && y >= ovd_coverRect.y && y <= ovd_coverRect.y + ovd_coverRect.h) return -2;
	for (var k = 0; k < ovd_hits.length; k++) {
		var r = ovd_hits[k];
		if (x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h) return r.i;
	}
	return -1;
}

function ovd_inRect(x, y) {
	return ovd_rect && x >= ovd_rect.x && x <= ovd_rect.x + ovd_rect.w && y >= ovd_rect.y && y <= ovd_rect.y + ovd_rect.h;
}

function ovd_paint(gr) {
	var bp = cf_bgParts();
	gr.FillSolidRect(0, 0, cfW, cfH, RGBA(bp[0], bp[1], bp[2], 215));
	var a = cf_albums[ovd_alb];
	if (!a) { ovd_alb = -1; return; }
	var P = z(22), cs = z(200), rowH = z(34);
	var W = Math.min(z(680), cfW - z(120));
	var listNeed = z(76) + ovd_tracks.length * rowH;
	var H = Math.min(cfH - z(88), P * 2 + Math.max(cs + z(30), listNeed));
	var X = Math.round((cfW - W) / 2), Y = Math.max(z(56), Math.round((cfH - H) / 2));
	ovd_rect = { x: X, y: Y, w: W, h: H };
	gr.FillSolidRect(X, Y, W, H, blendColors(cf_colBg, 0xFFFFFFFF, 0.05));
	gr.DrawRect(X, Y, W, H, 1, blendColors(cf_colBg, cf_colTxt, 0.15));
	// 封面 (点击 = 去封面墙)
	var cx0 = X + P, cy0 = Y + P;
	cf_ensureArt(ovd_alb);
	if (a.img) {
		var iw = a.img.Width, ih = a.img.Height;
		var rr = Math.min(cs / iw, cs / ih);
		var dw = iw * rr, dh = ih * rr;
		gr.DrawImage(a.img, cx0 + (cs - dw) / 2, cy0 + (cs - dh) / 2, dw, dh, 0, 0, iw, ih);
	} else {
		gr.FillSolidRect(cx0, cy0, cs, cs, blendColors(cf_colBg, 0xFFFFFFFF, 0.06));
		gr.GdiDrawText("♪", cf_fontNote, cf_colSub, cx0, cy0, cs, cs, CF_FMT);
	}
	ovd_coverRect = { x: cx0, y: cy0, w: cs, h: cs };
	if (ovd_hover === -2) gr.DrawRect(cx0 - 1, cy0 - 1, cs + 1, cs + 1, 1, (cf_colAcc & 0x00FFFFFF) | (210 << 24));
	gr.GdiDrawText("点击封面 → 封面墙", cf_fontCsub, blendColors(cf_colBg, cf_colTxt, ovd_hover === -2 ? 0.55 : 0.32), cx0, cy0 + cs + z(8), cs, z(20), CF_FMT);
	// 右侧: 专辑信息 + 曲目
	var tx = cx0 + cs + z(22);
	var tw = X + W - P - tx;
	gr.GdiDrawText(a.name, cf_fontHead, blendColors(cf_colBg, cf_colTxt, 0.94), tx, cy0 - z(2), tw, z(30), CF_FMT_L);
	gr.GdiDrawText((a.year ? a.year + " · " : "") + ovd_tracks.length + " 首 · " + ovd_total, cf_fontSub, cf_colSub, tx, cy0 + z(32), tw, z(24), CF_FMT_L);
	gr.FillSolidRect(tx, cy0 + z(62), z(48), z(2), cf_colAcc);
	var ly0 = cy0 + z(76);
	var lh = Y + H - P - ly0;
	var maxRows = Math.max(1, Math.floor(lh / rowH));
	if (ovd_scroll > Math.max(0, ovd_tracks.length - maxRows)) ovd_scroll = Math.max(0, ovd_tracks.length - maxRows);
	if (ovd_scroll < 0) ovd_scroll = 0;
	ovd_hits = [];
	var numW = z(40), lenW = z(56);
	for (var r = 0; r < maxRows; r++) {
		var ti = ovd_scroll + r;
		if (ti >= ovd_tracks.length) break;
		var t = ovd_tracks[ti];
		var ry = ly0 + r * rowH;
		if (ti === ovd_hover) gr.FillSolidRect(tx - z(8), ry, tw + z(16), rowH, blendColors(cf_colBg, 0xFFFFFFFF, 0.05));
		gr.GdiDrawText(t.num, cf_fontCsub, t.isPlaying ? cf_colAcc : blendColors(cf_colBg, cf_colTxt, 0.38), tx, ry, numW, rowH, CF_FMT_L);
		gr.GdiDrawText(t.title, cf_fontCell, t.isPlaying ? cf_colAcc : blendColors(cf_colBg, cf_colTxt, 0.86), tx + numW, ry, tw - numW - lenW - z(10), rowH, CF_FMT_L);
		gr.GdiDrawText(t.len, cf_fontCsub, blendColors(cf_colBg, cf_colTxt, 0.50), tx + tw - lenW, ry, lenW, rowH, CF_FMT_R);
		ovd_hits.push({ x: tx - z(8), y: ry, w: tw + z(16), h: rowH, i: ti });
	}
	if (ovd_tracks.length > maxRows) {
		var thH = Math.max(z(20), lh * maxRows / ovd_tracks.length);
		var thY = ly0 + (lh - thH) * (ovd_scroll / (ovd_tracks.length - maxRows));
		gr.FillSolidRect(X + W - z(6), thY, z(2), thH, (cf_colAcc & 0x00FFFFFF) | 0x60000000);
	}
}

function ov_paint(gr) {
	var g = ov_geom();
	var headH = z(OV_HEADH);
	var viewH = cfH - headH;
	var maxSc = Math.max(0, ov_totalH - viewH);
	if (ov_scroll > maxSc) ov_scroll = maxSc;
	if (ov_scroll < 0) ov_scroll = 0;
	ov_hits = [];
	var n = cf_albums.length;
	var curI = n ? cf_clamp(Math.round(cf_pos), 0, n - 1) : -1;
	var tracks = 0;
	for (var t = 0; t < n; t++) tracks += cf_albums[t].count;
	// 封面网格 (先画, 头部横条后画盖住滚上来的部分)
	for (var i = 0; i < n; i++) {
		var pos = ov_cellPos(g, i);
		var cy = headH + pos.y - ov_scroll;
		if (cy + g.cell + g.labH < headH || cy > cfH) continue;
		cf_ensureArt(i);
		var a = cf_albums[i];
		var x = pos.x;
		var dx = x, dy = cy, dw = g.cell, dh = g.cell;
		if (a.img) {
			var iw = a.img.Width, ih = a.img.Height;
			var rr = Math.min(g.cell / iw, g.cell / ih);
			dw = iw * rr; dh = ih * rr;
			dx = x + (g.cell - dw) / 2; dy = cy + (g.cell - dh);
			gr.DrawImage(a.img, dx, dy, dw, dh, 0, 0, iw, ih);
		} else {
			gr.FillSolidRect(dx, dy, dw, dh, blendColors(cf_colBg, 0xFFFFFFFF, 0.06));
			gr.GdiDrawText("♪", cf_fontNote, cf_colSub, dx, dy, dw, dh, CF_FMT);
		}
		var hovered = (i === ov_hover);
		if (hovered) gr.DrawRect(dx - 1, dy - 1, dw + 1, dh + 1, 1, (cf_colAcc & 0x00FFFFFF) | (210 << 24));
		else if (i === curI) gr.DrawRect(dx - 1, dy - 1, dw + 1, dh + 1, 1, (cf_colAcc & 0x00FFFFFF) | (110 << 24));   // 你在这
		if (a.isPlaying) {
			gr.FillEllipse(dx + dw - z(17), dy + z(7), z(10), z(10), RGBA(0, 0, 0, 130));
			gr.FillEllipse(dx + dw - z(15), dy + z(9), z(6), z(6), cf_colAcc);
		}
		gr.GdiDrawText(a.name, cf_fontCell, blendColors(cf_colBg, cf_colTxt, hovered ? 0.95 : 0.85), x, cy + g.cell + z(4), g.cell, z(24), CF_FMT_L);
		gr.GdiDrawText((a.year ? a.year + " · " : "") + a.count + " 首", cf_fontCsub, blendColors(cf_colBg, cf_colTxt, 0.40), x, cy + g.cell + z(30), g.cell, z(19), CF_FMT_L);
		ov_hits.push({ x: x, y: cy, w: g.cell, h: g.cell + g.labH, i: i });
	}
	// 头部横条: 列表名 + 专辑/歌曲计数
	gr.FillSolidRect(0, 0, cfW, headH, cf_colBg);
	var plName = cf_srcPl >= 0 ? plman.GetPlaylistName(cf_srcPl) : "";
	gr.GdiDrawText(plName, cf_fontHead, blendColors(cf_colBg, cf_colTxt, 0.94), z(58), z(8), cfW - z(58) - z(330), z(32), CF_FMT_L);
	gr.GdiDrawText(n + " 张专辑 · " + tracks + " 首", cf_fontSub, cf_colSub, cfW - z(326), z(12), z(310), z(26), CF_FMT_R);
	gr.FillSolidRect(z(58), headH - z(4), z(56), z(2), cf_colAcc);
	if (!n) {
		gr.GdiDrawText("当前列表没有曲目", cf_fontSub, cf_colSub, 0, 0, cfW, cfH, CF_FMT);
		return;
	}
	// 滚动渐隐与指示条
	var bp = cf_bgParts();
	if (ov_scroll > 0)
		gr.FillGradRect(0, headH, cfW, z(18), 90, RGBA(bp[0], bp[1], bp[2], 235), RGBA(bp[0], bp[1], bp[2], 0), 1.0);
	if (ov_scroll < maxSc)
		gr.FillGradRect(0, cfH - z(18), cfW, z(18), 90, RGBA(bp[0], bp[1], bp[2], 0), RGBA(bp[0], bp[1], bp[2], 235), 1.0);
	if (ov_totalH > viewH) {
		var thumbH = Math.max(z(24), viewH * viewH / ov_totalH);
		var thumbY = headH + (viewH - thumbH) * (ov_scroll / maxSc);
		gr.FillSolidRect(cfW - z(5), thumbY, z(2), thumbH, (cf_colAcc & 0x00FFFFFF) | 0x60000000);
	}
}

// 左上角开关按钮 (总览打开时变为 ×)
function cf_drawGridBtn(gr) {
	var col = ov_btnHover ? cf_colAcc : blendColors(cf_colBg, cf_colTxt, 0.38);
	var x0 = z(16), y0 = z(12);
	if (ov_on) {
		gr.DrawLine(x0 + z(2), y0 + z(4), x0 + z(15), y0 + z(17), z(2), col);
		gr.DrawLine(x0 + z(15), y0 + z(4), x0 + z(2), y0 + z(17), z(2), col);
	} else {
		var b = z(8), g2 = z(3);
		gr.FillSolidRect(x0, y0 + z(1), b, b, col);
		gr.FillSolidRect(x0 + b + g2, y0 + z(1), b, b, col);
		gr.FillSolidRect(x0, y0 + z(1) + b + g2, b, b, col);
		gr.FillSolidRect(x0 + b + g2, y0 + z(1) + b + g2, b, b, col);
	}
}

function cf_gridBtnAt(x, y) {
	return x >= z(8) && x <= z(46) && y >= z(4) && y <= z(42);
}

// ---------- 绘制 ----------
function on_paint(gr) {
	if (!cf_colBg) cf_getColors();
	if (ov_on) {
		try { gr.SetInterpolationMode(7); } catch (e0) {}
		try { gr.SetSmoothingMode(2); } catch (e1) {}
		gr.FillSolidRect(0, 0, cfW, cfH, cf_colBg);
		ov_paint(gr);
		if (ovd_alb >= 0) ovd_paint(gr);
		cf_drawGridBtn(gr);
		return;
	}
	try { gr.SetInterpolationMode(cf_animTimer ? 0 : 7); } catch (e) {}
	gr.FillSolidRect(0, 0, cfW, cfH, cf_colBg);
	cf_hits = [];
	var n = cf_albums.length;
	if (!n) {
		gr.GdiDrawText("当前列表没有曲目", cf_fontSub, cf_colSub, 0, 0, cfW, cfH, CF_FMT);
		cf_drawGridBtn(gr);
		return;
	}
	var S = Math.min(cfW * CF_SIZE_W, cfH * CF_SIZE_H, (cfH * 0.34 - z(100)) / CF_REFL);
	if (S < z(60)) S = z(60);
	var cx = cfW / 2;
	var floorY = Math.round(cfH * 0.61);
	var iMin = cf_clamp(Math.floor(cf_pos) - CF_RANGE, 0, n - 1);
	var iMax = cf_clamp(Math.ceil(cf_pos) + CF_RANGE, 0, n - 1);
	var order = [];
	for (var i = iMin; i <= iMax; i++) { cf_ensureArt(i); order.push(i); }
	order.sort(function(a, b) { return Math.abs(b - cf_pos) - Math.abs(a - cf_pos); });

	var bp = cf_bgParts();
	for (var k = 0; k < order.length; k++) {
		var idx2 = order[k];
		var a = cf_albums[idx2];
		var d = idx2 - cf_pos;
		var ad = Math.abs(d);
		var scale = 1 / (1 + CF_SCALE_K * ad);
		var size = S * scale;
		var sgn = d > 0 ? 1 : (d < 0 ? -1 : 0);
		var x = cx + d * S * CF_STEP + sgn * Math.min(1, ad) * S * CF_CENTER_GAP;
		var alpha = Math.round(255 - Math.min(140, CF_DIM_K * ad));
		var dw = size, dh = size, iw = 0, ih = 0;
		if (a.img) {
			iw = a.img.Width; ih = a.img.Height;
			var rr = Math.min(size / iw, size / ih);
			dw = iw * rr; dh = ih * rr;
		}
		var dx = x - dw / 2;
		var dy = floorY - dh;
		if (a.img) {
			gr.DrawImage(a.img, dx, dy, dw, dh, 0, 0, iw, ih, 0, alpha);
			if (a.refl) {
				var rH = Math.round(dh * CF_REFL);
				var srcH = Math.max(1, Math.round(ih * (rH / dh)));
				gr.DrawImage(a.refl, dx, floorY + z(2), dw, rH, 0, 0, iw, srcH, 0, Math.round(alpha * 0.30));
			}
		} else {
			gr.FillSolidRect(dx, dy, dw, dh, blendColors(cf_colBg, 0xFFFFFFFF, 0.06));
			gr.GdiDrawText("♪", cf_fontNote, cf_colSub, dx, dy, dw, dh, CF_FMT);
		}
		if (ad < 0.6) {
			var ga = Math.round((1 - ad / 0.6) * 210);
			gr.DrawRect(dx - 1, dy - 1, dw + 1, dh + 1, 1, (cf_colAcc & 0x00FFFFFF) | (ga << 24));
		}
		if (a.isPlaying) {
			gr.FillEllipse(dx + dw - z(17), dy + z(7), z(10), z(10), RGBA(0, 0, 0, 130));
			gr.FillEllipse(dx + dw - z(15), dy + z(9), z(6), z(6), cf_colAcc);
		}
		cf_hits.push({ x: dx, y: dy, w: dw, h: dh, i: idx2 });
	}
	// 倒影渐隐幕布
	gr.FillGradRect(0, floorY + z(1), cfW, Math.round(S * CF_REFL) + z(6), 90,
		RGBA(bp[0], bp[1], bp[2], 150), RGBA(bp[0], bp[1], bp[2], 255), 1.0);
	// 右上角位置计数 (专辑信息已移交下方专辑卡)
	gr.GdiDrawText((Math.round(cf_pos) + 1) + " / " + n, cf_fontSub, blendColors(cf_colBg, cf_colTxt, 0.38), cfW - z(120), z(8), z(104), z(22), CF_FMT_R);
	// 中心专辑标题/副标题
	var cur = cf_albums[cf_clamp(Math.round(cf_pos), 0, n - 1)];
	if (cur) {
		var ty = Math.min(cfH - z(100), floorY + Math.round(S * CF_REFL) + z(8));
		gr.GdiDrawText(cur.name, cf_fontTitle, blendColors(cf_colBg, cf_colTxt, 0.94), z(10), ty, cfW - z(20), z(50), CF_FMT);
		var sub = cur.artist + (cur.year ? "  ·  " + cur.year : "") + "  ·  " + cur.count + " 首";
		gr.GdiDrawText(sub, cf_fontSub, cf_colSub, z(10), ty + z(52), cfW - z(20), z(32), CF_FMT);
	}
	cf_drawGridBtn(gr);
}

// ---------- 交互 ----------
function cf_hitTest(x, y) {
	for (var k = cf_hits.length - 1; k >= 0; k--) {
		var r = cf_hits[k];
		if (x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h) return r.i;
	}
	return -1;
}

function on_mouse_wheel(step) {
	if (ov_on) {
		if (ovd_alb >= 0) { ovd_scroll -= step * 2; window.Repaint(); return; }
		ov_scroll -= step * z(136);
		window.Repaint();
		return;
	}
	if (!cf_albums.length) return;
	cf_touchUser();
	cf_target = cf_clamp(Math.round(cf_target) - step, 0, cf_albums.length - 1);
	cf_animate();
}

function on_mouse_lbtn_up(x, y) {
	if (ov_swallowUp) { ov_swallowUp = false; return; }
	if (cf_gridBtnAt(x, y)) { ov_toggle(); return; }
	if (ov_on) {
		if (ovd_alb >= 0) {
			var d = ovd_hitAt(x, y);
			if (d === -2) { ov_swallowDbl = Date.now(); ov_jump(ovd_alb, false); }
			else if (d >= 0) ovd_playTrack(d);
			else if (!ovd_inRect(x, y)) ovd_close();
			return;
		}
		var h = ov_hitAt(x, y);
		if (h >= 0) {
			if (ovd_pendTimer) clearTimeout(ovd_pendTimer);
			ovd_pendTimer = setTimeout(function() { ovd_pendTimer = null; ovd_open(h); }, 240);
		}
		return;
	}
	var i = cf_hitTest(x, y);
	if (i < 0) return;
	cf_touchUser();
	if (i !== Math.round(cf_pos) || i !== cf_target) { cf_target = i; cf_animate(); }
}

function on_mouse_lbtn_dblclk(x, y) {
	if (ov_swallowDbl && Date.now() - ov_swallowDbl < 500) { ov_swallowDbl = 0; ov_swallowUp = true; return; }
	ov_swallowDbl = 0;
	if (ov_on) {
		if (ovd_alb >= 0) { on_mouse_lbtn_up(x, y); ov_swallowUp = true; return; }
		if (ovd_pendTimer) { clearTimeout(ovd_pendTimer); ovd_pendTimer = null; }
		var h = ov_hitAt(x, y);
		if (h >= 0) ov_jump(h, true);
		ov_swallowUp = true;
		return;
	}
	if (cf_gridBtnAt(x, y)) return;
	var i = cf_hitTest(x, y);
	if (i >= 0 && i === Math.round(cf_pos)) cf_play(i);
}

function on_mouse_move(x, y) {
	var b = cf_gridBtnAt(x, y);
	var h = -1, d = -1;
	if (ov_on) {
		if (ovd_alb >= 0) d = ovd_hitAt(x, y);
		else h = ov_hitAt(x, y);
	}
	if (b !== ov_btnHover || h !== ov_hover || d !== ovd_hover) { ov_btnHover = b; ov_hover = h; ovd_hover = d; window.Repaint(); }
}

function on_mouse_leave() {
	if (ov_btnHover || ov_hover >= 0 || ovd_hover !== -1) { ov_btnHover = false; ov_hover = -1; ovd_hover = -1; window.Repaint(); }
}

// 整张专辑的原生右键菜单 (播放/队列/标签/转换/属性 作用于全部曲目)
function cf_albumHandles(i) {
	var a = cf_albums[i];
	var res = plman.GetPlaylistItems(-1);
	if (!a || cf_srcPl < 0) return res;
	var list = plman.GetPlaylistItems(cf_srcPl);
	for (var k = 0; k < list.Count; k++) {
		if (CF_TF_KEY.EvalWithMetadb(list[k]) === a.key) res.Add(list[k]);
	}
	return res;
}

function cf_popupAlbumMenu(handles, x, y) {
	if (!handles.Count) return;
	var menu = window.CreatePopupMenu();
	var Context = fb.CreateContextMenuManager();
	Context.InitContext(handles);
	Context.BuildMenu(menu, 10, -1);
	var ret = menu.TrackPopupMenu(x, y);
	if (ret >= 10) Context.ExecuteByID(ret - 10);
}

function on_mouse_rbtn_up(x, y) {
	if (ov_on) {
		if (ovd_alb >= 0) { ovd_close(); return true; }
		var h = ov_hitAt(x, y);
		if (h >= 0) cf_popupAlbumMenu(cf_albumHandles(h), x, y);
		else ov_toggle();   // 空白处右键 = 返回封面墙
		return true;
	}
	var i = cf_hitTest(x, y);
	if (i < 0) return;
	cf_touchUser();
	cf_popupAlbumMenu(cf_albumHandles(i), x, y);
	return true;
}

function on_key_down(vkey) {
	if (ov_on) {
		if (ovd_alb >= 0) {
			if (vkey === 27) ovd_close();
			return;
		}
		var pg = Math.max(z(120), cfH - z(OV_HEADH));
		if (vkey === 27) ov_toggle();
		else if (vkey === 36) { ov_scroll = 0; window.Repaint(); }
		else if (vkey === 35) { ov_scroll = 1e9; window.Repaint(); }
		else if (vkey === 33) { ov_scroll -= Math.round(pg * 0.9); window.Repaint(); }
		else if (vkey === 34) { ov_scroll += Math.round(pg * 0.9); window.Repaint(); }
		return;
	}
	var n = cf_albums.length;
	if (!n) return;
	cf_touchUser();
	switch (vkey) {
		case 37: cf_target = cf_clamp(Math.round(cf_target) - 1, 0, n - 1); cf_animate(); break;
		case 39: cf_target = cf_clamp(Math.round(cf_target) + 1, 0, n - 1); cf_animate(); break;
		case 36: cf_target = 0; cf_animate(); break;
		case 35: cf_target = n - 1; cf_animate(); break;
		case 13: cf_play(cf_clamp(Math.round(cf_pos), 0, n - 1)); break;
	}
}

// ---------- 生命周期与回调 ----------
function on_init() { cf_getColors(); cf_build(false); }
function on_size() { cfW = window.Width; cfH = window.Height; }
function on_colours_changed() { cf_getColors(); window.Repaint(); }
function on_playlist_switch() { cf_build(false); }
function on_playlists_changed() { if (plman.ActivePlaylist !== cf_srcPl) cf_build(false); else window.Repaint(); }
function on_playlist_items_added(p) { if (p === cf_srcPl) cf_build(true); }
function on_playlist_items_removed(p) { if (p === cf_srcPl) cf_build(true); }
function on_playlist_items_reordered(p) { if (p === cf_srcPl) cf_build(true); }
function on_notify_data(name, info) {
	if (name === "amber_locate" && info && info.length >= 2) {
		if (ov_on) {
			// 搜索/外部跳转时收起总览, 让封面墙可见
			ov_on = false; ov_hover = -1; ovd_alb = -1; ovd_hover = -1;
			if (ovd_pendTimer) { clearTimeout(ovd_pendTimer); ovd_pendTimer = null; }
		}
		if (cf_srcPl !== info[0]) cf_build(false);
		var list = plman.GetPlaylistItems(info[0]);
		if (info[1] >= list.Count) return;
		var key = CF_TF_KEY.EvalWithMetadb(list[info[1]]);
		for (var i = 0; i < cf_albums.length; i++) {
			if (cf_albums[i].key === key) {
				cf_target = i;
				cf_touchUser();
				cf_animate();
				break;
			}
		}
	}
}
function on_playback_new_track() {
	cf_markPlaying();
	if (ovd_alb >= 0) ovd_refreshPlaying();
	if (Date.now() - cf_lastUser > 4000) cf_returnToPlaying();
	window.Repaint();
}
function on_playback_stop(reason) { if (reason !== 2) { cf_markPlaying(); if (ovd_alb >= 0) ovd_refreshPlaying(); window.Repaint(); } }
function on_script_unload() {
	if (cf_animTimer) { clearInterval(cf_animTimer); cf_animTimer = null; }
	if (cf_returnTimer) { clearTimeout(cf_returnTimer); cf_returnTimer = null; }
	if (ovd_pendTimer) { clearTimeout(ovd_pendTimer); ovd_pendTimer = null; }
}

on_size();
cf_getColors();
cf_build(false);
