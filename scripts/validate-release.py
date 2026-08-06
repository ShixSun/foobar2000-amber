#!/usr/bin/env python3
"""
Amber release validation.

Enforces the rules in manifest.json: UTF-8 BOM for panel scripts, no absolute
Windows paths in layouts, LF line endings, include() targets exist, and JS syntax.

Exit 0 when all checks pass; exit 1 on first violation.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "manifest.json"

# ANSI colors for terminal output.
RED = "\033[91m"
GREEN = "\033[92m"
YELLOW = "\033[93m"
RESET = "\033[0m"


def main():
    if not MANIFEST.exists():
        fail(f"manifest.json not found at {MANIFEST}")

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    scripts_dir = ROOT / manifest["payload"]["scriptDir"]
    layouts_dir = ROOT / manifest["payload"].get("layoutDir", "amber-layouts")

    print(f"{GREEN}Amber release validation{RESET}\n")

    # 1. UTF-8 BOM check for panel scripts.
    print(f"{YELLOW}[1/5]{RESET} Checking UTF-8 BOM on panel scripts...")
    for script_rel in manifest["payload"]["scripts"]:
        script = ROOT / script_rel
        if not script.exists():
            fail(f"Script declared in manifest does not exist: {script_rel}")
        check_utf8_bom(script)
    ok("All panel scripts have UTF-8 BOM")

    # 2. JS syntax check with Node.
    print(f"{YELLOW}[2/5]{RESET} Checking JavaScript syntax...")
    for js in scripts_dir.glob("*.js"):
        check_js_syntax(js)
    ok("All JS files pass syntax check")

    # 3. include() path completeness.
    print(f"{YELLOW}[3/5]{RESET} Checking include() references...")
    for js in scripts_dir.glob("*.js"):
        check_includes(js, scripts_dir)
    ok("All include() targets exist")

    # 4. Absolute path scan in layouts.
    print(f"{YELLOW}[4/5]{RESET} Scanning layouts for absolute Windows paths...")
    if layouts_dir.exists():
        for fth in layouts_dir.glob("*.fth"):
            check_no_absolute_paths(fth)
    else:
        warn(f"Layouts directory {layouts_dir} does not exist yet; skipping.")
    ok("No absolute Windows paths in layouts")

    # 5. LF line-ending check for JS (CRLF breaks foobar2000 JSplitter on some setups).
    print(f"{YELLOW}[5/6]{RESET} Checking LF line endings on panel scripts...")
    for script_rel in manifest["payload"]["scripts"]:
        script = ROOT / script_rel
        check_lf_endings(script)
    ok("All panel scripts use LF endings")

    # 6. The installer must take its version from the generated header, never
    #    from a literal. A stale hardcoded version ships an installer that
    #    reports the wrong version and writes the wrong uninstall registry key.
    print(f"{YELLOW}[6/6]{RESET} Checking installer does not hardcode the version...")
    check_installer_version_source(manifest["version"])
    ok("Installer sources its version from the generated header")

    print(f"\n{GREEN}✓ All validation checks passed.{RESET}")


def check_utf8_bom(path: Path):
    """Panel scripts must start with UTF-8 BOM (0xEF 0xBB 0xBF) for JSplitter."""
    raw = path.read_bytes()
    if not raw.startswith(b"\xef\xbb\xbf"):
        fail(f"{path.name} lacks UTF-8 BOM (JSplitter will show mojibake).")


def check_js_syntax(path: Path):
    """Run `node --check` to validate JS syntax."""
    result = subprocess.run(
        ["node", "--check", str(path)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        fail(f"{path.name} has syntax errors:\n{result.stderr}")


def check_includes(path: Path, base_dir: Path):
    """Ensure every include('...') references an existing file."""
    text = path.read_text(encoding="utf-8-sig")
    # Match: include(fb.ProfilePath + 'amber\\whatever.js');
    pattern = r"include\s*\(\s*fb\.ProfilePath\s*\+\s*['\"]([^'\"]+)['\"]\s*\)"
    for match in re.finditer(pattern, text):
        rel = match.group(1).replace("\\\\", "/").replace("\\", "/")
        # Construct absolute path from base_dir (which is already <root>/amber).
        # rel looks like "amber/albumcard.js", so strip the leading "amber/" if present.
        if rel.startswith("amber/"):
            rel = rel[6:]
        target = base_dir / rel
        if not target.exists():
            fail(f"{path.name} includes missing file: {rel}")


def check_no_absolute_paths(path: Path):
    r"""Scan .fth for Windows absolute paths (C:\, E:\, etc.)."""
    # .fth is binary; read as latin-1 to avoid decode errors, then regex match.
    try:
        text = path.read_bytes().decode("latin-1", errors="ignore")
    except Exception as e:
        warn(f"Could not read {path.name} for path scan: {e}")
        return

    # Match C:\, D:\, E:\, etc. — common patterns in exported foobar2000 layouts.
    matches = re.findall(r"[A-Z]:\\[^\x00-\x1f\"<>|]*", text)
    if matches:
        # Deduplicate and show up to 5 examples.
        unique = sorted(set(matches))[:5]
        fail(
            f"{path.name} contains absolute Windows paths (dev machine leak):\n  "
            + "\n  ".join(unique)
        )


def check_lf_endings(path: Path):
    """Ensure the file uses LF (not CRLF) line endings."""
    raw = path.read_bytes()
    # Strip BOM if present, then check for CRLF.
    body = raw[3:] if raw.startswith(b"\xef\xbb\xbf") else raw
    if b"\r\n" in body:
        fail(f"{path.name} contains CRLF line endings (must be LF).")


def check_installer_version_source(version: str):
    """The NSI must !include the generated header and define no version literal.

    manifest.json is the single source of truth. A `!define PRODUCT_VERSION`
    left in the NSI silently wins over the generated header, so guard against
    it being reintroduced.
    """
    nsi = ROOT / "installer" / "Amber.nsi"
    if not nsi.exists():
        warn(f"{nsi.relative_to(ROOT)} not found; skipping.")
        return

    text = nsi.read_text(encoding="utf-8")

    if not re.search(r'!include\s+"[^"]*version\.nsh"', text):
        fail("installer/Amber.nsi does not !include the generated version.nsh")

    for literal in re.finditer(r"^\s*!define\s+PRODUCT_VERSION\b", text, re.MULTILINE):
        line = text[: literal.start()].count("\n") + 1
        fail(
            f"installer/Amber.nsi:{line} hardcodes PRODUCT_VERSION. "
            f"It must come from dist/version.nsh, generated from manifest.json."
        )

    # A bare version string anywhere in the NSI is almost always a leftover.
    if version in text:
        line = text[: text.index(version)].count("\n") + 1
        fail(
            f"installer/Amber.nsi:{line} contains the literal version {version!r}. "
            f"Reference ${{PRODUCT_VERSION}} instead."
        )


def ok(msg: str):
    print(f"  {GREEN}✓{RESET} {msg}")


def warn(msg: str):
    print(f"  {YELLOW}⚠{RESET} {msg}")


def fail(msg: str):
    print(f"\n{RED}✗ Validation failed:{RESET} {msg}\n", file=sys.stderr)
    sys.exit(1)


if __name__ == "__main__":
    main()
