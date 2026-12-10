#!/usr/bin/env python3
"""Fail-fast release guard for AMapNoAds.

This intentionally checks high-risk invariants without pretending to replace
device regression testing.
"""
from pathlib import Path
import re, sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "Tweak.xm").read_text(encoding="utf-8")
CONTROL = (ROOT / "control").read_text(encoding="utf-8")
WORKFLOW = (ROOT / ".github/workflows/build.yml").read_text(encoding="utf-8")

errors=[]

def require(condition, message):
    if not condition: errors.append(message)

# Safety defaults: a bad saved rule must not automatically mutate UI after update.
require('AMGet(@"customRulesEnabled", NO)' in SOURCE,
        "custom rules are not fail-safe OFF by default")
# Diagnostics must stay passive: persistence exists, and no diagnostic function may
# directly detach views or schedule recursive scans.
require("AMapNoAds.diagnostic.lastCompleted.v1" in SOURCE,
        "last completed diagnostic snapshot is missing")
def function_body(name):
    needle=name+"("
    pos=0
    while True:
        pos=SOURCE.find(needle,pos)
        if pos < 0: return None
        close=SOURCE.find(")",pos+len(needle))
        if close < 0: return None
        brace=close+1
        while brace < len(SOURCE) and SOURCE[brace].isspace(): brace += 1
        if brace < len(SOURCE) and SOURCE[brace]=="{": break
        pos=close+1
    depth=1
    i=brace+1
    start=i
    while i < len(SOURCE) and depth:
        if SOURCE[i]=="{": depth += 1
        elif SOURCE[i]=="}": depth -= 1
        i += 1
    return SOURCE[start:i-1] if depth == 0 else None

for fn in ("AMDiagnosticReport", "AMDiagLog"):
    body=function_body(fn)
    require(body is not None, f"{fn} definition missing/unbalanced")
    if body is not None:
        for forbidden in ("removeFromSuperview", "AMScheduleScan(", "setNeedsLayout", "layoutIfNeeded"):
            require(forbidden not in body, f"{fn} contains UI mutation/scheduling: {forbidden}")
# Guard against accidental return to aggressive periodic scanning.
require("NSTimer scheduledTimerWithTimeInterval:0." not in SOURCE,
        "sub-second periodic scanner detected")
# Release metadata and CI must remain explicit.
require("Version:" in CONTROL, "package version missing")
require("Release quality gates" in WORKFLOW, "CI release gate missing")
require("if-no-files-found: error" in WORKFLOW, "artifact presence is not enforced")

if errors:
    print("RELEASE GUARD FAILED")
    for e in errors: print(" -", e)
    sys.exit(1)
print("Release guard passed:", len(SOURCE.splitlines()), "source lines checked")
