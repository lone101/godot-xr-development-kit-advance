#!/usr/bin/env python3
# MIT License
#
# Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

"""gdlint of the given .gd files, compared with their version in a reference (GXDK Advance, P10).

Usage: python misc/workflow_scripts/gdlint_changed.py [--base REF] file.gd ...

A file fails if it has more warnings than in REF (godotvr/main by default), or any if it does not
exist in REF. That way the warnings inherited from upstream do not turn CI red and new ones do. If
gdlint can't parse the file, it fails unless it could not parse the REF version either.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

WARNING = re.compile(r":\d+: Error: ")


def lint(gdlint, path):
    """Returns (warnings, parseable, output)."""
    r = subprocess.run([gdlint, path], capture_output=True, text=True, encoding="utf-8",
                       errors="replace")
    out = (r.stdout + r.stderr).strip()
    warnings = sum(1 for line in out.splitlines() if WARNING.search(line))
    parseable = warnings > 0 or r.returncode == 0 and "Success" in out
    return warnings, parseable, out


def base_version(base, path):
    r = subprocess.run(["git", "show", f"{base}:{path}"], capture_output=True)
    return r.stdout if r.returncode == 0 else None


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--base", default="godotvr/main")
    parser.add_argument("files", nargs="*")
    args = parser.parse_args()
    gdlint = shutil.which("gdlint")
    if not gdlint:
        print("gdlint is not installed: python -m pip install 'gdtoolkit==4.*'")
        return 1
    files = [f.replace("\\", "/") for f in args.files if f.endswith(".gd") and os.path.isfile(f)]
    if not files:
        print("Nothing to check")
        return 0
    failures = 0
    with tempfile.TemporaryDirectory() as tmp:
        for f in files:
            warnings, ok, out = lint(gdlint, f)
            before = base_version(args.base, f)
            if before is None:
                base_warnings, base_ok = 0, True
            else:
                copy = os.path.join(tmp, os.path.basename(f))
                with open(copy, "wb") as g:
                    g.write(before)
                base_warnings, base_ok, _ = lint(gdlint, copy)
            if not ok and base_ok:
                state = "FAIL (can't be parsed)"
            elif not ok:
                state = "warning: can't be parsed, like the base"
            elif warnings > base_warnings:
                state = f"FAIL ({warnings} warnings; {base_warnings} in {args.base})"
            else:
                state = f"OK ({warnings} warnings; {base_warnings} in {args.base})"
            print(f"{f}: {state}")
            if state.startswith("FAIL"):
                failures += 1
                print("  " + out.replace("\n", "\n  "))
    print(f"{len(files)} files, {failures} with new warnings")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
