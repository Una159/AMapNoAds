# Contributing

Thanks for contributing to AMapNoAds.

This project modifies a closed-source host application at runtime, so changes require a higher standard of evidence than ordinary UI code.

## Before opening a change

Please include:

- AMap host version;
- iOS version;
- affected page/tab;
- the behavior being changed;
- whether the change is observation-only or mutates UI;
- relevant diagnostic output or device evidence;
- rollback behavior.

## Engineering requirements

Changes should:

- fail safely when the expected host structure is missing;
- avoid broad class-wide behavior unless the class is explicitly verified;
- keep diagnostics bounded and passive;
- preserve existing restore paths;
- avoid data-source mutation unless there is strong host-specific evidence;
- avoid assuming compile success means runtime correctness;
- keep main-thread work bounded.

## Pull requests

A good PR describes:

1. **Problem** — what is wrong today.
2. **Evidence** — logs, hierarchy, binary signature or reproducible behavior.
3. **Change** — what code path is modified.
4. **Risk** — what could regress.
5. **Fallback** — what happens if the host structure is different.
6. **Test plan** — exact device regression steps.

Run before submitting:

```bash
python3 scripts/release_guard.py
python3 -m unittest discover -s tests -p 'test_*.py' -v
make package FINALPACKAGE=1
```

## Commit style

Use short imperative commit subjects, for example:

```text
Harden lifecycle scan cancellation
Collapse verified AJX module cells
Add diagnostics for stale scheduled work
```

Avoid vague messages such as `fix`, `update`, or `test` for release-facing commits.
