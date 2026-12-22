#!/usr/bin/env python3
"""Static SystemVerilog checker for rv64gc-ada.
Checks balanced module/endmodule, forbids always_latch/defparam/TODO/FIXME,
and prints exact line counts per file.
"""
import pathlib
import re
import sys

def check_file(path: pathlib.Path) -> tuple[int, list[str]]:
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    issues: list[str] = []
    mod_count = 0
    endmod_count = 0
    for i, line in enumerate(lines, 1):
        code = line.split("//", 1)[0]
        if re.search(r"\b(TODO|FIXME)\b", line):
            issues.append(f"{path}:{i}: contains TODO/FIXME")
        if "always_latch" in code:
            issues.append(f"{path}:{i}: forbidden always_latch")
        if re.search(r"\bdefparam\b", code):
            issues.append(f"{path}:{i}: forbidden defparam")
        if re.search(r"\bmodule\s+\w+", code):
            mod_count += 1
        if re.search(r"\bendmodule\b", code):
            endmod_count += 1
    if mod_count != endmod_count:
        issues.append(f"{path}: unbalanced module ({mod_count}) vs endmodule ({endmod_count})")
    return len(lines), issues

def main() -> int:
    files = sorted(pathlib.Path("rtl").rglob("*.sv"))
    total_lines = 0
    all_issues: list[str] = []
    print(f"{'FILE':<35} {'LINES':>6}  STATUS")
    print("-" * 52)
    for f in files:
        n, issues = check_file(f)
        total_lines += n
        status = "PASS" if not issues else f"FAIL ({len(issues)})"
        print(f"{str(f):<35} {n:>6}  {status}")
        all_issues.extend(issues)
    print("-" * 52)
    print(f"{'TOTAL':<35} {total_lines:>6}  ({len(files)} files)")
    if all_issues:
        for iss in all_issues:
            print("ISSUE:", iss)
        return 1
    print("[PASS] 0 static SystemVerilog issues.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
