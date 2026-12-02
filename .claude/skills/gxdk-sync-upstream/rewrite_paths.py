#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Rewrites upstream's install folder to the fork's in a checkout of the kit (KIT-29, patch P28).

Usage (from the root of the checkout to rewrite, e.g. a temporary branch made from godotvr/main):
    python .claude/skills/gxdk-sync-upstream/rewrite_paths.py [--root DIR] [--check]
                                                              [--exclude PATH ...]

GodotVR installs the kit in addons/godot-xr-development-kit/; since 1.0.0-dev3-advance.7 GXDK
Advance installs it in addons/gxdk_advance/. Every git-tracked text file gets the old folder
replaced by the new one (res:// paths, preload()s, ext_resources, plugin registrations, docs).
In .import files the names of the imported files (<file>-<md5 of the res:// path>) are
recomputed for the new path, as Godot would, so the editor does not re-import them.

Left untouched:
  - README.md: upstream's original text stays intact (KIT-16); the fork's section is edited by
    hand.
  - what only the fork has (DOC/, skills/, .claude/, index.md, CLAUDE.md): its documentation
    mentions the old folder on purpose (history, migration), and upstream never brings it.
  - binary files: if one embeds the old folder it is listed, and it has to be re-saved from Godot.

So on this repository `--check` must list nothing: any file it lists names the old folder.

Exit code: 0 = done (or, with --check, nothing to rewrite); 1 = with --check, files would change,
or a binary file embeds the old folder.
"""

import argparse
import hashlib
import os
import re
import subprocess
import sys

OLD_FOLDER = "addons/" + "godot-xr-development-kit"
NEW_FOLDER = "addons/gxdk_advance"
OLD_PATTERN = re.compile(re.escape(OLD_FOLDER) + r"(?![\w-])")
DEFAULT_EXCLUDE = ("README.md", "index.md", "CLAUDE.md", "DOC/", "skills/", ".claude/")
SOURCE_FILE = re.compile(r'^source_file="(res://[^"]+)"', re.MULTILINE)


def tracked_files(root):
    out = subprocess.run(["git", "ls-files", "-z"], cwd=root, capture_output=True, check=True)
    return [f for f in out.stdout.decode("utf-8").split("\0") if f]


def md5_text(text):
    return hashlib.md5(text.encode("utf-8")).hexdigest()


def rewrite_import(old_text, new_text):
    """Renames <file>-<md5 of the old path> to <file>-<md5 of the new path>, as Godot does."""
    old_match = SOURCE_FILE.search(old_text)
    new_match = SOURCE_FILE.search(new_text)
    if not old_match or not new_match:
        return new_text
    old_hash = md5_text(old_match.group(1))
    new_hash = md5_text(new_match.group(1))
    return new_text.replace("-" + old_hash + ".", "-" + new_hash + ".")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--root", default=".", help="checkout to rewrite (default: current folder)")
    parser.add_argument("--check", action="store_true", help="only list what would change")
    parser.add_argument("--exclude", nargs="*", default=[],
                        help="more files (or folders ending in /) to leave untouched")
    args = parser.parse_args()

    root = os.path.abspath(args.root)
    exclude = set(DEFAULT_EXCLUDE) | {p.replace("\\", "/") for p in args.exclude}
    changed = []
    binaries = []
    for rel in tracked_files(root):
        if any(rel == e or (e.endswith("/") and rel.startswith(e)) for e in exclude):
            continue
        path = os.path.join(root, *rel.split("/"))
        if not os.path.isfile(path):
            continue
        with open(path, "rb") as f:
            data = f.read()
        if OLD_FOLDER.encode("utf-8") not in data:
            continue
        if b"\0" in data:
            binaries.append(rel)
            continue
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            binaries.append(rel)
            continue
        new_text = OLD_PATTERN.sub(NEW_FOLDER, text)
        if rel.endswith(".import"):
            new_text = rewrite_import(text, new_text)
        if new_text == text:
            continue
        changed.append((rel, text.count(OLD_FOLDER)))
        if not args.check:
            with open(path, "wb") as f:
                f.write(new_text.encode("utf-8"))

    verb = "Would rewrite" if args.check else "Rewrote"
    for rel, count in changed:
        print(f"{verb} {rel} ({count})")
    print(f"{verb} {len(changed)} files: {OLD_FOLDER} -> {NEW_FOLDER}")
    for rel in binaries:
        print(f"BINARY with {OLD_FOLDER}: {rel} (re-save it from Godot)")
    if binaries or (args.check and changed):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
