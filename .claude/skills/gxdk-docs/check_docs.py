#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Checks the documentation of GXDK Advance.

Usage (from the repository root):
    python .claude/skills/gxdk-docs/check_docs.py

Reviews index.md, CLAUDE.md, README.md, DOC/**, .claude/skills/** and skills/**:
  - broken relative links and anchors (#section) that do not exist;
  - in the game skills (skills/*/SKILL.md): frontmatter with name equal to the folder and a
    description, and that the kit paths they quote exist (addons/godot-xr-development-kit/... or
    <kit>/..., with their #anchor if any);
  - DOC/ files not linked from the index.md of their folder (orphans);
  - DOC/ topic files without the line "> **When to read:**".
Exit code 0 = all good, 1 = failures.
"""

import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)")
HEADING = re.compile(r"^#{1,6}\s+(.*)$")
KIT_PATH = re.compile(r"(?:addons/godot-xr-development-kit|<kit>)/([\w./-]+(?:#[\w%-]+)?)")
WHEN_TO_READ = "> **When to read:**"


def anchor(text):
    text = re.sub(r"[`*_]|\[([^\]]*)\]\([^)]*\)", r"\1", text).strip().lower()
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def anchors_of(path):
    seen, result = {}, set()
    in_code = False
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.lstrip().startswith("```"):
                in_code = not in_code
            m = None if in_code else HEADING.match(line)
            if m:
                base = anchor(m.group(1))
                n = seen.get(base, 0)
                result.add(base if n == 0 else f"{base}-{n}")
                seen[base] = n + 1
    return result


def md_files():
    files = [os.path.join(ROOT, n) for n in ("index.md", "CLAUDE.md", "README.md")]
    for folder in ("DOC", os.path.join(".claude", "skills"), "skills"):
        for base, _, names in os.walk(os.path.join(ROOT, folder)):
            files += [os.path.join(base, n) for n in names if n.endswith(".md")]
    return [f for f in files if os.path.isfile(f)]


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    failures, linked, total = [], set(), 0
    for md in md_files():
        rel_md = os.path.relpath(md, ROOT).replace("\\", "/")
        in_code = False
        with open(md, encoding="utf-8") as f:
            for num, line in enumerate(f, 1):
                if line.lstrip().startswith("```"):
                    in_code = not in_code
                if in_code:
                    continue
                for target in LINK.findall(re.sub(r"`[^`]*`", "", line)):
                    if re.match(r"^[a-z]+:", target):
                        continue  # http:, mailto:...
                    total += 1
                    path, _, frag = target.partition("#")
                    goal = os.path.normpath(os.path.join(os.path.dirname(md), path)) \
                        if path else md
                    goal = re.sub(r":\d+$", "", goal)
                    if not os.path.exists(goal):
                        failures.append(f"{rel_md}:{num}: {target} does not exist")
                        continue
                    linked.add((os.path.normcase(goal), os.path.normcase(md)))
                    if frag and goal.endswith(".md") and frag not in anchors_of(goal):
                        failures.append(f"{rel_md}:{num}: anchor #{frag} is not in "
                                        f"{path or rel_md}")

    # Orphans and headers in DOC/
    for base, _, names in os.walk(os.path.join(ROOT, "DOC")):
        index = os.path.normcase(os.path.join(base, "index.md"))
        for n in names:
            if not n.endswith(".md") or n == "index.md":
                continue
            path = os.path.join(base, n)
            rel = os.path.relpath(path, ROOT).replace("\\", "/")
            if (os.path.normcase(path), index) not in linked:
                folder = os.path.relpath(base, ROOT).replace("\\", "/")
                failures.append(f"{rel}: orphan ({folder}/index.md does not link it)")
            with open(path, encoding="utf-8") as f:
                if WHEN_TO_READ not in f.read(2000):
                    failures.append(f"{rel}: the line \"{WHEN_TO_READ}\" is missing")

    failures += check_game_skills()
    for f in failures:
        print(f"FAIL {f}")
    print(f"{len(md_files())} files, {total} links, {len(failures)} failures")
    sys.exit(1 if failures else 0)


def check_game_skills():
    """Skills for the games: frontmatter and kit paths (from the game's root)."""
    failures = []
    folder = os.path.join(ROOT, "skills")
    if not os.path.isdir(folder):
        return failures
    for name in sorted(os.listdir(folder)):
        skill = os.path.join(folder, name, "SKILL.md")
        if not os.path.isfile(skill):
            continue
        rel = f"skills/{name}/SKILL.md"
        with open(skill, encoding="utf-8") as f:
            text = f.read().replace("\r\n", "\n")
        header = re.match(r"^---\n(.*?)\n---\n", text, re.S)
        if not header or not re.search(rf"^name: {re.escape(name)}$", header.group(1), re.M) \
                or not re.search(r"^description: \S", header.group(1), re.M):
            failures.append(f"{rel}: frontmatter without name: {name} or without description")
        for num, line in enumerate(text.splitlines(), 1):
            for kit_path in KIT_PATH.findall(line):
                path, _, frag = kit_path.rstrip(".").partition("#")
                goal = os.path.join(ROOT, path)
                if not os.path.exists(goal):
                    failures.append(f"{rel}:{num}: {path} does not exist in the kit")
                elif frag and goal.endswith(".md") and frag not in anchors_of(goal):
                    failures.append(f"{rel}:{num}: anchor #{frag} is not in {path}")
    return failures


if __name__ == "__main__":
    main()
