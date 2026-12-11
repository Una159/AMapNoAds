# Development Guide

## Toolchain

Recommended environment:

- macOS
- Xcode with an iPhoneOS SDK
- Theos
- GNU Make
- ldid
- Python 3 for release guards/tests

The repository targets:

```make
ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME = rootless
```

## Local build

```bash
export THEOS="$HOME/theos"
make clean
make package FINALPACKAGE=1
```

Expected outputs:

- `packages/*.deb`
- compiled tweak dylib under `.theos/_/`

CI additionally copies the standalone dylib to `output/AMapNoAds.dylib`.

## Pre-commit checks

Run the same lightweight guards used by CI:

```bash
python3 scripts/release_guard.py
python3 -m unittest discover -s tests -p 'test_*.py' -v
```

A change should not weaken any existing fail-safe invariant simply to make a target easier to hide.

## Working on host UI

Before adding a new hook or selector assumption:

1. capture the host version;
2. identify the target class and selector;
3. verify the method signature where practical;
4. collect on-device structure evidence;
5. define a safe no-op fallback;
6. add a diagnostic counter/state;
7. test restore/rollback behavior.

Avoid turning a single device coordinate into a global semantic rule.

## Rule design

Prefer, in order:

1. verified host model identity;
2. stable AJX source/CSS identity;
3. reusable-cell identity + source identity;
4. class/path structure;
5. geometry as a secondary constraint.

Coordinates alone are insufficient for a durable rule.

## Performance

UI work runs on the main thread, so every new scan or rule must be treated as latency-sensitive.

Guidelines:

- no unbounded tree walks;
- no periodic sub-second global scanners;
- no recursive scheduling from diagnostics;
- keep per-page rule evaluation bounded;
- invalidate stale jobs on lifecycle transitions;
- avoid repeated `reloadData` as a layout fix;
- prefer one controlled layout invalidation over repeated hide/re-hide loops.

## Stability

If a device log shows a freeze, crash or watchdog termination:

1. stop adding new mutation behavior;
2. reproduce with a minimal feature set;
3. inspect the system `.ips` or crash log;
4. map the stack back to the current dylib build;
5. add a guard or rollback before resuming feature development.

Compilation success is not runtime proof.

## Versioning

Current development uses semantic-like RC versions:

```text
0.5.8-rc1
```

Debian package metadata uses:

```text
0.5.8~rc1
```

Keep `control`, user-visible version strings and release notes synchronized for release commits.
