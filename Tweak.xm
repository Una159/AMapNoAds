#import <QuartzCore/QuartzCore.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <substrate.h>
#import <string.h>
#import <CommonCrypto/CommonDigest.h>
#import "Sources/AMRuleRuntime.h"
#import "Sources/AMLifecycleGate.h"
#import "Sources/AMScanMetrics.h"
#import "Sources/AMMutationPolicy.h"
#import "Sources/AMCollectionCollapse.h"
#import "Sources/AMMutationPlan.h"
#import "Sources/AMModelFilter.h"
#import "Sources/AMPageConvergence.h"
#import "Sources/AMRuleHealth.h"
#import "Sources/AMConvergenceController.h"
#import "Sources/AMLightScan.h"
#import "Sources/AMSafetyController.h"
#import "Sources/AMPreflight.h"
#import "Sources/AMReleaseGate.h"
#import "Sources/AMPanelGrid.h"

// ============ 日志 ============
static BOOL const kLogEnabled = NO;      // 功能详细日志默认关闭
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

static NSString *const AMUsageKey=@"AMapNoAds.usagePhraseAccepted.v1";
static NSString *const AMUsagePhrase=@"中国人会飞";
static BOOL AMUsageAccepted(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:AMUsageKey];
}
static BOOL AMGet(NSString *k, BOOL def) {
    if (!AMUsageAccepted()) return NO;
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

static NSString *AMStableString(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    return [(NSString *)value copy];
}
static BOOL AMStringHasPrefix(id value, NSString *prefix) {
    NSString *stable=AMStableString(value);
    return stable.length && [prefix isKindOfClass:NSString.class] && [stable hasPrefix:prefix];
}
static BOOL AMCanRunUIWork(void) {
    return AMLifecycleCanRunUIWork();
}

static BOOL AMDefault(NSString *key) {
    // 未真机验证的首页隐藏功能默认关闭。
    return [key isEqualToString:@"master"] || [key isEqualToString:@"splash"] || AMStringHasPrefix(key, @"group.") || [key isEqualToString:@"liquidGlass"] || [key isEqualToString:@"promotionSourceFilter"];
}

static BOOL AMAutoApplyDiagnosticTargets(void) {
    return AMGet(@"autoApplyDiagnosticTargets", YES);
}
static void AMRefreshEntrypoints(void);
static void AMScanWindow(UIWindow *window);
static NSString *AMDiagnosticReport(void);
static void AMScheduleScan(void);
static void AMInstallLiveHooks(void);
static void AMBeginTargetProbe(UIWindow *window, BOOL debugMode);
static void AMBeginBatchProbe(UIWindow *window);
static void AMBeginCategoryProbe(UIWindow *window, NSString *group);
static BOOL AMHostMatches(void);
static UIWindow *AMCurrentKeyWindow(void);

static NSArray<NSDictionary *> *AMCategories(void) {
    return @[
        @{@"title":@"首页", @"items":@[
            @{@"group":@"group.home.rank", @"title":@"榜单与推荐", @"tab":@0},
            @{@"group":@"group.home.posts", @"title":@"帖子与瀑布流", @"tab":@0},
            @{@"group":@"group.home.weather", @"title":@"天气卡片", @"tab":@0},
            @{@"group":@"group.home.tools", @"title":@"快捷工具", @"tab":@0},
            @{@"group":@"group.home.orders", @"title":@"订单与路线卡片", @"tab":@0},
            @{@"group":@"group.home.coupon", @"title":@"优惠券与横幅", @"tab":@0},
            @{@"group":@"group.home.minimal", @"title":@"自定义首页极简模板", @"tab":@0},
        ]},
        @{@"title":@"打车", @"items":@[
            @{@"group":@"group.ride.banner", @"title":@"优惠活动与横幅", @"tab":@3},
            @{@"group":@"group.ride.widgets", @"title":@"浮窗及非必要入口", @"tab":@3},
            @{@"group":@"group.ride.cards", @"title":@"推广卡片与工具", @"tab":@3},
        ]},
        @{@"title":@"我的", @"items":@[
            @{@"group":@"group.mine.footprint", @"title":@"足迹卡片", @"tab":@4},
            @{@"group":@"group.mine.voice", @"title":@"语音包与车标", @"tab":@4},
            @{@"group":@"group.mine.services", @"title":@"订单及车辆服务", @"tab":@4},
            @{@"group":@"group.mine.tasks", @"title":@"达人任务", @"tab":@4},
            @{@"group":@"group.mine.social", @"title":@"好友动态与活动", @"tab":@4},
            @{@"group":@"group.mine.feed", @"title":@"猜你喜欢", @"tab":@4},
        ]}
    ];
}
static NSDictionary *AMCategory(NSString *group) {
    for (NSDictionary *section in AMCategories())
        for (NSDictionary *item in section[@"items"])
            if ([item[@"group"] isEqual:group]) return item;
    return nil;
}
static BOOL AMRuleGroupEnabled(NSDictionary *rule) {
    NSString *group = rule[@"group"];
    return !group.length || AMGet(group, YES);
}
// 通过系统 UIGlassEffect 工厂动态调用，旧 SDK 也能编译；低版本和辅助功能使用系统材质。
static UIVisualEffect *AMGlassEffect(void) {
    if (!UIAccessibilityIsReduceTransparencyEnabled() && AMGet(@"liquidGlass", YES)) {
        if (@available(iOS 26.0, *)) {
            Class cls = NSClassFromString(@"UIGlassEffect");
            SEL selector = NSSelectorFromString(@"effectWithStyle:");
            if (cls && [cls respondsToSelector:selector]) {
                @try {
                    id effect = ((id (*)(id, SEL, NSInteger))objc_msgSend)(cls, selector, 0);
                    if ([effect isKindOfClass:UIVisualEffect.class]) return effect;
                } @catch (__unused NSException *e) {}
            }
        }
        return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    }
    return nil;
}
static UIVisualEffectView *AMGlassSurface(CGRect frame, CGFloat radius) {
    UIVisualEffectView *view = [[UIVisualEffectView alloc] initWithEffect:AMGlassEffect()];
    view.frame = frame;
    view.layer.cornerRadius = radius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.clipsToBounds = YES;
    if (!view.effect) view.backgroundColor = UIColor.secondarySystemBackgroundColor;
    return view;
}

// 调试规则仅保存版本、类名、父级路径及比例坐标，不保存宿主文本。
static NSString *const AMDebugDefaultsKey = @"AMapNoAds.debug.rules.v1";
static NSDictionary *AMDebugPreview;
static __weak UIView *AMDebugPreviewTarget;
static const NSUInteger AMDebugRuleLimit = 128;
static NSMapTable<NSString *, UIView *> *AMDebugRuleTargets;
static NSMutableDictionary<NSString *, NSString *> *AMDebugRuleStatus;
static NSMutableDictionary *AMDebugTabs;
static NSString *AMDebugVersion(void) {
    return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?";
}
static NSDictionary *AMDebugRuleSignature(NSDictionary *rule) {
    NSMutableDictionary *signature = [rule mutableCopy];
    [signature removeObjectForKey:@"id"];
    return signature;
}
static NSArray<NSDictionary *> *AMDebugSavedRules(void) {
    id saved = [NSUserDefaults.standardUserDefaults objectForKey:AMDebugDefaultsKey];
    if (![saved isKindOfClass:NSArray.class]) return @[];
    // 只合并完全相同的旧隐藏规则；同位置但不同层级的规则仍各自保留。
    static BOOL normalized = NO;
    if (!normalized) {
        normalized = YES;
        NSMutableSet *seen = [NSMutableSet set];
        NSMutableArray *unique = [NSMutableArray array];
        for (NSDictionary *rule in saved) {
            if (![rule isKindOfClass:NSDictionary.class]) continue;
            if ([rule[@"mode"] isEqual:@"hide"]) {
                NSDictionary *signature = AMDebugRuleSignature(rule);
                if ([seen containsObject:signature]) continue;
                [seen addObject:signature];
            }
            [unique addObject:rule];
        }
        if (unique.count != [saved count]) {
            [NSUserDefaults.standardUserDefaults setObject:unique forKey:AMDebugDefaultsKey];
            return unique;
        }
    }
    return saved;
}
static NSArray<NSDictionary *> *AMDebugActiveRules(void) {
    NSArray *saved = AMGet(@"customRulesEnabled", NO) ? AMDebugSavedRules() : @[];
    if (!AMDebugPreview) return saved;
    return [saved arrayByAddingObject:AMDebugPreview];
}

static BOOL AMFeatureEnabled(NSString *k) {
    if (!AMGet(@"master", YES)) return NO;
    if (AMStringHasPrefix(k, @"debug:")) {
        for (NSDictionary *rule in AMDebugActiveRules())
            if ([rule[@"id"] isEqual:k] && [rule[@"version"] isEqual:AMDebugVersion()] && AMRuleGroupEnabled(rule)) return YES;
        return NO;
    }
    return AMGet(k, AMDefault(k));
}

// ============ 精确匹配与可逆隐藏（仅主线程） ============
static NSMapTable<UIView *, NSDictionary *> *AMHiddenViews;
static NSUInteger AMDiagHiddenReopens, AMDiagRestores, AMDiagSuppressed;
// 保存原始视图属性，仅恢复本插件改过的控件。
static void AMSuppressView(UIView *view) {
    if (!view) return;
    if (!AMHiddenViews) AMHiddenViews = [NSMapTable weakToStrongObjectsMapTable];
    if (![AMHiddenViews objectForKey:view]) {
        if (view.hidden) return;
        [AMHiddenViews setObject:@{@"interaction": @(view.userInteractionEnabled),
                                   @"accessibility": @(view.accessibilityElementsHidden),
                                   @"element": @(view.isAccessibilityElement)} forKey:view];
    }
    if (view.userInteractionEnabled) view.userInteractionEnabled = NO;
    if (!view.accessibilityElementsHidden) view.accessibilityElementsHidden = YES;
    if (view.isAccessibilityElement) view.isAccessibilityElement = NO;
    if (!view.hidden) { AMDiagSuppressed++; view.hidden = YES; }
}

static void AMRestoreView(UIView *view) {
    NSDictionary *state = [AMHiddenViews objectForKey:view];
    if (!state) return;
    [AMHiddenViews removeObjectForKey:view];
    AMDiagRestores++;
    view.userInteractionEnabled = [state[@"interaction"] boolValue];
    view.accessibilityElementsHidden = [state[@"accessibility"] boolValue];
    view.isAccessibilityElement = [state[@"element"] boolValue];
    view.hidden = NO;
}

@interface AMRemovedWidget : NSObject
@property(nonatomic, weak) UIView *parent;
@property(nonatomic, strong) UIView *view;
@property(nonatomic, copy) NSString *feature;
@property(nonatomic) NSUInteger index;
@end
@implementation AMRemovedWidget
@end
static NSMutableArray<AMRemovedWidget *> *AMRemovedWidgets;

static void AMRemoveWidget(UIView *view, NSString *feature) {
    UIView *parent = view.superview;
    if (!parent) return;
    if (!AMRemovedWidgets) AMRemovedWidgets = [NSMutableArray array];
    // 宿主更新同类组件时只保留最后一份；不复活过期组件。
    for (AMRemovedWidget *old in [AMRemovedWidgets copy]) {
        if (old.parent == parent && [old.feature isEqualToString:feature]) {
            if (old.view == view) {
                AMSuppressView(view);
                [view removeFromSuperview];
                return;
            }
            AMRestoreView(old.view);
            [AMRemovedWidgets removeObject:old];
        }
    }
    AMRemovedWidget *record = [AMRemovedWidget new];
    record.parent = parent;
    record.view = view;
    record.feature = feature;
    record.index = [parent.subviews indexOfObjectIdenticalTo:view];
    [AMRemovedWidgets addObject:record];
    AMSuppressView(view);
    [view removeFromSuperview];
}

static void AMRestoreRemovedWidgets(void) {
    for (AMRemovedWidget *record in [AMRemovedWidgets copy]) {
        UIView *parent = record.parent;
        if (!parent || (record.view.superview && record.view.superview != parent)) {
            AMRestoreView(record.view);
            [AMRemovedWidgets removeObject:record];
            continue;
        }
        if (!AMFeatureEnabled(record.feature)) {
            AMRestoreView(record.view);
            if (!record.view.superview)
                [parent insertSubview:record.view atIndex:MIN(record.index, parent.subviews.count)];
            [AMRemovedWidgets removeObject:record];
        }
    }
}

static NSString *AMLastReport;
static BOOL AMScanQueued;
// Passive telemetry: process-local counters; no UI mutation, scheduling or traversal in hooks.
static double AMDiagLastQueueDelayMS, AMDiagMaxQueueDelayMS;
static NSString *AMDiagLatest, *AMDiagPreviousSession;
static NSMutableArray<NSString *> *AMDiagHistory;
static NSString * const AMDiagCacheKey = @"AMapNoAds.diagnostic.lastCompleted.v1";
static double AMDiagClock(void) { return NSProcessInfo.processInfo.systemUptime; }

static id AMReadObject(id object, NSString *name) {
    if (!object) return nil;
    SEL sel = NSSelectorFromString(name);
    Method m = class_getInstanceMethod(object_getClass(object), sel);
    if (!m || method_getNumberOfArguments(m) != 2) return nil;
    char type[16] = {};
    method_getReturnType(m, type, sizeof(type));
    if (type[0] != '@') return nil;
    @try { return ((id (*)(id, SEL))objc_msgSend)(object, sel); }
    @catch (__unused NSException *exception) { return nil; }
}

static NSString *AMText(id value) {
    if ([value isKindOfClass:NSAttributedString.class]) value = [(NSAttributedString *)value string];
    return [value isKindOfClass:NSString.class] ? [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
}

static char AMAJXTextMatchKey;
static NSUInteger AMSplashHits, AMOrbAttachHits;
static BOOL AMSplashPresenterInstalled, AMSplashViewInstalled;
static BOOL AMImageSplashReady, AMVideoSplashReady, AMWidgetReady, AMTAReady, AMLTMReady;
static NSUInteger AMAIActionHits, AMWidgetActionHits, AMModelFilterHits, AMAIDeadZoneHits;
static BOOL AMAIItemHooks, AMAIBarHooks, AMWidgetModelHooks;

static NSString *AMNormalize(id value) {
    NSString *text = AMText(value);
    if (!text) return nil;
    text = [[text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsJoinedByString:@""];
    for (NSString *invisible in @[@"\u200B", @"\u200C", @"\u200D", @"\uFEFF"]) {
        text = [text stringByReplacingOccurrencesOfString:invisible withString:@""];
    }
    return text;
}

static BOOL AMTermMatches(id value, NSSet<NSString *> *terms) {
    NSString *normalized = AMNormalize(value);
    if (!normalized.length) return NO;
    for (NSString *term in terms) {
        if ([normalized isEqualToString:AMNormalize(term)]) return YES;
    }
    return NO;
}

static NSSet<NSString *> *AMKnownAIText(void) {
    static NSSet *terms;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        terms = [NSSet setWithArray:@[@"长按说话", @"按住说话", @"长按对话", @"问问AI", @"问问 AI", @"问问AI，发掘更多好去处"]];
    });
    return terms;
}

static NSSet<NSString *> *AMKnownInviteText(void) {
    static NSSet *terms;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        terms = [NSSet setWithArray:@[@"邀请赚现金", @"邀请好友赚现金", @"推荐司机 你赚现金", @"推荐司机，你赚现金", @"推荐司机赚现金", @"邀请有礼", @"邀请好友领现金"]];
    });
    return terms;
}

// 只保存白名单命中标记，不保存宿主用户文字。
static void AMRememberAJXText(UIView *view, id value) {
    NSMutableSet *known = [NSMutableSet set];
    NSString *normalized = AMNormalize(value);
    for (NSSet *terms in @[AMKnownAIText(), AMKnownInviteText()]) {
        for (NSString *term in terms) {
            if ([normalized isEqualToString:AMNormalize(term)]) [known addObject:term];
        }
    }
    objc_setAssociatedObject(view, &AMAJXTextMatchKey, known.count ? [known copy] : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL AMMatchesText(UIView *view, NSSet<NSString *> *terms) {
    if (AMTermMatches(view.accessibilityLabel, terms) || AMTermMatches(view.accessibilityIdentifier, terms)) return YES;
    if ([view isKindOfClass:UILabel.class] && AMTermMatches(((UILabel *)view).text, terms)) return YES;
    if ([view isKindOfClass:UIButton.class] && AMTermMatches(((UIButton *)view).currentTitle, terms)) return YES;
    NSString *name = NSStringFromClass(view.class);
    if (AMStringHasPrefix(name, @"AJX")) {
        NSSet *cached = objc_getAssociatedObject(view, &AMAJXTextMatchKey);
        if ([cached intersectsSet:terms]) return YES;
        if ([name containsString:@"Label"]) {
            for (NSString *selector in @[@"text", @"attributedText", @"attributedString"]) {
                if (AMTermMatches(AMReadObject(view, selector), terms)) return YES;
            }
        }
        id element = AMReadObject(view, @"element");
        id model = AMReadObject(element, @"propertyModel");
        id props = AMReadObject(model, @"attributeProps");
        if ([props isKindOfClass:NSDictionary.class]) {
            for (NSString *key in @[@"text", @"content", @"title", @"value", @"aria-label", @"accessibilityLabel"]) {
                if (AMTermMatches(props[key], terms)) return YES;
            }
        }
        for (id object in @[element ?: NSNull.null, model ?: NSNull.null]) {
            if (AMTermMatches(AMReadObject(object, @"text"), terms) ||
                AMTermMatches(AMReadObject(object, @"attributedString"), terms)) return YES;
        }
    }
    if (![name containsString:@"Tab"]) return NO;
    return AMTermMatches(AMReadObject(AMReadObject(view, @"model"), @"title"), terms);
}

static BOOL AMAIComponent(UIView *view) {
    if (!AMStringHasPrefix(NSStringFromClass(view.class), @"AJX")) return NO;
    id element = AMReadObject(view, @"element");
    id props = AMReadObject(AMReadObject(element, @"propertyModel"), @"attributeProps");
    if (![props isKindOfClass:NSDictionary.class]) return NO;
    NSSet *known = [NSSet setWithArray:@[@"qs-ai-default-view-container", @"ai-flow-container-scene-home_qs-region-2026", @"AiAtomScrollButton-item"]];
    for (NSString *key in @[@"class", @"className", @"id"]) {
        NSString *value = AMText(props[key]);
        for (NSString *token in [value componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) {
            if ([known containsObject:token]) return YES;
        }
    }
    return NO;
}

static CGRect AMRect(UIView *view, UIWindow *window) {
    return [view convertRect:view.bounds toView:window];
}

static BOOL AMUsableRect(CGRect r, UIWindow *window) {
    return !CGRectIsEmpty(r) && !CGRectIsInfinite(r) && !CGRectIsNull(r) && CGRectIntersectsRect(r, window.bounds);
}

// 严格的点选规则：限定版本、窗口方向、最近控制器、五级类路径、尺寸和坐标。
// 不允许对整页、地图容器、列表、底栏、导航控件等大范围视图应用自定义规则。
// 17.06.0 Mach-O: AJXContainerView -> AJXImageView -> AJXAnimatedImageView -> UIImageView.
// 容器虽继承 UIImageView，却不等同于纯图片；不能因此排除整个业务组件。
static BOOL AMDebugIsContainer(UIView *v) {
    Class container = NSClassFromString(@"AJXContainerView");
    return container && [v isKindOfClass:container];
}
static BOOL AMDebugIsImage(UIView *v) {
    NSString *name = NSStringFromClass(v.class);
    if (AMDebugIsContainer(v) && v.subviews.count) return NO;
    if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image != nil) return YES;
    if (v.subviews.count) return NO;
    if (AMStringHasPrefix(name, @"AJXImage") || AMStringHasPrefix(name, @"AJXGif") || AMDebugIsContainer(v)) {
        if (v.layer.contents != nil) return YES;
        // 仅检查资源是否存在，不记录 URL、图像或业务数据。
        return AMText(AMReadObject(v, @"src")).length > 0 ||
               AMText(AMReadObject(v, @"bgImgSrc")).length > 0;
    }
    return NO;
}

static BOOL AMDebugSafeTargetMode(UIView *v, UIWindow *window, NSString *scope) {
    if (!v || v == window || !v.superview || v == window.rootViewController.viewIfLoaded ||
        [v isKindOfClass:UIScrollView.class] || [v isKindOfClass:UITabBar.class] ||
        [v isKindOfClass:UINavigationBar.class] || [v isKindOfClass:UIWindow.class]) return NO;
    NSString *name = NSStringFromClass(v.class);
    for (UIView *p = v; p && p != window; p = p.superview) {
        NSString *ancestor = NSStringFromClass(p.class);
        if ([p isKindOfClass:UITabBar.class] || [p isKindOfClass:UINavigationBar.class] ||
            [ancestor containsString:@"TabBar"] || AMStringHasPrefix(ancestor, @"AMProbeOverlay") ||
            AMStringHasPrefix(ancestor, @"AMAIDeadZone") || AMStringHasPrefix(ancestor, @"AMFloatBall") ||
            AMStringHasPrefix(ancestor, @"AMSettings")) return NO;
    }
    for (NSString *blocked in @[@"RootView", @"MapView", @"MapWidgetContainer", @"TabBar", @"Navigation", @"Transition", @"AMProbeOverlay", @"AMAIDeadZone", @"AMFloatBall", @"AMSettings"])
        if ([name containsString:blocked]) return NO;
    CGRect r = AMRect(v, window);
    CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
    BOOL image = [scope isEqual:@"image"], block = [scope isEqual:@"block"];
    if (image && !AMDebugIsImage(v)) return NO;
    if (block && ![name isEqualToString:@"AJXContainerView"]) return NO;
    if (image) {
        // 仅允许业务组件内的图片，不选择地图瓦片、系统图标或导航按钮。
        BOOL content = NO;
        for (UIView *p = v; p && p != window; p = p.superview) {
            NSString *cls = NSStringFromClass(p.class);
            if (AMStringHasPrefix(cls, @"AJX") || AMStringHasPrefix(cls, @"WINAJXCombined")) { content = YES; break; }
            if ([cls containsString:@"MapView"] || [cls containsString:@"MapWidgetContainer"]) break;
        }
        if (!content) return NO;
    }
    if (block) {
        NSMutableArray *children = [NSMutableArray arrayWithArray:v.subviews];
        for (NSUInteger i=0; i<children.count && i<400; i++) {
            UIView *child = children[i];
            NSString *cls = NSStringFromClass(child.class);
            if ([cls containsString:@"MapView"] || [cls containsString:@"Navigation"] ||
                [cls containsString:@"TabBar"] || [child isKindOfClass:UIScrollView.class]) return NO;
            [children addObjectsFromArray:child.subviews];
        }
        if (children.count > 400) return NO;
    }
    CGFloat maxHeight = (image || block) ? MIN(480, h * 0.48) : MIN(190, h * 0.21);
    return AMUsableRect(r, window) && CGRectGetWidth(r) >= 20 && CGRectGetHeight(r) >= 20 &&
        CGRectGetWidth(r) <= w * ((image || block) ? 1.02 : 0.96) && CGRectGetHeight(r) <= maxHeight &&
        CGRectGetMidY(r) > window.safeAreaInsets.top;
}
static BOOL AMDebugSafeTarget(UIView *v, UIWindow *window) { return AMDebugSafeTargetMode(v, window, nil); }
static NSDictionary *AMDebugStableIdentity(UIView *v, UIWindow *window);
static NSString *AMDebugSourceKey(UIView *v);

static BOOL AMDebugCanDetach(UIView *v, UIWindow *window);


static BOOL AMDebugContainsProtectedStructure(UIView *v, UIWindow *window) {
    return AMMutationContainsProtectedStructure(v, window, 160);
}

static NSDictionary *AMDebugModuleScore(UIView *v, UIWindow *window, NSString *scope, CGPoint point) {
    if (!AMDebugSafeTargetMode(v, window, scope)) return nil;
    CGRect r = AMRect(v, window), bounds = window.bounds;
    if (!CGRectContainsPoint(CGRectInset(r, -2, -2), point)) return nil;
    CGFloat wr = CGRectGetWidth(r) / MAX(1.0, CGRectGetWidth(bounds));
    CGFloat hr = CGRectGetHeight(r) / MAX(1.0, CGRectGetHeight(bounds));
    NSString *name = NSStringFromClass(v.class);

    // 接近整页的容器永远不是自动点选目标。这个阈值专门挡住 440x849/440x956 一类页面骨架。
    if ((wr > 0.92 && hr > 0.52) || CGRectGetHeight(r) > 560) return nil;
    for (NSString *blocked in @[@"WINRootView", @"AJXWINView", @"WINMultiStyleRootView",
                                @"NMMoveContentView", @"AMCommonContentBackgroundView",
                                @"UILayoutContainerView", @"UINavigationTransitionView",
                                @"UIViewControllerWrapperView"])
        if ([name isEqualToString:blocked]) return nil;
    if (AMDebugContainsProtectedStructure(v, window)) return nil;

    NSInteger score = 10;
    NSMutableArray<NSString *> *reasons = [NSMutableArray array];
    BOOL container = AMDebugIsContainer(v);
    BOOL stable = AMDebugStableIdentity(v, window) != nil;
    BOOL source = AMDebugSourceKey(v).length > 0;

    if (container) { score += 24; [reasons addObject:@"AJX业务容器"]; }
    if (stable) { score += 25; [reasons addObject:@"稳定AJX身份"]; }
    if (source) { score += 14; [reasons addObject:@"源码/CSS指纹"]; }

    if (wr >= 0.72 && wr <= 1.01) { score += 13; [reasons addObject:@"横向完整模块"]; }
    else if (wr >= 0.35) score += 5;

    CGFloat height = CGRectGetHeight(r);
    if (height >= 52 && height <= 240) { score += 14; [reasons addObject:@"模块高度合理"]; }
    else if (height >= 36 && height < 52) score += 5;
    else if (height < 28) score -= 14;

    NSUInteger children = v.subviews.count;
    if (children >= 1 && children <= 12) { score += 8; [reasons addObject:@"子层结构完整"]; }
    else if (children > 30) score -= 12;

    NSUInteger labels=0, images=0, controls=0;
    NSMutableArray<UIView *> *nodes=[NSMutableArray arrayWithArray:v.subviews];
    for (NSUInteger i=0; i<nodes.count && i<80; i++) {
        UIView *child=nodes[i];
        NSString *cls=NSStringFromClass(child.class);
        if ([child isKindOfClass:UILabel.class] || [cls isEqualToString:@"AJXLabel"]) labels++;
        if (AMDebugIsImage(child)) images++;
        if ([child isKindOfClass:UIControl.class] || child.userInteractionEnabled) controls++;
        [nodes addObjectsFromArray:child.subviews];
    }
    NSUInteger kinds=(labels>0)+(images>0)+(controls>0);
    if (kinds >= 2) { score += 8; [reasons addObject:@"内容类型完整"]; }

    // 小的内部文本/图像层可以参与候选，但不能压过真正的模块边界。
    if (wr < 0.7 && height < 45) score -= 8;
    if ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UIImageView.class]) score -= 15;

    NSInteger confidence = MAX(0, MIN(99, score));
    NSString *risk = confidence >= 78 && stable ? @"低" : confidence >= 58 ? @"中" : @"高";
    return @{@"view": v, @"score": @(score), @"confidence": @(confidence),
             @"risk": risk, @"reasons": reasons};
}

