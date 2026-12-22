#!/usr/bin/env python3
"""Static SystemVerilog hygiene checker for rv64gc-ada."""
import pathlib
import re
import sys

def check_file(path: pathlib.Path) -> list[str]:
    issues = []
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    mod_name = None
    for i, line in enumerate(lines, 1):
        stripped = line.split("//", 1)[0]
        if "always_latch" in stripped:
            issues.append(f"{path}:{i}: forbidden always_latch")
        if re.search(r"\bdefparam\b", stripped):
            issues.append(f"{path}:{i}: forbidden defparam")
        if re.search(r"\balways\s*@\s*\(\s*\*\s*\)", stripped):
            issues.append(f"{path}:{i}: use always_comb instead of always @(*)")
        m = re.search(r"\bmodule\s+(\w+)", stripped)
        if m:
            mod_name = m.group(1)
    if path.name != "rv64_pkg.sv" and mod_name is None:
        issues.append(f"{path}: no module declaration found")
    return issues

def main() -> int:
    files = sorted(pathlib.Path("rtl").rglob("*.sv"))
    if not files:
        print("No .sv files found under rtl/")
        return 1
    all_issues = []
    for f in files:
        all_issues.extend(check_file(f))
    print(f"Checked {len(files)} SystemVerilog files.")
    if all_issues:
        for iss in all_issues:
            print("ISSUE:", iss)
        return 1
    print("[PASS] All SystemVerilog files pass static hygiene checks (0 issues).")
    return 0

if __name__ == "__main__":
    sys.exit(main())
