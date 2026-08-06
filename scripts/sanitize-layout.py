#!/usr/bin/env python3
"""
Sanitise a foobar2000 .fth layout by stripping developer-machine absolute paths.

WHY THIS IS BYTE-LENGTH PRESERVING
----------------------------------
.fth is a binary container. Strings appear in two framings:

  1. foobar2000 native config: uint32-LE length prefix + raw UTF-8 bytes
     e.g.  15 00 00 00 "E:\\foobar2000\\profile"   (0x15 = 21 = len)

  2. protobuf-framed component config: varint tag + varint length + bytes
     e.g.  2a 24 "E:\\BaiduNetdiskDownload\\12<utf8>.jpg"  (0x24 = 36 = len)

In framing (2) the blob is *nested* — its length is also counted by one or more
parent length prefixes. Changing the byte length of a string would require
rewriting every ancestor length field. Getting that wrong silently corrupts the
layout, and the breakage only shows up inside foobar2000 on Windows.

So this script only ever substitutes replacements of EXACTLY the same byte
length. File size is unchanged, every length prefix stays valid, and no offset
shifts. The script refuses to write output if the size changed.

NOTE: this is damage control for an already-exported layout. The authoritative
fix is to re-export .fth from a clean foobar2000 profile that never had personal
paths in it. See docs/release-process.md.
"""

import argparse
import re
import sys
from pathlib import Path

# Replacement table. Keys are the leaked byte strings, values are neutral
# replacements of IDENTICAL byte length. Length equality is asserted at runtime.
#
# Rationale per entry:
#   profile path  -> a relative marker; foobar2000 recreates/ignores a stale
#                    profile hint, and the relative form leaks nothing.
#   background jpg-> points inside the Amber asset folder. Amber ships no
#                    background image, so the panel simply draws no background
#                    instead of referencing someone's Baidu download folder.
REPLACEMENTS = {
    rb"E:\foobar2000\profile": rb".\profile\amber-theme",
    # NOTE: filename is 12黑场.jpg (U+9ED1 U+573A). Byte sequence is taken
    # verbatim from the container, not transcribed by eye — an earlier attempt
    # misread it as 12墨绿.jpg and the length assert below caught it.
    b"E:\\BaiduNetdiskDownload\\12\xe9\xbb\x91\xe5\x9c\xba.jpg": rb"amber\assets\no-background-image.jpg",
}

# Stop at the first byte that is not valid in a Windows path. \x80-\xff is allowed
# because paths may contain UTF-8 multi-byte characters, but a trailing lone
# continuation byte belonging to the *next* binary field must not be swallowed —
# hence we decode-validate matches before reporting them.
ABS_PATH_RE = re.compile(rb"[A-Z]:\\[^\x00-\x1f\"<>|*?]{2,}")


def _trim_to_valid_utf8(candidate: bytes) -> bytes:
    """Drop trailing bytes that are not part of a decodable UTF-8 sequence.

    Binary containers place arbitrary bytes right after a string blob. A greedy
    byte-regex will happily absorb them; decoding tells us where the real string
    ends.
    """
    while candidate:
        try:
            candidate.decode("utf-8")
            return candidate
        except UnicodeDecodeError:
            candidate = candidate[:-1]
    return candidate


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("source", type=Path, help="input .fth")
    ap.add_argument("output", type=Path, help="output .fth")
    ap.add_argument("--check", action="store_true",
                    help="report leaks and exit non-zero; write nothing")
    args = ap.parse_args()

    if not args.source.exists():
        print(f"error: {args.source} not found", file=sys.stderr)
        return 2

    original = args.source.read_bytes()

    # Validate the replacement table before touching anything.
    for old, new in REPLACEMENTS.items():
        if len(old) != len(new):
            print(f"error: replacement length mismatch for {old!r}: "
                  f"{len(old)} != {len(new)}", file=sys.stderr)
            return 2

    leaks = sorted({_trim_to_valid_utf8(m) for m in ABS_PATH_RE.findall(original)})
    leaks = [leak for leak in leaks if leak]
    if not leaks:
        print("No absolute Windows paths found; nothing to do.")
        if not args.check:
            args.output.write_bytes(original)
        return 0

    print(f"Found {len(leaks)} distinct absolute path(s):")
    for leak in leaks:
        count = original.count(leak)
        handled = "handled" if any(leak.startswith(k) for k in REPLACEMENTS) else "UNHANDLED"
        print(f"  [{handled}] {leak.decode('utf-8', 'replace')}  ({count}x)")

    if args.check:
        return 1

    patched = original
    total = 0
    for old, new in REPLACEMENTS.items():
        n = patched.count(old)
        if n:
            patched = patched.replace(old, new)
            total += n
            print(f"  replaced {n}x  {old.decode('utf-8', 'replace')!r}"
                  f"  ->  {new.decode('utf-8', 'replace')!r}")

    # Hard invariant: byte length must not change, or every downstream length
    # prefix in the container is now wrong.
    if len(patched) != len(original):
        print(f"error: size changed {len(original)} -> {len(patched)}; refusing to write",
              file=sys.stderr)
        return 2

    remaining = sorted({_trim_to_valid_utf8(m) for m in ABS_PATH_RE.findall(patched)})
    remaining = [r for r in remaining if r]
    if remaining:
        print("\nerror: absolute paths remain after sanitising:", file=sys.stderr)
        for r in remaining:
            print(f"  {r.decode('utf-8', 'replace')}", file=sys.stderr)
        print("Add them to REPLACEMENTS with an equal-byte-length replacement.",
              file=sys.stderr)
        return 1

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(patched)
    print(f"\nWrote {args.output}")
    print(f"  size unchanged: {len(patched)} bytes")
    print(f"  replacements:   {total}")
    print(f"  absolute paths: 0")
    return 0


if __name__ == "__main__":
    sys.exit(main())
