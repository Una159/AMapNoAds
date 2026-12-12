#!/usr/bin/env python3
"""Architecture guard for AMapNoAds 0.6 runtime modules.

The goal is not style enforcement. It protects the high-value runtime properties
that were introduced after device logs showed rule-scan and lifecycle pressure.
"""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
TWEAK = (ROOT / "Tweak.xm").read_text(encoding="utf-8")
MAKEFILE = (ROOT / "Makefile").read_text(encoding="utf-8")

MODULES = {
    "rule_h": ROOT / "Sources" / "AMRuleRuntime.h",
    "rule_m": ROOT / "Sources" / "AMRuleRuntime.m",
    "life_h": ROOT / "Sources" / "AMLifecycleGate.h",
    "life_m": ROOT / "Sources" / "AMLifecycleGate.m",
    "metrics_h": ROOT / "Sources" / "AMScanMetrics.h",
    "metrics_m": ROOT / "Sources" / "AMScanMetrics.m",
    "mutation_h": ROOT / "Sources" / "AMMutationPolicy.h",
    "mutation_m": ROOT / "Sources" / "AMMutationPolicy.m",
    "collapse_h": ROOT / "Sources" / "AMCollectionCollapse.h",
    "collapse_m": ROOT / "Sources" / "AMCollectionCollapse.m",
    "plan_h": ROOT / "Sources" / "AMMutationPlan.h",
    "plan_m": ROOT / "Sources" / "AMMutationPlan.m",
    "filter_h": ROOT / "Sources" / "AMModelFilter.h",
    "filter_m": ROOT / "Sources" / "AMModelFilter.m",
    "page_m": ROOT / "Sources" / "AMPageConvergence.m",
    "health_m": ROOT / "Sources" / "AMRuleHealth.m",
    "convergence_m": ROOT / "Sources" / "AMConvergenceController.m",
    "light_m": ROOT / "Sources" / "AMLightScan.m",
    "safety_m": ROOT / "Sources" / "AMSafetyController.m",
    "preflight_m": ROOT / "Sources" / "AMPreflight.m",
    "release_m": ROOT / "Sources" / "AMReleaseGate.m",
}

errors = []


def require(condition, message):
    if not condition:
        errors.append(message)


def content(key):
    path = MODULES[key]
    require(path.is_file(), f"missing runtime module: {path.relative_to(ROOT)}")
    if not path.is_file():
        return ""
    return path.read_text(encoding="utf-8")


rule = content("rule_m")
life = content("life_m")
metrics = content("metrics_m")
mutation = content("mutation_m")

# Build integration.
for source in (
    "Sources/AMRuleRuntime.m",
    "Sources/AMLifecycleGate.m",
    "Sources/AMScanMetrics.m",
    "Sources/AMMutationPolicy.m",
    "Sources/AMCollectionCollapse.m",
    "Sources/AMMutationPlan.m",
    "Sources/AMModelFilter.m",
    "Sources/AMPageConvergence.m",
    "Sources/AMRuleHealth.m",
    "Sources/AMConvergenceController.m",
    "Sources/AMLightScan.m",
    "Sources/AMSafetyController.m",
    "Sources/AMPreflight.m",
    "Sources/AMReleaseGate.m",
):
    require(source in MAKEFILE, f"Makefile does not compile {source}")

# Public integration points.
for header in (
    '#import "Sources/AMRuleRuntime.h"',
    '#import "Sources/AMLifecycleGate.h"',
    '#import "Sources/AMScanMetrics.h"',
    '#import "Sources/AMMutationPolicy.h"',
    '#import "Sources/AMCollectionCollapse.h"',
    '#import "Sources/AMMutationPlan.h"',
    '#import "Sources/AMModelFilter.h"',
    '#import "Sources/AMPageConvergence.h"',
    '#import "Sources/AMRuleHealth.h"',
    '#import "Sources/AMConvergenceController.h"',
    '#import "Sources/AMLightScan.h"',
    '#import "Sources/AMSafetyController.h"',
    '#import "Sources/AMPreflight.h"',
    '#import "Sources/AMReleaseGate.h"',
):
    require(header in TWEAK, f"Tweak.xm missing {header}")

# Rule matching must stay indexed.
require(
    "AMRuleRuntimeBuildPlan" in TWEAK,
    "Tweak.xm is not using the compiled rule runtime plan",
)
require(
    "rulesForClassName:name" in TWEAK,
    "scan loop is not selecting rules by runtime class",
)
scan_start = TWEAK.find("for (; cursor < pending.count")
scan_end = TWEAK.find("// 若扫描触及上限", scan_start)
scan_hot_path = (
    TWEAK[scan_start:scan_end]
    if scan_start >= 0 and scan_end > scan_start
    else ""
)
require(
    bool(scan_hot_path),
    "could not isolate the main view-scan hot path",
)
require(
    "for (NSDictionary *rule in eligibleRules)" not in scan_hot_path,
    "all-selected-rules hot loop returned to the view scan",
)
require(
    "rulesForClassName:name" in scan_hot_path,
    "main view-scan hot path is not using the compiled class index",
)
require(
    "rulesByFirstClass" in rule and "wildcardRules" in rule,
    "rule runtime index/wildcard separation is missing",
)
require(
    "AMRuleRuntimeKey" in rule and "AMRuleRuntimePriority" in rule,
    "runtime dedupe/priority implementation is incomplete",
)

