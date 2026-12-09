# AMapNoAds

高德地图 iOS 插件（独立源码）。注入目标：`com.autonavi.amap`。

## 功能与状态
- 原生设置入口「插件」保留宿主已有导航按钮。
- 分组设置、应用/取消、旧偏好迁移。
- 开屏广告拦截默认开启；总开关可停用拦截。
- 首页浮球、AI、邀请、右上角隐藏与悬浮设置入口均为未验证功能，默认关闭。
- 仅在目标类和关键方法签名符合时安装对应 hook。关闭设置后已隐藏的视图可能需要重新进入页面或重启。
- 默认不弹出全屏诊断界面；调试可在源码启用日志。

## 编译
macOS/Xcode + Theos，运行 `make package FINALPACKAGE=1`。默认 rootless，arm64/arm64e，最低 iOS 15。
也保留 Dylix 的 MobileCompiler.json 和 LocalLogosTest.plist。
GitHub Actions 负责自动构建；只有实际成功的构建才视为可下载产物。

## 验证
目前为源码维护版本，尚未完成真实高德版本的注入、导航、设置及广告回归测试。请勿在驾驶过程中测试。

MIT
