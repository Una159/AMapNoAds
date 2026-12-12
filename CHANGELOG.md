# Changelog

## 1.0.0
- First Stable release for AMap 17.06.0 after the 0.9.6-rc1 real-device regression cycle.
- Promotes the validated RC runtime without adding new product behavior.
- Stable acceptance evidence: RC preflight passed, runtime returned to normal safety mode, page convergence remained stable, residual layout gaps were zero, and active rules reported no ambiguous or unstable selectors.
- Preserves the native four-item Liquid Glass tab bar, lifecycle/watchdog protection, reversible UI mutation, AJX collection collapse, source-level promotion filtering, light scans, rule health governance, and release diagnostics.
- Keeps saved custom rules intact and retains fail-open behavior for unsupported host/model conditions.


## 0.9.6-rc1
- Removes the final obsolete reusable-cell helper left behind after AMMutationPolicy modularization.
- Fixes Build #63's sole remaining -Werror unused-function failure.
- Keeps reusable-cell safety centralized in AMMutationPolicy rather than duplicating policy in Tweak.xm.
- Adds an architecture guard preventing the legacy helper from returning.
- No runtime feature changes; this is the final compile-cleanup RC.


## 0.9.5-rc1
- Fixes the remaining Build #62 Tweak.xm compiler errors after all runtime modules compiled successfully for arm64/arm64e.
- Replaces removed inline collapse counters with AMCollectionCollapse diagnostics as the single source of truth.
- Adds an explicit AMHostMatches forward declaration before RC preflight code.
- Replaces the nonexistent legacy AMKeyWindow helper with a bounded scene-aware AMCurrentKeyWindow implementation.
- Extends the architecture guard to prevent all three integration regressions from returning.
- No new product behavior is introduced; this round is strictly RC compile/integration hardening.


## 0.9.4-rc1
- Fixes the real Build #61 compiler failure: the private Objective-C health record class collided with the exported AMRuleHealthRecord function name.
- Renames the private implementation type to AMRuleHealthEntry without changing the public runtime API or persisted configuration.
- Extends the architecture guard to reject this class/function collision if it is accidentally reintroduced.
- Keeps the 0.9.3 recoverable recent-window health model and exact orb/rightTop mutation identity fixes intact.


## 0.9.3-rc1
- Preserves exact host-widget identity through deterministic mutation planning: orb and rightTop detach records no longer collapse into a generic host-widget reason.
- Restores accurate removed-widget diagnostics and feature-specific reversible bookkeeping.
- Makes rule instability recoverable by evaluating replacement/reappearance pressure inside the bounded recent health window instead of lifetime counters.
- Adds the missing stdint include used by deterministic pointer ordering.
- Extends the runtime architecture guard through page convergence, rule health, convergence controller, light scan, safety, preflight and release-gate modules.
- CI run #60 was inspected: its package job was cancelled rather than reporting a compiler failure.


## 0.9.2-rc1
- Adds AMReleaseGate, an explicit Stable acceptance matrix.
- Evaluates RC preflight, runtime safety, page convergence, light-scan fallback, rule health, residual layout gaps and peak scan latency.
- Hard-blocks Stable when preflight fails, runtime is degraded, a residual gap remains or a scan reaches 220ms.
- Settings now reports continue observing, ready for Stable validation, or Stable blocked.
- Settings header and copied diagnostics surface the current release-gate state.
- Release gating is observation-only and never mutates user configuration.


## 0.9.1-rc1
- Adds an in-app RC preflight that reports host identity, verified AMap version, lifecycle state, native WINTabBar availability, saved-rule count and current safety state.
- Adds a dedicated release-preflight row to the existing native settings page rather than creating another floating UI.
- Full diagnostics can be copied directly from preflight and now start with the build version plus compact preflight state.
- Adds one-tap safe runtime recovery: resets process-local safety/convergence learning, cancels preview state and disables custom saved rules without deleting them.
- Safe recovery preserves all saved rules and built-in configuration so troubleshooting is reversible.
- Keeps the two-finger long-press settings entry and existing diagnostic/debug tools.


## 0.9.0-rc1
- Begins release-candidate hardening with AMSafetyController.
- Detects severe/continuous scan latency and repeated page regressions, then degrades expensive custom governance before core map UI is affected.
- Degraded mode reduces the active custom-rule budget to 6 and suspends page-aware aggressive whole-cell promotion.
- Recovery mode restores a bounded budget of 10 first; normal mode returns only after a sustained healthy streak.
- Existing source-level promotion filtering, protected homepage core UI, lifecycle watchdog gates and native compact tab bar remain available while custom governance is degraded.
- Adds normal/degraded/recovery state and transition counters to device diagnostics.
- Safety state is process-local and resets on launch; no destructive rule migration or persistent lockout.


