# -*- coding: utf-8 -*-
"""抹除 .fth 里的本机痕迹，产出可发布文件。

原理：DUI 把字符串按「4 字节小端长度 + ASCII 内容」存储。
只做等长替换 —— 长度前缀不变，外层容器的长度字段就不会失效。
改长度需要完整掌握 DUI 容器格式，风险高，本工具不做。

用法：
    python sanitize-fth.py 输入.fth 输出.fth
"""
import re
import sys

BS = chr(92)

# 认定为本机路径：盘符 + 反斜杠 + 至少两个路径字符
PATH_RE = re.compile(
    ('[A-Za-z]:' + re.escape(BS) + '[A-Za-z0-9_. ' + re.escape(BS) + r'\-]{2,}').encode('ascii')
)


def redact(original: bytes) -> bytes:
    """产出与 original 等长的匿名路径。"""
    n = len(original)
    base = ('C:' + BS + 'foobar2000' + BS + 'profile').encode('ascii')
    if n == len(base):
        return base
    if n > len(base):
        return base + b'_' * (n - len(base))
    return (b'C:' + BS.encode() + b'_' * max(0, n - 3))[:n]


def find_prefixed_paths(data: bytes):
    """找出带长度前缀的路径字段，返回 [(起始偏移, 原始字节), ...]"""
    out = []
    for m in PATH_RE.finditer(data):
        start, end = m.start(), m.end()
        raw = data[start:end]
        # 末尾常粘上二进制噪声，按长度前缀裁剪到准确边界
        if start < 4:
            continue
        declared = int.from_bytes(data[start - 4:start], 'little')
        if 3 <= declared <= len(raw):
            out.append((start, raw[:declared]))
    return out


def sanitize(src: str, dst: str) -> int:
    data = bytearray(open(src, 'rb').read())
    original_size = len(data)
    hits = find_prefixed_paths(bytes(data))

    if not hits:
        open(dst, 'wb').write(bytes(data))
        print('[结果] 未发现本机路径，已原样复制')
        return 0

    changed = {}
    for start, raw in hits:
        new = redact(raw)
        assert len(new) == len(raw), 'redact 必须等长'
        data[start:start + len(raw)] = new
        key = raw.decode('ascii', 'replace')
        changed[key] = changed.get(key, 0) + 1

    assert len(data) == original_size, '文件大小必须不变'
    open(dst, 'wb').write(bytes(data))

    print('[抹除的路径]')
    for k, v in sorted(changed.items()):
        print('  %-40s x%d  ->  %s' % (k, v, redact(k.encode()).decode()))
    print()
    print('[校验] 大小 %d 字节，与输入一致（等长替换）' % len(data))
    return len(hits)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    sys.exit(0 if sanitize(sys.argv[1], sys.argv[2]) >= 0 else 1)