static NSArray<NSDictionary *> *AMDebugRankModuleCandidates(UIView *target, UIView *leaf, UIWindow *window, NSString *scope, CGPoint point) {
    NSMutableArray<UIView *> *views=[NSMutableArray array];
    NSMutableSet<NSValue *> *seen=[NSMutableSet set];
    for (UIView *start in @[leaf ?: NSNull.null, target ?: NSNull.null]) {
        if (![start isKindOfClass:UIView.class]) continue;
        NSUInteger depth=0;
        for (UIView *p=start; p && p!=window && depth<9; p=p.superview, depth++) {
            NSValue *key=[NSValue valueWithNonretainedObject:p];
            if ([seen containsObject:key]) continue;
            [seen addObject:key];
            [views addObject:p];
        }
    }
    NSMutableArray<NSDictionary *> *ranked=[NSMutableArray array];
    for (UIView *v in views) {
        NSDictionary *entry=AMDebugModuleScore(v, window, scope, point);
        if (entry) [ranked addObject:entry];
    }
    [ranked sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSInteger sa=[a[@"score"] integerValue], sb=[b[@"score"] integerValue];
        if (sa>sb) return NSOrderedAscending;
        if (sa<sb) return NSOrderedDescending;
        CGRect ra=AMRect(a[@"view"], window), rb=AMRect(b[@"view"], window);
        CGFloat aa=CGRectGetWidth(ra)*CGRectGetHeight(ra), ab=CGRectGetWidth(rb)*CGRectGetHeight(rb);
        return aa<ab ? NSOrderedAscending : aa>ab ? NSOrderedDescending : NSOrderedSame;
    }];
    return ranked;
}

static NSString *AMDebugCandidateSummary(NSDictionary *entry, UIWindow *window) {
    if (!entry) return @"未找到安全模块边界";
    UIView *v=entry[@"view"];
    CGRect r=AMRect(v, window);
    NSArray *reasons=entry[@"reasons"];
    return [NSString stringWithFormat:@"推荐模块：%@ %.0fx%.0f\n置信度：%@%% · 风险：%@\n原因：%@",
            NSStringFromClass(v.class), CGRectGetWidth(r), CGRectGetHeight(r),
            entry[@"confidence"], entry[@"risk"], [reasons componentsJoinedByString:@" / "]];
}


static BOOL AMDebugCanAutoHide(NSDictionary *entry, UIWindow *window) {
    UIView *v=entry[@"view"];
    NSInteger confidence=[entry[@"confidence"] integerValue];
    return AMMutationEvaluateAutoHide(v, window, confidence).allowed;
}
static NSString *AMDebugAutoApplyEntry(NSDictionary *entry, UIWindow *window) {
    if (!AMAutoApplyDiagnosticTargets() || !AMDebugCanAutoHide(entry, window)) return @"仅诊断";
    UIView *v=entry[@"view"];
    if (AMDebugCanDetach(v, window)) {
        AMRemoveWidget(v, @"debug:auto-diagnostic");
        return @"已自动移出";
    }
    AMSuppressView(v);
    return @"已自动隐藏";
}
static NSArray *AMDebugPath(UIView *v, UIWindow *window) {
    NSMutableArray *path = [NSMutableArray array];
    for (UIView *p = v; p && p != window && path.count < 5; p = p.superview)
        [path addObject:NSStringFromClass(p.class)];
    return path;
}
// 同类兄弟序号及数量区分重叠的 AJX 容器；不读取任何业务文本。
static NSArray *AMDebugSiblingPath(UIView *v, UIWindow *window) {
    NSMutableArray *path = [NSMutableArray array];
    for (UIView *p = v; p && p != window && p.superview && path.count < 5; p = p.superview) {
        NSUInteger ordinal = 0, count = 0;
        NSString *name = NSStringFromClass(p.class);
        for (UIView *sibling in p.superview.subviews) {
            if (![NSStringFromClass(sibling.class) isEqualToString:name]) continue;
            if (sibling == p) ordinal = count;
            count++;
        }
        [path addObject:@[@(ordinal), @(count)]];
    }
    return path;
}
static NSString *AMDebugOwner(UIView *v) {
    UIResponder *p = v;
    for (NSUInteger i = 0; p && i < 40; i++, p = p.nextResponder)
        if ([p isKindOfClass:UIViewController.class]) return NSStringFromClass(p.class);
    return @"";
}
static NSArray *AMDebugGeometry(UIView *v, UIWindow *window) {
    CGRect r = AMRect(v, window);
    CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
    return @[@(CGRectGetMinX(r)/w), @(CGRectGetMinY(r)/h), @(CGRectGetWidth(r)/w), @(CGRectGetHeight(r)/h)];
}
// 17.06.0 已确认 AJXContainerView 的两个调试元数据 getter 返回对象。
// 仅记录源码行与 CSS 类的摘要，不读取可见文字、业务数据或账号。
static NSString *AMDebugSourceKeyMode(UIView *v, BOOL includeImages) {
    if (![AMDebugVersion() isEqualToString:@"17.06.0"]) return nil;
    Class imageClass = NSClassFromString(@"AJXImageView");
    if (![NSStringFromClass(v.class) isEqualToString:@"AJXContainerView"] &&
        !(includeImages && imageClass && [v isKindOfClass:imageClass])) return nil;
    id line = AMReadObject(v, @"getElementLine");
    if ([line isKindOfClass:NSNumber.class]) line = [line stringValue];
    if (![line isKindOfClass:NSString.class] || ![line length] || [line length] > 512 ||
        [line isEqual:@"0"] || [line isEqual:@"-1"]) return nil;
    id css = AMReadObject(v, @"getElementCssClassName");
    if (![css isKindOfClass:NSString.class] || [css length] > 512) css = @"";
    NSData *data = [[NSString stringWithFormat:@"%@|%@", line, css] dataUsingEncoding:NSUTF8StringEncoding];
    if (!data.length) return nil;
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, bytes);
    NSMutableString *result = [NSMutableString string];
    for (NSUInteger i = 0; i < sizeof(bytes); i++) [result appendFormat:@"%02x", bytes[i]];
    return result;
}
static NSString *AMDebugSourceKey(UIView *v) { return AMDebugSourceKeyMode(v, YES); }
// 组件元数据 + 祖先级别 + 局部结构。避免屏幕 y 改变时丢失；复用单元格额外校验列表索引。
static NSDictionary *AMDebugStableIdentityMode(UIView *v, UIWindow *window, BOOL includeImages) {
    NSMutableArray *sources = [NSMutableArray array];
    NSDictionary *cellIdentity = nil;
    NSUInteger depth = 0, ordinalLimit = 5;
    for (UIView *p=v; p && p != window; p=p.superview, depth++) {
        if ([p isKindOfClass:UICollectionViewCell.class] || [p isKindOfClass:UITableViewCell.class]) {
            // 复用视图还必须有实际列表索引；不把同模板的其他行误当作目标。
            NSIndexPath *index = nil;
            UIView *list = p.superview;
            for (; list && list != window; list=list.superview) {
                if ([p isKindOfClass:UICollectionViewCell.class] && [list isKindOfClass:UICollectionView.class]) {
                    index = [(UICollectionView *)list indexPathForCell:(UICollectionViewCell *)p]; break;
                }
                if ([p isKindOfClass:UITableViewCell.class] && [list isKindOfClass:UITableView.class]) {
                    index = [(UITableView *)list indexPathForCell:(UITableViewCell *)p]; break;
                }
            }
            if (!index || cellIdentity) return nil;
            cellIdentity = @{@"class": NSStringFromClass(list.class), @"section": @(index.section), @"item": @(index.item)};
            ordinalLimit = MIN(ordinalLimit, depth);
            continue;
        }
        if ([NSStringFromClass(p.class) containsString:@"Cell"]) return nil;
        if (depth < 5) {
            NSString *key = AMDebugSourceKeyMode(p, includeImages);
            if (key) [sources addObject:@[@(depth), key]];
        }
    }
    NSArray *first = sources.firstObject;
    if (!first || [first[0] integerValue] > 2) return nil;
    NSArray *siblings = AMDebugSiblingPath(v, window);
    NSMutableArray *ordinals = [NSMutableArray array];
    for (NSUInteger i=0; i<MIN(siblings.count, ordinalLimit); i++) {
        NSArray *pair = siblings[i];
        [ordinals addObject:pair[0]];
    }
    NSMutableDictionary *identity = [@{@"sources": sources, @"ordinals": ordinals} mutableCopy];
    if (cellIdentity) identity[@"cell"] = cellIdentity;
    if (includeImages) identity[@"schema"] = @2;
    return identity;
}
static NSDictionary *AMDebugStableIdentity(UIView *v, UIWindow *window) {
    return AMDebugStableIdentityMode(v, window, YES);
}
static BOOL AMDebugStableMatches(UIView *v, UIWindow *window, NSDictionary *rule) {
    NSDictionary *identity = rule[@"stable"];
    if (![identity isKindOfClass:NSDictionary.class] ||
        ![identity isEqual:AMDebugStableIdentityMode(v, window, [identity[@"schema"] integerValue] == 2)]) return NO;
    NSArray *geometry = rule[@"geometry"], *now = AMDebugGeometry(v, window);
    // 保留宽高约束，避免同一模板切成另一种大的组件。位置允许变动。
    for (NSUInteger i=2; i<4; i++) {
        double old = [geometry[i] doubleValue], current = [now[i] doubleValue];
        double tolerance = MAX(0.012, old*0.12);
        if (ABS(old-current) > tolerance) return NO;
    }
    return YES;
}
static NSDictionary *AMDebugScrollAnchor(UIView *v, UIWindow *window) {
    for (UIView *p = v.superview; p && p != window; p = p.superview) {
        // 列表复用单元格不能仅依据滚动坐标识别。
        if ([p isKindOfClass:UICollectionViewCell.class] || [p isKindOfClass:UITableViewCell.class] ||
            [NSStringFromClass(p.class) containsString:@"Cell"]) return nil;
        if (![p isKindOfClass:UIScrollView.class]) continue;
        CGRect r = [v convertRect:v.bounds toView:p];
        CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
        if (w <= 0 || h <= 0 || CGRectIsEmpty(r) || CGRectIsInfinite(r) || CGRectIsNull(r)) return nil;
        return @{@"class": NSStringFromClass(p.class),
            @"geometry": @[@(CGRectGetMinX(r)/w), @(CGRectGetMinY(r)/h), @(CGRectGetWidth(r)/w), @(CGRectGetHeight(r)/h)]};
    }
    return nil;
}
static BOOL AMDebugCanDetach(UIView *v, UIWindow *window) {
    return AMDebugSafeTarget(v, window) &&
        [NSStringFromClass(v.class) isEqualToString:@"WINAJXCombinedWidgetView"] &&
        [NSStringFromClass(v.superview.class) isEqualToString:@"MapWidgetContainerView"];
}
static NSNumber *AMDebugTabIndex(UIView *bar) {
    if (![NSStringFromClass(bar.class) isEqualToString:@"WINTabBar"]) return nil;
    for (UIView *child in bar.subviews) {
        if (![NSStringFromClass(child.class) isEqualToString:@"WINTabBarSystemBar"]) continue;
        id items = AMReadObject(bar, @"systemItems"), selected = AMReadObject(child, @"selectedItem");
        if (![items isKindOfClass:NSArray.class]) items = AMReadObject(child, @"items");
        if (![items isKindOfClass:NSArray.class] || !selected) continue;
        NSUInteger i = [items indexOfObjectIdenticalTo:selected];
        if (i != NSNotFound && i < 5) return @(i);
    }
    // 17.06.0 主二进制确认 selectIndex 返回 NSInteger (q)。
    if ([AMDebugVersion() isEqualToString:@"17.06.0"]) {
        SEL sel = NSSelectorFromString(@"selectIndex");
        Method m = class_getInstanceMethod(bar.class, sel);
        char type[16] = {};
        if (m && method_getNumberOfArguments(m) == 2) {
            method_getReturnType(m, type, sizeof(type));
            if (type[0] == 'q') {
                NSInteger index = ((NSInteger (*)(id, SEL))objc_msgSend)(bar, sel);
                if (index >= 0 && index < 5) return @(index);
            }
        }
    }
    return nil;
}
static NSNumber *AMDebugCurrentTab(UIWindow *window) {
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithArray:window.subviews];
    for (NSUInteger i = 0; i < pending.count && i < 1500; i++) {
        UIView *v = pending[i];
        if (v.hidden || v.alpha < 0.01) continue;
        NSNumber *index = AMDebugTabIndex(v);
        if (index) return index;
        [pending addObjectsFromArray:v.subviews];
    }
    return nil;
}
static NSDictionary *AMDebugMakeRuleScoped(UIView *v, UIWindow *window, BOOL detach, NSString *scope) {
    if (!AMDebugSafeTargetMode(v, window, scope)) return nil;
    NSMutableDictionary *rule = [@{@"id": [@"debug:" stringByAppendingString:NSUUID.UUID.UUIDString],
             @"version": AMDebugVersion(), @"path": AMDebugPath(v, window),
             @"owner": AMDebugOwner(v), @"geometry": AMDebugGeometry(v, window),
             @"siblings": AMDebugSiblingPath(v, window),
             @"tab": AMDebugCurrentTab(window) ?: @(-1),
             @"portrait": @(CGRectGetHeight(window.bounds) >= CGRectGetWidth(window.bounds)),
             @"mode": detach && AMDebugCanDetach(v, window) ? @"detach" : @"hide"} mutableCopy];
    if (scope.length) rule[@"scope"] = scope;
    NSDictionary *stable = AMDebugStableIdentity(v, window);
    if (stable) rule[@"stable"] = stable;
    NSString *source = AMDebugSourceKey(v);
    if (source) {
        rule[@"sourceKey"] = source;
        NSDictionary *anchor = AMDebugScrollAnchor(v, window);
        if (anchor) rule[@"scrollAnchor"] = anchor;
    }
    return rule;
}
static NSDictionary *AMDebugMakeRule(UIView *v, UIWindow *window, BOOL detach) {
    return AMDebugMakeRuleScoped(v, window, detach, nil);
}
static BOOL AMDebugLivePreview(UIWindow *window, NSNumber *tab) {
    UIView *v = AMDebugPreviewTarget;
    NSDictionary *rule = AMDebugPreview;
    if (!v || !rule || v.window != window || !AMDebugSafeTarget(v, window)) return NO;
    if ([rule[@"tab"] integerValue] >= 0 && ![rule[@"tab"] isEqual:tab]) return NO;
    return [rule[@"version"] isEqual:AMDebugVersion()] &&
        [rule[@"portrait"] boolValue] == (CGRectGetHeight(window.bounds) >= CGRectGetWidth(window.bounds)) &&
        [rule[@"path"] isEqual:AMDebugPath(v, window)] &&
        [rule[@"owner"] isEqual:AMDebugOwner(v)];
}
static BOOL AMDebugMatches(UIView *v, UIWindow *window, NSDictionary *rule, NSNumber *tab) {
    if ([rule[@"tab"] integerValue] >= 0 && ![rule[@"tab"] isEqual:tab]) return NO;
    if (![rule[@"version"] isEqual:AMDebugVersion()] ||
        [rule[@"portrait"] boolValue] != (CGRectGetHeight(window.bounds) >= CGRectGetWidth(window.bounds))) return NO;
    NSArray *path = rule[@"path"], *geometry = rule[@"geometry"];
    if (![path isKindOfClass:NSArray.class] || ![geometry isKindOfClass:NSArray.class] || geometry.count != 4 ||
        ![path.firstObject isEqual:NSStringFromClass(v.class)] || !AMDebugSafeTargetMode(v, window, rule[@"scope"]) ||
        ![path isEqual:AMDebugPath(v, window)] || ![rule[@"owner"] isEqual:AMDebugOwner(v)]) return NO;
    // 新规则优先要求来源和结构身份相符；旧规则仍走原来的精确匹配。
    if (rule[@"stable"]) return AMDebugStableMatches(v, window, rule);
    if (rule[@"siblings"] && ![rule[@"siblings"] isEqual:AMDebugSiblingPath(v, window)]) return NO;
    if (rule[@"sourceKey"] && ![rule[@"sourceKey"] isEqual:AMDebugSourceKey(v)]) return NO;
    NSArray *current = AMDebugGeometry(v, window);
    NSDictionary *anchor = rule[@"scrollAnchor"];
    if (anchor) {
        NSDictionary *actual = AMDebugScrollAnchor(v, window);
        if (![anchor[@"class"] isEqual:actual[@"class"]] ||
            ![anchor[@"geometry"] isKindOfClass:NSArray.class] || [anchor[@"geometry"] count] != 4) return NO;
        geometry = anchor[@"geometry"];
        current = actual[@"geometry"];
    }
    for (NSUInteger i = 0; i < 4; i++) {
        CGFloat tolerance = i % 2 == 0 ? 5.0 / CGRectGetWidth(window.bounds) : 5.0 / CGRectGetHeight(window.bounds);
        if (ABS([geometry[i] doubleValue] - [current[i] doubleValue]) > tolerance) return NO;
    }
    return YES;
}
// 只记录真实 UITabBar 的选中索引；没有可读索引时不虚构五个页面。
static void AMDebugRecordTab(UIView *bar, UIWindow *window) {
    if (![NSStringFromClass(bar.class) isEqualToString:@"WINTabBar"]) return;
    NSNumber *index = AMDebugTabIndex(bar);
    if (!index) return;
    NSMutableArray *items = [NSMutableArray array];
    for (UIView *v in bar.subviews) if ([NSStringFromClass(v.class) isEqualToString:@"WINTabBarItem"])
        [items addObject:@{@"class": NSStringFromClass(v.class), @"geometry": AMDebugGeometry(v, window)}];
    if (!AMDebugTabs) AMDebugTabs = [NSMutableDictionary dictionary];
    AMDebugTabs[index.stringValue] = @{@"tab": index, @"items": items};
}
static NSString *AMDebugJSON(void) {
    NSDictionary *document = @{@"schema": @1, @"hostVersion": AMDebugVersion(),
        @"rules": AMDebugSavedRules(), @"preview": AMDebugPreview ?: NSNull.null,
        @"tabs": AMDebugTabs ?: @{}, @"ruleStatus": AMDebugRuleStatus ?: @{},
        @"automaticDiagnostic": AMDiagLatest ?: @"", @"previousSessionDiagnostic": AMDiagPreviousSession ?: @""};
    NSData *data = [NSJSONSerialization dataWithJSONObject:document options:NSJSONWritingPrettyPrinted error:NULL];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"{}";
}
static NSString *AMDebugStoreRule(NSDictionary *rule, UIView *target, BOOL *added) {
    if (added) *added = NO;
    if (!rule[@"id"]) return nil;
    NSMutableArray *rules = [AMDebugSavedRules() mutableCopy];
    NSDictionary *signature = AMDebugRuleSignature(rule);
    NSString *ruleID = nil;
    for (NSDictionary *existing in rules) {
        if ([AMDebugRuleSignature(existing) isEqual:signature]) {
            ruleID = existing[@"id"];
            break;
        }
    }
    if (!ruleID) {
        if (rules.count >= AMDebugRuleLimit) return nil;
        [rules addObject:rule];
        [NSUserDefaults.standardUserDefaults setObject:rules forKey:AMDebugDefaultsKey];
        ruleID = rule[@"id"];
        if (added) *added = YES;
    }
    if (target) {
        if (!AMDebugRuleTargets) AMDebugRuleTargets = [NSMapTable strongToWeakObjectsMapTable];
        [AMDebugRuleTargets setObject:target forKey:ruleID];
    }
    return ruleID;
}
static void AMDebugAssignGroup(NSString *ruleID, NSString *group) {
    NSMutableArray *rules = [AMDebugSavedRules() mutableCopy];
    for (NSUInteger i=0; i<rules.count; i++) {
        NSDictionary *rule = rules[i];
        if (![rule[@"id"] isEqual:ruleID]) continue;
        NSDictionary *category = AMCategory(group);
        if (group.length && (!category || ![category[@"tab"] isEqual:rule[@"tab"]])) return;
        NSMutableDictionary *updated = [rule mutableCopy];
        if (group.length) updated[@"group"] = group;
        else [updated removeObjectForKey:@"group"];
        rules[i] = updated;
        [NSUserDefaults.standardUserDefaults setObject:rules forKey:AMDebugDefaultsKey];
        break;
    }
}
static NSUInteger AMCategoryRuleCount(NSString *group) {
    NSUInteger count = 0;
    for (NSDictionary *rule in AMDebugSavedRules())
        if ([rule[@"group"] isEqual:group] && [rule[@"version"] isEqual:AMDebugVersion()]) count++;
    return count;
}
static BOOL AMDebugSavePreview(void) {
    if (!AMDebugPreview || !AMDebugStoreRule(AMDebugPreview, AMDebugPreviewTarget, NULL)) return NO;
    AMDebugPreview = nil; AMDebugPreviewTarget = nil;
    return YES;
}
static void AMDebugRemoveSavedRule(NSString *ruleID) {
    NSMutableArray *rules = [AMDebugSavedRules() mutableCopy];
    NSIndexSet *matches = [rules indexesOfObjectsPassingTest:^BOOL(NSDictionary *rule, NSUInteger idx, BOOL *stop) {
        return [rule[@"id"] isEqual:ruleID];
    }];
    [rules removeObjectsAtIndexes:matches];
    [NSUserDefaults.standardUserDefaults setObject:rules forKey:AMDebugDefaultsKey];
    [AMDebugRuleTargets removeObjectForKey:ruleID];
}