## 0.8.1-rc1
- Adds AMLightScan, the first true stable-page fast path.
- Stable pages validate existing bound rule targets before traversing the full host view tree.
- A stale target, reusable-cell mismatch, detached view or host-reopened hidden target immediately escalates back to the complete scanner.
- Light scans do not mutate new host views and never replace the full scanner while page state is uncertain.
- Records accepted/escalated/stale/reopened light-scan diagnostics alongside convergence and rule-health telemetry.
- Keeps preview/debug targeting on the full scan path so interactive diagnostics remain exact.
- Reduces repeated thousand-view traversal only after four clean convergence scans.


## 0.8.0-rc1
- Introduces AMConvergenceController as the product-level runtime coordinator for page cleanup.
- Learns per-tab convergence from residual gaps, target reappearance, view replacement, scan latency and mutation volume.
- Promotes a page through learning -> settling -> stable, and immediately marks a stable page regressed when gaps/reappearance return.
- Adapts scan scheduling by convergence state: regressed pages rescan faster, learning pages retain the existing cadence, and stable pages back off to reduce UI churn and main-thread work.
- Keeps lifecycle generation checks and watchdog protections in front of every delayed scan.
- Adds convergence state/streak/regression/delay diagnostics to real-device reports.
- Does not persist convergence state, so a new process always starts conservatively and relearns the live UI.


## 0.7.2-rc1
- Adds bounded AMRuleHealth runtime learning for the existing saved-rule population.
- Tracks the latest 12 observations per active rule: unique hit, miss, ambiguity, target replacement and hidden-view reappearance.
- Raises healthy stable selectors in the page budget and automatically lowers ambiguous, unstable or dormant selectors without deleting saved rules.
- Keeps health state memory-only and bounded to 256 rules, avoiding persistent migration risk.
- Integrates health feedback directly into AMRuleRuntime priority before per-page budget trimming.
- Adds compact health diagnostics so real-device reports show whether the active rule set is converging instead of merely growing.


## 0.7.1-rc1
- Adds AMPageConvergence, a page-aware convergence policy for turning repeated rule evidence into whole-cell layout collapse.
- Hard-protects the verified homepage quick-action core card using a tolerant geometry band instead of a brittle exact frame.
- Allows homepage cleanup only below the protected core region and promotes repeated/high-coverage rule hits to reusable-cell collapse.
- Uses stronger page semantics on Mine: repeated rules in the same reasonable card can promote the entire card to collapse even when nested AJX layers individually cover less than the generic threshold.
- Keeps all promotion reversible through AMCollapseReconcileCandidates; no collection data-source deletion and no saved-rule deletion.
- Extends diagnostics with protected/cleanup/promoted/rejected convergence counters to measure whether historical gap=1/gap=6 cases are actually closing.


## 0.7.0-rc1
- Starts the product-focused convergence phase instead of further micro-refactors.
- Adds AMModelFilter and moves verified WINWidgetViewItemModel promotion decisions to a source-level filter before rendering.
- Filters exact invite/rank promotion models and bounded generic promotion labels on AMap 17.06.0 only; unknown versions/classes fail open.
- Keeps UI mutation as fallback while the model filter removes supported promotional items before they become visible widgets.
- Integrates source-filter diagnostics with mutation-plan and collection-collapse diagnostics.
- Adds explicit homepage and Mine-page convergence telemetry so device logs show whether remaining gaps are model, mutation, or layout problems.
- Keeps the homepage core card protected and preserves the native compact Liquid Glass tab bar.
- Retains reversible collapse reconciliation and saved-rule data without destructive migration.


## 0.6.3-rc1
- Adds AMMutationPlan as a deterministic page-level mutation planning layer.
- Coalesces matched views before mutation so the same live view is not processed repeatedly by overlapping feature/rule paths.
- Defines explicit mutation precedence: exact verified host-widget detach > rule detach > ordinary suppression.
- Keeps matching/diagnostics separate from mutation execution, preparing later AJX/model-source filtering without rewriting the scan loop.
- Skips stale intents whose views are no longer attached to the current window.


## 0.6.2-rc1
- Makes collection collapse state reversible with per-scan reconciliation.
- Restores obsolete collapsed index paths when a rule is disabled, the visible page changes, or a reusable cell/index path is no longer a current collapse target.
- Coalesces layout invalidation to once per touched collection instead of invalidating once per candidate.
- Adds restored/reconciliation counters to collapse diagnostics.
- Keeps saved rules intact and does not mutate collection data sources.


## 0.6.1-rc1
- Replaces the inline collection-collapse implementation with AMCollectionCollapse.
- Uses union coverage for nested AJX rule hits so overlapping child/container matches do not inflate the Cell coverage ratio.
- Supports two bounded collapse backends: the existing collection delegate size callback and a custom-layout item-attributes backend.
- The layout backend only patches a concrete non-UIKit UICollectionViewLayout subclass and returns copied attributes instead of mutating host-cached attributes in place.
- Keeps collection data sources untouched: no item deletion, reloadData, or reusable-cell removal.
- Adds collapse diagnostics for candidates, eligibility, applied cells, backend hooks, misses and coverage rejection.
- Preserves the existing homepage/core-card and native tab-bar safety boundaries.


