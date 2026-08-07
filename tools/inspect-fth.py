#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
inspect-fth.py — 审计 foobar2000 DUI 主题文件 (.fth)

用途：发布前确认布局里没有本机路径、没有第三方脚本的属性残留。
用法：python tools/inspect-fth.py <file.fth> [more.fth ...]

.fth 是 DUI 私有二进制格式，内部混有可读的 JSON 配置片段。
本脚本按 ASCII 抽取可读片段后做模式匹配，不解析二进制结构。
"""
import re
import sys
import os

# 盘符路径：字母 + 冒号 + 反斜杠。用 chr(92) 构造反斜杠，避免转义层数出错。
BS = chr(92)
PATH_RE = re.compile(r'[A-Za-z]:' + re.escape(BS) + r'[A-Za-z0-9_. \-' + re.escape(BS) + r']{2,}')

# 第三方脚本的属性键前缀
NEEDLES = ['foobox', 'Search Box:', '_PROPERTY:', 'PlaylistManager']

# 组件自身写入的路径字段（如 Spectrum Analyzer 会存一份 profile 路径）。
# 这类值不含用户身份信息，导入方也不会读取，经 sanitize-fth.py 归一化后视为无害。
BENIGN_PATHS = {
    'C:' + chr(92) + 'foobar2000' + chr(92) + 'profile',
}

# JS 里合法的转义字符。'amber\playlists.js' 中的 \p 不在其中，
# JS 会静默丢弃反斜杠 -> 'amberplaylists.js'，运行时才报 include failed。
JS_VALID_ESCAPES = set('\\\'"`bfnrtv0xu\n')


def js_unescape(s):
    """按 JS 字符串字面量规则求值，返回 (结果, 被静默吞掉的转义列表)。"""
    out, swallowed, i = [], [], 0
    while i < len(s):
        if s[i] == BS and i + 1 < len(s):
            nxt = s[i + 1]
            if nxt == BS:
                out.append(BS)
            elif nxt in JS_VALID_ESCAPES:
                # \n \t \r 等虽是合法转义，但出现在路径里一定是漏写反斜杠。
                # 例如 'amber\nested\x.js' 会被静默拼成含换行的路径。
                ch = {'n': '\n', 't': '\t', 'r': '\r', 'b': '\b',
                      'f': '\f', 'v': '\v', '0': '\0'}.get(nxt, nxt)
                if ch in '\n\t\r\b\f\v\0':
                    swallowed.append(BS + nxt)
                out.append(ch)
            else:
                swallowed.append(BS + nxt)
                out.append(nxt)
            i += 2
        else:
            out.append(s[i])
            i += 1
    return ''.join(out), swallowed

# 可选组件名（存在不算错，但要在 INSTALL.md 里声明）
OPTIONAL = ['ESLyric', 'Spectrum', 'Biography', 'openhacks', 'Waveform']


def ascii_text(path):
    with open(path, 'rb') as f:
        return f.read().decode('ascii', 'ignore')


def panels(text):
    """按 panelId 出现位置切成不重叠的片段，返回 [(panelId, segment), ...]"""
    marks = [(m.start(), m.group(1))
             for m in re.finditer(r'"panelId":\s*"([^"]+)"', text)]
    out = []
    for i, (pos, pid) in enumerate(marks):
        end = marks[i + 1][0] if i + 1 < len(marks) else len(text)
        out.append((pid, text[pos:end]))
    return out


def report(path):
    text = ascii_text(path)
    size = os.path.getsize(path)
    print('=' * 62)
    print('%s  (%d bytes)' % (path, size))
    print('=' * 62)

    # --- 本机绝对路径 ---
    all_hits = sorted(set(m.group().strip() for m in PATH_RE.finditer(text)))
    hits = [h for h in all_hits if h not in BENIGN_PATHS]
    benign = [h for h in all_hits if h in BENIGN_PATHS]
    print()
    print('[本机绝对路径]')
    if hits:
        for h in hits:
            print('  FAIL  ' + h)
        print('        用 tools/sanitize-fth.py 抹除，或按 REBUILD-THEME.md 重导')
    else:
        print('  PASS  无用户痕迹')
    for h in benign:
        print('  note  %s（组件写死的字段，已归一化）' % h)

    # --- 第三方残留（全局计数）---
    print()
    print('[第三方属性键]')
    any_needle = False
    for n in NEEDLES:
        c = text.count(n)
        if c:
            print('  FAIL  %-18s 出现 %d 次' % (n, c))
            any_needle = True
    if not any_needle:
        print('  PASS  无')

    # --- 可选组件 ---
    print()
    print('[可选组件引用]')
    found_opt = [n for n in OPTIONAL if n in text]
    print('  ' + (', '.join(found_opt) if found_opt else '无'))

    # --- include 路径可解析性 ---
    # .fth 内是 JSON 编码，先解 JSON 转义再解 JS 字符串转义，
    # 才能得到 JSplitter 运行时真正拼出的路径。
    print()
    print('[include 路径]')
    profile_dir = os.path.dirname(os.path.abspath(path))
    frags = sorted(set(re.findall(r"include\(fb\.ProfilePath \+ '([^']*)'\)", text)))
    include_ok = True
    if not frags:
        print('  WARN  未找到任何 include(fb.ProfilePath + ...)')
    for raw in frags:
        after_json = raw.replace(BS + BS, BS)          # JSON 层
        final, swallowed = js_unescape(after_json)     # JS 层
        if swallowed:
            print('  FAIL  %s' % raw)
            print('        JS 吞掉无效转义 %s -> 实际路径 %r'
                  % (', '.join(repr(x) for x in swallowed), final))
            print('        修正：反斜杠写成双反斜杠，或改用正斜杠')
            include_ok = False
            continue
        # 尝试在 .fth 同目录 / 上级 profile 里定位脚本，仅作提示
        found = any(os.path.isfile(os.path.join(b, final.replace(BS, os.sep)))
                    for b in (profile_dir, os.path.dirname(profile_dir)))
        print('  %s  %s' % ('PASS ' if found else 'note ', final)
              + ('' if found else '   (未在本机定位到，安装后再验)'))

    # --- 面板结构（不重叠切分）---
    ps = panels(text)
    print()
    print('[面板块]  共 %d 个' % len(ps))
    uniq = {}
    for pid, seg in ps:
        inc = re.search(r"include\([^)]*'([^']+)'\)", seg)
        script = inc.group(1) if inc else '(无脚本)'
        nf = sum(seg.count(n) for n in NEEDLES)
        key = (pid, script)
        if key not in uniq:
            uniq[key] = {'count': 0, 'dirty': 0}
        uniq[key]['count'] += 1
        uniq[key]['dirty'] += nf
    for (pid, script), v in sorted(uniq.items()):
        flag = 'DIRTY' if v['dirty'] else 'clean'
        print('  %-20s x%-3d %-5s  %s' % (pid, v['count'], flag, script))

    # --- 结论 ---
    print()
    clean = not hits and not any_needle and include_ok
    if any_needle and len(ps) > 12:
        # 属性块多 + 有第三方键 = 真的继承了旧布局
        print('[提示] %d 个面板块且带第三方属性 —— 布局继承自旧配置，需从空白布局重搭' % len(ps))
    print('[结论] ' + ('可发布' if clean else '需处理 — 见上方 FAIL 项'))
    print()
    return clean


if __name__ == '__main__':
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    results = [report(p) for p in sys.argv[1:]]
    sys.exit(0 if all(results) else 1)