# Lifecycle must be owned by the gate, not duplicated in Logos state.
require(
    "AMLifecycleInstall" in TWEAK,
    "lifecycle gate is not installed by the tweak",
)
require(
    "AMLifecycleGeneration" in TWEAK,
    "delayed work does not use lifecycle generation checks",
)
require(
    "static BOOL AMRuntimeActive" not in TWEAK,
    "duplicated AMRuntimeActive state returned to Tweak.xm",
)
for notification in (
    "UIApplicationWillResignActiveNotification",
    "UIApplicationDidEnterBackgroundNotification",
    "UIApplicationDidBecomeActiveNotification",
):
    require(notification in life, f"lifecycle gate missing {notification}")

# Metrics must remain bounded.
require(
    "kHistoryLimit=32" in metrics,
    "scan metrics history is no longer explicitly bounded to 32 samples",
)
require(
    "removeObjectAtIndex:0" in metrics,
    "scan metrics history has no bounded eviction",
)
require(
    "AMPercentile" in metrics and "p95MS" in metrics,
    "p95 scan metric is missing",
)
require(
    "AMScanMetricsRecord" in TWEAK,
    "scan completion is not feeding the metrics store",
)
require(
    "AMMutationEvaluateAutoHide" in TWEAK,
    "auto-hide path is not routed through AMMutationPolicy",
)
require(
    "AMMutationContainsProtectedStructure" in TWEAK,
    "protected-structure checks are not routed through AMMutationPolicy",
)
require(
    "AMMutationInsideReusableCell" in mutation and
    "AMMutationRiskLevelBlocked" in mutation,
    "mutation policy does not contain reusable-cell/risk gating",
)


collapse = content("collapse_m")
plan = content("plan_m")
model_filter = content("filter_m")

require(
    "AMCollapseReconcileCandidates" in TWEAK and
    "AMCollapseReconcileCandidates" in collapse,
    "collection collapse reconciliation is not integrated",
)
require(
    "AMMutationPlanBuild" in TWEAK and
    "AMMutationActionDetach" in plan,
    "deterministic mutation planning is not integrated",
)
require(
    "AMModelFilterEvaluate" in TWEAK and
    "WINWidgetViewItemModel" in model_filter,
    "source-level model filtering is not integrated",
)
require(
    'isEqualToString:@"17.06.0"' in model_filter,
    "model filter is not pinned to the verified host version",
)

require("exactDetachReasons" in TWEAK and 'reason=[@"exact:"' in plan, "exact detach feature identity is not preserved")
require("unstableSamples" in content("health_m"), "rule health no longer uses recoverable recent-window instability")
require("@interface AMRuleHealthRecord" not in content("health_m"), "internal class collides with exported AMRuleHealthRecord function")
require("AMReleaseGateEvaluate" in TWEAK, "Stable release gate is not integrated")
require("AMDiagCollapsedCells" not in TWEAK and "AMDiagCollapseHookMisses" not in TWEAK, "removed inline collapse counters returned to Tweak.xm")
require("AMKeyWindow()" not in TWEAK, "undefined legacy AMKeyWindow helper returned to Tweak.xm")
require("static BOOL AMHostMatches(void);" in TWEAK, "AMHostMatches forward declaration is missing before RC preflight")
require("static BOOL AMDebugInsideReusableCell(" not in TWEAK, "obsolete reusable-cell helper returned after mutation-policy modularization")

# Guard against obvious accidental source bloat in the main Logos translation unit.
line_count = len(TWEAK.splitlines())
require(
    line_count < 4000,
    f"Tweak.xm grew to {line_count} lines; split new runtime code into Sources/",
)

# Simple implementation sanity checks.
require(
    "selectedRules" in rule and "deduplicatedCount" in rule,
    "rule runtime result accounting is incomplete",
)
require(
    "gGeneration" in life and "AMAdvanceGeneration" in life,
    "lifecycle generation invalidation is incomplete",
)
require(
    "ewmaMS" in metrics and "recentMS" in metrics,
    "scan metrics rolling state is incomplete",
)

if errors:
    print("RUNTIME ARCHITECTURE GUARD FAILED")
    for error in errors:
        print(" -", error)
    sys.exit(1)

module_lines = sum(
    len(path.read_text(encoding="utf-8").splitlines())
    for path in MODULES.values()
    if path.is_file()
)

print(
    "Runtime architecture guard passed:",
    f"Tweak.xm={line_count} lines, runtime modules={module_lines} lines",
)
