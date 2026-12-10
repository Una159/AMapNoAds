# Changelog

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