static BOOL AMHasTabAncestor(UIView *view) {
    for (UIView *p = view; p; p = p.superview) {
        NSString *name = NSStringFromClass(p.class);
        if ([p isKindOfClass:UITabBar.class] || [name containsString:@"TabBar"]) return YES;
    }
    return NO;
}

static BOOL AMBottomAI(UIView *view, UIWindow *window) {
    CGRect r = AMRect(view, window);
    CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
    return AMUsableRect(r, window) && CGRectGetMidY(r) > h * 0.85 &&
        CGRectGetMidX(r) > w * 0.32 && CGRectGetMidX(r) < w * 0.68 &&
        CGRectGetWidth(r) <= w * 0.26 && CGRectGetHeight(r) <= 120;
}

static BOOL AMTopRight(UIView *view, UIWindow *window) {
    CGRect r = AMRect(view, window);
    CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
    return AMUsableRect(r, window) && CGRectGetMinX(r) > w * 0.76 &&
        CGRectGetMidY(r) < h * 0.3 && CGRectGetWidth(r) <= w * 0.24 &&
        CGRectGetHeight(r) >= 25 && CGRectGetHeight(r) <= 180;
}

// 只提升到尺寸相符的单个按钮/卡片。绝不隐藏整个底栏、地图或列表。
static UIView *AMSmallTarget(UIView *v, UIWindow *window, NSString *feature) {
    UIView *target = v;
    CGRect origin = AMRect(v, window);
    for (UIView *p = v.superview; p && p != window && p != window.rootViewController.viewIfLoaded; p = p.superview) {
        CGRect r = AMRect(p, window);
        if (!AMUsableRect(r, window)) break;
        if ([feature isEqualToString:@"aiVoice"]) {
            if (!AMBottomAI(p, window)) break;
        } else {
            if (CGRectGetWidth(r) > MIN(CGRectGetWidth(window.bounds) * 0.58, MAX(160, CGRectGetWidth(origin) * 2.6)) ||
                CGRectGetHeight(r) > MIN(150, MAX(100, CGRectGetHeight(origin) * 3.5))) break;
        }
        if ([p isKindOfClass:UIScrollView.class] || [p isKindOfClass:UITabBar.class]) break;
        target = p;
    }
    return target;
}

static void AMMark(NSMutableDictionary<NSString *, NSMutableSet<UIView *> *> *hits, NSString *key, UIView *v) {
    if (v) [hits[key] addObject:v];
}

static BOOL AMContainsBothRideLabels(UIView *view) {
    NSSet *coupon = [NSSet setWithArray:@[@"券", @"优惠券", @"卡券"]];
    NSSet *enterprise = [NSSet setWithArray:@[@"企", @"企业", @"企业用车"]];
    BOOL a = NO, b = NO;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:view];
    for (NSUInteger i = 0; i < pending.count && i < 80; i++) {
        UIView *v = pending[i];
        a |= AMMatchesText(v, coupon); b |= AMMatchesText(v, enterprise);
        if (a && b) return YES;
        [pending addObjectsFromArray:v.subviews];
    }
    return NO;
}

// 参考的底栏模型保留原有索引，只有可辨认的 AI 项才隐藏。
// 真机点选证据（17.06.0）：WINTabBar 0,872 440x60;
 // WINTabBarItem 178,876 85x54。仅匹配五个同排直系 item 中的中央项。
@interface AMCompactTabState : NSObject
@property(nonatomic, weak) UITabBar *systemBar;
@property(nonatomic, weak) UIView *middle;
@property(nonatomic, copy) NSArray<UITabBarItem *> *fullItems;
@property(nonatomic, copy) NSArray<UITabBarItem *> *visibleItems;
@property(nonatomic, copy) NSArray<UIView *> *nativeItems;
@property(nonatomic, copy) NSIndexSet *removedIndices;
@property(nonatomic) BOOL updating;
@end
@implementation AMCompactTabState
@end
static char AMCompactStateKey;
static BOOL AMAICompactHooks;
static AMCompactTabState *AMCompactState(UIView *bar) {
    return bar ? objc_getAssociatedObject(bar, &AMCompactStateKey) : nil;
}
static BOOL AMCurrentTabDisabled(NSUInteger index);
static NSIndexSet *AMRemovedTabIndices(void) {
    NSMutableIndexSet *indices = [NSMutableIndexSet indexSet];
    for (NSUInteger i=1;i<=3;i++) if (AMCurrentTabDisabled(i)) [indices addIndex:i];
    return indices;
}
static BOOL AMCompactActive(UIView *bar) {
    AMCompactTabState *state = AMCompactState(bar);
    return state && state.middle.superview == bar && state.systemBar.superview == bar &&
        [state.systemBar.items isEqualToArray:state.visibleItems] &&
        [AMReadObject(bar, @"systemItems") isEqual:state.fullItems];
}
static UIView *AMConfirmedAITab(UIView *bar, UIWindow *window) {
    if (![NSStringFromClass(bar.class) isEqualToString:@"WINTabBar"] ||
        !AMAICompactHooks) return nil;
    if (AMCompactActive(bar)) return AMCompactState(bar).middle;
    CGRect bounds = AMRect(bar, window);
    CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
    if (!AMUsableRect(bounds, window) || CGRectGetWidth(bounds) < w * 0.88 ||
        CGRectGetHeight(bounds) < 44 || CGRectGetHeight(bounds) > 90 ||
        CGRectGetMidY(bounds) < h * 0.88) return nil;
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    for (UIView *child in bar.subviews) {
        if (![NSStringFromClass(child.class) isEqualToString:@"WINTabBarItem"]) continue;
        CGRect r = AMRect(child, window);
        if (!AMUsableRect(r, window) || CGRectGetWidth(r) < w * 0.13 || CGRectGetWidth(r) > w * 0.25 ||
            CGRectGetHeight(r) < 35 || CGRectGetHeight(r) > 85 ||
            !CGRectContainsRect(CGRectInset(bounds, -4, -4), r)) return nil;
        [items addObject:child];
    }
    if (items.count != 5) return nil;
    [items sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat x = CGRectGetMidX(AMRect(a, window)), y = CGRectGetMidX(AMRect(b, window));
        if (x < y) return NSOrderedAscending;
        if (x > y) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    CGFloat centerY = CGRectGetMidY(AMRect(items[2], window));
    for (NSUInteger i = 0; i < items.count; i++) {
        CGRect r = AMRect(items[i], window);
        if (ABS(CGRectGetMidY(r) - centerY) > 8) return nil;
        if (i) {
            CGFloat distance = CGRectGetMidX(r) - CGRectGetMidX(AMRect(items[i-1], window));
            if (distance < w * 0.13 || distance > w * 0.25) return nil;
        }
    }
    UIView *middle = items[2];
    if (ABS(CGRectGetMidX(AMRect(middle, window)) - CGRectGetMidX(bounds)) > w * 0.05 ||
        !AMBottomAI(middle, window)) return nil;
    return middle;
}

// 保留宿主的原始五项索引；真实 UITabBar 只接收四项，系统负责玻璃底栏布局。
static void AMSyncCompactTab(UIView *bar, UIWindow *window) {
    if (!AMAICompactHooks || ![NSStringFromClass(bar.class) isEqualToString:@"WINTabBar"] ||
        !window) return;
    AMCompactTabState *state = AMCompactState(bar);
    if (state.updating) return;
    UITabBar *system = AMReadObject(bar, @"systemTabBar");
    NSArray *full = AMReadObject(bar, @"systemItems"), *native = AMReadObject(bar, @"tabBarItems");
    NSIndexSet *removed = AMRemovedTabIndices();
    BOOL enabled = removed.count > 0;
    if (state && (!enabled || ![removed isEqual:state.removedIndices] || state.systemBar != system || ![full isEqual:state.fullItems] ||
                  ![native isKindOfClass:NSArray.class] || native.count != 5 || ![native isEqualToArray:state.nativeItems])) {
        state.updating = YES;
        if ([state.systemBar.items isEqualToArray:state.visibleItems]) {
            UITabBarItem *selected = state.systemBar.selectedItem;
            NSArray *restore = state.fullItems;
            if (state.systemBar == system && [full isKindOfClass:NSArray.class] && full.count == 5) {
                BOOL valid = YES;
                for (NSUInteger i = 0; i < 5; i++) if (![full[i] isKindOfClass:UITabBarItem.class] || ((UITabBarItem *)full[i]).tag != 1000 + (NSInteger)i) valid = NO;
                if (valid) restore = full;
            }
            // Disable compact frame mapping before UIKit requests the restored layout.
            state.visibleItems=@[];
            [state.systemBar setItems:restore animated:NO];
            if ([restore containsObject:selected]) state.systemBar.selectedItem = selected;
        }
        [state.removedIndices enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) { AMRestoreView(state.nativeItems[idx]); }];
        objc_setAssociatedObject(bar, &AMCompactStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [bar setNeedsLayout];
        state = nil;
    }
    if (!enabled || !window.isKeyWindow || ![system isKindOfClass:UITabBar.class] ||
        system.superview != bar || ![full isKindOfClass:NSArray.class] ||
        ![native isKindOfClass:NSArray.class] || full.count != 5 || native.count != 5) return;
    if (AMCompactActive(bar)) {
        [removed enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) { AMSuppressView(state.nativeItems[idx]); }];
        return;
    }
    if (![system.items isEqualToArray:full]) return;
    UIView *middle = state.middle ?: AMConfirmedAITab(bar, window);
    if (!middle && [native[2] isKindOfClass:UIView.class] && AMBottomAI(native[2],window)) middle=native[2];
    if (!middle || native[2] != middle || middle.superview != bar) return;
    for (NSUInteger i = 0; i < 5; i++) {
        if (![full[i] isKindOfClass:UITabBarItem.class] || ((UITabBarItem *)full[i]).tag != 1000 + (NSInteger)i ||
            ![native[i] isKindOfClass:UIView.class] || ![NSStringFromClass([native[i] class]) isEqualToString:@"WINTabBarItem"] || ((UIView *)native[i]).superview != bar) return;
    }
    UITabBarItem *selected = system.selectedItem;
    if (!selected || ![full containsObject:selected] || [removed containsIndex:[full indexOfObjectIdenticalTo:selected]]) return;
    if (!state) {
        state = [AMCompactTabState new];
        state.middle = middle; state.systemBar = system; state.fullItems = full;
        state.nativeItems = native;
        state.removedIndices = removed;
        NSMutableArray *visible = [full mutableCopy];
        [visible removeObjectsAtIndexes:removed];
        state.visibleItems = visible;
        objc_setAssociatedObject(bar, &AMCompactStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    state.updating = YES;
    // 旧的五项 UIKit 按钮可能被复用，先恢复本插件的旧隐藏属性。
    for (UIView *v in AMHiddenViews.keyEnumerator.allObjects)
        if ([v isDescendantOfView:system]) AMRestoreView(v);
    [system setItems:state.visibleItems animated:NO];
    if ([system.items isEqualToArray:state.visibleItems]) {
        system.selectedItem = selected;
        [removed enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) { AMSuppressView(native[idx]); }];
        [bar setNeedsLayout];
        [system setNeedsLayout];
    }
    state.updating = NO;
}

// 17.06.0 二进制确认的真实触摸/选择回调；仅限已点选确认的中央 AI 项。
static UIView *AMActionAITab(UIView *bar) {
    if (![NSThread isMainThread] || !AMFeatureEnabled(@"aiVoice") || !bar.window.isKeyWindow ||
        bar.hidden || bar.alpha < 0.01) return nil;
    return AMConfirmedAITab(bar, bar.window);
}
static BOOL AMBlockAIItem(UIView *item) {
    if (!item) return NO;
    UIView *bar = item.superview;
    AMCompactTabState *state = AMCompactState(bar);
    BOOL removed = AMCompactActive(bar) && [state.removedIndices containsIndex:[state.nativeItems indexOfObjectIdenticalTo:item]];
    if (!removed && AMActionAITab(bar) != item) return NO;
    AMAIActionHits++;
    return YES;
}
static BOOL AMBlockAIGesture(UIView *bar, id gesture) {
    if (AMCompactActive(bar)) return NO;
    UIView *middle = AMActionAITab(bar);
    if (!middle || ![gesture isKindOfClass:UIGestureRecognizer.class]) return NO;
    CGPoint p = [(UIGestureRecognizer *)gesture locationInView:bar];
    // 相邻项存在重叠区域时取中心间分界线，防止误伤相邻入口。
    CGRect r = [middle convertRect:middle.bounds toView:bar];
    CGFloat center = CGRectGetMidX(r), left = CGRectGetMinX(r), right = CGRectGetMaxX(r);
    for (UIView *v in bar.subviews) {
        if (v == middle || ![NSStringFromClass(v.class) isEqualToString:@"WINTabBarItem"]) continue;
        CGFloat x = CGRectGetMidX([v convertRect:v.bounds toView:bar]);
        if (x < center) left = MAX(left, (x + center)/2);
        else if (x > center) right = MIN(right, (x + center)/2);
    }
    if (p.x < left || p.x > right || p.y < CGRectGetMinY(r) || p.y > CGRectGetMaxY(r)) return NO;
    AMAIActionHits++;
    return YES;
}
static BOOL AMBlockSystemAISelection(UIView *bar, id systemBar, id item) {
    AMCompactTabState *state = AMCompactState(bar);
    if (AMCompactActive(bar) && state.systemBar == systemBar &&
        [state.removedIndices containsIndex:[state.fullItems indexOfObjectIdenticalTo:item]]) { AMAIActionHits++; return YES; }
    UIView *middle = AMActionAITab(bar);
    if (!middle || ![systemBar isKindOfClass:UITabBar.class] ||
        systemBar != AMReadObject(bar, @"systemTabBar")) return NO;
    id native = AMReadObject(bar, @"tabBarItems"), system = AMReadObject(bar, @"systemItems");
    if (![native isKindOfClass:NSArray.class] || ![system isKindOfClass:NSArray.class] ||
        [native count] != 5 || [system count] != 5 || native[2] != middle || system[2] != item) return NO;
    AMAIActionHits++;
    return YES;
}

// iOS 液态玻璃底栏同时包含宿主触控项和两套系统绘制按钮。
// 只有五个系统按钮与已确认中央宿主项一一对齐时才匹配，绝不移除系统 tab 数据。
static NSArray<UIView *> *AMConfirmedAITabLayers(UIView *bar, UIWindow *window) {
    UIView *middle = AMConfirmedAITab(bar, window);
    if (!middle) return @[];
    NSMutableArray<UIView *> *result = [NSMutableArray arrayWithObject:middle];
    if (AMCompactActive(bar)) return result;
    NSMutableArray<UIView *> *nativeItems = [NSMutableArray array];
    NSMutableArray<UIView *> *nodes = [NSMutableArray array];
    for (UIView *child in bar.subviews) {
        NSString *name = NSStringFromClass(child.class);
        if ([name isEqualToString:@"WINTabBarItem"]) [nativeItems addObject:child];
        if ([name isEqualToString:@"WINTabBarSystemBar"]) [nodes addObject:child];
    }
    if (nativeItems.count != 5) return result;
    for (NSUInteger i = 0; i < nodes.count && i < 240; i++) {
        UIView *parent = nodes[i];
        NSString *name = NSStringFromClass(parent.class);
        BOOL selected = [name containsString:@"_UITabBarVisualProvider_Floating"] && [name containsString:@"SelectedContentView"];
        BOOL ordinary = [name containsString:@"_UITabBarPlatterView"] && [name hasSuffix:@"ContentView"];
        if (selected || ordinary) {
            NSMutableArray<UIView *> *buttons = [NSMutableArray array];
            for (UIView *child in parent.subviews) {
                if ([NSStringFromClass(child.class) isEqualToString:@"_UITabButton"]) [buttons addObject:child];
            }
            if (buttons.count == 5) {
                UIView *central = nil;
                NSMutableSet<UIView *> *matched = [NSMutableSet set];
                for (UIView *button in buttons) {
                    CGRect r = AMRect(button, window);
                    UIView *match = nil;
                    for (UIView *native in nativeItems) {
                        CGRect n = AMRect(native, window);
                        if (ABS(CGRectGetMidX(r)-CGRectGetMidX(n)) <= 8 &&
                            ABS(CGRectGetMidY(r)-CGRectGetMidY(n)) <= 8 &&
                            ABS(CGRectGetWidth(r)-CGRectGetWidth(n)) <= 12 &&
                            ABS(CGRectGetHeight(r)-CGRectGetHeight(n)) <= 12) {
                            match = native; break;
                        }
                    }
                    if (!match || [matched containsObject:match]) break;
                    [matched addObject:match];
                    if (match == middle) central = button;
                }
                if (matched.count == 5 && central) [result addObject:central];
            }
        }
        [nodes addObjectsFromArray:parent.subviews];
    }
    return result;
}

// 中央空位仍可能由宿主整个 tabBar 的手势识别器接收点击。
// 在已确认的宿主底栏同级放置透明触摸隔离控件，避免事件进入底栏；不拦截相邻标签。
@interface AMAIDeadZone : UIControl
@property(nonatomic, weak) UIView *ownerBar;
@end
@implementation AMAIDeadZone
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *bar = self.ownerBar;
    if (!bar || !bar.window || bar.hidden || bar.alpha < 0.01 || bar.superview != self.superview ||
        !AMFeatureEnabled(@"aiVoice")) return NO;
    return [super pointInside:point withEvent:event];
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    AMAIDeadZoneHits += touches.count;
    [super touchesBegan:touches withEvent:event];
}
@end
static NSMapTable<UIView *, AMAIDeadZone *> *AMAIDeadZones;

static void AMSyncAIDeadZone(UIView *bar, UIView *middle) {
    AMAIDeadZone *zone = [AMAIDeadZones objectForKey:bar];
    UIView *parent = bar.superview;
    if (!AMFeatureEnabled(@"aiVoice") || AMCompactActive(bar) || !middle || bar.hidden || !bar.window ||
        ![NSStringFromClass(parent.class) isEqualToString:@"WINMultiStyleRootView"]) {
        [zone removeFromSuperview];
        [AMAIDeadZones removeObjectForKey:bar];
        return;
    }
    CGRect r = [middle convertRect:middle.bounds toView:parent];
    CGFloat x = CGRectGetMidX(r), left = CGRectGetMinX(r), right = CGRectGetMaxX(r);
    for (UIView *item in bar.subviews) {
        if (item == middle || ![NSStringFromClass(item.class) isEqualToString:@"WINTabBarItem"]) continue;
        CGFloat other = CGRectGetMidX([item convertRect:item.bounds toView:parent]);
        if (other < x) left = MAX(left, (other+x)/2);
        if (other > x) right = MIN(right, (other+x)/2);
    }
    r.origin.x = left;
    r.size.width = right-left;
    if (CGRectIsEmpty(r)) return;
    if (!AMAIDeadZones) AMAIDeadZones = [NSMapTable weakToStrongObjectsMapTable];
    if (!zone) {
        zone = [[AMAIDeadZone alloc] initWithFrame:r];
        zone.backgroundColor = UIColor.clearColor;
        zone.ownerBar = bar;
        zone.accessibilityElementsHidden = YES;
        zone.isAccessibilityElement = NO;
        zone.exclusiveTouch = YES;
        [AMAIDeadZones setObject:zone forKey:bar];
    }
    if (!CGRectEqualToRect(zone.frame, r)) zone.frame = r;
    if (zone.superview != parent) [parent insertSubview:zone aboveSubview:bar];
    else {
        NSArray *siblings = parent.subviews;
        if ([siblings indexOfObjectIdenticalTo:zone] < [siblings indexOfObjectIdenticalTo:bar])
            [parent insertSubview:zone aboveSubview:bar];
    }
}

static void AMApplyAITabLayers(UIView *bar, UIWindow *window) {
    if (AMCompactState(bar).updating) return;
    AMSyncCompactTab(bar, window);
    NSArray<UIView *> *layers = AMConfirmedAITabLayers(bar, window);
    if (AMFeatureEnabled(@"aiVoice"))
        for (UIView *target in layers) AMSuppressView(target);
    AMSyncAIDeadZone(bar, layers.firstObject);
}

static UIView *AMTabModelTarget(UIView *view, UIWindow *window, NSSet<NSString *> *terms) {
    if (![NSStringFromClass(view.class) isEqualToString:@"WINTabBar"]) return nil;
    id list = AMReadObject(view, @"tabBarItems");
    if (![list isKindOfClass:NSArray.class]) list = AMReadObject(view, @"systemItems");
    if (![list isKindOfClass:NSArray.class] || [list count] != 5) return nil;
    id middle = list[2];
    if ([middle isKindOfClass:UIView.class] && [middle window] == window &&
        AMBottomAI(middle, window) && AMMatchesText(middle, terms)) return middle;
    NSString *title = AMText(AMReadObject(middle, @"title")) ?: AMText(AMReadObject(AMReadObject(middle, @"model"), @"title"));
    if (![terms containsObject:title ?: @""]) return nil;
    for (UIView *child in view.subviews) {
        if (AMBottomAI(child, window) && CGRectGetHeight(AMRect(child, window)) >= 30 &&
            CGRectGetWidth(AMRect(child, window)) >= 30) return child;
    }
    return nil;
}

// 17.06.0 实测组合组件：44×88、两个相邻 44×44 item。
static BOOL AMConfirmedCombinedWidget(UIView *view, UIWindow *window) {
    if (![NSStringFromClass(view.class) isEqualToString:@"WINAJXCombinedWidgetView"] || !AMTopRight(view, window)) return NO;
    // 不把首页同样大小的功能组误当作打车页券/企。
    if (![AMDebugVersion() isEqualToString:@"17.06.0"] ||
        ![AMDebugCurrentTab(window) isEqual:@3]) return NO;
    CGRect r = AMRect(view, window);
    CGFloat width = CGRectGetWidth(r), height = CGRectGetHeight(r);
    if (width < 34 || width > 65 || height < width * 1.7 || height > width * 3.4) return NO;
    id model = AMReadObject(view, @"mapWidgetModel");
    NSString *kind = AMText(AMReadObject(AMReadObject(model, @"dslWidgetModel"), @"widgetType"));
    if ([kind isEqualToString:@"template_rank"]) return NO;
    NSMutableArray<UIView *> *nodes = [NSMutableArray arrayWithArray:view.subviews];
    NSMutableArray<NSNumber *> *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < nodes.count && i < 120; i++) {
        UIView *child = nodes[i];
        if ([NSStringFromClass(child.class) isEqualToString:@"WINAJXCombinedItemView"]) {
            CGRect c = AMRect(child, window);
            if (child.alpha > 0.01 && CGRectContainsRect(CGRectInset(r, -3, -3), c) &&
                ABS(CGRectGetWidth(c) - width) < 10 && ABS(CGRectGetHeight(c) - width) < 12) {
                [rows addObject:@(CGRectGetMidY(c))];
            }
        }
        [nodes addObjectsFromArray:child.subviews];
    }
    NSArray<NSNumber *> *sorted = [rows sortedArrayUsingSelector:@selector(compare:)];
    if (sorted.count < 2 || sorted.count > 3) return NO;
    for (NSUInteger i = 1; i < sorted.count; i++) {
        CGFloat distance = sorted[i].doubleValue - sorted[i-1].doubleValue;
        if (distance < width * 0.65 || distance > width * 1.35) return NO;
    }
    return YES;
}

