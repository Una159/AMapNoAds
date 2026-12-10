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
# A page with no active rules still needs its settings entry, without a view scan.
page_rescans = function_body("AMSchedulePageRescans") or ""
entry_only = function_body("AMRefreshEntryGesturesOnly") or ""
entry_windows = function_body("AMRefreshEntryWindows") or ""
install_window = function_body("AMInstallOnWindowWithScan") or ""
require("AMRefreshEntryGesturesOnly();" in page_rescans,
        "page transitions no longer refresh the entry without rules")
require(entry_only.strip() == "AMRefreshEntryWindows(NO);"
        and "AMScanWindow(" not in entry_windows
        and "AMInstallOnWindowWithScan(window, scan);" in entry_windows
        and "AMInstallOnWindowWithScan(delegate.window, scan);" in entry_windows
        and len(re.findall(r"\bAMScanWindow\(win\);", install_window)) == 2
        and "if (scan) AMScanWindow(win);" in install_window
        and re.search(r"if \(scan\) \{\s+UIViewController \*presenter[^{}]+AMScanWindow\(win\);\s+\}", install_window),
        "entry-only path must never run a view scan")

home_fold = function_body("AMUpdateHomeFeedFold") or ""
require('[tab isEqual:@0]' in home_fold and '17.06.0' in home_fold
        and 'candidates.count==1' in home_fold
        and 'first.item==0 && second.item==1 && first.section==second.section' in home_fold
        and 'start=second;' in home_fold,
        "home feed fold lost its confirmed homepage/second-card boundary")
require("scan = scan && win.isKeyWindow;" in install_window
        and "win.windowLevel >= UIWindowLevelAlert" in (function_body("AMEntryWindowEligible") or ""),
        "global entry must not scan background windows or cover alert windows")
retired = function_body("AMRetiredBuiltIn") or ""
feature = function_body("AMFeatureEnabled") or ""
for key in ("invite", "rightTop", "tabExplore", "tabTaxi"):
    require(f'@"{key}"' in retired and f'@"key": @"{key}"' not in SOURCE
            and "if (AMRetiredBuiltIn(k)) return NO;" in feature,
            f"retired built-in {key} is still active or configurable")

report = function_body("AMDiagnosticReport") or ""
require("AMDiagTwoFingerBegins" in report and "AMDiagLastSettingsAttempt" in report,
        "settings entry diagnostics were dropped")
require('#import "AMNDiag.h"' not in SOURCE,
        "diagnostic report should not depend on an external AMNDiag header")

require("AMFloatBall" not in SOURCE and "floatingEntry" not in SOURCE
        and "gesture.numberOfTouchesRequired = 2;" in (function_body("AMEnsureEntryGesture") or ""),
        "floating shortcut must stay removed without dropping two-finger entry")

entry_gesture = function_body("AMEnsureEntryGesture") or ""
require("AMScanWindow(" not in entry_gesture and "AMInstallOnWindowWithScan(" not in entry_gesture
        and "finger.phase == UITouchPhaseBegan" in SOURCE and "AMEnsureEntryGesture(self)" in SOURCE,
        "first-touch entry repair must stay lightweight")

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
