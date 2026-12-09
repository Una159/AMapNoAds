#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>

// ============ 日志 ============
static BOOL const kLogEnabled = NO;      // 观察日志：真机排查时改 NO
#define AMLog(fmt, ...) do { if (kLogEnabled) NSLog(@"[AMapNoAds] " fmt, ##__VA_ARGS__); } while (0)

// 仅在调试日志启用时记录诊断；避免导航期间自动弹窗或写入文件。
static void AMDiagLog(NSString *msg) {
    AMLog(@"%@", msg);
}

// ============ 运行时类声明（仅供编译器；真实类在 AMap 主二进制内） ============
@interface TASettingViewController : UIViewController
@end
@interface LTMSettingViewController : UIViewController
@end
@interface WINSplashScreenPresenter : NSObject
@end
@interface WINSplashView : UIView
@end
@interface AGenUIAMapOrbView : UIView
@end
@interface AGenUIVideoChatStaticIslandView : UIView
@end
@interface AGenUIVideoChatGlassButton : UIView
@end
@interface AISkillLiquidGlassButton : UIView
@end
@interface WINAJXCombinedWidgetView : UIView
@end
@interface AMapInviteCodeManager : NSObject
@end

// ============ 版本化开关存储 ============
// 使用自己的命名空间，不读取或覆盖参考插件 AMapTwoTabs 的设置。
static NSDictionary<NSString *, NSString *> *AMPreferenceNames(void) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @{
            @"master": @"AMapNoAds.enabled.v1",
            @"splash": @"AMapNoAds.home.hideSplash.v1",
            @"orb": @"AMapNoAds.home.hideRankFloat.v1",
            @"aiVoice": @"AMapNoAds.home.hideAI.v1",
            @"invite": @"AMapNoAds.home.hideInvite.v1",
            @"rightTop": @"AMapNoAds.home.hideRightTop.v1",
        };
    });
    return names;
}

static NSString *AMKey(NSString *k) {
    return AMPreferenceNames()[k] ?: [NSString stringWithFormat:@"AMapNoAds.%@.v1", k];
}

static NSString *AMLegacyKey(NSString *k) {
    return [NSString stringWithFormat:@"amapnoads.%@", k];
}

static BOOL AMGet(NSString *k, BOOL def) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:AMKey(k)];
    if (value) return [value boolValue];

    // 一次性迁移旧版键，避免更新插件后丢失用户选择。
    id legacy = [defaults objectForKey:AMLegacyKey(k)];
    if (legacy) {
        BOOL migrated = [legacy boolValue];
        [defaults setBool:migrated forKey:AMKey(k)];
        return migrated;
    }
    return def;
}

static void AMSet(NSString *k, BOOL val) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:val forKey:AMKey(k)];
}

static BOOL AMDefault(NSString *key) {
    // 未真机验证的首页隐藏功能默认关闭。
    return [key isEqualToString:@"master"] || [key isEqualToString:@"splash"];
}
static BOOL AMFeatureEnabled(NSString *k) {
    return AMGet(@"master", YES) && AMGet(k, AMDefault(k));
}

// ============ 分组设置面板：快照、应用、取消 ============
@interface AMSettingsViewController : UITableViewController
@end