// 17.06.0 扫街榜真机点选：MapWidgetContainerView > WINAJXCombinedWidgetView
// > UIView > WINAJXCombinedItemView > LOTAnimationView；单项 44×44。
static BOOL AMConfirmedRankOrb(UIView *view, UIWindow *window) {
    if (![NSStringFromClass(view.class) isEqualToString:@"WINAJXCombinedWidgetView"] ||
        ![@[@"17.06.0",@"17.6.0",@"17.07.1",@"17.7.1"] containsObject:AMDebugVersion()]) return NO;
    CGRect r = AMRect(view, window);
    CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
    UIView *host=view.superview;
    BOOL direct=[NSStringFromClass(host.class) isEqualToString:@"MapWidgetContainerView"];
    for (NSUInteger depth=0;host && depth<3 && ![NSStringFromClass(host.class) isEqualToString:@"MapWidgetContainerView"];depth++)
        host=host.superview;
    if (![NSStringFromClass(host.class) isEqualToString:@"MapWidgetContainerView"]) return NO;
    CGFloat side = CGRectGetWidth(r);
    if (!AMUsableRect(r, window) || side < 36 || side > 54 ||
        ABS(CGRectGetHeight(r) - side) > 5 || CGRectGetMinX(r) < w * 0.82 ||
        CGRectGetMidY(r) < h * 0.15 || CGRectGetMidY(r) > h * 0.25) return NO;
    NSMutableArray<UIView *> *nodes = [NSMutableArray arrayWithArray:view.subviews];
    if ([view.accessibilityLabel containsString:@"扫街榜"]) return YES;
    NSUInteger numberOfItems = 0;
    BOOL animation = NO;
    for (NSUInteger i = 0; i < nodes.count && i < 64; i++) {
        UIView *child = nodes[i];
        NSString *name = NSStringFromClass(child.class);
        CGRect c = AMRect(child, window);
        if (!child.hidden && child.alpha>.01 && CGRectIntersectsRect(c,r) &&
            ([child.accessibilityLabel containsString:@"扫街榜"] ||
             ([child isKindOfClass:UILabel.class] && [((UILabel *)child).text containsString:@"扫街榜"]))) return YES;
        if ([name isEqualToString:@"WINAJXCombinedItemView"]) {
            numberOfItems++;
            if (ABS(CGRectGetWidth(c) - side) > 5 || ABS(CGRectGetHeight(c) - side) > 5 ||
                !CGRectContainsRect(CGRectInset(r, -3, -3), c)) return NO;
            for (UIView *inner in child.subviews) {
                if ([NSStringFromClass(inner.class) isEqualToString:@"LOTAnimationView"] &&
                    CGRectContainsRect(CGRectInset(r, -3, -3), AMRect(inner, window))) animation = YES;
            }
        }
        [nodes addObjectsFromArray:child.subviews];
    }
    return direct && numberOfItems == 1 && animation;
}

static BOOL AMRideWidgetShape(UIView *v, UIWindow *window) {
    NSString *name = NSStringFromClass(v.class);
    if (![name containsString:@"Taxi"] && ![name containsString:@"Ride"]) return NO;
    CGRect r = AMRect(v, window);
    if (CGRectGetHeight(r) < 75 || CGRectGetHeight(r) > 140 ||
        CGRectGetWidth(r) < 25 || CGRectGetWidth(r) > 60) return NO;
    // Only a compact 3-row private ride/widget control, not map or navigation controls.
    NSUInteger rows = 0;
    CGFloat last = -1000;
    NSMutableArray<NSNumber *> *centers = [NSMutableArray array];
    for (UIView *child in v.subviews) {
        CGRect c = AMRect(child, window);
        if (!child.hidden && child.userInteractionEnabled && CGRectGetHeight(c) >= 20 &&
            CGRectGetHeight(c) <= 55 && CGRectGetWidth(c) >= 20 &&
            CGRectGetWidth(c) <= 60 && CGRectContainsRect(CGRectInset(r, -3, -3), c))
            [centers addObject:@(CGRectGetMidY(c))];
    }
    for (NSNumber *center in [centers sortedArrayUsingSelector:@selector(compare:)]) {
        if (center.doubleValue - last >= 20) { rows++; last = center.doubleValue; }
    }
    return rows == 3;
}

// 源头可见性过滤只认确切推广文案，不对邀请业务管理器或整个 widget 类型动手。
static BOOL AMBlockPromoModel(id model) {
    AMModelFilterDecision *decision=AMModelFilterEvaluate(
        model,
        AMDebugVersion(),
        AMFeatureEnabled(@"invite"),
        AMFeatureEnabled(@"orb"),
        AMGet(@"promotionSourceFilter", YES)
    );
    return decision.blocked;
}
static BOOL AMBlockWidgetAction(UIView *view) {
    if (![NSThread isMainThread] || !view.window.isKeyWindow) return NO;
    if ((AMFeatureEnabled(@"orb") && AMConfirmedRankOrb(view, view.window)) ||
        (AMFeatureEnabled(@"rightTop") && AMConfirmedCombinedWidget(view, view.window))) {
        AMWidgetActionHits++;
        return YES;
    }
    return NO;
}

// Snapshot structure from the existing scan. No new tree search, layout or hit-testing.
static NSMapTable<NSString *, UIView *> *AMDiagPreviousTargets;
static NSMutableSet<NSString *> *AMDiagSeenRules;
static NSUInteger AMDiagScanCount, AMDiagSlowScans, AMDiagReplacementCount, AMDiagLastGapCount;
static double AMDiagPeakMS, AMDiagLastPersist;
static BOOL AMDiagScanRunning;
static const NSUInteger AMRuleBudgetDefault = 16;
static const NSUInteger AMRuleBudgetReduced = 10;
static NSString *AMDiagStructure(UIView *v, UIWindow *window) {
    CGRect r = AMRect(v, window);
    NSMutableArray<NSString *> *path = [NSMutableArray array];
    NSString *cell = @"-";
    for (UIView *p = v; p && p != window && path.count < 7; p = p.superview) {
        [path addObject:NSStringFromClass(p.class)];
        if ([p isKindOfClass:UICollectionViewCell.class] || [p isKindOfClass:UITableViewCell.class]) {
            cell = NSStringFromClass(p.class);
        }
    }
    UIView *parent = v.superview;
    NSString *source = AMDebugSourceKey(v);
    return [NSString stringWithFormat:@"%@ rect=%.0f,%.0f %.0fx%.0f parentChildren=%lu cell=%@ source=%@",
        [path componentsJoinedByString:@">"], r.origin.x,r.origin.y,r.size.width,r.size.height,
        (unsigned long)parent.subviews.count, cell, source.length >= 12 ? [source substringToIndex:12] : @"-"];
}
static BOOL AMDiagAncestorsVisible(UIView *v, UIWindow *window) {
    NSUInteger depth = 0;
    for (UIView *p = v.superview; p && p != window; p = p.superview) {
        if (++depth > 32 || p.hidden || p.alpha < 0.01) return NO;
    }
    return v.window == window;
}
static BOOL AMDiagOccupied(UIView *v, UIWindow *window) {
    if (!v.hidden || !v.superview || !AMDiagAncestorsVisible(v, window)) return NO;
    CGRect r = CGRectIntersection(AMRect(v, window), window.bounds);
    return !CGRectIsNull(r) && CGRectGetWidth(r) >= 12 && CGRectGetHeight(r) >= 12;
}
static void AMDiagPublish(NSString *summary, NSString *detail) {
    if (!AMDiagHistory) AMDiagHistory = [NSMutableArray array];
    [AMDiagHistory addObject:summary];
    if (AMDiagHistory.count > 16) [AMDiagHistory removeObjectAtIndex:0];
    AMDiagLatest = [NSString stringWithFormat:@"%@\n%@\n近期扫描（最近16轮）:\n%@",
        summary, detail, [AMDiagHistory componentsJoinedByString:@"\n"]];
    // Preserve a bounded last-completed snapshot across app restarts; no disk I/O in hooks.
    static BOOL loaded = NO;
    if (!loaded) {
        loaded = YES;
        id prior = [NSUserDefaults.standardUserDefaults objectForKey:AMDiagCacheKey];
        if ([prior isKindOfClass:NSString.class] && [prior length] <= 18000) AMDiagPreviousSession = prior;
    }
    double now = AMDiagClock();
    if (!AMDiagLastPersist || now - AMDiagLastPersist >= 10.0) {
        AMDiagLastPersist = now;
        NSString *snapshot = AMDiagLatest.length <= 18000 ? AMDiagLatest : [AMDiagLatest substringToIndex:18000];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            [NSUserDefaults.standardUserDefaults setObject:snapshot forKey:AMDiagCacheKey];
        });
    }
}
static void AMScanWindow(UIWindow *window) {
    UIView *root = window.rootViewController.viewIfLoaded;
    if (!AMCanRunUIWork()) { AMLifecycleRecordBackgroundSkip(); return; }
    if (!root || !window.isKeyWindow || window.hidden || AMDiagScanRunning) return;
    AMDiagScanRunning = YES;
    AMRuleHealthBeginScan();
    @try {
    double scanStart = AMDiagClock();
    NSUInteger beforeHide = AMDiagSuppressed, beforeRestore = AMDiagRestores;
    NSMutableArray<NSString *> *diagModules = [NSMutableArray array];
    NSMutableArray<NSString *> *diagRules = [NSMutableArray array];
    NSMutableDictionary<NSString *, UIView *> *diagMatched = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSValue *, AMCollapseCandidate *> *collapseGroups=[NSMutableDictionary dictionary];
    NSUInteger diagVisibleCells = 0, diagVisibleImages = 0, diagReappeared = 0, diagReplaced = 0;
    if (!AMHiddenViews) AMHiddenViews = [NSMapTable weakToStrongObjectsMapTable];
    AMRestoreRemovedWidgets();
    NSArray *keys = @[@"orb", @"aiVoice", @"invite", @"rightTop", @"tabExplore", @"tabTaxi"];
    NSMutableDictionary<NSString *, NSMutableSet<UIView *> *> *hits = [NSMutableDictionary dictionary];
    for (NSString *key in keys) hits[key] = [NSMutableSet set];
    NSSet *ai = AMKnownAIText();
    NSSet *invite = AMKnownInviteText();
    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    NSMutableArray<NSString *> *topCandidates = [NSMutableArray array];
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithArray:window.subviews];
    NSArray *debugRules = AMGet(@"master", YES) ? AMDebugActiveRules() : @[];
    NSNumber *debugTab = AMDebugCurrentTab(window);

    // Once a page has converged, validate bound targets first instead of
    // immediately walking thousands of host views. Any uncertainty escalates.
    if (AMConvergenceCanUseLightScan(debugTab) && !AMDebugPreview) {
        NSMutableArray<NSDictionary *> *lightRules=[NSMutableArray array];
        for (NSDictionary *rule in debugRules) {
            if (![rule[@"version"] isEqual:AMDebugVersion()] || !AMRuleGroupEnabled(rule)) continue;
            if ([rule[@"tab"] integerValue]>=0 && ![rule[@"tab"] isEqual:debugTab]) continue;
            [lightRules addObject:rule];
        }
        AMLightScanResult *light=AMLightScanEvaluate(
            window, debugTab, lightRules, AMDebugRuleTargets,
            ^BOOL(UIView *view, NSDictionary *rule, NSNumber *tab) {
                return AMDebugMatches(view, window, rule, tab);
            },
            ^BOOL(UIView *view) {
                return [AMHiddenViews objectForKey:view]!=nil && view.hidden;
            }
        );
        if (light.valid && !light.needsFullScan) {
            double lightElapsed=(AMDiagClock()-scanStart)*1000.0;
            AMDiagScanCount++;
            AMConvergenceRecord(debugTab,0,0,0,lightElapsed,0);
            NSString *summary=[NSString stringWithFormat:@"#%lu tab=%@ LIGHT %.1fms checked=%lu alive=%lu",
                (unsigned long)AMDiagScanCount,debugTab?:@"?",lightElapsed,
                (unsigned long)light.checkedRules,(unsigned long)light.aliveTargets];
            NSString *detail=[NSString stringWithFormat:@"轻量稳定扫描: %@\n页面收敛: %@\n规则健康度: %@",
                AMLightScanCompactSummary(),AMConvergenceCompactSummary(debugTab),AMRuleHealthCompactSummary()];
            AMDiagPublish(summary,detail);
            AMLastReport=detail;
            return;
        }
    }
    NSMutableDictionary<NSString *, NSMutableArray<UIView *> *> *debugHits = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, UIView *> *debugBoundTargets = [NSMutableDictionary dictionary];
    NSMutableArray<NSDictionary *> *eligibleCandidates = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSString *> *debugStates = [NSMutableDictionary dictionary];
    for (NSDictionary *rule in debugRules) {
        NSString *ruleID = rule[@"id"];
        if (!ruleID.length) continue;
        if (!AMRuleGroupEnabled(rule)) { debugStates[ruleID] = @"分类已关闭"; continue; }
        if (![rule[@"version"] isEqual:AMDebugVersion()]) { debugStates[ruleID] = @"版本不同"; continue; }
        if ([rule[@"tab"] integerValue] >= 0 && ![rule[@"tab"] isEqual:debugTab]) {
            debugStates[ruleID] = debugTab ? @"其他页面" : @"页面未知";
            continue;
        }
        if ([rule[@"portrait"] boolValue] != (CGRectGetHeight(window.bounds) >= CGRectGetWidth(window.bounds))) {
            debugStates[ruleID] = @"方向不同"; continue;
        }
        [eligibleCandidates addObject:rule];
    }
    NSUInteger ruleBudget = AMSafetyRuleBudget(AMScanMetricsBudgetForTab(debugTab, AMRuleBudgetDefault));
    NSString *previewRuleID = [AMDebugPreview[@"id"] isKindOfClass:NSString.class] ? AMDebugPreview[@"id"] : nil;
    AMRuleRuntimePlan *rulePlan = AMRuleRuntimeBuildPlan(eligibleCandidates, ruleBudget, debugStates, previewRuleID);
    NSArray<NSDictionary *> *eligibleRules = rulePlan.selectedRules;
    NSUInteger runtimeDeduped = rulePlan.deduplicatedCount;
    NSUInteger runtimeBudgetSkipped = rulePlan.budgetSkippedCount;
    for (NSDictionary *rule in eligibleRules) {
        NSString *ruleID=rule[@"id"];
        debugHits[ruleID] = [NSMutableArray array];
        UIView *bound = [AMDebugRuleTargets objectForKey:ruleID];
        if ([ruleID isEqual:AMDebugPreview[@"id"]] && AMDebugLivePreview(window, debugTab)) bound = AMDebugPreviewTarget;
        else if (bound && (bound.window != window || !AMDebugMatches(bound, window, rule, debugTab))) bound = nil;
        // 同一个活视图仍须通过规则校验（复用行额外检查实际列表索引）。
        if (bound) debugBoundTargets[ruleID] = bound;
    }
    NSUInteger cursor = 0, nativeAILayers = 0, compactBars = 0;
    for (; cursor < pending.count && cursor < 6000; cursor++) {
        UIView *v = pending[cursor];
        if ([NSStringFromClass(v.class) isEqualToString:@"AMProbeOverlay"]) continue;
        if ([v isKindOfClass:AMAIDeadZone.class]) {
            AMAIDeadZone *zone = (AMAIDeadZone *)v;
            if (!zone.ownerBar || !zone.ownerBar.window || zone.ownerBar.superview != zone.superview || !AMFeatureEnabled(@"aiVoice")) [zone removeFromSuperview];
            continue;
        }
        // 已由本插件隐藏的视图仍参与匹配，宿主主动隐藏的子树则跳过。
        if ((v.hidden && ![AMHiddenViews objectForKey:v]) || v.alpha < 0.01) continue;
        [pending addObjectsFromArray:v.subviews];
        CGRect r = AMRect(v, window);
        if (!AMUsableRect(r, window)) continue;
        NSString *name = NSStringFromClass(v.class);
        BOOL cell = [v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class];
        BOOL image = [name isEqualToString:@"AJXImageView"] || [name isEqualToString:@"AJXAnimatedImageView"];
        if (!v.hidden && (cell || image) && AMDiagAncestorsVisible(v, window) && CGRectIntersectsRect(r, window.bounds) &&
            CGRectGetWidth(r) >= 44 && CGRectGetHeight(r) >= 44) {
            if (cell) diagVisibleCells++; else diagVisibleImages++;
            if (diagModules.count < 16)
                [diagModules addObject:AMDiagStructure(v, window)];
        }
        if ([name isEqualToString:@"WINTabBar"]) {
            AMSyncCompactTab(v, window);
            if (AMCompactActive(v)) {
                compactBars++;
                AMCompactTabState *state = AMCompactState(v);
                if ([state.removedIndices containsIndex:1]) AMMark(hits, @"tabExplore", state.nativeItems[1]);
                if ([state.removedIndices containsIndex:3]) AMMark(hits, @"tabTaxi", state.nativeItems[3]);
            }
            AMDebugRecordTab(v, window);
        }
        NSArray<NSDictionary *> *rulesForClass = [rulePlan rulesForClassName:name];
        for (NSDictionary *rule in rulesForClass) {
            NSString *ruleID = rule[@"id"];
            UIView *bound = debugBoundTargets[ruleID];
            if (bound ? (v == bound) : AMDebugMatches(v, window, rule, debugTab)) [debugHits[ruleID] addObject:v];
        }
        if ([name isEqualToString:@"AGenUIAMapOrbView"] || [name isEqualToString:@"AGenUIVideoChatStaticIslandView"] || AMConfirmedRankOrb(v, window))
            AMMark(hits, @"orb", v);
        NSArray<UIView *> *layers = AMConfirmedAITabLayers(v, window);
        nativeAILayers += layers.count;
        if ([name isEqualToString:@"WINTabBar"]) AMSyncAIDeadZone(v, layers.firstObject);
        for (UIView *layer in layers) AMMark(hits, @"aiVoice", layer);
        if (!layers.count) AMMark(hits, @"aiVoice", AMTabModelTarget(v, window, ai));
        if (AMBottomAI(v, window) && AMMatchesText(v, ai))
            AMMark(hits, @"aiVoice", AMSmallTarget(v, window, @"aiVoice"));
        else if (AMAIComponent(v) && CGRectGetMidY(r) > CGRectGetHeight(window.bounds) * 0.5 && CGRectGetWidth(r) <= CGRectGetWidth(window.bounds) * 0.62 && CGRectGetHeight(r) <= 120)
            AMMark(hits, @"aiVoice", v);
        else if (AMBottomAI(v, window) && AMHasTabAncestor(v) &&
                 ([name isEqualToString:@"AGenUIVideoChatGlassButton"] || [name isEqualToString:@"AISkillLiquidGlassButton"]))
            AMMark(hits, @"aiVoice", v);
        if (AMMatchesText(v, invite))
            AMMark(hits, @"invite", AMSmallTarget(v, window, @"invite"));
        if (AMTopRight(v, window) && CGRectGetHeight(r) > CGRectGetWidth(r) * 1.45 && (AMConfirmedCombinedWidget(v, window) || (AMRideWidgetShape(v, window) && AMContainsBothRideLabels(v))))
            AMMark(hits, @"rightTop", v);
        if ((candidates.count < 64 && CGRectGetMidY(r) > CGRectGetHeight(window.bounds) * 0.85 && CGRectGetHeight(r) <= 120 && (AMHasTabAncestor(v) || [name containsString:@"AJX"])) ||
            (topCandidates.count < 40 && AMTopRight(v, window) && !AMStringHasPrefix(name, @"_"))) {
            NSString *line = [NSString stringWithFormat:@"%@ %.0f,%.0f %.0fx%.0f <%@>", name, r.origin.x, r.origin.y, r.size.width, r.size.height, v.superview ? NSStringFromClass(v.superview.class) : @"-"];
            if (AMTopRight(v, window) && topCandidates.count < 40 && ![topCandidates containsObject:line]) [topCandidates addObject:line];
            else if (candidates.count < 64 && ![candidates containsObject:line]) [candidates addObject:line];
        }
    }
    // 若扫描触及上限，不据此恢复未扫描到的对象。
    BOOL complete = cursor == pending.count;
    double matchEnd = AMDiagClock();
    NSMutableSet<UIView *> *desired = [NSMutableSet set];
    NSMutableString *report = [NSMutableString stringWithFormat:@"人民的高德 1.0.1\n高德 %@\n扫描 %lu 个视图%s\n", [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?", (unsigned long)cursor, complete ? "" : " (有上限)"];
    for (NSString *key in keys) {
        BOOL enabled = AMFeatureEnabled(key);
        [report appendFormat:@"%@: %lu 个匹配 (%@)\n", key, (unsigned long)hits[key].count, enabled ? @"开" : @"关"];
        if (enabled) [desired unionSet:hits[key]];
    }
    NSMapTable<UIView *, NSString *> *debugDetach = [NSMapTable weakToStrongObjectsMapTable];
    NSUInteger debugApplied = 0, debugAmbiguous = 0;
    AMDebugRuleStatus = debugStates;
    if (!complete) for (NSDictionary *rule in eligibleRules) AMDebugRuleStatus[rule[@"id"]] = @"扫描未完成";
    NSMutableDictionary *upgrades = [NSMutableDictionary dictionary];
    if (complete) for (NSDictionary *rule in eligibleRules) {
        NSArray *matches = debugHits[rule[@"id"]];
        NSString *ruleID = rule[@"id"];
        if (!ruleID) continue;
        if (matches.count > 1) {
            AMRuleHealthRecord(ruleID, matches.count, NO, NO);
            debugAmbiguous++; AMDebugRuleStatus[ruleID] = @"歧义"; continue;
        }
        UIView *candidate = matches.firstObject;
        if (!candidate) {
            AMRuleHealthRecord(ruleID, 0, NO, NO);
            BOOL detached = NO;
            for (AMRemovedWidget *record in AMRemovedWidgets)
                if ([record.feature isEqual:ruleID] && record.parent.window == window && !record.view.superview) { detached = YES; break; }
            if (detached) { debugApplied++; AMDebugRuleStatus[ruleID] = @"已移出"; }
            else AMDebugRuleStatus[ruleID] = @"未命中";
            continue;
        }
        AMDebugRuleStatus[ruleID] = @"唯一命中";
        // A different live object matched the same rule: recreation/reuse candidate, not proven rebound.
        if (!AMDiagPreviousTargets) AMDiagPreviousTargets = [NSMapTable strongToWeakObjectsMapTable];
        if (!AMDiagSeenRules) AMDiagSeenRules = [NSMutableSet set];
        if (AMDiagSeenRules.count >= 256 && ![AMDiagSeenRules containsObject:ruleID]) {
            [AMDiagSeenRules removeAllObjects]; [AMDiagPreviousTargets removeAllObjects];
        }
        UIView *prior = [AMDiagPreviousTargets objectForKey:ruleID];
        BOOL replaced = [AMDiagSeenRules containsObject:ruleID] && prior != candidate;
        BOOL reappeared = !candidate.hidden && candidate.window == window && [AMHiddenViews objectForKey:candidate] != nil;
        if (replaced) { diagReplaced++; AMDiagReplacementCount++; }
        if (reappeared) diagReappeared++;
        AMRuleHealthRecord(ruleID, 1, replaced, reappeared);
        [AMDiagSeenRules addObject:ruleID];
        [AMDiagPreviousTargets setObject:candidate forKey:ruleID];
        diagMatched[ruleID] = candidate;
        if (diagRules.count < 24) {
            [diagRules addObject:[NSString stringWithFormat:@"%@ %@%@%@ %@",
                ruleID, rule[@"group"] ?: @"-", reappeared ? @" [同对象再显示]" : @"",
                replaced ? @" [实例变化]" : @"", AMDiagStructure(candidate, window)]];
        }
        if (!AMDebugRuleTargets) AMDebugRuleTargets = [NSMapTable strongToWeakObjectsMapTable];
        [AMDebugRuleTargets setObject:candidate forKey:ruleID];
        // 只在带兄弟结构的旧规则精确唯一命中后补充定位身份，保留原 ID。
        if (!rule[@"stable"] && rule[@"siblings"] && ![ruleID isEqual:AMDebugPreview[@"id"]]) {
            NSDictionary *identity = AMDebugStableIdentity(candidate, window);
            if (identity) {
                NSMutableDictionary *updated = [rule mutableCopy];
                updated[@"stable"] = identity;
                upgrades[ruleID] = updated;
            }
        }
        AMCollapseCandidate *collapseCandidate=nil;
        UICollectionViewCell *collapseCell=nil;
        for (UIView *p=candidate; p && p!=window; p=p.superview) {
            if ([p isKindOfClass:UICollectionViewCell.class]) {
                collapseCell=(UICollectionViewCell *)p;
                break;
            }
            if ([p isKindOfClass:UITableViewCell.class]) break;
        }
        if (collapseCell) {
            NSValue *cellKey=[NSValue valueWithNonretainedObject:collapseCell];
            collapseCandidate=collapseGroups[cellKey];
            if (!collapseCandidate) {
                collapseCandidate=AMCollapseCandidateCreate(candidate, window);
                if (collapseCandidate) collapseGroups[cellKey]=collapseCandidate;
            }
            if (collapseCandidate) AMCollapseCandidateAccumulate(collapseCandidate, candidate, window);
        }
        [desired addObject:candidate];
        debugApplied++;
        if ([rule[@"mode"] isEqual:@"detach"] && AMDebugCanDetach(candidate, window) && ![rule[@"tab"] isEqual:@4])
            [debugDetach setObject:rule[@"id"] forKey:candidate];
    }
    if (upgrades.count) {
        NSMutableArray *saved = [AMDebugSavedRules() mutableCopy];
        for (NSUInteger i=0; i<saved.count; i++) {
            NSDictionary *updated = upgrades[saved[i][@"id"]];
            if (updated) saved[i] = updated;
        }
        [NSUserDefaults.standardUserDefaults setObject:saved forKey:AMDebugDefaultsKey];
    }
    [report appendFormat:@"当前底栏索引: %@（0首页/1探索/2 AI/3打车/4我的）\n", debugTab ?: @"未知"];
    [report appendFormat:@"当前页面适用规则：%lu（候选 %lu，预算 %lu，去重 %lu，预算暂停 %lu）\n",
        (unsigned long)eligibleRules.count, (unsigned long)eligibleCandidates.count, (unsigned long)ruleBudget,
        (unsigned long)runtimeDeduped, (unsigned long)runtimeBudgetSkipped];
    [report appendFormat:@"调试规则：已保存 %lu，预览 %@，命中 %lu，歧义跳过 %lu；已记录底栏 %lu 页\n",
        (unsigned long)AMDebugSavedRules().count, AMDebugPreview ? @"有" : @"无", (unsigned long)debugApplied,
        (unsigned long)debugAmbiguous, (unsigned long)AMDebugTabs.count];
    for (UIView *v in AMHiddenViews.keyEnumerator.allObjects) {
        if (v.window != window) continue;
        NSString *hiddenClass = NSStringFromClass(v.class);
        if (AMFeatureEnabled(@"orb") && ([hiddenClass isEqualToString:@"AGenUIAMapOrbView"] || [hiddenClass isEqualToString:@"AGenUIVideoChatStaticIslandView"])) continue;
        if (![desired containsObject:v] && (complete || !AMGet(@"master", YES))) {
            AMRestoreView(v);
        }
    }
    // Compile all matched UI changes into one deterministic mutation plan.
    // Exact host widgets outrank rule detach, which outranks ordinary suppression.
    NSMapTable<UIView *,NSString *> *exactDetachReasons=[NSMapTable weakToStrongObjectsMapTable];
    for (UIView *v in desired) {
        BOOL exactWidget = [[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] isEqualToString:@"17.06.0"] &&
            [NSStringFromClass(v.class) isEqualToString:@"WINAJXCombinedWidgetView"] &&
            [NSStringFromClass(v.superview.class) isEqualToString:@"MapWidgetContainerView"];
        BOOL exactOrb = exactWidget && [hits[@"orb"] containsObject:v] && AMFeatureEnabled(@"orb") && AMConfirmedRankOrb(v, window);
        BOOL exactRight = exactWidget && [hits[@"rightTop"] containsObject:v] && AMFeatureEnabled(@"rightTop") && AMConfirmedCombinedWidget(v, window);
        if (exactOrb) [exactDetachReasons setObject:@"orb" forKey:v];
        else if (exactRight) [exactDetachReasons setObject:@"rightTop" forKey:v];
    }
    AMMutationPlan *mutationPlan=AMMutationPlanBuild(desired, debugDetach, exactDetachReasons);
    for (AMMutationIntent *intent in mutationPlan.intents) {
        UIView *v=intent.view;
        if (!v || v.window!=window) continue;
        if (intent.action==AMMutationActionDetach) {
            NSString *feature=@"host:exact-widget";
            if ([intent.reason hasPrefix:@"rule:"]) feature=[intent.reason substringFromIndex:5];
            else if ([intent.reason hasPrefix:@"exact:"]) feature=[intent.reason substringFromIndex:6];
            AMRemoveWidget(v, feature);
        } else {
            AMSuppressView(v);
        }
    }
    [report appendFormat:@"变更计划: %@\n", AMMutationPlanCompactSummary(mutationPlan)];
    if ([debugTab isEqual:@0]) {
        [report appendFormat:@"首页收口: collapseCandidates=%lu exactDetach=%lu protectedCore=1\n",
            (unsigned long)collapseGroups.count,(unsigned long)exactDetachReasons.count];
    } else if ([debugTab isEqual:@4]) {
        [report appendFormat:@"我的页收口: collapseCandidates=%lu activeRules=%lu\n",
            (unsigned long)collapseGroups.count,(unsigned long)eligibleRules.count];
    }
    NSUInteger removedOrb = 0, removedRight = 0, blockedAI = 0, hiddenAI = 0;
    for (UIView *v in hits[@"aiVoice"]) {
        if (v.hidden) hiddenAI++;
        if (!v.userInteractionEnabled) blockedAI++;
    }
    for (AMRemovedWidget *record in AMRemovedWidgets) {
        if (record.parent.window != window || record.view.superview) continue;
        if ([record.feature isEqualToString:@"orb"]) removedOrb++;
        if ([record.feature isEqualToString:@"rightTop"]) removedRight++;
    }
    [report appendFormat:@"\n已移出层级: orb=%lu rightTop=%lu\nAI 原生/系统绘制层匹配: %lu\nAI 已隐藏: %lu，禁用交互: %lu\n", (unsigned long)removedOrb, (unsigned long)removedRight, (unsigned long)nativeAILayers, (unsigned long)hiddenAI, (unsigned long)blockedAI];
    [report appendFormat:@"原生底栏重排钩子=%d，已重排底栏数=%lu\n", AMAICompactHooks, (unsigned long)compactBars];
    [report appendFormat:@"AI 透明触控隔离层实际接收 %lu 次\n", (unsigned long)AMAIDeadZoneHits];
    [report appendFormat:@"AI 原生事件钩子：item=%d bar=%d，实际拦截 %lu 次\n地图组件模型钩子：%d，推广过滤 %lu 次，点击拦截 %lu 次\n模型源头过滤: %@\n", AMAIItemHooks, AMAIBarHooks, (unsigned long)AMAIActionHits, AMWidgetModelHooks, (unsigned long)AMModelFilterHits, (unsigned long)AMWidgetActionHits, AMModelFilterCompactSummary()];
    [report appendFormat:@"\n开屏钩子: %d/%d，拦截累计 %lu 次\n扫街榜 attach 累计: %lu 次\n窗口: %.0fx%.0f\n", AMSplashPresenterInstalled, AMSplashViewInstalled, (unsigned long)AMSplashHits, (unsigned long)AMOrbAttachHits, CGRectGetWidth(window.bounds), CGRectGetHeight(window.bounds)];
    NSArray<AMCollapseCandidate *> *collapseCandidates=collapseGroups.allValues;
    for (AMCollapseCandidate *collapseCandidate in collapseCandidates) {
        AMCollapseCandidateFinalize(collapseCandidate);
        UICollectionViewCell *cell=collapseCandidate.cell;
        CGRect cellRect=cell ? [cell convertRect:cell.bounds toView:window] : CGRectNull;
        AMPageConvergenceDecision *pageDecision=AMPageConvergenceEvaluate(
            debugTab, cell, cellRect, collapseCandidate.ruleHitCount,
            collapseCandidate.coverageRatio, window.bounds.size
        );
        if (pageDecision.zone==AMPageConvergenceZoneProtectedCore) {
            collapseCandidate.eligible=NO;
            collapseCandidate.reason=pageDecision.reason;
        } else if (pageDecision.allowCollapse && pageDecision.promoteCell) {
            if (AMSafetyAllowsAggressiveCollapse()) {
                collapseCandidate.eligible=YES;
                collapseCandidate.reason=pageDecision.reason;
            } else {
                collapseCandidate.eligible=NO;
                collapseCandidate.reason=@"safety-degraded";
            }
        }
    }
    AMCollapseReconcileCandidates(collapseCandidates, window);
    NSDictionary *collapseDiag=AMCollapseDiagnostics();
    [report appendFormat:@"布局级折叠: %@\n退出保护: 后台跳过 %lu 次，过期任务跳过 %lu 次\n",
        [NSString stringWithFormat:@"%@｜%@", AMCollapseCompactSummary(), AMPageConvergenceCompactSummary()],
        (unsigned long)AMLifecycleBackgroundSkipCount(), (unsigned long)AMLifecycleStaleSkipCount()];
    [report appendFormat:@"\nAJXLabel=%d AJXContainerView=%d WINTabBar=%d\n", NSClassFromString(@"AJXLabel") != Nil, NSClassFromString(@"AJXContainerView") != Nil, NSClassFromString(@"WINTabBar") != Nil];
    [report appendString:@"\n右上角候选类/坐标 (无用户文本)\n"];
    [report appendString:[topCandidates componentsJoinedByString:@"\n"]];
    [report appendString:@"\n\n底栏候选类/坐标 (无用户文本)\n"];
    [report appendString:[candidates componentsJoinedByString:@"\n"]];
    // Read post-apply state without forcing layout. A nonzero frame is a potential gap, not proof of blank pixels.
    NSUInteger diagOccupied = 0, diagDetached = 0, diagStillVisible = 0, diagClickable = 0;
    NSMutableArray<NSString *> *diagGaps = [NSMutableArray array];
    for (NSString *ruleID in diagMatched) {
        UIView *v = diagMatched[ruleID];
        if (!v.superview) { diagDetached++; continue; }
        if (!v.hidden) diagStillVisible++;
        if (v.userInteractionEnabled) diagClickable++;
        if (AMDiagOccupied(v, window)) {
            diagOccupied++;
            if (diagGaps.count < 16) [diagGaps addObject:[NSString stringWithFormat:@"%@ %@", ruleID, AMDiagStructure(v, window)]];
        }
    }
    AMDiagLastGapCount=diagOccupied;
    double elapsed = (AMDiagClock()-scanStart)*1000.0;
    AMDiagScanCount++;
    if (elapsed >= 100.0) AMDiagSlowScans++;
    AMDiagPeakMS = MAX(AMDiagPeakMS, elapsed);
    AMScanMetricsRecord(debugTab, elapsed, cursor, eligibleCandidates.count, eligibleRules.count,
        AMRuleBudgetDefault, AMRuleBudgetReduced, 180.0, 80.0);
    AMConvergenceRecord(debugTab, diagOccupied, diagReappeared, diagReplaced, elapsed,
        (AMDiagSuppressed-beforeHide)+(AMDiagRestores-beforeRestore)+diagDetached);
    NSDictionary *convergenceDiag=AMConvergenceDiagnostics(debugTab);
    AMSafetyRecordScan(elapsed,diagOccupied,[convergenceDiag[@"regressions"] unsignedIntegerValue]);
    NSString *summary = [NSString stringWithFormat:@"#%lu tab=%@ views=%lu complete=%d match=%.1fms total=%.1fms queueLate=%.1fms rules=%lu/%lu budget=%lu dedupe=%lu paused=%lu reopen=%lu replace=%lu gap=%lu",
        (unsigned long)AMDiagScanCount, debugTab ?: @"?", (unsigned long)cursor, complete, (matchEnd-scanStart)*1000.0, elapsed, AMDiagLastQueueDelayMS,
        (unsigned long)debugApplied,(unsigned long)eligibleCandidates.count,(unsigned long)ruleBudget,(unsigned long)runtimeDeduped,(unsigned long)runtimeBudgetSkipped,(unsigned long)diagReappeared,(unsigned long)diagReplaced,(unsigned long)diagOccupied];
    NSString *detail = [NSString stringWithFormat:@"自定义规则启用=%d；可见模块候选 cell=%lu image=%lu\n累计隐藏重开=%lu 实例变化=%lu 慢扫描(>=100ms)=%lu 峰值=%.1fms 调度延迟峰值=%.1fms\n本轮隐藏=%lu 恢复=%lu 规则移出=%lu 未隐藏=%lu 仍启用交互=%lu\n候选占位（非零隐藏框，待布局核实）=%lu；布局折叠累计=%lu，尺寸代理缺失=%lu\n%@\n规则定位（最多24条）:\n%@\n可见模块结构（最多16条）:\n%@",
        AMGet(@"customRulesEnabled", NO), (unsigned long)diagVisibleCells, (unsigned long)diagVisibleImages,
        (unsigned long)AMDiagHiddenReopens,(unsigned long)AMDiagReplacementCount,(unsigned long)AMDiagSlowScans,AMDiagPeakMS,AMDiagMaxQueueDelayMS,
        (unsigned long)(AMDiagSuppressed-beforeHide),(unsigned long)(AMDiagRestores-beforeRestore),(unsigned long)diagDetached,
        (unsigned long)diagStillVisible,(unsigned long)diagClickable,(unsigned long)diagOccupied,
        (unsigned long)[collapseDiag[@"applied"] unsignedIntegerValue],(unsigned long)[collapseDiag[@"hookMisses"] unsignedIntegerValue],
        [diagGaps componentsJoinedByString:@"\n"],[diagRules componentsJoinedByString:@"\n"],[diagModules componentsJoinedByString:@"\n"]];
    [report appendFormat:@"规则健康度: %@\n页面收敛: %@\n轻量扫描: %@\n运行安全: %@\n", AMRuleHealthCompactSummary(), AMConvergenceCompactSummary(debugTab), AMLightScanCompactSummary(), AMSafetyCompactSummary()];
    [report appendFormat:@"规则运行时索引: buckets=%lu indexed=%lu wildcard=%lu｜%@\n",
        (unsigned long)rulePlan.rulesByFirstClass.count,
        (unsigned long)rulePlan.indexedRuleCount,
        (unsigned long)rulePlan.wildcardRuleCount,
        AMScanMetricsCompactSummary(debugTab)];
    AMDiagPublish(summary, detail);
    AMLastReport = [report copy];
    AMDiagLog(AMLastReport);
    } @finally {
        AMDiagScanRunning = NO;
    }
}

static void AMHideOrbOnAttach(UIView *view) {
    if (![NSThread isMainThread] || !view.window || !AMFeatureEnabled(@"orb") || view.hidden) return;
    AMOrbAttachHits++;
    AMSuppressView(view);
}

static AMPreflightResult *AMCurrentPreflight(void) {
    return AMPreflightEvaluate(
        AMDebugVersion(), AMHostMatches(), AMCanRunUIWork(),
        NSClassFromString(@"WINTabBar") != Nil,
        AMDebugSavedRules().count, AMSafetyCompactSummary()
    );
}
static AMReleaseGateResult *AMCurrentReleaseGate(void) {
    AMPreflightResult *preflight=AMCurrentPreflight();
    NSNumber *tab=AMDebugCurrentTab(AMCurrentKeyWindow());
    return AMReleaseGateEvaluate(
        preflight.status==AMPreflightStatusReady, AMSafetyCurrentMode(),
        AMConvergenceDiagnostics(tab), AMLightScanDiagnostics(), AMRuleHealthDiagnostics(),
        AMDiagLastGapCount, AMDiagPeakMS
    );
}
static NSString *AMDiagnosticReport(void) {
    return [NSString stringWithFormat:@"人民的高德 1.0.1\n%@\n%@\n\n%@\n\n自动诊断（仅观察，不触发额外扫描）\n%@\n\n上一进程最后完成的快照（非崩溃堆栈）\n%@",
        AMPreflightCompactSummary(AMCurrentPreflight()),
        AMReleaseGateCompactSummary(AMCurrentReleaseGate()),
        AMLastReport ?: @"尚未扫描到宿主窗口；请返回主页后重试。",
        AMDiagLatest ?: @"尚未采样。", AMDiagPreviousSession ?: @"无"];
}

static void AMScheduleScan(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ AMScheduleScan(); }); return;
    }
    if (!AMCanRunUIWork()) { AMLifecycleRecordBackgroundSkip(); return; }
    if (AMScanQueued) return;
    AMScanQueued = YES;
    double queuedAt = AMDiagClock();
    NSUInteger generation=AMLifecycleGeneration();
    NSNumber *scheduledTab=AMDebugCurrentTab(AMCurrentKeyWindow());
    NSTimeInterval convergenceDelay=AMConvergenceRecommendedDelay(scheduledTab);
    int64_t delayNanos=(int64_t)(convergenceDelay*(double)NSEC_PER_SEC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delayNanos), dispatch_get_main_queue(), ^{
        AMScanQueued = NO;
        if (!AMCanRunUIWork() || generation != AMLifecycleGeneration()) { AMLifecycleRecordStaleSkip(); return; }
        AMDiagLastQueueDelayMS = MAX(0.0, (AMDiagClock()-queuedAt)*1000.0-convergenceDelay*1000.0);
        AMDiagMaxQueueDelayMS = MAX(AMDiagMaxQueueDelayMS, AMDiagLastQueueDelayMS);
        AMRefreshEntrypoints();
    });
}

