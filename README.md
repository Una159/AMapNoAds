# AMapNoAds

高德地图 iOS 插件（独立源码）。注入目标：`com.autonavi.amap`。

## 功能与状态
- 原生设置入口「插件」保留宿主已有导航按钮；不再依赖其出现才能打开设置。
- 首次启动默认显示右侧「插件」悬浮按钮；三指长按约 1 秒是独立备用入口，关闭悬浮按钮后仍可使用。
- 窗口启动、激活、重新成为 key window 时重新检查入口；不会重复添加。
- 注入后控制台输出 `[AMapNoAds 0.2.1] dylib constructor` 和宿主 Bundle ID，设置页底部也显示版本。
- 分组设置、应用/取消、旧偏好迁移。
- 开屏广告拦截默认开启；总开关可停用拦截。
- 首页浮球、AI、邀请、右上角隐藏均为未验证功能，默认关闭。悬浮设置入口默认开启，可在设置中关闭。
- 仅在目标类和关键方法签名符合时安装对应 hook。关闭设置后已隐藏的视图可能需要重新进入页面或重启。
- 默认不弹出全屏诊断界面；调试可在源码启用日志。

## 编译
macOS/Xcode + Theos，运行 `make package FINALPACKAGE=1`。默认 rootless，arm64/arm64e，最低 iOS 15。
也保留 Dylix 的 MobileCompiler.json 和 LocalLogosTest.plist。
GitHub Actions 负责自动构建 DEB 及独立 dylib；IPA 侧载可使用 dylib，需在已安装应用完全退出后重新注入。

## 验证
目前为源码维护版本，尚未完成真实高德版本的注入、导航、设置及广告回归测试。请勿在驾驶过程中测试。

MIT
