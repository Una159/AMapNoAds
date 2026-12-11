# Architecture

## Overview

AMapNoAds is a runtime UI-customization tweak for the AMap iOS application. The project is intentionally organized around a conservative pipeline:

```text
Host lifecycle
     │
     ▼
Entrypoint / hook validation
     │
     ▼
Bounded observation
     │
     ├── native UIKit structure
     ├── AJX structure identity
     ├── anonymous source fingerprints
     └── current tab / orientation / host version
     │
     ▼
Rule eligibility + runtime budget
     │
     ├── compatibility checks
     ├── deduplication
     ├── confidence / priority
     └── per-page evaluation limit
     │
     ▼
Safe mutation
     │
     ├── reversible hide
     ├── interaction suppression
     ├── verified detach
     └── CollectionView layout collapse
     │
     ▼
Passive diagnostics
```

The core rule is simple: **unknown host structure must fail closed**.

## Runtime layers

### 1. Host compatibility layer

Before installing or applying a behavior, the implementation checks as much host evidence as practical:

- expected bundle identifier;
- host version assumptions;
- Objective-C class existence;
- selector availability;
- method encoding/signature;
- active window and page context.

A selector existing in the binary is not treated as proof that a feature is working on-device. Runtime counters and device evidence remain authoritative.

### 2. Observation layer

The scanner reuses the existing view hierarchy instead of introducing an always-on periodic crawler.

It records bounded structural information such as:

- class paths;
- normalized geometry;
- current tab;
- AJX element/source fingerprints;
- reusable-cell identity;
- rule match state.

Observation must remain bounded. Diagnostics should not recursively trigger another scan or perform unrelated UI mutation.

### 3. Rule engine

Saved rules are filtered before view evaluation.

Typical gates include:

- feature/group enabled state;
- host version;
- page/tab;
- orientation;
- stable AJX identity;
- source fingerprint;
- runtime deduplication;
- adaptive evaluation budget.

The engine prefers newer selector metadata and stable source identity over legacy coordinate-heavy rules.

### 4. Mutation layer

Mutation strategies are ordered by risk.

**Lowest risk:** reversible hide + interaction/accessibility suppression.

**Medium risk:** layout-level collapse when the host already exposes a compatible size delegate.

**Highest accepted risk:** detach from superview only for explicitly verified host widgets with a reversible restore record.

The following structures are treated as protected unless there is explicit host-specific evidence:

- map views;
- navigation containers;
- tab bars;
- large/root page containers;
- scroll skeletons;
- reusable collection/table cells as raw detached views.

### 5. Lifecycle guard

AMapNoAds must not continue expensive UI work while the host is inactive or backgrounded.

Delayed jobs carry a generation token. A lifecycle transition invalidates old work so stale scans cannot execute after resign-active/background events.

The scan lock is released through `@try/@finally` to avoid a permanent locked state after unexpected exceptions.

### 6. Diagnostics

Diagnostics are designed to answer engineering questions, not to serve as a telemetry product.

Important metrics include:

- views scanned;
- match/total duration;
- queue delay;
- candidate/evaluated/deduplicated/paused rules;
- hidden/reopened/replaced targets;
- potential layout gaps;
- collapsed cells;
- background and stale-task skips.

## Failure model

The project assumes host UI internals can change without notice.

Expected failure modes include:

- class/selector removal;
- AJX template changes;
- layout engine changes;
- cell reuse creating false structural similarity;
- delayed host rendering;
- duplicate legacy rules;
- lifecycle races.

When evidence is insufficient, the preferred behavior is **no-op + diagnostic state**, not speculative mutation.

## Release architecture

CI verifies compile-time and source invariants. It cannot prove runtime compatibility.

A release therefore requires two independent layers:

1. **Automated gates** — metadata validation, release guard, unit tests, arm64/arm64e build and artifact checks.
2. **Device regression** — launch, tab switching, scrolling, navigation, background/foreground, rollback and crash/watchdog checks.

See [RELEASE.md](RELEASE.md).