// ============ 分组设置面板：快照、应用、取消 ============
static UIWindow *AMCurrentKeyWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *ws=(UIWindowScene *)scene;
        for (UIWindow *window in ws.windows) if (window.isKeyWindow) return window;
    }
    return nil;
}

// ============ 不依赖私有设置页类的入口 ============
static BOOL AMHostMatches(void) {
    NSBundle *bundle = NSBundle.mainBundle;
    NSString *identifier = bundle.bundleIdentifier ?: @"";
    NSString *original = @"com.autonavi.amap";
    if ([identifier isEqualToString:original] ||
        [identifier hasPrefix:[original stringByAppendingString:@"."]] ||
        [identifier hasSuffix:[@"." stringByAppendingString:original]]) return YES;
    // IPA 重签名可能改变 Bundle ID；只在高德的明确宿主标记匹配时继续。
    NSString *display = [bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"];
    NSString *name = [bundle objectForInfoDictionaryKey:@"CFBundleName"];
    if ([display isEqualToString:@"高德地图"] || [name isEqualToString:@"高德地图"]) return YES;
    NSString *executable=[bundle objectForInfoDictionaryKey:@"CFBundleExecutable"];
    if ([executable isEqual:@"AMapiPhone"] &&
        ([@[@"AMap Global",@"AMap",@"Amap"] containsObject:display ?: @""] ||
         [name isEqual:@"AMapiPhone"])) return YES;
    return NSClassFromString(@"WINSplashScreenPresenter") &&
           (NSClassFromString(@"WINSplashView") || NSClassFromString(@"TASettingViewController") || NSClassFromString(@"LTMSettingViewController"));
}

static UIViewController *AMPresenter(UIWindow *window) {
    UIViewController *top = window.rootViewController;
    while (top) {
        UIViewController *next = nil;
        if (top.presentedViewController && !top.presentedViewController.isBeingDismissed)
            next = top.presentedViewController;
        else if ([top isKindOfClass:UINavigationController.class])
            next = ((UINavigationController *)top).visibleViewController;
        else if ([top isKindOfClass:UITabBarController.class])
            next = ((UITabBarController *)top).selectedViewController;
        if (!next || next == top) break;
        top = next;
    }
    return top;
}

// 一次性点选诊断，阻止目标操作，仅报告视图层级与尺寸。
// 查找非交互绘制层：hitTest 不返回 UIImageView 等不可点击视图。
static UIView *AMDebugImageAtPoint(UIView *root, UIWindow *window, CGPoint point, NSUInteger *budget) {
    if (!root || !*budget || root.hidden || root.alpha < 0.01) return nil;
    (*budget)--;
    if ([NSStringFromClass(root.class) isEqualToString:@"AMProbeOverlay"]) return nil;
    if (!CGRectContainsPoint(AMRect(root, window), point)) return nil;
    for (UIView *child in [root.subviews reverseObjectEnumerator]) {
        UIView *found = AMDebugImageAtPoint(child, window, point, budget);
        if (found) return found;
    }
    return AMDebugSafeTargetMode(root, window, @"image") ? root : nil;
}
@interface AMProbeOverlay : UIView
@property(nonatomic, weak) UIWindow *hostWindow;
@property(nonatomic) BOOL debugMode;
@property(nonatomic) BOOL batchMode;
@property(nonatomic) BOOL batchPaused;
@property(nonatomic) NSUInteger batchScope;
@property(nonatomic, copy) NSString *categoryGroup;
@property(nonatomic, strong) NSMutableArray<NSString *> *batchRuleIDs;
@property(nonatomic, strong) UILabel *statusLabel;
@property(nonatomic, strong) UIView *toolbar;
@end
@implementation AMProbeOverlay
- (void)batchStatus:(NSString *)message {
    NSString *prefix = self.categoryGroup.length ? [NSString stringWithFormat:@"%@ · ", AMCategory(self.categoryGroup)[@"title"] ?: @"分类"] : @"";
    self.statusLabel.text = [NSString stringWithFormat:@"%@%@ · 本轮 %lu 项", prefix, message, (unsigned long)self.batchRuleIDs.count];
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (self.batchMode && self.batchPaused && hit == self) return nil;
    return hit;
}
- (void)moveToolbar:(UIPanGestureRecognizer *)pan {
    CGPoint delta = [pan translationInView:self];
    CGRect safe = UIEdgeInsetsInsetRect(self.bounds, self.safeAreaInsets);
    CGRect frame = self.toolbar.frame;
    frame.origin.y = MAX(CGRectGetMinY(safe), MIN(CGRectGetMaxY(safe)-CGRectGetHeight(frame), frame.origin.y+delta.y));
    self.toolbar.frame = frame;
    [pan setTranslation:CGPointZero inView:self];
}
- (void)cycleScope:(UIButton *)sender {
    self.batchScope = (self.batchScope+1)%3;
    NSArray *titles = @[@"自动", @"图片", @"区块"];
    [sender setTitle:titles[self.batchScope] forState:UIControlStateNormal];
    [self batchStatus:@[@"自动：点选独立组件", @"图片：点选纯图片广告", @"区块：点选较大的卡片区域"][self.batchScope]];
}
- (void)toggleBatch:(UIButton *)sender {
    self.batchPaused = !self.batchPaused;
    self.backgroundColor = self.batchPaused ? UIColor.clearColor : [UIColor colorWithWhite:0 alpha:0.05];
    [sender setTitle:self.batchPaused ? @"继续" : @"暂停" forState:UIControlStateNormal];
    [self batchStatus:self.batchPaused ? @"已暂停，可滚动或切换页面" : @"点一下立即保存"];
    if (!self.batchPaused && self.hostWindow) AMScanWindow(self.hostWindow);
}
- (void)undoBatch {
    NSString *ruleID = self.batchRuleIDs.lastObject;
    if (!ruleID) { [self batchStatus:@"没有可撤销的新增项"]; return; }
    AMDebugRemoveSavedRule(ruleID);
    [self.batchRuleIDs removeLastObject];
    if (self.hostWindow) AMScanWindow(self.hostWindow);
    [self batchStatus:@"已撤销上一项"];
}
- (void)copyBatch {
    if (self.hostWindow) AMScanWindow(self.hostWindow);
    UIPasteboard.generalPasteboard.string = AMDebugJSON();
    [self batchStatus:@"完整调试 JSON 已复制"];
}
- (void)cancelProbe {
    UIWindow *window = self.hostWindow;
    [self removeFromSuperview];
    if (self.batchMode && window) { AMScanWindow(window); AMScheduleScan(); }
}
- (void)probeTap:(UITapGestureRecognizer *)tap {
    UIWindow *window = self.hostWindow;
    CGPoint point = [tap locationInView:window];
    if (!window) { [self removeFromSuperview]; return; }
    if (self.batchMode && (self.batchPaused || CGRectContainsPoint(AMRect(self.toolbar, window), point))) return;
    for (UIView *child in self.subviews) {
        if ([child isKindOfClass:UIButton.class] && CGRectContainsPoint(AMRect(child, window), point)) return;
    }
    self.hidden = YES;
    UIView *target = [window hitTest:point withEvent:nil];
    // AJX 文本绘制层可能没有交互，选择命中位置的最小可见后代。
    UIView *leaf = target;
    for (NSUInteger depth = 0; depth < 16 && leaf; depth++) {
        UIView *next = nil;
        for (UIView *child in [leaf.subviews reverseObjectEnumerator]) {
            if (child.hidden || child.alpha < 0.01) continue;
            if (CGRectContainsPoint(AMRect(child, window), point)) { next = child; break; }
        }
        if (!next) break;
        leaf = next;
    }
    if (self.batchMode) {
        if (!AMGet(@"master", YES)) { self.hidden = NO; [self batchStatus:@"请先开启插件总开关"]; return; }
        NSNumber *tab = AMDebugCurrentTab(window);
        if (!tab) { self.hidden = NO; [self batchStatus:@"当前页面无法安全识别"]; return; }
        NSDictionary *category = AMCategory(self.categoryGroup);
        if (category && ![category[@"tab"] isEqual:tab]) {
            self.hidden = NO; [self batchStatus:@"请暂停并切换到分类对应页面"]; return;
        }
        UIView *candidate = nil;
        NSString *scope = self.batchScope == 1 ? @"image" : self.batchScope == 2 ? @"block" : nil;
        NSDictionary *best = nil;
        if ([scope isEqual:@"image"]) {
            NSUInteger budget = 1500;
            for (UIView *p=target; p && p != window && !candidate && budget; p=p.superview)
                candidate = AMDebugImageAtPoint(p, window, point, &budget);
            if (!candidate) candidate = AMDebugImageAtPoint(window, window, point, &budget);
        } else {
            NSArray<NSDictionary *> *ranked = AMDebugRankModuleCandidates(target, leaf, window, scope, point);
            best = ranked.firstObject;
            candidate = best[@"view"];
            // 自动模式低置信度时宁可不改 UI；诊断模式仍可显示候选供分析。
            if (!scope && best && [best[@"confidence"] integerValue] < 58) candidate = nil;
        }
        if (!candidate && !scope) {
            NSUInteger budget = 1500;
            UIView *image = AMDebugImageAtPoint(window, window, point, &budget);
            NSDictionary *imageScore = image ? AMDebugModuleScore(image, window, @"image", point) : nil;
            if (imageScore && [imageScore[@"confidence"] integerValue] >= 62) {
                candidate = image; best = imageScore; scope = @"image";
            }
        }
        NSDictionary *rule = candidate ? AMDebugMakeRuleScoped(candidate, window, !scope && AMDebugCanDetach(candidate, window), scope) : nil;
        if (rule && best) {
            NSMutableDictionary *scored=[rule mutableCopy];
            scored[@"selectorVersion"]=@2;
            scored[@"confidence"]=best[@"confidence"];
            scored[@"risk"]=best[@"risk"];
            rule=scored;
        }
        if (rule && category) {
            NSMutableDictionary *categorized = [rule mutableCopy];
            categorized[@"group"] = self.categoryGroup;
            rule = categorized;
        }
        if (!rule) { self.hidden = NO; [self batchStatus:@"此处没有安全的可隐藏组件"]; return; }
        BOOL added = NO;
        NSString *ruleID = AMDebugStoreRule(rule, candidate, &added);
        if (!ruleID) { self.hidden = NO; [self batchStatus:@"规则已满，请先管理旧规则"]; return; }
        if (added) [self.batchRuleIDs addObject:ruleID];
        AMScanWindow(window);
        NSString *status = AMDebugRuleStatus[ruleID] ?: @"待扫描";
        self.hidden = NO;
        [self batchStatus:[NSString stringWithFormat:@"%@ · %@ · %@", added ? @"已保存" : @"已有规则", status, scope ?: @"组件"]];
        return;
    }
    if (self.debugMode) {
        NSArray<NSDictionary *> *ranked = AMDebugRankModuleCandidates(target, leaf, window, nil, point);
        NSArray<NSDictionary *> *candidates = ranked.count > 5 ? [ranked subarrayWithRange:NSMakeRange(0, 5)] : ranked;
        [self removeFromSuperview];
        UIViewController *presenter = AMPresenter(window);
        if (!presenter || presenter.presentedViewController) return;
        NSDictionary *recommended = candidates.firstObject;
        UIAlertController *pick = [UIAlertController alertControllerWithTitle:@"智能模块识别"
            message:[NSString stringWithFormat:@"%@\n\n坐标仅作辅助；整页、地图、底栏、滚动骨架会自动排除。", AMDebugCandidateSummary(recommended, window)]
            preferredStyle:UIAlertControllerStyleAlert];

        if (recommended && AMDebugCanAutoHide(recommended, window)) {
            UIView *recommendedView=recommended[@"view"];
            [pick addAction:[UIAlertAction actionWithTitle:@"直接应用推荐结果" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                if (recommendedView.window != window) return;
                AMDebugAutoApplyEntry(recommended, window);
                AMScheduleScan();
            }]];
        }
        for (NSDictionary *entry in candidates) {
            UIView *candidate = entry[@"view"];
            CGRect r = AMRect(candidate, window);
            BOOL detach = AMDebugCanDetach(candidate, window);
            NSDictionary *rule = AMDebugMakeRule(candidate, window, detach);
            NSString *title = [NSString stringWithFormat:@"%@ %@%% · %@ %.0fx%.0f",
                entry == recommended ? @"推荐" : @"候选", entry[@"confidence"], NSStringFromClass(candidate.class), r.size.width, r.size.height];
            [pick addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                if (!rule || AMDebugPreview || candidate.window != window) return;
                AMDebugPreview = AMDebugMakeRule(candidate, window, detach) ?: rule;
                if (AMDebugPreview) {
                    NSMutableDictionary *scored=[AMDebugPreview mutableCopy];
                    scored[@"selectorVersion"]=@2;
                    scored[@"confidence"]=entry[@"confidence"];
                    scored[@"risk"]=entry[@"risk"];
                    AMDebugPreview=scored;
                }
                AMDebugPreviewTarget = candidate;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                    if (AMDebugLivePreview(window, AMDebugCurrentTab(window))) {
                        NSDictionary *fresh = AMDebugMakeRule(candidate, window, detach);
                        if (fresh) {
                            NSMutableDictionary *updated = [fresh mutableCopy];
                            updated[@"id"] = AMDebugPreview[@"id"];
                            AMDebugPreview = updated;
                        }
                        AMSuppressView(candidate);
                    }
                    AMScanWindow(window);
                    AMScheduleScan();
                });
            }]];
        }
        [pick addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [presenter presentViewController:pick animated:YES completion:nil];
        return;
    }
    NSMutableString *report = [NSMutableString stringWithFormat:@"人民的高德 1.0.1 智能点选诊断\n高德 %@\n窗口 %.0fx%.0f\n",
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
        CGRectGetWidth(window.bounds), CGRectGetHeight(window.bounds)];
    NSArray<NSDictionary *> *rankedDiagnosis = AMDebugRankModuleCandidates(target, leaf, window, nil, point);
    NSDictionary *recommendedDiagnosis = rankedDiagnosis.firstObject;
    NSString *autoAction = AMDebugAutoApplyEntry(recommendedDiagnosis, window);
    [report appendFormat:@"\n%@\n处理：%@\n\n候选层级：\n", AMDebugCandidateSummary(recommendedDiagnosis, window), autoAction];
    for (UIView *p = leaf; p && p != window; p = p.superview) {
        CGRect r = AMRect(p, window);
        [report appendFormat:@"%@ %.0f,%.0f %.0fx%.0f，子视图 %lu\n", NSStringFromClass(p.class), r.origin.x, r.origin.y, r.size.width, r.size.height, (unsigned long)p.subviews.count];
        if (p == window.rootViewController.viewIfLoaded) break;
    }
    [self removeFromSuperview];
    UIViewController *presenter = AMPresenter(window);
    if (!presenter || presenter.presentedViewController) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"控件定位结果" message:report preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制诊断" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) { UIPasteboard.generalPasteboard.string = report; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}