## 0.6.0-rc1
- Starts runtime modularization: rule planning, lifecycle gating and scan metrics move out of the monolithic Logos file into dedicated Sources modules.
- Replaces the per-view × all-rules hot loop with a compiled first-class rule index. Each scanned view evaluates only rules whose path[0] matches its runtime class, plus a bounded legacy wildcard bucket.
- Preserves non-destructive runtime deduplication and budget pausing while moving key/priority/selection logic into AMRuleRuntime.
- Moves active/background generation and stale-work counters into AMLifecycleGate. Delayed jobs are invalidated across host lifecycle transitions.
- Adds bounded per-tab scan metrics (32 samples, EWMA, p50, p95, peak) and conservative budget restoration in AMScanMetrics.
- Diagnostic output now reports class bucket/index/wildcard counts and tab-level scan metrics.
- Adds an architecture guard to CI so hot-path logic cannot silently regress back into an unindexed all-rules scan.
- Adds AMMutationPolicy as a centralized safety layer for protected map/navigation/tab/scroll structures, reusable cells, near-fullscreen containers and confidence-gated automatic hiding.


## 0.5.8-rc1
- Watchdog hardening from iPhone .ips evidence: stops UI scans while inactive/backgrounded and invalidates queued work across lifecycle transitions.
- Adds generation checks to delayed scans/rescans so stale main-thread jobs cannot run after background/termination transitions.
- Wraps AMScanWindow with @try/@finally so the scan lock is always released.
- Guards hasPrefix string checks with stable NSString copies instead of trusting transient host objects.
- Adds runtime counters for background-skipped and stale-skipped scan work.


## 0.5.7-rc1
- Adds bounded CollectionView layout collapse for hidden AJX module groups that still leave space.
- Groups matched hidden targets by their live UICollectionViewCell and measures combined covered area.
- Collapses a cell only when >=3 hidden targets cover >=52% of the cell, or one target covers >=82%.
- Hooks only an existing collectionView:layout:sizeForItemAtIndexPath: implementation on the concrete delegate class; if unavailable, leaves the cell untouched and reports a hook miss.
- Uses height 0.5 plus layout invalidation; no data-source deletion, reloadData, or reusable-cell removeFromSuperview.
- Adds diagnostics for collapsed-cell count and missing size-delegate hooks.


## 0.5.6-rc1
- Diagnostic point selection can now directly act on high-confidence module recognition.
- Confidence >=82 plus strict safety gates can auto-hide the recognized AJX module.
- Only already-verified detachable host widgets are physically removed; ordinary AJX modules are hidden reversibly.
- Reusable collection/table cells, scrolling skeletons, map/navigation/tab structures and large page containers are never auto-removed.
- Diagnostic report records whether the recommendation was auto-hidden, auto-removed or left diagnostic-only.
- Debug picker includes a one-tap “directly apply recommended result” action for safe high-confidence candidates.


## 0.5.5-rc1
- Added non-destructive runtime deduplication for legacy point-selection rules.
- Added a per-page evaluation budget (16 rules, adaptive reduction to 10 after >=180ms scans).
- Prioritizes selectorVersion=2, stable AJX identity, source fingerprints and higher-confidence rules.
- Duplicate or over-budget rules remain saved but are skipped at runtime and reported as such.
- Diagnostic output now shows candidate/evaluated/deduped/budget-paused counts.
- Targets the 0.5.4 device evidence where 101 Mine-page rules produced up to ~895ms scans while pages with no rules stayed around tens of milliseconds.


## 0.5.4-rc1
- Replaced first-parent/coordinate-first point selection with bounded module candidate scoring.
- Scores AJX stable identity, source/CSS fingerprint, module proportions, child structure and content completeness.
- Hard-rejects near-fullscreen page skeletons and protected map/navigation/tab/scroll structures.
- Auto mode refuses low-confidence candidates instead of mutating the UI.
- Diagnostic picker shows ranked candidates, confidence, risk and reasons; coordinates remain secondary evidence.
- New rules carry selectorVersion=2 plus confidence/risk metadata for later migration and analysis.


## 0.5.3-rc1
- Added fail-fast release guard for unsafe UI-scanning regressions.
- Added automated tests for fail-safe custom-rule defaults.
- Added artifact validation for both rootless deb and standalone dylib.
- Added an explicit RC/stable release contract and device regression checklist.
- Keeps 0.5.2 passive rebound/layout diagnostics; no new UI-removal behavior is enabled by default.
