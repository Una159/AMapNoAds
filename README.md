# AMapNoAds

[![Build](https://github.com/Una159/AMapNoAds/actions/workflows/build.yml/badge.svg)](https://github.com/Una159/AMapNoAds/actions/workflows/build.yml)
[![iOS](https://img.shields.io/badge/iOS-15%2B-black?logo=apple)](https://developer.apple.com/ios/)
[![Theos](https://img.shields.io/badge/build-Theos-2f6fdd)](https://theos.dev/)
[![License](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

AMapNoAds 是面向 **高德地图 iOS** 的界面精简与交互定制插件。项目采用 Theos / Logos 构建，当前主要针对 **高德地图 17.06.0** 做结构适配与真机验证。

项目目标不是简单地“把视图隐藏掉”，而是在尽量不破坏宿主导航、列表复用、底栏状态和页面生命周期的前提下，对已确认的 UI 模块进行**可逆、可诊断、可回退**的精简。

> 当前状态：**Release Candidate / device-validation in progress**  
> 编译成功不等于稳定版。Stable 版本必须通过真机回归清单。

---

## Features

### Native UI cleanup

- 高德原生底栏适配与标签项精简。
- AI 入口、地图悬浮组件及已确认业务模块的可逆隐藏/移出。
- 基于 AJX 结构身份、源码/CSS 指纹、视图层级和几何信息进行模块识别。
- 对列表型模块支持布局级折叠，减少“隐藏后仍占位”的空白区域。
- 未验证的大范围容器、地图、导航、滚动骨架默认拒绝自动修改。

### Runtime diagnostics

- 页面级扫描耗时、规则数量、运行时去重和预算统计。
- AJX 模块结构、匿名来源指纹、规则命中及歧义状态。
- 隐藏重开、实例变化、潜在占位、布局折叠等运行时指标。
- 后台/前台生命周期与过期扫描任务保护。
- 点选诊断支持候选评分、置信度和风险等级。

### Safe customization

- 双指长按打开插件设置。
- 分页面、分功能组管理自定义规则。
- 自定义规则默认采用 fail-safe 策略；异常规则不会无条件持续修改页面。
- 支持逐项恢复、规则暂停及整体回退。
- 不主动修改高德账号数据、地图数据、订单状态或业务数据源。

---

## Compatibility

| Component | Current target |
| --- | --- |
| Host app | AMap / 高德地图 17.06.0 |
| iOS | 15.0+ |
| Architectures | arm64, arm64e |
| Package scheme | rootless |
| Build system | Theos + Logos |
| Injection target | `com.autonavi.amap` |

高德属于高频更新的宿主应用。任何宿主版本变化都可能导致类名、方法签名、AJX 模板或布局行为改变，因此**不保证跨版本兼容**。

---

## Engineering principles

AMapNoAds 当前遵循以下约束：

1. **Observe before mutate** — 先诊断，再修改；未知结构默认保持不动。
2. **Reversible by default** — 优先可逆隐藏和布局折叠，避免直接破坏宿主数据源。
3. **Bounded runtime work** — 扫描、规则匹配、诊断历史均设置明确预算。
4. **Fail safe** — 规则歧义、宿主版本不符、生命周期异常时停止修改而不是“猜测执行”。
5. **Host lifecycle aware** — 后台、失活和退出阶段不继续执行 UI 扫描。
6. **Device evidence first** — Stable 必须由真机日志和回归测试支持。

详细设计见 [Architecture](docs/ARCHITECTURE.md)。

---

## Project structure

```text
AMapNoAds/
├── Tweak.xm                    # Logos hooks / runtime matching / UI mutation
├── AMapNoAds.plist             # injection filter
├── Makefile                    # Theos build configuration
├── control                     # Debian package metadata
├── .github/
│   └── workflows/build.yml     # CI build + release quality gates
├── scripts/
│   └── release_guard.py        # fail-fast release invariants
├── tests/
│   └── test_release_guard.py   # automated guard tests
└── docs/
    ├── ARCHITECTURE.md         # architecture and runtime flow
    ├── DEVELOPMENT.md          # local development guide
    ├── RELEASE.md              # release contract / device checklist
    ├── host-ui-evidence.md     # host binary/UI evidence
    ├── feed-collapse.md        # feed layout notes
    └── native-cleanup.md       # native cleanup strategy
```

---

## Build

### Requirements

- macOS
- Xcode / iPhoneOS SDK
- Theos
- `ldid`
- GNU Make

### Package

```bash
make clean
make package FINALPACKAGE=1
```

The default package scheme is **rootless**, targeting `arm64` and `arm64e`.

GitHub Actions also exports a standalone `AMapNoAds.dylib` together with the `.deb` package.

See [Development Guide](docs/DEVELOPMENT.md) for the complete workflow.

---

## Validation

Before considering a release stable, at minimum verify:

- cold launch / warm launch;
- Home / Explore / Ride / Mine tab switching;
- map pan, zoom and search return path;
- AJX recycled list scrolling;
- background → foreground transitions;
- enable / disable / restore each customization;
- plugin entry gesture and settings navigation;
- diagnostic export;
- restart with custom rules disabled;
- no reproducible freeze, watchdog termination, blank region or touch interception.

The authoritative release rules are documented in [docs/RELEASE.md](docs/RELEASE.md).

---

## Diagnostics and privacy

Diagnostics are intentionally structural. The plugin may record information such as:

- class names;
- view geometry;
- anonymous AJX source fingerprints;
- rule state;
- scan timing;
- layout and lifecycle counters.

The diagnostics are designed **not** to collect account credentials, map locations, screenshots, user-entered text or business transaction data.

---

## Development status

Current line: **0.6.x RC**

Recent engineering focus:

- compiled per-class rule indexing, runtime deduplication and per-page evaluation budgets;
- confidence-based module selection;
- CollectionView gap reduction;
- modular lifecycle-aware scan cancellation and generation invalidation;
- watchdog hardening based on device crash evidence.

Full history: [CHANGELOG.md](CHANGELOG.md).

---

## Contributing

Contributions should preserve the project's safety invariants and include enough evidence to explain why a new hook or host assumption is valid.

See [CONTRIBUTING.md](CONTRIBUTING.md).

---

## Disclaimer

This project is an independent compatibility/customization project and is not affiliated with or endorsed by AutoNavi / AMap.

Do not test UI modification behavior while driving or in any situation where navigation reliability is safety-critical.

---

## License

[MIT](LICENSE)