@end

static void AMBeginProbe(UIWindow *window, BOOL debugMode, BOOL batchMode, NSString *categoryGroup) {
    if (!window || !window.isKeyWindow) return;
    for (UIView *view in window.subviews) if ([view isKindOfClass:AMProbeOverlay.class]) return;
    AMProbeOverlay *overlay = [[AMProbeOverlay alloc] initWithFrame:window.bounds];
    overlay.hostWindow = window;
    overlay.debugMode = debugMode;
    overlay.batchMode = batchMode;
    overlay.categoryGroup = categoryGroup;
    overlay.batchRuleIDs = [NSMutableArray array];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.backgroundColor = [UIColor colorWithWhite:0 alpha:0.08];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(12, window.safeAreaInsets.top + 8, CGRectGetWidth(window.bounds)-24, 38)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    label.textColor = UIColor.whiteColor;
    label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.85];
    label.layer.cornerRadius = 9;
    label.clipsToBounds = YES;
    label.text = debugMode ? @"点击目标组件 · 选择预览范围" : @"点击未隐藏控件 · 不会触发原操作";
    if (batchMode) {
        UIView *toolbar = [[UIView alloc] initWithFrame:CGRectMake(12, window.safeAreaInsets.top + 8, CGRectGetWidth(window.bounds)-24, 79)];
        toolbar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        toolbar.backgroundColor = UIColor.clearColor;
        toolbar.layer.cornerRadius = 22;
        UIVisualEffectView *material = AMGlassSurface(toolbar.bounds, 22);
        material.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        material.userInteractionEnabled = NO;
        [toolbar addSubview:material];
        overlay.toolbar = toolbar;
        overlay.statusLabel = label;
        label.frame = CGRectMake(4, 2, CGRectGetWidth(toolbar.bounds)-8, 35);
        label.backgroundColor = UIColor.clearColor;
        label.textColor = UIColor.labelColor;
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.6;
        label.userInteractionEnabled = YES;
        [label addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:overlay action:@selector(moveToolbar:)]];
        [toolbar addSubview:label];
        [overlay batchStatus:categoryGroup.length ? @"点选该分类组件；暂停可切页" : @"点一下立即保存（拖动标题移位）"];
        NSArray *titles = @[@"完成", @"撤销", @"暂停", @"自动", @"复制日志"];
        SEL actions[] = {@selector(cancelProbe), @selector(undoBatch), @selector(toggleBatch:), @selector(cycleScope:), @selector(copyBatch)};
        CGFloat width = (CGRectGetWidth(toolbar.bounds)-24)/5.0;
        for (NSUInteger i = 0; i < titles.count; i++) {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
            button.frame = CGRectMake(4+i*(width+4), 39, width, 36);
            button.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
            button.backgroundColor = [UIColor.secondarySystemBackgroundColor colorWithAlphaComponent:0.8];
            button.layer.cornerRadius = 15;
            button.layer.cornerCurve = kCACornerCurveContinuous;
            button.tintColor = UIColor.systemBlueColor;
            [button setTitle:titles[i] forState:UIControlStateNormal];
            button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
            [button addTarget:overlay action:actions[i] forControlEvents:UIControlEventTouchUpInside];
            [toolbar addSubview:button];
        }
        [overlay addSubview:toolbar];
    } else {
    [overlay addSubview:label];
    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    cancel.frame = CGRectMake(12, CGRectGetMaxY(label.frame)+5, 80, 36);
    cancel.backgroundColor = UIColor.systemBackgroundColor;
    cancel.layer.cornerRadius = 8;
    [cancel setTitle:@"取消定位" forState:UIControlStateNormal];
    [cancel addTarget:overlay action:@selector(cancelProbe) forControlEvents:UIControlEventTouchUpInside];
    [overlay addSubview:cancel];
    }
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:overlay action:@selector(probeTap:)];
    tap.cancelsTouchesInView = NO;
    [overlay addGestureRecognizer:tap];
    [window addSubview:overlay];
    if (!batchMode) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [overlay removeFromSuperview]; });
}
static void AMBeginTargetProbe(UIWindow *window, BOOL debugMode) { AMBeginProbe(window, debugMode, NO, nil); }
static void AMBeginBatchProbe(UIWindow *window) { AMBeginProbe(window, YES, YES, nil); }
static void AMBeginCategoryProbe(UIWindow *window, NSString *group) { AMBeginProbe(window, YES, YES, group); }

#import "Sources/AMCollector.h"
#import "Sources/AMFocusedPanel.h"
static void AMFindSettingsCard(UIView *root);
static void AMPresentSettings(UIWindow *window) {
    AMFindSettingsCard(window.rootViewController.viewIfLoaded);
    UIViewController *top=AMPresenter(window);
    if (!top || !top.viewIfLoaded.window || top.isBeingPresented || top.isBeingDismissed ||
        top.presentedViewController || [top isKindOfClass:UIAlertController.class] ||
        [top isKindOfClass:AMFocusedPanel.class]) return;
    AMFocusedPanel *vc=[[AMFocusedPanel alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.navigationBar.tintColor = UIColor.systemBlueColor;
    if (@available(iOS 15.0, *)) {
        nav.sheetPresentationController.detents = @[[UISheetPresentationControllerDetent largeDetent]];
        nav.sheetPresentationController.prefersGrabberVisible = YES;
    }
    [top presentViewController:nav animated:YES completion:nil];
}

@interface AMFloatBall : UIButton
@end
@implementation AMFloatBall
- (void)tap { AMPresentSettings(self.window); }
- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    if (!v.superview) return;
    CGPoint t = [g translationInView:v.superview];
    CGRect bounds = UIEdgeInsetsInsetRect(v.superview.bounds, v.superview.safeAreaInsets);
    CGFloat halfW = CGRectGetWidth(v.bounds)/2, halfH = CGRectGetHeight(v.bounds)/2;
    v.center = CGPointMake(MAX(CGRectGetMinX(bounds)+halfW, MIN(CGRectGetMaxX(bounds)-halfW, v.center.x+t.x)),
                           MAX(CGRectGetMinY(bounds)+halfH, MIN(CGRectGetMaxY(bounds)-halfH, v.center.y+t.y)));
    [g setTranslation:CGPointZero inView:v.superview];
}
@end

@interface AMEntryGesture : UILongPressGestureRecognizer <UIGestureRecognizerDelegate>
@end
@implementation AMEntryGesture
- (void)open:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan || ![gesture.view isKindOfClass:UIWindow.class]) return;
    UIWindow *window = (UIWindow *)gesture.view;
    for (UIView *view in window.subviews) if ([view isKindOfClass:AMProbeOverlay.class]) return;
    AMPresentSettings(window);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}
@end

static void AMInstallOnWindow(UIWindow *win) {
    if (!win.isKeyWindow || win.hidden || win.windowLevel!=UIWindowLevelNormal ||
        !win.rootViewController || [NSStringFromClass(win.class) hasPrefix:@"FLEX"]) return;
    BOOL hasGesture = NO;
    for (UIGestureRecognizer *g in win.gestureRecognizers) {
        if ([g isKindOfClass:AMEntryGesture.class]) { hasGesture = YES; break; }
    }
    if (!hasGesture) {
        AMEntryGesture *gesture = [[AMEntryGesture alloc] init];
        [gesture addTarget:gesture action:@selector(open:)];
        gesture.numberOfTouchesRequired = 2;
        gesture.minimumPressDuration = 0.8;
        gesture.allowableMovement = 10;
        gesture.cancelsTouchesInView = NO;
        gesture.delegate = gesture;
        [win addGestureRecognizer:gesture];
        NSLog(@"[AMapNoAds 1.0.0] settings gesture installed");
    }
}

static void AMRefreshEntrypoints(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ AMRefreshEntrypoints(); }); return; }
    if (!AMHostMatches()) return;
    AMInstallLiveHooks();
    UIApplication *app = UIApplication.sharedApplication;
    id<UIApplicationDelegate> delegate = app.delegate;
    if ([delegate respondsToSelector:@selector(window)]) AMInstallOnWindow(delegate.window);
    for (UIScene *scene in app.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            (scene.activationState != UISceneActivationStateForegroundActive &&
             scene.activationState != UISceneActivationStateForegroundInactive)) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) AMInstallOnWindow(window);
    }
}

static void AMStartEntrypoints(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSNotificationName name in @[UIApplicationDidFinishLaunchingNotification,
                                     UIApplicationDidBecomeActiveNotification,
                                     UISceneDidActivateNotification,
                                     UIWindowDidBecomeKeyNotification]) {
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (AMHostMatches() && [note.object isKindOfClass:UIWindow.class]) AMInstallOnWindow((UIWindow *)note.object);
            AMRefreshEntrypoints();
        }];
    }
    // 冷启动或覆盖注入时窗口可能还未建立；有限次重试，并由生命周期通知继续维护。
    for (NSNumber *delay in @[@0, @0.5, @1, @2, @4, @8, @15]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue*NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ AMRefreshEntrypoints(); });
    }
}

// ============ 去开屏广告 ============
// 主拦截点：presenter 把开屏视图加到窗口前拦下（最干净）。
// 返回 void、参数全是对象，签名与原始方法一致，不破坏 ABI。
%group AM_WINSplashScreenPresenter
%hook WINSplashScreenPresenter
- (void)addSplashViewForResource:(id)resource creative:(id)creative sessionId:(id)sessionId {
    if (AMFeatureEnabled(@"splash")) {
        AMSplashHits++;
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
        AMSplashHits++;
        return;
    }
    %orig;
}

%end
%end

%group AM_VideoSplash
%hook WINSplashView
- (void)showVideoWithLocalPath:(id)path creative:(id)creative {
    if (AMFeatureEnabled(@"splash")) {
        AMSplashHits++;
        return;
    }
    %orig;
}
%end
%end

%group AM_FocusedCoupons
%hook UIAlertController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if ((AMFocusedCoupon((UIAlertController *)self) || AMOptionalUpgradeAlert((UIAlertController *)self)) && !self.isBeingDismissed)
        [self dismissViewControllerAnimated:NO completion:nil];
}
%end
%end

%group AM_FocusedAds
%hook WINAJXCombinedWidgetView
- (BOOL)shouldShowItemForModel:(id)model {
    if (AMFocusedPromotion(model)) return NO;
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

// Settings home only. A single account card precedes either footprint layout.
@interface AMInlineSettingsRow : UIButton
@property(nonatomic,weak) UILabel *caption;
@property(nonatomic,weak) UIView *accountCard;
@property(nonatomic,weak) UIScrollView *list;
@property(nonatomic,strong) NSMapTable<UIView *,NSArray *> *changes;
@property(nonatomic) CGFloat originalHeight;
@property(nonatomic) CGFloat appliedHeight;
@end

static char AMSettingsFallback, AMResolvedIndex;
static void AMResolveList(UIScrollView *list);
static NSHashTable<UIScrollView *> *AMSettingsLists;
static NSHashTable<UIView *> *AMMountedEntries;
static BOOL AMMountSettingsCard(UIView *account);
static NSHashTable<UIView *> *AMNavCards, *AMNavSuppressed;
static void AMRestoreNavigationIfDisabled(void) {
    if (!AMNavSuppressed.count || AMGet(AMHideKey(AMNavigationSection),NO)) return;
    NSArray<UIView *> *owned=AMNavSuppressed.allObjects;
    [AMNavSuppressed removeAllObjects];
    for (UIView *card in owned) if (card.hidden) card.hidden=NO;
}

@implementation AMInlineSettingsRow
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.caption.highlighted=highlighted;
}
- (void)openPanel { if (self.window) AMPresentSettings(self.window); }
- (void)refreshVisibility:(NSNotification *)note {
    UIView *account=self.accountCard;
    [UIView performWithoutAnimation:^{
        AMRestoreNavigationIfDisabled();
        [self removeFromSuperview];
        if (account.window && !AMMountSettingsCard(account) && self.list) AMResolveList(self.list);
    }];
}
- (void)willMoveToSuperview:(UIView *)parent {
    if (!parent && self.superview) {
        [NSNotificationCenter.defaultCenter removeObserver:self name:@"AMSettingsVisibilityChanged" object:nil];
        for (UIView *v in self.changes.keyEnumerator) {
            NSArray *state=[self.changes objectForKey:v];
            if (v!=self.superview && ![v isDescendantOfView:self.superview]) continue;
            if (CGRectEqualToRect(v.frame,[state[1] CGRectValue])) v.frame=[state[0] CGRectValue];
            if ([state[2] boolValue]) v.hidden=NO;
        }
        UIScrollView *list=self.list;
        if (list && fabs(list.contentSize.height-self.appliedHeight)<0.1)
            list.contentSize=CGSizeMake(list.contentSize.width,self.originalHeight);
    }
    [super willMoveToSuperview:parent];
}
@end

// Keep weak view keys. Never retain the host through the button.
static void AMChangeSettingsView(AMInlineSettingsRow *row, UIView *v, CGRect frame, BOOL hide) {
    if (!v || v.hidden || (!hide && CGRectEqualToRect(frame,v.frame))) return;
    CGRect before=v.frame;
    if (hide) v.hidden=YES;
    else v.frame=frame;
    [row.changes setObject:@[[NSValue valueWithCGRect:before],[NSValue valueWithCGRect:v.frame],@(hide)] forKey:v];
}

static BOOL AMCardContains(UIView *root, NSSet *terms, UILabel *__autoreleasing *sample) {
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:root];
    for (NSUInteger i=0; i<queue.count && i<96; ++i) {
        UIView *v=queue[i];
        if (v.hidden || v.alpha<0.01) continue;
        NSNumber *index=objc_getAssociatedObject(v,&AMResolvedIndex);
        if ((index && [terms containsObject:AMHideTitles()[index.unsignedIntegerValue]]) || AMMatchesText(v,terms)) {
            if (sample && [v isKindOfClass:UILabel.class]) *sample=(UILabel *)v;
            return YES;
        }
        [queue addObjectsFromArray:v.subviews];
    }
    return NO;
}

static UIView *AMSettingTarget(UIView *card, NSUInteger index) {
    NSSet *terms=[NSSet setWithObject:AMHideTitles()[index]];
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:card];
    UIView *match=nil;
    CGFloat width=card.bounds.size.width;
    for (NSUInteger i=0;i<queue.count && i<144;i++) {
        UIView *v=queue[i];
        if (v.hidden || v.alpha<0.01) continue;
        CGSize size=v.bounds.size;
        BOOL shape=index==0 ? (size.width>=80 && size.width<width*0.6 && size.height<=52)
                            : (size.width>=width*0.91 && size.height>=40 && size.height<=54);
        if (shape && CGAffineTransformIsIdentity(v.transform) && AMCardContains(v,terms,NULL)) {
            if (match && match!=v) return nil;
            match=v;
            continue;
        }
        [queue addObjectsFromArray:v.subviews];
    }
    return match;
}

// Collapse only regular rows sharing the same parent. Keep mixed cards intact.
static CGFloat AMCollapseSettings(AMInlineSettingsRow *row, UIView *card, NSIndexSet *enabled) {
    NSMutableSet<UIView *> *targets=[NSMutableSet set];
    UIView *parent=nil;
    for (NSUInteger i=2;i<AMNavigationSection;i++) {
        if (![enabled containsIndex:i]) continue;
        UIView *v=AMSettingTarget(card,i);
        if (!v) continue;
        if (v==card) { AMChangeSettingsView(row,card,card.frame,YES); return card.frame.size.height; }
        if (parent && parent!=v.superview) return 0;
        parent=v.superview;
        [targets addObject:v];
    }
    if (!targets.count) return 0;
    NSArray<UIView *> *children=[parent.subviews sortedArrayUsingComparator:^NSComparisonResult(UIView *a,UIView *b) {
        return [@(a.frame.origin.y) compare:@(b.frame.origin.y)];
    }];
    CGFloat removed=0;
    for (UIView *v in children) {
        if (v.hidden) continue;
        if ([targets containsObject:v]) removed+=v.frame.size.height;
    }
    if (removed>card.bounds.size.height+0.5) return 0;
    if (card.bounds.size.height-removed<20) {
        AMChangeSettingsView(row,card,card.frame,YES);
        return card.frame.size.height;
    }
    CGFloat offset=0;
    for (UIView *v in children) {
        if (v.hidden) continue;
        if ([targets containsObject:v]) {
            offset+=v.frame.size.height;
            AMChangeSettingsView(row,v,v.frame,YES);
        } else if (offset>0 && v.frame.size.width>parent.bounds.size.width*0.7) {
            AMChangeSettingsView(row,v,CGRectOffset(v.frame,0,-offset),NO);
        }
    }
    return removed;
}