@implementation AMSettingsViewController {
    NSArray<NSDictionary *> *_sections;
    NSMutableDictionary<NSString *, NSNumber *> *_draft;
    NSDictionary<NSString *, NSNumber *> *_initial;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"AMapNoAds 设置";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"取消"
                                                                            style:UIBarButtonItemStylePlain
                                                                           target:self
                                                                           action:@selector(cancelTapped)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"应用"
                                                                             style:UIBarButtonItemStyleDone
                                                                            target:self
                                                                            action:@selector(applyTapped)];

    _sections = @[
        @{@"title": @"通用", @"items": @[
            @{@"key": @"master", @"title": @"总开关", @"detail": @"关闭后本插件功能均停用"},
            @{@"key": @"splash", @"title": @"去开屏广告", @"detail": @"跳过启动时的开屏广告"},
            @{@"key": @"floatingEntry", @"title": @"实验性悬浮入口", @"detail": @"重启应用后生效；导航时建议关闭"},
        ]},
        @{@"title": @"首页", @"items": @[
            @{@"key": @"orb", @"title": @"隐藏扫街榜悬浮球", @"detail": @"移除右侧「扫街榜 2026」橙色圆标"},
            @{@"key": @"aiVoice", @"title": @"隐藏 AI 长按说话", @"detail": @"移除底部 AI 语音/聊天入口"},
            @{@"key": @"invite", @"title": @"隐藏邀请赚现金", @"detail": @"移除邀请活动入口/弹窗"},
            @{@"key": @"rightTop", @"title": @"隐藏右上角组合入口", @"detail": @"头像、券、企；视图目标待真机核实"},
        ]},
    ];

    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];
    for (NSDictionary *section in _sections) {
        for (NSDictionary *item in section[@"items"]) {
            NSString *key = item[@"key"];
            snapshot[key] = @(AMGet(key, AMDefault(key)));
        }
    }
    _initial = [snapshot copy];
    _draft = [snapshot mutableCopy];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv {
    return _sections.count;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)section {
    return _sections[section][@"title"];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    return [_sections[section][@"items"] count];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"amcell";
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        [sw addTarget:self action:@selector(swChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    }
    NSDictionary *item = _sections[ip.section][@"items"][ip.row];
    cell.textLabel.text = item[@"title"];
    cell.detailTextLabel.text = item[@"detail"];
    UISwitch *sw = (UISwitch *)cell.accessoryView;
    sw.tag = ip.section * 1000 + ip.row;
    sw.on = [_draft[item[@"key"]] boolValue];
    return cell;
}

- (void)swChanged:(UISwitch *)sw {
    NSInteger section = sw.tag / 1000;
    NSInteger row = sw.tag % 1000;
    if (section < 0 || section >= (NSInteger)_sections.count || row < 0 || row >= (NSInteger)[_sections[section][@"items"] count]) return;
    NSDictionary *item = _sections[section][@"items"][row];
    _draft[item[@"key"]] = @(sw.on);
}

- (void)applyTapped {
    [_draft enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSNumber *value, BOOL *stop) {
        if (![_initial[key] isEqual:value]) AMSet(key, value.boolValue);
    }];
    AMLog(@"设置已应用；已显示的视图可能需要重进页面");
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)cancelTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

// ============ 全局悬浮球入口 ============
@interface AMFloatBall : UIButton
+ (void)install;
+ (void)tryInstallAfter:(NSTimeInterval)delay retry:(int)retry;
@end

@implementation AMFloatBall

+ (void)install {
    if (AMGet(@"floatingEntry", NO)) [self tryInstallAfter:1.0 retry:0];
}

+ (void)tryInstallAfter:(NSTimeInterval)delay retry:(int)retry {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        // iOS 13+ UIScene：优先从 connectedScenes 遍历（高德 17 是多 scene 应用）
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]] && scene.activationState == UISceneActivationStateForegroundActive) {
                for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                    if (w.isKeyWindow) { win = w; break; }
                }
                if (win) break;
            }
        }
        // 兜底：老 API
        if (!win) {
            AMLog(@"悬浮球等待窗口（重试 %d）", retry);
            AMDiagLog([NSString stringWithFormat:@"[ball] 无 keyWindow，重试 %d", retry]);
            if (retry < 10) {
                [self tryInstallAfter:1.0 retry:retry + 1];
            }
            return;
        }
        for (UIView *v in win.subviews) {
            if ([v isKindOfClass:[AMFloatBall class]]) return; // 已安装
        }
        CGFloat side = 44;
        AMFloatBall *ball = [[AMFloatBall alloc] initWithFrame:CGRectMake(win.bounds.size.width - side - 12, 180, side, side)];
        ball.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.8];
        ball.layer.cornerRadius = side / 2;
        ball.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        [ball setTitle:@"插件" forState:UIControlStateNormal];
        [ball setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [ball addTarget:ball action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:ball action:@selector(pan:)];
        [ball addGestureRecognizer:pan];
        [win addSubview:ball];
        [win bringSubviewToFront:ball];
        AMLog(@"悬浮球已安装");
        AMDiagLog(@"[ball] 悬浮球已安装");
    });
}

