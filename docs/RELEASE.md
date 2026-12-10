# AMapNoAds release contract

## Goal
Make AMap 17.06.0 simpler without turning UI cleanup into a source of freezes,
blank regions, touch interception, or unrecoverable configuration.

## Release stages
- **diagnostic**: observation only; may collect bounded anonymous structural telemetry.
- **rc**: build passes automated gates and targeted device regression is requested.
- **stable**: RC has passed the device checklist with no blocker.

## Blockers
A release is blocked by any reproducible freeze/crash, persistent blank layout,
unrecoverable rule state, touch interception outside the target module, or a failed
rollback.

## Device regression checklist
1. cold launch and warm launch;
2. switch Home / remaining tabs repeatedly;
3. pan/zoom map, search and return;
4. scroll pages containing AJX recycled cells;
5. background/foreground twice;
6. enable one customization at a time, then restore it;
7. verify diagnostic report is bounded and copyable;
8. restart with custom rules disabled and confirm the host remains usable.

Compilation success is necessary but never sufficient for Stable.