static BOOL AMMountSettingsCard(UIView *account) {
    UIView *host=account.superview;
    if (!host || [account isKindOfClass:AMInlineSettingsRow.class] || !account.window || account.hidden || account.alpha<0.01 ||
        !CGAffineTransformIsIdentity(account.transform)) return NO;
    UIScrollView *scroll=nil;
    for (UIView *p=host;p;p=p.superview) {
        if (p.hidden || p.alpha<0.01 || [p isKindOfClass:UITableView.class] ||
            [p isKindOfClass:UICollectionView.class]) return NO;
        if ([p isKindOfClass:UIScrollView.class]) { scroll=(UIScrollView *)p; break; }
    }
    if (!scroll || objc_getAssociatedObject(scroll,&AMSettingsFallback) ||
        [host isKindOfClass:UIStackView.class] || !CGAffineTransformIsIdentity(host.transform)) return NO;
    CGRect a=account.frame;
    CGFloat width=scroll.bounds.size.width;
    if (a.size.height<46 || a.size.height>62 || fabs(a.size.width-width+16)>6) return NO;
    for (UIView *v in host.subviews) {
        if ([v isKindOfClass:AMInlineSettingsRow.class]) {
            AMInlineSettingsRow *row=(AMInlineSettingsRow *)v;
            if (row.accountCard==account) return YES;
            if (row.accountCard.superview==host) return NO;
            [row removeFromSuperview];
        }
    }
    UILabel *sample=nil;
    if (!AMCardContains(account,[NSSet setWithObjects:@"账号与安全",@"帐号与安全",nil],&sample)) return NO;
    NSMutableArray<UIView *> *below=[NSMutableArray array];
    UIView *next=nil;
    BOOL settings=NO;
    for (UIView *v in host.subviews) {
        if (v==account || v.hidden || v.frame.size.width<width*0.65 || CGRectGetMaxY(v.frame)<=a.origin.y+1) continue;
        if (CGRectGetMinY(v.frame)<CGRectGetMaxY(a)-1 || !CGAffineTransformIsIdentity(v.transform)) return NO;
        if (!next || v.frame.origin.y<next.frame.origin.y) next=v;
        [below addObject:v];
        if (AMCardContains(v,[NSSet setWithObjects:@"存储空间",@"关于高德地图",@"手机车机互联",nil],NULL)) settings=YES;
    }
    if (!settings || !next || !AMCardContains(next,[NSSet setWithObjects:@"足迹设置",@"地点与足迹",nil],NULL)) return NO;
    CGFloat gap=CGRectGetMinY(next.frame)-CGRectGetMaxY(a);
    if (gap<3 || gap>16) return NO;
    CGFloat delta=a.size.height+gap;
    AMInlineSettingsRow *row=[[AMInlineSettingsRow alloc] initWithFrame:CGRectOffset(a,0,delta)];
    row.accessibilityIdentifier=@"AMPluginEntry";
    row.accountCard=account;
    row.list=scroll;
    row.changes=[NSMapTable weakToStrongObjectsMapTable];
    row.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    UIColor *fill=account.backgroundColor;
    row.backgroundColor=(fill && CGColorGetAlpha(fill.CGColor)>0.01) ? fill : UIColor.secondarySystemGroupedBackgroundColor;
    row.layer.cornerRadius=account.layer.cornerRadius ?: 8;
    UILabel *caption=[[UILabel alloc] initWithFrame:CGRectMake(12,0,MAX(0.0,a.size.width-44),a.size.height)];
    caption.autoresizingMask=UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    caption.font=sample.font ?: [UIFont systemFontOfSize:16];
    caption.textColor=sample.textColor ?: UIColor.labelColor;
    caption.highlightedTextColor=UIColor.secondaryLabelColor;
    caption.text=@"人民的高德";
    caption.userInteractionEnabled=NO;
    caption.isAccessibilityElement=NO;
    row.accessibilityLabel=caption.text;
    row.caption=caption;
    [row addSubview:caption];
    UIImageView *arrow=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    arrow.frame=CGRectMake(a.size.width-24,(a.size.height-14)/2,12,14);
    arrow.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin;
    arrow.contentMode=UIViewContentModeScaleAspectFit;
    arrow.tintColor=UIColor.tertiaryLabelColor;
    [row addSubview:arrow];
    [row addTarget:row action:@selector(openPanel) forControlEvents:UIControlEventTouchUpInside];
    NSMutableIndexSet *enabled=[NSMutableIndexSet indexSet];
    for (NSUInteger i=0;i<AMHideTitles().count;i++)
        if (AMGet(AMHideKey(i),NO)) [enabled addIndex:i];
    row.originalHeight=scroll.contentSize.height;
    [host addSubview:row];
    if (!AMMountedEntries) AMMountedEntries=[NSHashTable weakObjectsHashTable];
    [AMMountedEntries addObject:row];
    if (!AMSettingsLists) AMSettingsLists=[NSHashTable weakObjectsHashTable];
    [AMSettingsLists addObject:scroll];
    [NSNotificationCenter.defaultCenter addObserver:row selector:@selector(refreshVisibility:) name:@"AMSettingsVisibilityChanged" object:nil];
    // The navigation section precedes the account card in both AJX layouts.
    CGFloat navOffset=0;
    if ([enabled containsIndex:AMNavigationSection]) {
        for (UIView *v in host.subviews) {
            CGRect f=v.frame;
            CGFloat spacing=a.origin.y-CGRectGetMaxY(f);
            if ((v.hidden && ![AMNavSuppressed containsObject:v]) || !CGAffineTransformIsIdentity(v.transform) ||
                fabs(f.origin.x-a.origin.x)>3 || fabs(f.size.width-a.size.width)>4 ||
                fabs(spacing-gap)>2 || f.size.height<100 || f.size.height>300) continue;
            BOOL knownLayout=[NSStringFromClass(v.class) hasPrefix:@"AJX"] &&
                (fabs(f.size.height-198)<4 || fabs(f.size.height-217)<4);
            if (![AMNavSuppressed containsObject:v] && !knownLayout && !AMCardContains(v,[NSSet setWithObjects:@"导航",@"全部导航设置",@"车道级导航",@"避开限行",nil],NULL)) continue;
            navOffset=a.origin.y-f.origin.y;
            AMChangeSettingsView(row,v,f,YES);
            break;
        }
    }
    if (!navOffset && [enabled containsIndex:0]) {
        for (UIView *v in host.subviews) {
            if (CGRectGetMaxY(v.frame)>a.origin.y+1 || v.frame.size.width<width*0.8) continue;
            UIView *link=AMSettingTarget(v,0);
            if (link) AMChangeSettingsView(row,link,link.frame,YES);
        }
    }
    if ([enabled containsIndex:1]) {
        AMChangeSettingsView(row,account,a,YES);
        row.frame=a;
        delta=0;
    }
    if (navOffset>0) {
        if (![enabled containsIndex:1])
            AMChangeSettingsView(row,account,CGRectOffset(a,0,-navOffset),NO);
        row.frame=CGRectOffset(row.frame,0,-navOffset);
        delta-=navOffset;
    }
    [below sortUsingComparator:^NSComparisonResult(UIView *left, UIView *right) {
        return [@(left.frame.origin.y) compare:@(right.frame.origin.y)];
    }];
    for (UIView *v in below) {
        CGRect frame=v.frame;
        // Keep the legacy 184pt mixed list under its individual row switches.
        if (v==next && [enabled containsIndex:AMPlacesSection] &&
            (fabs(frame.size.height-172)<=3 || AMCardContains(v,[NSSet setWithObject:@"地点与足迹"],NULL))) {
            AMChangeSettingsView(row,v,frame,YES);
            delta-=frame.size.height+gap;
            continue;
        }
        CGFloat removed=AMCollapseSettings(row,v,enabled);
        if (v.hidden) { delta-=frame.size.height+gap; continue; }
        frame.origin.y+=delta;
        frame.size.height-=removed;
        AMChangeSettingsView(row,v,frame,NO);
        delta-=removed;
    }
    if (host!=scroll) {
        CGRect frame=host.frame;
        frame.size.height=MAX(CGRectGetMaxY(row.frame),frame.size.height+delta);
        AMChangeSettingsView(row,host,frame,NO);
    }
    row.appliedHeight=MAX(0.0,row.originalHeight+delta);
    scroll.contentSize=CGSizeMake(scroll.contentSize.width,row.appliedHeight);
    [host bringSubviewToFront:row];
    return YES;
}

// Some AJX pages draw text in layers and add several wrappers per section.
static char AMSettingsPending, AMSettingsHidden, AMSettingsImmediate;

static NSString *AMRowString(UIView *v) {
    NSString *s=nil;
    if ([v isKindOfClass:UILabel.class]) s=((UILabel *)v).text;
    else if ([NSStringFromClass(v.class) hasPrefix:@"AJX"]) {
        if ([NSStringFromClass(v.class) containsString:@"Label"])
            s=AMText(AMReadObject(v,@"text")) ?: AMText(AMReadObject(v,@"attributedText"));
        if (!s.length && [v.layer isKindOfClass:CATextLayer.class]) s=AMText(((CATextLayer *)v.layer).string);
        if (!s.length && !v.subviews.count) {
            id model=AMReadObject(AMReadObject(v,@"element"),@"propertyModel");
            id props=AMReadObject(model,@"attributeProps");
            if ([props isKindOfClass:NSDictionary.class]) s=AMText(props[@"text"]) ?: AMText(props[@"title"]);
        }
    }
    return AMText(s) ?: AMText(v.accessibilityLabel);
}
// Identify the navigation card from its own subtree, independent of account rows.