- (void)tap {
    AMSettingsViewController *vc = [[AMSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    if (top && !top.isBeingPresented && ![top isKindOfClass:[UIAlertController class]] && !([top isKindOfClass:[UINavigationController class]] && [((UINavigationController *)top).topViewController isKindOfClass:[AMSettingsViewController class]])) [top presentViewController:nav animated:YES completion:nil];
}

- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    CGPoint t = [g translationInView:v.superview];
    CGRect bounds = UIEdgeInsetsInsetRect(v.superview.bounds, v.superview.safeAreaInsets);
    CGFloat halfW = CGRectGetWidth(v.bounds) / 2, halfH = CGRectGetHeight(v.bounds) / 2;
    v.center = CGPointMake(MAX(CGRectGetMinX(bounds)+halfW, MIN(CGRectGetMaxX(bounds)-halfW, v.center.x+t.x)), MAX(CGRectGetMinY(bounds)+halfH, MIN(CGRectGetMaxY(bounds)-halfH, v.center.y+t.y)));
    [g setTranslation:CGPointZero inView:v.superview];
}


@end

// ============ 去开屏广告 ============
// 主拦截点：presenter 把开屏视图加到窗口前拦下（最干净）。
// 返回 void、参数全是对象，签名与原始方法一致，不破坏 ABI。
%group AM_WINSplashScreenPresenter
%hook WINSplashScreenPresenter
- (void)addSplashViewForResource:(id)resource creative:(id)creative sessionId:(id)sessionId {
    if (AMFeatureEnabled(@"splash")) {
        return;
    }
    %orig;
}
%end
%end

// 兜底：即便视图已上屏，也不渲染广告内容。
%group AM_WINSplashView
%hook WINSplashView
- (void)showWithImageData:(id)data localPath:(id)path creative:(id)creative {
    if (AMFeatureEnabled(@"splash")) {
        return;
    }
    %orig;
}

- (void)showVideoWithLocalPath:(id)path creative:(id)creative {
    if (AMFeatureEnabled(@"splash")) {
        return;
    }
    %orig;
}
%end
%end

// ============ 隐藏扫街榜悬浮球（AI orb） ============
%group AM_AGenUIAMapOrbView
%hook AGenUIAMapOrbView
- (void)didMoveToWindow {
    %orig;
    if (AMFeatureEnabled(@"orb") && self.window != nil) {
        AMLog(@"隐藏命中 orb: %@", NSStringFromClass([self class]));
        self.hidden = YES;
    }
}
%end
%end

%group AM_AGenUIVideoChatStaticIslandView
%hook AGenUIVideoChatStaticIslandView
- (void)didMoveToWindow {
    %orig;
    if (AMFeatureEnabled(@"orb") && self.window != nil) {
        AMLog(@"隐藏命中 island: %@", NSStringFromClass([self class]));
        self.hidden = YES;
    }
}
%end
%end

// ============ 隐藏 AI 长按说话按钮 ============
%group AM_AGenUIVideoChatGlassButton
%hook AGenUIVideoChatGlassButton
- (void)didMoveToWindow {
    %orig;
    if (AMFeatureEnabled(@"aiVoice") && self.window != nil) {
        AMLog(@"隐藏命中 glassBtn: %@", NSStringFromClass([self class]));
        self.hidden = YES;
    }
}
%end
%end

%group AM_AISkillLiquidGlassButton
%hook AISkillLiquidGlassButton
- (void)didMoveToWindow {
    %orig;
    if (AMFeatureEnabled(@"aiVoice") && self.window != nil) {
        AMLog(@"隐藏命中 skillBtn: %@", NSStringFromClass([self class]));
        self.hidden = YES;
    }
}
%end
%end

// ============ 隐藏右上角头像/券/企组合图标 ============
%group AM_WINAJXCombinedWidgetView
%hook WINAJXCombinedWidgetView
- (void)didMoveToWindow {
    %orig;
    if (AMFeatureEnabled(@"rightTop") && self.window != nil) {
        AMLog(@"隐藏命中 rightTop: %@", NSStringFromClass([self class]));
        self.hidden = YES;
    }
}
%end
%end

// ============ 隐藏邀请赚现金（让邀请功能“不存在”） ============
%group AM_AMapInviteCodeManager
%hook AMapInviteCodeManager
- (BOOL)isExisted:(id)arg {
    if (AMFeatureEnabled(@"invite")) {
        AMLog(@"隐藏命中 invite: isExisted -> NO");
        return NO;
    }
    return %orig;
}
%end
%end

// ============ 原生设置入口：保留宿主按钮并去重 ============
static BOOL AMMethodMatches(Class cls, SEL selector, char returnType, unsigned int arguments) {
    if (!cls) return NO;
    Method method = class_getInstanceMethod(cls, selector);
    if (!method || method_getNumberOfArguments(method) != arguments + 2) return NO;
    char type[16] = {0};
    method_getReturnType(method, type, sizeof(type));
    if (type[0] != returnType && !(returnType == 'B' && type[0] == 'c')) return NO;
    for (unsigned int i = 2; i < arguments + 2; i++) {
        method_getArgumentType(method, i, type, sizeof(type));
        if (type[0] != '@') return NO;
    }
    return YES;
}

static void AMInstallSettingsButton(UIViewController *controller) {
    NSMutableArray *items = [controller.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    for (UIBarButtonItem *item in items) {
        if (item.target == controller && item.action == @selector(am_openSettings)) return;
    }
    [items addObject:[[UIBarButtonItem alloc] initWithTitle:@"插件" style:UIBarButtonItemStylePlain target:controller action:@selector(am_openSettings)]];
    controller.navigationItem.rightBarButtonItems = items;
}
static void AMOpenSettings(UIViewController *controller) {
    if (controller.presentedViewController || controller.isBeingDismissed) return;
    AMSettingsViewController *vc = [[AMSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped];
    [controller presentViewController:[[UINavigationController alloc] initWithRootViewController:vc] animated:YES completion:nil];
}

%group AM_TASettingViewController
%hook TASettingViewController
- (void)viewDidLoad {
    %orig;
    AMInstallSettingsButton(self);
}
%new
- (void)am_openSettings {
    AMOpenSettings(self);
}
%end
%end

%group AM_LTMSettingViewController
%hook LTMSettingViewController
- (void)viewDidLoad {
    %orig;
    AMInstallSettingsButton(self);
}
%new
- (void)am_openSettings {
    AMOpenSettings(self);
}
%end
%end

%ctor {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.autonavi.amap"]) return;
    AMDiagLog(@"[%ctor] 已执行");
    // 先挂悬浮球入口，不依赖 hook 初始化是否成功
    [AMFloatBall install];

    if (AMMethodMatches(NSClassFromString(@"WINSplashScreenPresenter"), @selector(addSplashViewForResource:creative:sessionId:), 'v', 3)) {
        %init(AM_WINSplashScreenPresenter);
    }
    if (AMMethodMatches(NSClassFromString(@"WINSplashView"), @selector(showWithImageData:localPath:creative:), 'v', 3) && AMMethodMatches(NSClassFromString(@"WINSplashView"), @selector(showVideoWithLocalPath:creative:), 'v', 2)) {
        %init(AM_WINSplashView);
    }
    if ([NSClassFromString(@"AGenUIAMapOrbView") isSubclassOfClass:[UIView class]]) {
        %init(AM_AGenUIAMapOrbView);
    }
    if ([NSClassFromString(@"AGenUIVideoChatStaticIslandView") isSubclassOfClass:[UIView class]]) {
        %init(AM_AGenUIVideoChatStaticIslandView);
    }
    if ([NSClassFromString(@"AGenUIVideoChatGlassButton") isSubclassOfClass:[UIView class]]) {
        %init(AM_AGenUIVideoChatGlassButton);
    }
    if ([NSClassFromString(@"AISkillLiquidGlassButton") isSubclassOfClass:[UIView class]]) {
        %init(AM_AISkillLiquidGlassButton);
    }
    if ([NSClassFromString(@"WINAJXCombinedWidgetView") isSubclassOfClass:[UIView class]]) {
        %init(AM_WINAJXCombinedWidgetView);
    }
    if (AMMethodMatches(NSClassFromString(@"AMapInviteCodeManager"), @selector(isExisted:), 'B', 1)) {
        %init(AM_AMapInviteCodeManager);
    }
    if ([NSClassFromString(@"TASettingViewController") isSubclassOfClass:[UIViewController class]]) {
        %init(AM_TASettingViewController);
    }
    if ([NSClassFromString(@"LTMSettingViewController") isSubclassOfClass:[UIViewController class]]) {
        %init(AM_LTMSettingViewController);
    }

    // 类存在性检查：诊断用，一眼看出哪些 hook 目标真的存在
    AMDiagLog([NSString stringWithFormat:@"存在检查 splashPresenter=%d splashView=%d orb=%d island=%d glassBtn=%d skillBtn=%d rightTop=%d invite=%d",
          NSClassFromString(@"WINSplashScreenPresenter") != NULL,
          NSClassFromString(@"WINSplashView") != NULL,
          NSClassFromString(@"AGenUIAMapOrbView") != NULL,
          NSClassFromString(@"AGenUIVideoChatStaticIslandView") != NULL,
          NSClassFromString(@"AGenUIVideoChatGlassButton") != NULL,
          NSClassFromString(@"AISkillLiquidGlassButton") != NULL,
          NSClassFromString(@"WINAJXCombinedWidgetView") != NULL,
          NSClassFromString(@"AMapInviteCodeManager") != NULL]);
}
