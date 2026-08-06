#!/usr/bin/env python3
"""
Stage Amber release artefacts into dist/.

Produces:
  dist/Amber-ThemeOnly-v<version>.zip   theme + layouts + docs, no third-party binaries
  dist/staging/                          flat tree the NSIS installer compiles from
  dist/SHA256SUMS.txt                    checksums for every published artefact

Version and file list come from manifest.json. Nothing is hardcoded here.

Deliberately NOT bundled: JSplitter, ESLyric, Spectrum Analyzer, Waveform Minibar.
Their redistribution terms are unverified (see manifest.json -> components), so
the installer detects them and links to the official source instead.
"""

import argparse
import hashlib
import json
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
STAGING = DIST / "staging"

GREEN = "\033[92m"
YELLOW = "\033[93m"
RED = "\033[91m"
RESET = "\033[0m"

# Docs shipped inside the theme-only zip.
DOC_FILES = ["README.md", "INSTALL.md", "CHANGELOG.md", "LICENSE", "manifest.json"]
OPTIONAL_DOC_FILES = ["THIRD_PARTY_LICENSES.md"]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--clean", action="store_true", help="wipe dist/ before staging")
    ap.add_argument("--checksums-only", action="store_true",
                    help="only recompute SHA256SUMS.txt over existing dist/ artefacts "
                         "(run after makensis so the installer .exe is covered)")
    args = ap.parse_args()

    if args.checksums_only:
        return write_checksums()

    manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
    version = manifest["version"]

    print(f"{GREEN}Staging Amber v{version}{RESET}\n")

    if args.clean and DIST.exists():
        shutil.rmtree(DIST)
        print(f"  cleaned {DIST}")

    STAGING.mkdir(parents=True, exist_ok=True)

    # --- 1. Panel scripts -------------------------------------------------
    script_dir = manifest["payload"]["scriptDir"]
    staged_scripts = STAGING / script_dir
    staged_scripts.mkdir(parents=True, exist_ok=True)

    print("Staging panel scripts:")
    for rel in manifest["payload"]["scripts"]:
        src = ROOT / rel
        if not src.exists():
            return fail(f"missing script declared in manifest: {rel}")
        dst = STAGING / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        # Re-assert the BOM survived the copy; JSplitter needs it.
        if not dst.read_bytes().startswith(b"\xef\xbb\xbf"):
            return fail(f"{rel} lost its UTF-8 BOM during staging")
        print(f"  + {rel}  ({src.stat().st_size:,} bytes, BOM ok)")

    # Ship the panel README alongside the scripts if present.
    panel_readme = ROOT / script_dir / "README.md"
    if panel_readme.exists():
        shutil.copy2(panel_readme, staged_scripts / "README.md")
        print(f"  + {script_dir}/README.md")

    # --- 2. Layouts -------------------------------------------------------
    print("\nStaging layouts:")
    for layout in manifest["payload"]["layouts"]:
        src = ROOT / layout["file"]
        if not src.exists():
            return fail(f"missing layout: {layout['file']} "
                        f"(run scripts/sanitize-layout.py first)")
        # Refuse to ship a layout that still leaks absolute paths.
        blob = src.read_bytes()
        import re
        if re.search(rb"[A-Z]:\\[^\x00-\x1f\"<>|*?]{2,}", blob):
            return fail(f"{layout['file']} still contains absolute Windows paths; "
                        f"run scripts/sanitize-layout.py")
        dst = STAGING / layout["file"]
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        print(f"  + {layout['file']}  ({src.stat().st_size:,} bytes, no abs paths)")

    # --- 3. Docs ----------------------------------------------------------
    print("\nStaging docs:")
    for name in DOC_FILES:
        src = ROOT / name
        if not src.exists():
            return fail(f"missing required doc: {name}")
        shutil.copy2(src, STAGING / name)
        print(f"  + {name}")
    for name in OPTIONAL_DOC_FILES:
        src = ROOT / name
        if src.exists():
            shutil.copy2(src, STAGING / name)
            print(f"  + {name}")
        else:
            warn(f"{name} not present yet")

    # --- 3b. Generate version.nsh for NSIS -------------------------------
    # Single-source the version and URLs into the installer, avoiding
    # hardcoded duplicates. This lives outside staging/ so it doesn't end
    # up in the theme-only zip.
    print("\nGenerating version.nsh:")
    version_nsh = DIST / "version.nsh"

    # NSIS requires a 4-part version for VIProductVersion. Pad with .0s.
    parts = version.split(".")
    # Strip any -dev / -alpha / -rc suffix from the last part
    if parts and "-" in parts[-1]:
        parts[-1] = parts[-1].split("-")[0]
    while len(parts) < 4:
        parts.append("0")
    version_quad = ".".join(parts[:4])

    jsplitter = next((c for c in manifest["components"]["required"]
                      if c["id"] == "foo_uie_jsplitter"), None)
    jsplitter_url = jsplitter["source"] if jsplitter else ""

    nsh_lines = [
        f'; Auto-generated by scripts/stage-release.py from manifest.json',
        f'; DO NOT EDIT — the installer includes this file to single-source version data.',
        f'',
        f'!define PRODUCT_NAME "{manifest["displayName"]}"',
        f'!define PRODUCT_VERSION "{version}"',
        f'!define PRODUCT_VERSION_QUAD "{version_quad}"',
        f'!define PRODUCT_PUBLISHER "{manifest["publisher"]}"',
        f'!define PRODUCT_WEB_SITE "{manifest["homepage"]}"',
        f'!define FB2K_MIN_VERSION "{manifest["target"]["foobar2000"]["minimumVersion"]}"',
        f'!define FB2K_REQUIRED_ARCH "{manifest["target"]["foobar2000"]["architecture"]}"',
        f'!define JSPLITTER_URL "{jsplitter_url}"',
        f'',
    ]
    version_nsh.write_text("\n".join(nsh_lines), encoding="utf-8")
    print(f"  + {version_nsh.relative_to(ROOT)}")

    # --- 4. Theme-only zip ------------------------------------------------
    zip_name = f"Amber-ThemeOnly-v{version}.zip"
    zip_path = DIST / zip_name
    print(f"\nBuilding {zip_name}:")
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for path in sorted(STAGING.rglob("*")):
            if path.is_file():
                arc = path.relative_to(STAGING)
                zf.write(path, arc)
    size = zip_path.stat().st_size
    print(f"  {zip_path.relative_to(ROOT)}  ({size:,} bytes)")

    # Verify the archive round-trips and the BOM survived compression.
    with zipfile.ZipFile(zip_path) as zf:
        bad = zf.testzip()
        if bad:
            return fail(f"corrupt entry in zip: {bad}")
        for rel in manifest["payload"]["scripts"]:
            data = zf.read(rel)
            if not data.startswith(b"\xef\xbb\xbf"):
                return fail(f"{rel} lost its BOM inside the zip")
        entries = len(zf.namelist())
    print(f"  archive verified: {entries} entries, all BOMs intact")

    # --- 5. Checksums -----------------------------------------------------
    # Note: the installer .exe does not exist yet at this point — NSIS runs
    # after staging. The release workflow re-runs this script with
    # --checksums-only once makensis has produced it.
    write_checksums()

    print(f"\n{GREEN}✓ Staging complete.{RESET}")
    print(f"  Installer payload root: {STAGING.relative_to(ROOT)}")
    return 0


def write_checksums() -> int:
    """(Re)compute SHA256SUMS.txt over every publishable artefact in dist/."""
    if not DIST.exists():
        return fail("dist/ does not exist — run staging first")

    sums_path = DIST / "SHA256SUMS.txt"
    lines = []
    for artefact in sorted(DIST.glob("*.zip")) + sorted(DIST.glob("*.exe")):
        digest = sha256(artefact)
        lines.append(f"{digest}  {artefact.name}")

    if not lines:
        return fail("no .zip or .exe artefacts found in dist/")

    sums_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"\nChecksums -> {sums_path.relative_to(ROOT)}")
    for line in lines:
        print(f"  {line}")
    return 0


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def warn(msg: str) -> None:
    print(f"  {YELLOW}⚠{RESET} {msg}")


def fail(msg: str) -> int:
    print(f"\n{RED}✗ Staging failed:{RESET} {msg}\n", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