static char AMNavPending;
static BOOL AMNavShape(UIView *v) {
    CGFloat width=v.window.bounds.size.width;
    CGSize z=v.bounds.size;
    return width>=280 && z.height>=135 && z.height<=295 &&
        z.width>=width*.87 && z.width<=width+1 &&
        [NSStringFromClass(v.class) hasPrefix:@"AJX"] && ![v isKindOfClass:UIScrollView.class];
}
static BOOL AMNavSignature(UIView *card) {
    if (!AMNavShape(card)) return NO;
    BOOL lane=NO,limit=NO,heading=NO,voice=NO,car=NO;
    NSMutableArray<UIView *> *q=[NSMutableArray arrayWithObject:card];
    for (NSUInteger i=0;i<q.count && i<128;i++) {
        UIView *v=q[i];
        if ([v isKindOfClass:AMInlineSettingsRow.class] ||
            [v.accessibilityIdentifier isEqualToString:@"AMPluginEntry"]) return NO;
        NSString *t=AMRowString(v);
        if ([t isEqualToString:@"账号与安全"] || [t isEqualToString:@"地点与足迹"]) return NO;
        lane |= [t isEqualToString:@"车道级导航"];
        limit |= [t isEqualToString:@"避开限行"];
        heading |= [t isEqualToString:@"导航"] || [t isEqualToString:@"全部导航设置"];
        voice |= [t isEqualToString:@"语音包"];
        car |= [t isEqualToString:@"车标"] || [t isEqualToString:@"3D车标"] || [t isEqualToString:@"皮肤"];
        for (UIView *child in v.subviews) {
            if (q.count>=128) break;
            [q addObject:child];
        }
    }
    return lane && limit && (heading || (voice && car));
}
// An incomplete AJX section can have its frame before the switch labels arrive.
static BOOL AMNavBesideAccount(UIView *card) {
    if (!AMNavShape(card) || card.superview.subviews.count>48) return NO;
    CGRect f=card.frame;
    if (fabs(f.size.width-card.window.bounds.size.width+16)>5 ||
        (fabs(f.size.height-198)>4 && fabs(f.size.height-217)>4)) return NO;
    for (UIView *sibling in card.superview.subviews) {
        CGRect a=sibling.frame;
        CGFloat gap=CGRectGetMinY(a)-CGRectGetMaxY(f);
        if (gap<3 || gap>16 || fabs(a.size.height-52)>3 ||
            fabs(a.origin.x-f.origin.x)>3 || fabs(a.size.width-f.size.width)>4 ||
            ![NSStringFromClass(sibling.class) hasPrefix:@"AJX"]) continue;
        for (UIView *entry in AMMountedEntries.allObjects)
            if (entry.superview==card.superview && ((AMInlineSettingsRow *)entry).accountCard==sibling) return YES;
        if (!sibling.hidden && AMCardContains(sibling,[NSSet setWithObjects:@"账号与安全",@"帐号与安全",nil],NULL)) return YES;
    }
    return NO;
}
static void AMApplyNavCard(UIView *card) {
    if (!card.window || (card.hidden && [AMNavSuppressed containsObject:card]) ||
        (!AMNavSignature(card) && !AMNavBesideAccount(card))) return;
    if (!AMNavCards) AMNavCards=[NSHashTable weakObjectsHashTable];
    [AMNavCards addObject:card];
    if (!AMGet(AMHideKey(AMNavigationSection),NO) || card.hidden) return;
    if (!AMNavSuppressed) AMNavSuppressed=[NSHashTable weakObjectsHashTable];
    [AMNavSuppressed addObject:card];
    card.hidden=YES;
}
static void AMCheckNavAnchor(UIView *label) {
    if (!label.window || label.bounds.size.height>64) return;
    NSString *t=AMRowString(label);
    BOOL account=[t isEqualToString:@"账号与安全"] || [t isEqualToString:@"帐号与安全"];
    if (!account && ![t isEqualToString:@"车道级导航"] && ![t isEqualToString:@"避开限行"] &&
        ![t isEqualToString:@"全部导航设置"]) return;
    if (!AMGet(AMHideKey(AMNavigationSection),NO)) return;
    for (UIView *p=label.superview;p && p!=label.window;p=p.superview) {
        if ([p isKindOfClass:UIScrollView.class] || p.bounds.size.height>300) break;
        if (account) {
            if (fabs(p.bounds.size.height-52)>3 || fabs(p.bounds.size.width-label.window.bounds.size.width+16)>5 ||
                p.superview.subviews.count>48) continue;
            for (UIView *candidate in p.superview.subviews) {
                CGFloat gap=p.frame.origin.y-CGRectGetMaxY(candidate.frame);
                if (gap>=3 && gap<=16 && AMNavShape(candidate) && !candidate.hidden) AMApplyNavCard(candidate);
            }
        } else if (AMNavShape(p) && !p.hidden) AMApplyNavCard(p);
    }
}
static void AMQueueNavCard(UIView *card) {
    if (!AMNavShape(card) || !AMGet(AMHideKey(AMNavigationSection),NO)) return;
    // Suppress before the current transaction commits, even during a pending retry.
    if (card.hidden && [AMNavSuppressed containsObject:card]) return;
    AMApplyNavCard(card);
    if (card.hidden || objc_getAssociatedObject(card,&AMNavPending)) return;
    objc_setAssociatedObject(card,&AMNavPending,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakCard=card;
    dispatch_async(dispatch_get_main_queue(),^{
        UIView *v=weakCard;
        if (!v) return;
        objc_setAssociatedObject(v,&AMNavPending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        AMApplyNavCard(v);
    });
}
// AJX can replay the original layout after the first inline mount.
static BOOL AMReconcileSettingsRow(UIScrollView *list) {
    for (UIView *entry in AMMountedEntries.allObjects) {
        AMInlineSettingsRow *row=(AMInlineSettingsRow *)entry;
        if (row.list!=list || ![row isDescendantOfView:list]) continue;
        UIView *host=row.superview;
        if (!row.accountCard || row.accountCard.superview!=host) {
            [row removeFromSuperview];
            continue;
        }
        for (UIView *v in row.changes.keyEnumerator) {
            if (v!=host && ![v isDescendantOfView:host]) continue;
            NSArray *change=[row.changes objectForKey:v];
            if ([change[2] boolValue]) {
                if (!v.hidden) v.hidden=YES;
            } else if (CGRectEqualToRect(v.frame,[change[0] CGRectValue]) &&
                       !CGRectEqualToRect(v.frame,[change[1] CGRectValue])) {
                v.frame=[change[1] CGRectValue];
            }
        }
        // A replacement navigation card may now occupy the old entry slot.
        for (UIView *card in host.subviews) {
            if (card==row || card.hidden || card.bounds.size.height<100 ||
                card.bounds.size.height>300 || card.bounds.size.width<list.bounds.size.width*.82 ||
                !CGRectIntersectsRect(row.frame,card.frame) ||
                ![NSStringFromClass(card.class) hasPrefix:@"AJX"]) continue;
            if (!AMCardContains(card,[NSSet setWithObjects:@"车道级导航",@"避开限行",@"全部导航设置",nil],NULL)) continue;
            if (AMGet(AMHideKey(AMNavigationSection),NO)) {
                AMChangeSettingsView(row,card,card.frame,YES);
            } else {
                [row removeFromSuperview];
                return NO;
            }
        }
        if (row.hidden) row.hidden=NO;
        if (host.subviews.lastObject!=row) [host bringSubviewToFront:row];
        if (fabs(list.contentSize.height-row.originalHeight)<.1 &&
            fabs(row.originalHeight-row.appliedHeight)>.1)
            list.contentSize=CGSizeMake(list.contentSize.width,row.appliedHeight);
        return YES;
    }
    return NO;
}
static void AMResolveList(UIScrollView *list) {
    if (!list.window || list.hidden || list.bounds.size.width<280 || list.bounds.size.height<240) return;
    if (AMReconcileSettingsRow(list)) {
        for (UIView *card in AMNavCards.allObjects)
            if (!card.hidden && [card isDescendantOfView:list]) AMQueueNavCard(card);
        return;
    }
    NSHashTable<UIView *> *prior=objc_getAssociatedObject(list,&AMSettingsHidden);
    for (UIView *v in prior) if ([v isDescendantOfView:list]) v.hidden=NO;
    [prior removeAllObjects];
    UIButton *oldButton=objc_getAssociatedObject(list,&AMSettingsFallback);
    NSMutableArray<UIView *> *nodes=[NSMutableArray arrayWithObject:list];
    NSMutableDictionary<NSNumber *,UIView *> *rows=[NSMutableDictionary dictionary];
    CGFloat w=list.bounds.size.width;
    NSMutableArray<UIView *> *cards=[NSMutableArray array];
    BOOL lane=NO,restriction=NO,navLink=NO;
    UIView *navCard=nil;
    for (NSUInteger i=0;i<nodes.count && i<1800;i++) {
        UIView *v=nodes[i];
        if (v==oldButton || (v.hidden && ![AMNavSuppressed containsObject:v]) || v.alpha<0.01) continue;
        if ([v isKindOfClass:AMInlineSettingsRow.class]) return;
        if (v!=list && [v isKindOfClass:UIScrollView.class] && v.bounds.size.height>240) continue;
        [nodes addObjectsFromArray:v.subviews];
        CGFloat h=v.bounds.size.height;
        if (fabs(v.bounds.size.width-w+16)<4 && h>=49 && h<=192 &&
            [NSStringFromClass(v.class) hasPrefix:@"AJX"]) [cards addObject:v];
        if (h>64 || v==list || h<10) continue;
        NSString *label=AMRowString(v);
        if (!label.length) continue;
        if ([label isEqualToString:@"车道级导航"]) lane=YES;
        if ([label isEqualToString:@"全部导航设置"]) navLink=YES;
        if ([label isEqualToString:@"避开限行"]) {
            restriction=YES;
            for (UIView *p=v.superview;p && p!=list;p=p.superview) {
                if (p.bounds.size.height>300) break;
                if (p.bounds.size.height>=100 && fabs(p.bounds.size.width-w+16)<6 &&
                    [NSStringFromClass(p.class) hasPrefix:@"AJX"]) { navCard=p; break; }
            }
        }
        NSUInteger idx=[AMHideTitles() indexOfObject:label];
        if ([label isEqualToString:@"帐号与安全"]) idx=1;
        if (idx>=AMNavigationSection) continue;
        for (UIView *p=v;p && p!=list;p=p.superview) {
            CGSize size=p.bounds.size;
            if (size.height>66) break;
            if (idx==0 ? (size.width>=72 && size.width<w*0.6 && size.height>=14) :
                (size.width>=w*0.85 && size.height>=38)) rows[@(idx)]=p;
        }
    }
    // Require the full section sequence and the separate switch-account card.
    // Recover the 44pt row wrappers when AJX exposes no UILabel text.
    if (cards.count>=5 && cards.count<=100) for (UIView *account in cards) {
        if (fabs(account.bounds.size.height-52)>2) continue;
        CGRect a=[account convertRect:account.bounds toView:list];
        if (fabs(a.origin.x-8)>3) continue;
        for (NSArray<NSNumber *> *heights in @[@[@172,@96,@184,@96],@[@184,@184,@96]]) {
            NSMutableArray<UIView *> *sections=[NSMutableArray array];
            CGFloat y=CGRectGetMaxY(a)+8;
            for (NSNumber *height in [heights arrayByAddingObject:@52]) {
                UIView *match=nil;
                for (UIView *card in cards) {
                    if (fabs(card.bounds.size.height-height.doubleValue)>3) continue;
                    CGRect r=[card convertRect:card.bounds toView:list];
                    if (fabs(r.origin.x-a.origin.x)<2 && fabs(r.origin.y-y)<3) { match=card; break; }
                }
                if (!match) break;
                [sections addObject:match];
                y=CGRectGetMaxY([match convertRect:match.bounds toView:list])+8;
            }
            if (sections.count!=heights.count+1) continue;
            BOOL confirmed=rows.count>=2 || AMCardContains(sections.lastObject,[NSSet setWithObject:@"切换账号"],NULL) ||
                AMCardContains(list.superview,[NSSet setWithObject:@"设置"],NULL);
            NSMutableDictionary<NSNumber *,UIView *> *geometry=[NSMutableDictionary dictionary];
            geometry[@1]=account;
            NSArray<NSArray *> *groups=heights.count==4 ? @[@[@2],@[@4,@5],@[@6,@7,@8,@9],@[@10,@11]] :
                @[@[@2,@3,@4,@5],@[@6,@7,@8,@9],@[@10,@11]];
            for (NSUInteger k=0;k<groups.count;k++) {
                UIView *section=sections[k];
                for (NSUInteger n=0;n<groups[k].count;n++) {
                    NSNumber *key=groups[k][n];
                    CGFloat cy=groups[k].count==1 ? 138 : 26+44*n;
                    for (UIView *item in nodes) {
                        if (fabs(item.bounds.size.height-44)>2 || item.bounds.size.width<w-25 ||
                            ![item isDescendantOfView:section]) continue;
                        if (fabs(CGRectGetMidY([item convertRect:item.bounds toView:section])-cy)<3) {
                            geometry[key]=item; break;
                        }
                    }
                }
            }
            if (!confirmed && geometry.count!=(heights.count==4 ? 10u : 11u)) continue;
            [rows addEntriesFromDictionary:geometry];
            break;
        }
        if (rows[@1]==account && rows.count>=6) break;
    }
    BOOL hasTail=rows[@8] || rows[@9] || rows[@11];
    BOOL settingsList=rows.count>=3 && hasTail && (rows[@1] || rows[@2] ||
        (rows[@6] && rows[@10] && rows[@11]));
    // A shortened settings page can contain only navigation and account.
    BOOL shortList=rows[@1] && ((lane && restriction) || (rows[@0] && (lane || restriction)));
    BOOL navOnly=!rows[@1] && !hasTail && lane && restriction && navCard &&
        (AMNavSignature(navCard) || (navLink && [AMSettingsLists containsObject:list]));
    if (navCard) AMQueueNavCard(navCard);
    if (!settingsList && !shortList && !navOnly) return;
    if (oldButton.superview==list && oldButton.tag==73142) {
        UIEdgeInsets inset=list.contentInset;
        inset.bottom-=60;
        list.contentInset=inset;
    }
    [oldButton removeFromSuperview];
    objc_setAssociatedObject(list,&AMSettingsFallback,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!AMSettingsLists) AMSettingsLists=[NSHashTable weakObjectsHashTable];
    [AMSettingsLists addObject:list];
    UIView *account=rows[@1];
    for (NSNumber *key in rows)
        objc_setAssociatedObject(rows[key],&AMResolvedIndex,key,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL mounted=account && AMMountSettingsCard(account);
    for (UIView *item in rows.allValues)
        objc_setAssociatedObject(item,&AMResolvedIndex,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (mounted) return;
    if (!prior) {
        prior=[NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(list,&AMSettingsHidden,prior,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (NSNumber *key in rows) {
        UIView *target=rows[key];
        if (target.hidden || !AMGet(AMHideKey(key.unsignedIntegerValue),NO)) continue;
        [prior addObject:target];
        target.hidden=YES;
    }
    {
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
        button.accessibilityIdentifier=@"AMPluginEntry";
        button.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
        button.layer.cornerRadius=8;
        button.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeft;
        [button setTitle:@"   人民的高德" forState:UIControlStateNormal];
        button.tintColor=UIColor.labelColor;
        [button addAction:[UIAction actionWithHandler:^(UIAction *action) {
            UIView *sender=(UIView *)action.sender;
            if (sender.window) AMPresentSettings(sender.window);
        }] forControlEvents:UIControlEventTouchUpInside];
        if (navOnly && AMGet(AMHideKey(AMNavigationSection),NO)) {
            CGRect f=[navCard convertRect:navCard.bounds toView:list];
            [prior addObject:navCard];
            navCard.hidden=YES;
            button.frame=CGRectMake(8,f.origin.y,w-16,52);
            [list addSubview:button];
        } else if (account && [prior containsObject:account]) {
            button.frame=account.frame;
            [account.superview addSubview:button];
        } else {
            button.tag=73142;
            CGFloat y=list.contentSize.height+4;
            if (navOnly) y=CGRectGetMaxY([navCard convertRect:navCard.bounds toView:list])+8;
            if (shortList && !hasTail && account) {
                CGFloat after=CGRectGetMaxY([account convertRect:account.bounds toView:list])+8;
                BOOL clear=YES;
                for (UIView *card in cards) {
                    if (card.hidden || card==account) continue;
                    if (CGRectIntersectsRect([card convertRect:card.bounds toView:list],CGRectMake(8,after,w-16,52))) { clear=NO; break; }
                }
                if (clear && after<=y+4) y=after;
            }
            button.frame=CGRectMake(8,y,w-16,52);
            UIEdgeInsets inset=list.contentInset;
            inset.bottom+=60;
            list.contentInset=inset;
            [list addSubview:button];
        }
        objc_setAssociatedObject(list,&AMSettingsFallback,button,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void AMQueueSettingsList(UIView *source) {
    for (UIView *p=source;p;p=p.superview) {
        if (![p isKindOfClass:UIScrollView.class] || p.bounds.size.height<240) continue;
        if (objc_getAssociatedObject(p,&AMSettingsPending)) {
            // Coalesce late arrivals for one main-queue turn, not the whole retry window.
            if (objc_getAssociatedObject(p,&AMSettingsImmediate)) return;
            objc_setAssociatedObject(p,&AMSettingsImmediate,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIScrollView *pendingList=(UIScrollView *)p;
            dispatch_async(dispatch_get_main_queue(), ^{
                UIScrollView *list=pendingList;
                if (!list) return;
                objc_setAssociatedObject(list,&AMSettingsImmediate,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (list.window && !list.dragging && !list.decelerating && !list.tracking) AMResolveList(list);
            });
            return;
        }
        objc_setAssociatedObject(p,&AMSettingsPending,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIScrollView *weakList=(UIScrollView *)p;
        for (NSNumber *delay in @[@0.0,@0.05,@0.55]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay.doubleValue*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                UIScrollView *list=weakList;
                if (!list) return;
                if (delay.doubleValue>0.5) objc_setAssociatedObject(list,&AMSettingsPending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (list.window && !list.dragging && !list.decelerating && !list.tracking) AMResolveList(list);
            });
        }
        return;
    }
}

static char AMSettingsFirstLayout;
static void AMSettingsBeforeDisplay(UIViewController *controller) {
    UIView *root=controller.viewIfLoaded;
    if (!root.window) return;
    NSUInteger pass=[objc_getAssociatedObject(root,&AMSettingsFirstLayout) unsignedIntegerValue];
    if (pass>=3) return;
    objc_setAssociatedObject(root,&AMSettingsFirstLayout,@(pass+1),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray<UIView *> *q=[NSMutableArray arrayWithObject:root];
    for (NSUInteger i=0;i<q.count && i<240;i++) {
        UIView *v=q[i];
        if (v.hidden || v.alpha<.01) continue;
        if (AMNavShape(v) && AMGet(AMHideKey(AMNavigationSection),NO)) AMApplyNavCard(v);
        if ([v isKindOfClass:UIScrollView.class] && ![v isKindOfClass:UITableView.class] &&
            ![v isKindOfClass:UICollectionView.class] && v.bounds.size.height>=240 &&
            v.bounds.size.width>=root.bounds.size.width*.85) {
            UIScrollView *list=(UIScrollView *)v;
            if (!list.tracking && !list.decelerating) AMResolveList(list);
            if ([AMSettingsLists containsObject:list]) {
                objc_setAssociatedObject(root,&AMSettingsFirstLayout,@3,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                return;
            }
        }
        if (q.count+v.subviews.count<=320) [q addObjectsFromArray:v.subviews];
    }
}
static void AMFindSettingsCard(UIView *root) {
    if (!root.window) return;
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:root];
    for (NSUInteger i=0;i<queue.count && i<900;i++) {
        UIView *v=queue[i];
        if (v.hidden || v.alpha<0.01) continue;
        if ([v isKindOfClass:UIScrollView.class]) AMQueueSettingsList(v);
        if (v.bounds.size.height>=46 && v.bounds.size.height<=62 && AMMountSettingsCard(v)) return;
        [queue addObjectsFromArray:v.subviews];
    }
}

#import "Sources/AMExtraVisibility.h"

// Only route rejected hits to this inert target. Never cover visible buttons or
// claim a point the original bar would have passed through.
static char AMTabGapKey;
static UIView *AMTabGapTarget(UIView *bar) {
    UIView *gap=objc_getAssociatedObject(bar,&AMTabGapKey);
    return gap.superview==bar ? gap : nil;
}
%group AM_AICompactLayout
%hook WINTabBar
- (id)amap_resolvedButtonFramesForCount:(NSInteger)count {
    if (count == 5 && AMCompactActive((UIView *)self)) return %orig((NSInteger)AMCompactState((UIView *)self).visibleItems.count);
    return %orig;
}
- (CGRect)amapItemFrameAtIndex:(NSInteger)index totalCount:(NSInteger)count buttonFrames:(id)frames platter:(CGRect)platter {
    if (count == 5 && index >= 0 && index < 5 && AMCompactActive((UIView *)self)) {
        AMCompactTabState *state = AMCompactState((UIView *)self);
        if ([state.removedIndices containsIndex:(NSUInteger)index]) return CGRectZero;
        NSInteger mapped = index - (NSInteger)[state.removedIndices countOfIndexesInRange:NSMakeRange(0, (NSUInteger)index)];
        NSInteger visibleCount = (NSInteger)state.visibleItems.count;
        id usable = [frames isKindOfClass:NSArray.class] && [frames count] == (NSUInteger)visibleCount ? frames : nil;
        return %orig(mapped, visibleCount, usable, platter);
    }
    return %orig;
}
%end
%end
static BOOL AMCurrentTabDisabled(NSUInteger index) {
    return [AMExtraEnabled containsIndex:300+index];
}
%group AM_ExtraTabs
%hook WINTabBar
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit=%orig;
    UIView *bar=(UIView *)self;
    UIWindow *win=bar.window;
    if (AMCompactActive(bar) || AMCompactState(bar).updating) return hit;
    if (!hit || !win || ![AMExtraEnabled intersectsIndexesInRange:NSMakeRange(301,3)]) return hit;
    CGPoint pos=[bar convertPoint:point toView:win];
    CGFloat width=win.bounds.size.width;
    if (width<=0 || pos.y<win.bounds.size.height-145 || !CGRectContainsPoint(bar.bounds,point)) return hit;
    BOOL compact=NO;
    UIView *target=nil;
    for (UIView *item in AMMovedTabs.allObjects) {
        if (item.hidden || item.alpha<.01 || ![item isDescendantOfView:bar]) continue;
        NSArray *placement=objc_getAssociatedObject(item,&AMTabPlacement);
        if (!placement || fabs(item.center.x-[placement[1] doubleValue])>.5 ||
            fabs(width-[placement[2] doubleValue])>.5) continue;
        compact=YES;
        if (!CGRectContainsPoint(AMRect(item,win),pos)) continue;
        if (hit && [hit isDescendantOfView:item]) return hit;
        UIView *candidate=[item hitTest:[item convertPoint:point fromView:bar] withEvent:event];
        if (candidate && (!target || [candidate isKindOfClass:UIControl.class])) target=candidate;
    }
    if (target) return target;
    if (compact) {
        // An unchanged center item may have no placement record.
        for (UIView *v=hit;v && v!=bar;v=v.superview) {
            if (!AMExtraItem(v) && ![NSStringFromClass(v.class) hasSuffix:@"TabBarButton"]) continue;
            if (v.hidden || !CGRectContainsPoint(AMRect(v,win),pos)) return AMTabGapTarget(bar);
            NSInteger original=lround(AMTabOriginalX(v,win)*5/width-.5);
            if (original>=1 && original<=3 && [AMExtraEnabled containsIndex:300+original]) return AMTabGapTarget(bar);
            return hit;
        }
        return AMTabGapTarget(bar);
    }
    if (pos.x<width*.2 || pos.x>=width*.8) return hit;
    NSUInteger slot=(NSUInteger)(pos.x*5/width);
    return [AMExtraEnabled containsIndex:300+slot] ? AMTabGapTarget(bar) : hit;
}
- (void)layoutSubviews {
    %orig;
    UIView *bar=(UIView *)self;
    AMLiveBar(bar);
    UIControl *gap=objc_getAssociatedObject(bar,&AMTabGapKey);
    if (AMCompactActive(bar) || ![AMExtraEnabled intersectsIndexesInRange:NSMakeRange(301,3)]) {
        if (gap) {
            [gap removeFromSuperview];
            objc_setAssociatedObject(bar,&AMTabGapKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } else if (!gap && bar.window) {
        gap=[[UIControl alloc] initWithFrame:CGRectZero];
        gap.isAccessibilityElement=NO;
        gap.accessibilityElementsHidden=YES;
        objc_setAssociatedObject(bar,&AMTabGapKey,gap,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [bar addSubview:gap];
    }
}
- (void)didMoveToWindow {
    %orig;
    AMExtraAttached((UIView *)self);
}
%end
%end

%group AM_LiveRank
%hook WINAJXCombinedWidgetView
- (void)layoutSubviews {
    %orig;
    AMLiveOrb((UIView *)self);
}
%end
%end

%group AM_LiveLabel
%hook AJXLabel
- (void)didMoveToWindow {
    %orig;
    AMCheckNavAnchor((UIView *)self);
    if (AMLiveAds) AMFeedLabelLayout((UIView *)self);
}
- (void)layoutSubviews {
    %orig;
    AMFeedLabelLayout((UIView *)self);
    UIView *label=(UIView *)self;
    if (!label.window || label.bounds.size.height>64) return;
    NSString *navText=AMRowString(label);
    if ([navText isEqualToString:@"账号与安全"] || [navText isEqualToString:@"帐号与安全"]) {
        AMCheckNavAnchor(label);
        return;
    }
    if ([navText isEqualToString:@"车道级导航"] || [navText isEqualToString:@"避开限行"] ||
        [navText isEqualToString:@"全部导航设置"]) {
        for (UIView *p=label.superview;p && p!=label.window;p=p.superview) {
            if (p.bounds.size.height>295 || [p isKindOfClass:UIScrollView.class]) break;
            if (AMNavShape(p)) { AMQueueNavCard(p); if (p.hidden) break; }
        }
    }
}
%end
%end

%group AM_LiveCells
%hook UICollectionViewCell
- (void)prepareForReuse {
    UIView *card=((UICollectionViewCell *)self).contentView;
    objc_setAssociatedObject(card,&AMFeedChecked,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (AMLiveHidden.count) AMLiveSet(card,NO);
    %orig;
}
- (void)layoutSubviews {
    %orig;
    if (AMLiveAds) AMFeedFirstLayout(((UICollectionViewCell *)self).contentView);
}
%end
%hook UITableViewCell
- (void)prepareForReuse {
    UIView *card=((UITableViewCell *)self).contentView;
    objc_setAssociatedObject(card,&AMFeedChecked,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (AMLiveHidden.count) AMLiveSet(card,NO);
    %orig;
}
- (void)layoutSubviews {
    %orig;
    if (AMLiveAds) AMFeedFirstLayout(((UITableViewCell *)self).contentView);
}
%end
%end

%group AM_InlineAJX
%hook AJXContainerView
- (void)setHidden:(BOOL)hidden {
    if (!hidden && [AMNavSuppressed containsObject:(UIView *)self] &&
        AMGet(AMHideKey(AMNavigationSection),NO) && ((UIView *)self).window) {
        UIView *card=(UIView *)self;
        if (AMNavSignature(card) || AMNavBesideAccount(card)) hidden=YES;
        else { [AMNavSuppressed removeObject:card]; [AMNavCards removeObject:card]; }
    }
    %orig(hidden);
    if (!hidden && AMLiveAds && [AMFeedCards containsObject:(UIView *)self])
        AMFeedQueue((UIView *)self);
    if (!hidden && AMNavCards && [AMNavCards containsObject:(UIView *)self] &&
        AMGet(AMHideKey(AMNavigationSection),NO)) AMQueueNavCard((UIView *)self);
}
- (void)didMoveToWindow {
    %orig;
    AMExtraAttached((UIView *)self);
    UIView *card=(UIView *)self;
    if (!card.window) return;
    if (fabs(card.bounds.size.width-card.window.bounds.size.width+16)<6 &&
        (fabs(card.bounds.size.height-198)<5 || fabs(card.bounds.size.height-217)<5) &&
        AMGet(AMHideKey(AMNavigationSection),NO) && card.subviews.count)
        AMApplyNavCard(card);
    // A late navigation card also invalidates an existing mounted layout.
    if (card.bounds.size.height>=100 && card.bounds.size.height<=300 &&
        fabs(card.bounds.size.width-card.window.bounds.size.width+16)<6) {
        for (UIScrollView *list in AMSettingsLists.allObjects)
            if ([card isDescendantOfView:list]) { AMQueueSettingsList(list); AMQueueNavCard(card); break; }
    }
    // Only an inset account card can anchor the settings list.
    if (!CGRectIsEmpty(card.bounds) && (fabs(card.bounds.size.height-52)>3 ||
        fabs(card.bounds.size.width-card.window.bounds.size.width+16)>5)) return;
    __weak UIView *weakCard=card;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *candidate=weakCard;
        if (!candidate.window || candidate.hidden || fabs(candidate.bounds.size.height-52)>3 ||
            fabs(candidate.bounds.size.width-candidate.window.bounds.size.width+16)>5) return;
        AMMountSettingsCard(candidate);
        AMQueueSettingsList(candidate);
    });
}
- (void)willMoveToSuperview:(UIView *)parent {
    UIView *card=(UIView *)self;
    if (!parent && [AMNavCards containsObject:card]) {
        [AMNavCards removeObject:card];
        if ([AMNavSuppressed containsObject:card]) {
            [AMNavSuppressed removeObject:card];
            card.hidden=NO;
        }
    }
    if (!parent && card.bounds.size.width>=300 && card.bounds.size.height>=46 && card.bounds.size.height<=62) {
        for (UIView *v in card.superview.subviews) {
            if ([v isKindOfClass:AMInlineSettingsRow.class] && ((AMInlineSettingsRow *)v).accountCard==card)
                [v removeFromSuperview];
        }
    }
    %orig;
}
%end
%end

// Persistent access to the plugin's own panel, only in the previously recognized settings controller.
static char AMFixedSettingsAccessKey;
static void AMEnsureSettingsAccess(UIViewController *owner) {
    UIView *root=owner.viewIfLoaded;
    if (!root.window || owner.isBeingDismissed) return;
    AMFindSettingsCard(root);
    UIButton *fixed=objc_getAssociatedObject(owner,&AMFixedSettingsAccessKey);
    if (!owner.navigationController || owner.navigationController.navigationBarHidden) {
        if (!fixed || fixed.superview!=root) {
            [fixed removeFromSuperview];
            fixed=[UIButton buttonWithType:UIButtonTypeSystem];
            fixed.accessibilityIdentifier=@"AMPluginFixedAccess";
            [fixed setTitle:@"人民的高德" forState:UIControlStateNormal];
            fixed.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
            fixed.translatesAutoresizingMaskIntoConstraints=NO;
            [fixed addTarget:owner action:NSSelectorFromString(@"am_openSettings") forControlEvents:UIControlEventTouchUpInside];
            [root addSubview:fixed];
            [NSLayoutConstraint activateConstraints:@[
                [fixed.trailingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.trailingAnchor constant:-14],
                [fixed.topAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor constant:1],
                [fixed.heightAnchor constraintEqualToConstant:44],
                [fixed.widthAnchor constraintGreaterThanOrEqualToConstant:100]
            ]];
            objc_setAssociatedObject(owner,&AMFixedSettingsAccessKey,fixed,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [root bringSubviewToFront:fixed];
        return;
    }
    [fixed removeFromSuperview];
    objc_setAssociatedObject(owner,&AMFixedSettingsAccessKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UINavigationItem *item=owner.navigationItem;
    NSMutableArray<UIBarButtonItem *> *buttons=[NSMutableArray arrayWithArray:item.rightBarButtonItems ?: @[]];
    for (UIBarButtonItem *button in buttons) {
        if (button.target==owner && button.action==NSSelectorFromString(@"am_openSettings")) return;
    }
    UIBarButtonItem *entry=[[UIBarButtonItem alloc] initWithTitle:@"人民的高德" style:UIBarButtonItemStylePlain target:owner action:NSSelectorFromString(@"am_openSettings")];
    [buttons addObject:entry];
    item.rightBarButtonItems=buttons;
}
static void AMInstallSettingsButton(UIViewController *controller) {
    AMFindSettingsCard(controller.viewIfLoaded);
    __weak UIViewController *weakController=controller;
    for (NSNumber *delay in @[@0,@0.18,@0.65]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay.doubleValue*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            UIViewController *owner=weakController;
            AMEnsureSettingsAccess(owner);
        });
    }
}
static void AMOpenSettings(UIViewController *controller) {
    if (controller.presentedViewController || controller.isBeingDismissed) return;
    AMFocusedPanel *vc = [[AMFocusedPanel alloc] initWithStyle:UITableViewStyleGrouped];
    [controller presentViewController:[[UINavigationController alloc] initWithRootViewController:vc] animated:YES completion:nil];
}

%group AM_TASettingViewController
%hook TASettingViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    objc_setAssociatedObject(((UIViewController *)self).viewIfLoaded,&AMSettingsFirstLayout,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    AMInstallSettingsButton(self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    AMSettingsBeforeDisplay((UIViewController *)self);
}
%new
- (void)am_openSettings {
    AMOpenSettings(self);
}
%end
%end

%group AM_LTMSettingViewController
%hook LTMSettingViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    objc_setAssociatedObject(((UIViewController *)self).viewIfLoaded,&AMSettingsFirstLayout,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    AMInstallSettingsButton(self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    AMSettingsBeforeDisplay((UIViewController *)self);
}
%new
- (void)am_openSettings {
    AMOpenSettings(self);
}
%end
%end

// 每个类只安装一次：允许宿主稍后加载 AJX/底栏。
static void AMInstallSplashHooks(void) {
    if (!AMSplashPresenterInstalled && AMMethodMatches(NSClassFromString(@"WINSplashScreenPresenter"), @selector(addSplashViewForResource:creative:sessionId:), 'v', 3)) {
        AMSplashPresenterInstalled = YES;
        %init(AM_WINSplashScreenPresenter);
    }
    Class splash=NSClassFromString(@"WINSplashView");
    if (![splash isSubclassOfClass:UIView.class]) return;
    if (!AMImageSplashReady && AMMethodMatches(splash,@selector(showWithImageData:localPath:creative:),'v',3)) {
        AMImageSplashReady=YES;
        %init(AM_WINSplashView);
    }
    if (!AMVideoSplashReady && AMMethodMatches(splash,@selector(showVideoWithLocalPath:creative:),'v',2)) {
        AMVideoSplashReady=YES;
        %init(AM_VideoSplash);
    }
    AMSplashViewInstalled=AMImageSplashReady || AMVideoSplashReady;
}

static BOOL AMExactMethodEncoding(Class cls, SEL sel, const char *encoding) {
    Method method = class_getInstanceMethod(cls, sel);
    return method && method_getTypeEncoding(method) && strcmp(method_getTypeEncoding(method), encoding) == 0;
}
static void AMInstallLiveHooks(void) {
    AMInstallSplashHooks();
    // Storefront versions omit the leading zero used by some device builds.
    NSString *version=AMDebugVersion();
    BOOL supported=[@[@"17.06.0",@"17.6.0",@"17.07.1",@"17.7.1"] containsObject:version];
    Class widget=NSClassFromString(@"WINAJXCombinedWidgetView");
    if (!AMWidgetReady && supported && [widget isSubclassOfClass:UIView.class] &&
        AMMethodMatches(widget,@selector(shouldShowItemForModel:),'B',1)) {
        AMWidgetReady=YES;
        %init(AM_FocusedAds);
    }
    static BOOL rankReady=NO, labelReady=NO;
    if (!rankReady && supported && [widget isSubclassOfClass:UIView.class] && AMMethodMatches(widget,@selector(layoutSubviews),'v',0)) {
        rankReady=YES;
        %init(AM_LiveRank);
    }
    Class labelClass=NSClassFromString(@"AJXLabel");
    if (!labelReady && [labelClass isSubclassOfClass:UIView.class] && AMMethodMatches(labelClass,@selector(layoutSubviews),'v',0)) {
        labelReady=YES;
        %init(AM_LiveLabel);
    }
    Class barClass=NSClassFromString(@"WINTabBar");
    if (supported && [barClass isSubclassOfClass:UIView.class]) {
        if (!AMAICompactHooks &&
            AMExactMethodEncoding(barClass, @selector(amap_resolvedButtonFramesForCount:), "@24@0:8q16") &&
            AMExactMethodEncoding(barClass, @selector(amapItemFrameAtIndex:totalCount:buttonFrames:platter:), "{CGRect={CGPoint=dd}{CGSize=dd}}72@0:8q16q24@32{CGRect={CGPoint=dd}{CGSize=dd}}40")) {
            %init(AM_AICompactLayout);
            AMAICompactHooks = YES;
        }
    }
    static BOOL tabReady=NO;
    Class tabClass=NSClassFromString(@"WINTabBar");
    if (!tabReady && [tabClass isSubclassOfClass:UIView.class] &&
        AMMethodMatches(tabClass,@selector(didMoveToWindow),'v',0)) {
        tabReady=YES;
        %init(AM_ExtraTabs);
    }
    static BOOL inlineReady=NO;
    Class container=NSClassFromString(@"AJXContainerView");
    if (!inlineReady && [container isSubclassOfClass:UIView.class] &&
        AMMethodMatches(container,@selector(didMoveToWindow),'v',0) &&
        AMMethodMatches(container,@selector(willMoveToSuperview:),'v',1)) {
        inlineReady=YES;
        %init(AM_InlineAJX);
    }
    Class ta=NSClassFromString(@"TASettingViewController");
    Class ltm=NSClassFromString(@"LTMSettingViewController");
    if (!AMTAReady && [ta isSubclassOfClass:UIViewController.class] &&
        !class_getInstanceMethod(ta,@selector(am_openSettings))) {
        AMTAReady=YES;
        %init(AM_TASettingViewController);
    }
    if (!AMLTMReady && [ltm isSubclassOfClass:UIViewController.class] &&
        !class_getInstanceMethod(ltm,@selector(am_openSettings))) {
        AMLTMReady=YES;
        %init(AM_LTMSettingViewController);
    }
}

%ctor {
    if (!AMHostMatches()) return;
    [NSNotificationCenter.defaultCenter addObserverForName:@"AMSettingsVisibilityChanged" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!AMGet(AMHideKey(AMNavigationSection),NO)) {
                AMRestoreNavigationIfDisabled();
            } else {
                for (UIView *card in AMNavCards.allObjects) AMQueueNavCard(card);
            }
            for (UIScrollView *list in AMSettingsLists.allObjects) AMQueueSettingsList(list);
        });
    }];
    AMExtraRefresh();
    AMLifecycleInstall(^{ AMRefreshEntrypoints(); });
    %init(AM_LiveCells);
    %init(AM_FocusedCoupons);
    AMInstallLiveHooks();
    dispatch_async(dispatch_get_main_queue(), ^{ AMStartEntrypoints(); });
}
