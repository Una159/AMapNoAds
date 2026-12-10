#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <substrate.h>
#import <string.h>
#import <CommonCrypto/CommonDigest.h>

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
    return [key isEqualToString:@"master"] || [key isEqualToString:@"splash"] || [key isEqualToString:@"homeFeedCollapse"] || [key hasPrefix:@"group."] || [key isEqualToString:@"liquidGlass"];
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

static NSString *AMDebugRuntimeRuleKey(NSDictionary *rule) {
    NSArray *geometry = [rule[@"geometry"] isKindOfClass:NSArray.class] ? rule[@"geometry"] : @[];
    NSMutableArray *q = [NSMutableArray array];
    for (NSUInteger i=0; i<MIN((NSUInteger)4, geometry.count); i++)
        [q addObject:@(llround([geometry[i] doubleValue] * 100.0))];
    NSString *first = [rule[@"path"] isKindOfClass:NSArray.class] ? [rule[@"path"] firstObject] : @"";
    return [NSString stringWithFormat:@"%@|%@|%@|%@|%@|%@|%@",
        rule[@"tab"] ?: @(-1), rule[@"group"] ?: @"-", rule[@"scope"] ?: @"-",
        rule[@"mode"] ?: @"hide", first ?: @"-", rule[@"sourceKey"] ?: @"-", q];
}
static NSInteger AMDebugRulePriority(NSDictionary *rule) {
    NSInteger p = [rule[@"selectorVersion"] integerValue] >= 2 ? 1000 : 0;
    if ([rule[@"stable"] isKindOfClass:NSDictionary.class]) p += 300;
    if ([rule[@"sourceKey"] isKindOfClass:NSString.class]) p += 120;
    p += MIN(99, MAX(0, [rule[@"confidence"] integerValue]));
    if ([rule[@"id"] isEqual:AMDebugPreview[@"id"]]) p += 5000;
    return p;
}
static NSArray<NSDictionary *> *AMDebugBudgetRules(NSArray<NSDictionary *> *rules, NSUInteger budget,
                                                   NSMutableDictionary<NSString *, NSString *> *states,
                                                   NSUInteger *deduped, NSUInteger *budgetSkipped) {
    NSMutableDictionary<NSString *, NSDictionary *> *bestByKey=[NSMutableDictionary dictionary];
    NSMutableArray<NSDictionary *> *unique=[NSMutableArray array];
    NSUInteger d=0, skipped=0;
    for (NSDictionary *rule in [rules reverseObjectEnumerator]) {
        NSString *key=AMDebugRuntimeRuleKey(rule);
        NSDictionary *existing=bestByKey[key];
        if (existing) {
            if (AMDebugRulePriority(rule) > AMDebugRulePriority(existing)) {
                NSUInteger idx=[unique indexOfObjectIdenticalTo:existing];
                if (idx != NSNotFound) unique[idx]=rule;
                bestByKey[key]=rule;
                if ([existing[@"id"] isKindOfClass:NSString.class]) states[existing[@"id"]]=@"运行时重复";
            } else if ([rule[@"id"] isKindOfClass:NSString.class]) states[rule[@"id"]]=@"运行时重复";
            d++;
            continue;
        }
        bestByKey[key]=rule;
        [unique addObject:rule];
    }
    [unique sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSInteger pa=AMDebugRulePriority(a), pb=AMDebugRulePriority(b);
        if (pa>pb) return NSOrderedAscending;
        if (pa<pb) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    if (unique.count > budget) {
        for (NSUInteger i=budget; i<unique.count; i++) {
            NSString *ruleID=unique[i][@"id"];
            if (ruleID.length) states[ruleID]=@"页面预算暂停";
            skipped++;
        }
        [unique removeObjectsInRange:NSMakeRange(budget, unique.count-budget)];
    }
    if (deduped) *deduped=d;
    if (budgetSkipped) *budgetSkipped=skipped;
    return unique;
}
static BOOL AMRetiredBuiltIn(NSString *k) {
    return [k isEqualToString:@"invite"] || [k isEqualToString:@"rightTop"] ||
           [k isEqualToString:@"tabExplore"] || [k isEqualToString:@"tabTaxi"];
}

static BOOL AMFeatureEnabled(NSString *k) {
    if (AMRetiredBuiltIn(k)) return NO;
    if (!AMGet(@"master", YES)) return NO;
    if ([k hasPrefix:@"debug:"]) {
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
    if ([name hasPrefix:@"AJX"]) {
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
    if (![NSStringFromClass(view.class) hasPrefix:@"AJX"]) return NO;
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
    if ([name hasPrefix:@"AJXImage"] || [name hasPrefix:@"AJXGif"] || AMDebugIsContainer(v)) {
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
            [ancestor containsString:@"TabBar"] || [ancestor hasPrefix:@"AMProbeOverlay"] ||
            [ancestor hasPrefix:@"AMAIDeadZone"] || [ancestor hasPrefix:@"AMFloatBall"] ||
            [ancestor hasPrefix:@"AMSettings"]) return NO;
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
            if ([cls hasPrefix:@"AJX"] || [cls hasPrefix:@"WINAJXCombined"]) { content = YES; break; }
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
    NSMutableArray<UIView *> *nodes = [NSMutableArray arrayWithArray:v.subviews];
    for (NSUInteger i=0; i<nodes.count && i<160; i++) {
        UIView *child = nodes[i];
        NSString *name = NSStringFromClass(child.class);
        if ([child isKindOfClass:UIScrollView.class] || [child isKindOfClass:UITabBar.class] ||
            [child isKindOfClass:UINavigationBar.class] || [name containsString:@"MapView"] ||
            [name containsString:@"TabBar"] || [name containsString:@"Navigation"]) return YES;
        [nodes addObjectsFromArray:child.subviews];
    }
    return nodes.count >= 160;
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

static BOOL AMDebugInsideReusableCell(UIView *v, UIWindow *window) {
    for (UIView *p=v; p && p!=window; p=p.superview)
        if ([p isKindOfClass:UICollectionViewCell.class] || [p isKindOfClass:UITableViewCell.class] ||
            [NSStringFromClass(p.class) containsString:@"Cell"]) return YES;
    return NO;
}
static BOOL AMDebugCanAutoHide(NSDictionary *entry, UIWindow *window) {
    UIView *v=entry[@"view"];
    if (!v || [entry[@"confidence"] integerValue] < 82) return NO;
    if (AMDebugInsideReusableCell(v, window)) return NO;
    if (AMDebugContainsProtectedStructure(v, window)) return NO;
    CGRect r=AMRect(v, window);
    CGFloat wr=CGRectGetWidth(r)/MAX(1.0,CGRectGetWidth(window.bounds));
    CGFloat hr=CGRectGetHeight(r)/MAX(1.0,CGRectGetHeight(window.bounds));
    return wr <= 1.01 && hr <= 0.28 && CGRectGetHeight(r) <= 260;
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
static NSIndexSet *AMRemovedTabIndices(void) {
    NSMutableIndexSet *indices = [NSMutableIndexSet indexSet];
    if (AMFeatureEnabled(@"tabExplore")) [indices addIndex:1];
    if (AMFeatureEnabled(@"aiVoice")) [indices addIndex:2];
    if (AMFeatureEnabled(@"tabTaxi")) [indices addIndex:3];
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
        ![[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] isEqualToString:@"17.06.0"]) return nil;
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
        ![AMDebugVersion() isEqualToString:@"17.06.0"]) return;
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
    if (AMCompactActive(bar)) return;
    if (![system.items isEqualToArray:full]) return;
    UIView *middle = state.middle ?: AMConfirmedAITab(bar, window);
    if (!middle || native[2] != middle || middle.superview != bar) return;
    for (NSUInteger i = 0; i < 5; i++) {
        if (![full[i] isKindOfClass:UITabBarItem.class] || ((UITabBarItem *)full[i]).tag != 1000 + (NSInteger)i ||
            ![native[i] isKindOfClass:UIView.class] || ((UIView *)native[i]).superview != bar) return;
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
        ![NSStringFromClass(view.superview.class) isEqualToString:@"MapWidgetContainerView"] ||
        ![[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] isEqualToString:@"17.06.0"]) return NO;
    CGRect r = AMRect(view, window);
    CGFloat w = CGRectGetWidth(window.bounds), h = CGRectGetHeight(window.bounds);
    CGFloat side = CGRectGetWidth(r);
    if (!AMUsableRect(r, window) || side < 36 || side > 54 ||
        ABS(CGRectGetHeight(r) - side) > 5 || CGRectGetMinX(r) < w * 0.82 ||
        CGRectGetMidY(r) < h * 0.15 || CGRectGetMidY(r) > h * 0.25) return NO;
    NSMutableArray<UIView *> *nodes = [NSMutableArray arrayWithArray:view.subviews];
    NSUInteger numberOfItems = 0;
    BOOL animation = NO;
    for (NSUInteger i = 0; i < nodes.count && i < 64; i++) {
        UIView *child = nodes[i];
        NSString *name = NSStringFromClass(child.class);
        CGRect c = AMRect(child, window);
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
    return numberOfItems == 1 && animation;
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
    if (![NSThread isMainThread] || ![AMDebugVersion() isEqualToString:@"17.06.0"] ||
        ![NSStringFromClass([model class]) isEqualToString:@"WINWidgetViewItemModel"]) return NO;
    for (NSString *key in @[@"text", @"titleText", @"widgetDescription"]) {
        id value = AMReadObject(model, key);
        if (AMFeatureEnabled(@"invite") && AMTermMatches(value, AMKnownInviteText())) return YES;
        if (AMFeatureEnabled(@"orb") && AMTermMatches(value, [NSSet setWithArray:@[@"扫街榜2026", @"扫街榜 2026", @"高德扫街榜"]])) return YES;
    }
    return NO;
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

static NSMapTable<UICollectionView *, NSMutableSet<NSIndexPath *> *> *AMCollapsedCollectionItems;
// Weak ownership: a closed/replaced homepage must not be retained.
static NSMapTable<UICollectionView *, NSIndexPath *> *AMHomeFoldFromIndex;
static NSMutableDictionary<NSString *, NSValue *> *AMCollapseOriginalIMPs;
static NSMutableSet<NSString *> *AMCollapseHookedClasses;
static NSUInteger AMDiagCollapsedCells, AMDiagCollapseHookMisses;

static CGSize AMCollapseSizeHook(id delegate, SEL cmd, UICollectionView *collectionView, UICollectionViewLayout *layout, NSIndexPath *indexPath) {
    NSString *className=NSStringFromClass([delegate class]);
    IMP original=(IMP)[AMCollapseOriginalIMPs[className] pointerValue];
    CGSize size=CGSizeZero;
    if (original) size=((CGSize (*)(id,SEL,UICollectionView *,UICollectionViewLayout *,NSIndexPath *))original)(delegate,cmd,collectionView,layout,indexPath);
    else if ([layout isKindOfClass:UICollectionViewFlowLayout.class]) size=((UICollectionViewFlowLayout *)layout).itemSize;
    NSMutableSet *collapsed=[AMCollapsedCollectionItems objectForKey:collectionView];
    NSIndexPath *homeStart=[AMHomeFoldFromIndex objectForKey:collectionView];
    BOOL homeFold=homeStart && [indexPath compare:homeStart]!=NSOrderedAscending &&
        AMGet(@"master", YES) && AMGet(@"homeFeedCollapse", YES);
    if (homeFold || [collapsed containsObject:indexPath]) {
        size.height=0.5;
        return size;
    }
    return size;
}

static BOOL AMEnsureCollectionCollapseHook(UICollectionView *collectionView) {
    id delegate=collectionView.delegate;
    if (!delegate) return NO;
    Class cls=[delegate class];
    NSString *name=NSStringFromClass(cls);
    if ([AMCollapseHookedClasses containsObject:name]) return YES;
    SEL sel=@selector(collectionView:layout:sizeForItemAtIndexPath:);
    Method method=class_getInstanceMethod(cls, sel);
    if (!method) { AMDiagCollapseHookMisses++; return NO; }
    IMP original=method_getImplementation(method);
    if (original == (IMP)AMCollapseSizeHook) return NO;
    const char *types=method_getTypeEncoding(method);
    // If inherited, materialize the method on this concrete delegate class before replacing it.
    class_addMethod(cls, sel, original, types);
    method=class_getInstanceMethod(cls, sel);
    if (!AMCollapseOriginalIMPs) AMCollapseOriginalIMPs=[NSMutableDictionary dictionary];
    if (!AMCollapseHookedClasses) AMCollapseHookedClasses=[NSMutableSet set];
    AMCollapseOriginalIMPs[name]=[NSValue valueWithPointer:(const void *)method_getImplementation(method)];
    method_setImplementation(method, (IMP)AMCollapseSizeHook);
    [AMCollapseHookedClasses addObject:name];
    return YES;
}

static UICollectionViewCell *AMCollectionCellAncestor(UIView *view, UIWindow *window, UICollectionView **collectionOut, NSIndexPath **indexOut) {
    UICollectionViewCell *cell=nil;
    for (UIView *p=view; p && p!=window; p=p.superview) {
        if ([p isKindOfClass:UICollectionViewCell.class]) { cell=(UICollectionViewCell *)p; break; }
        if ([p isKindOfClass:UITableViewCell.class]) return nil;
    }
    if (!cell) return nil;
    UICollectionView *collection=nil;
    for (UIView *p=cell.superview; p && p!=window; p=p.superview)
        if ([p isKindOfClass:UICollectionView.class]) { collection=(UICollectionView *)p; break; }
    NSIndexPath *index=collection ? [collection indexPathForCell:cell] : nil;
    if (!collection || !index) return nil;
    if (collectionOut) *collectionOut=collection;
    if (indexOut) *indexOut=index;
    return cell;
}

static void AMApplyCollectionCollapseGroups(NSDictionary<NSValue *, NSDictionary *> *groups, UIWindow *window) {
    if (!AMCollapsedCollectionItems) AMCollapsedCollectionItems=[NSMapTable weakToStrongObjectsMapTable];
    NSMutableSet<UICollectionView *> *touched=[NSMutableSet set];
    for (NSValue *key in groups) {
        NSDictionary *group=groups[key];
        UICollectionView *collection=group[@"collection"];
        UICollectionViewCell *cell=[key nonretainedObjectValue];
        NSIndexPath *index=group[@"index"];
        if (!collection || !cell || !index || cell.window!=window) continue;
        NSUInteger count=[group[@"count"] unsignedIntegerValue];
        CGFloat covered=[group[@"covered"] doubleValue];
        CGFloat area=MAX(1.0, CGRectGetWidth(cell.bounds)*CGRectGetHeight(cell.bounds));
        CGFloat ratio=MIN(1.0, covered/area);
        BOOL collapse=(count>=3 && ratio>=0.52) || (count==1 && ratio>=0.82);
        NSMutableSet *set=[AMCollapsedCollectionItems objectForKey:collection];
        if (!set) { set=[NSMutableSet set]; [AMCollapsedCollectionItems setObject:set forKey:collection]; }
        [touched addObject:collection];
        if (!collapse || !AMEnsureCollectionCollapseHook(collection)) continue;
        if (![set containsObject:index]) {
            [set addObject:index];
            AMDiagCollapsedCells++;
        }
    }
    // Only current visible collections are refreshed; no forced reload/data-source mutation.
    for (UICollectionView *collection in touched) {
        [collection.collectionViewLayout invalidateLayout];
        [collection setNeedsLayout];
    }
}

// Only the confirmed homepage collection on 17.06.0 is eligible. Coordinates
// identify the initial pair, never individual recycled cells after anchoring.
static NSString *AMHomeFoldDiagnosis;
static NSUInteger AMDiagEntryInstalls, AMDiagTwoFingerBegins, AMDiagEntryProbeBlocks;
static NSString *AMDiagLastSettingsAttempt;

static void AMUpdateHomeFeedFold(UIWindow *window, NSNumber *tab, NSArray<UICollectionView *> *candidates) {
    BOOL allowed=[tab isEqual:@0] && [AMDebugVersion() isEqualToString:@"17.06.0"] &&
        CGRectGetHeight(window.bounds)>CGRectGetWidth(window.bounds) && AMFeatureEnabled(@"homeFeedCollapse");
    UICollectionView *target=nil;
    NSIndexPath *start=nil;
    if (!AMFeatureEnabled(@"homeFeedCollapse")) AMHomeFoldDiagnosis=@"关闭";
    else if (!allowed) AMHomeFoldDiagnosis=@"不满足首页、版本或方向条件";
    else if (candidates.count==0) AMHomeFoldDiagnosis=@"未找到首页列表";
    else if (candidates.count>1) AMHomeFoldDiagnosis=@"候选列表不唯一";
    else AMHomeFoldDiagnosis=@"不是支持的纵向流式布局";
    if (allowed && candidates.count==1) {
        UICollectionView *collection=candidates.firstObject;
        if ([collection.collectionViewLayout isKindOfClass:UICollectionViewFlowLayout.class] &&
            ((UICollectionViewFlowLayout *)collection.collectionViewLayout).scrollDirection==UICollectionViewScrollDirectionVertical) {
            NSIndexPath *known=[AMHomeFoldFromIndex objectForKey:collection];
            if (known && known.section<collection.numberOfSections &&
                [collection numberOfItemsInSection:known.section]>=5) {
                target=collection;
                start=known;
                AMHomeFoldDiagnosis=@"已保留首卡，复用已确认边界";
            } else {
                CGFloat scale=CGRectGetWidth(window.bounds)/440.0;
                UICollectionViewCell *primary=nil, *next=nil;
                NSUInteger primaryHits=0, nextHits=0;
                for (UICollectionViewCell *cell in collection.visibleCells) {
                    if (cell.hidden || cell.alpha<0.01) continue;
                    CGRect r=AMRect(cell, window);
                    if (fabs(CGRectGetMinX(r))<8*scale && fabs(CGRectGetMinY(r)-605*scale)<20*scale &&
                        fabs(CGRectGetWidth(r)-440*scale)<8*scale && fabs(CGRectGetHeight(r)-133*scale)<10*scale) {
                        primary=cell; primaryHits++;
                    }
                    if (fabs(CGRectGetMinX(r)-14*scale)<8*scale && fabs(CGRectGetMinY(r)-754*scale)<20*scale &&
                        fabs(CGRectGetWidth(r)-412*scale)<8*scale && fabs(CGRectGetHeight(r)-94*scale)<10*scale) {
                        next=cell; nextHits++;
                    }
                }
                NSIndexPath *first=primary ? [collection indexPathForCell:primary] : nil;
                NSIndexPath *second=next ? [collection indexPathForCell:next] : nil;
                if (primaryHits==1 && nextHits==1 && first && second && primary.class==next.class &&
                    first.item==0 && second.item==1 && first.section==second.section &&
                    [collection numberOfItemsInSection:first.section]>=5) {
                    if (AMEnsureCollectionCollapseHook(collection)) {
                        target=collection;
                        start=second;
                        AMHomeFoldDiagnosis=@"首卡与折叠起点均已确认";
                    } else {
                        AMHomeFoldDiagnosis=@"两张卡已匹配，尺寸代理不可用";
                    }
                } else {
                    AMHomeFoldDiagnosis=[NSString stringWithFormat:@"首卡匹配 %lu，第二卡匹配 %lu；边界未确认",
                        (unsigned long)primaryHits, (unsigned long)nextHits];
                }
            }
        }
    }
    for (UICollectionView *collection in AMHomeFoldFromIndex.keyEnumerator.allObjects) {
        if (collection.window!=window || collection==target) continue;
        [AMHomeFoldFromIndex removeObjectForKey:collection];
        [collection.collectionViewLayout invalidateLayout];
    }
    if (target && start && ![[AMHomeFoldFromIndex objectForKey:target] isEqual:start]) {
        if (!AMHomeFoldFromIndex) AMHomeFoldFromIndex=[NSMapTable weakToStrongObjectsMapTable];
        [AMHomeFoldFromIndex setObject:start forKey:target];
        [target.collectionViewLayout invalidateLayout];
    }
}

// Snapshot structure from the existing scan. No new tree search, layout or hit-testing.
static NSMapTable<NSString *, UIView *> *AMDiagPreviousTargets;
static NSMutableSet<NSString *> *AMDiagSeenRules;
static NSUInteger AMDiagScanCount, AMDiagSlowScans, AMDiagReplacementCount;
static double AMDiagPeakMS, AMDiagLastPersist;
static BOOL AMDiagScanRunning;
static NSMutableDictionary<NSNumber *, NSNumber *> *AMDiagRuleBudgetByTab;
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
    if (!root || !window.isKeyWindow || window.hidden || AMDiagScanRunning) return;
    AMDiagScanRunning = YES;
    double scanStart = AMDiagClock();
    NSUInteger beforeHide = AMDiagSuppressed, beforeRestore = AMDiagRestores;
    NSMutableArray<NSString *> *diagModules = [NSMutableArray array];
    NSMutableArray<NSString *> *diagRules = [NSMutableArray array];
    NSMutableDictionary<NSString *, UIView *> *diagMatched = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSValue *, NSMutableDictionary *> *collapseGroups=[NSMutableDictionary dictionary];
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
    NSMutableArray<UICollectionView *> *homeCollections = [NSMutableArray array];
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
    if (!AMDiagRuleBudgetByTab) AMDiagRuleBudgetByTab=[NSMutableDictionary dictionary];
    NSUInteger ruleBudget = debugTab ? [AMDiagRuleBudgetByTab[debugTab] unsignedIntegerValue] : 0;
    if (!ruleBudget) ruleBudget=AMRuleBudgetDefault;
    NSUInteger runtimeDeduped=0, runtimeBudgetSkipped=0;
    NSArray<NSDictionary *> *eligibleRules = AMDebugBudgetRules(eligibleCandidates, ruleBudget, debugStates, &runtimeDeduped, &runtimeBudgetSkipped);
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
        if (!v.hidden && [debugTab isEqual:@0] && [name isEqualToString:@"AJXCollectioinView"] &&
            [v isKindOfClass:UICollectionView.class] && CGRectIntersectsRect(r, window.bounds) &&
            AMDiagAncestorsVisible(v, window)) [homeCollections addObject:(UICollectionView *)v];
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
        for (NSDictionary *rule in eligibleRules) {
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
            (topCandidates.count < 40 && AMTopRight(v, window) && ![name hasPrefix:@"_"])) {
            NSString *line = [NSString stringWithFormat:@"%@ %.0f,%.0f %.0fx%.0f <%@>", name, r.origin.x, r.origin.y, r.size.width, r.size.height, v.superview ? NSStringFromClass(v.superview.class) : @"-"];
            if (AMTopRight(v, window) && topCandidates.count < 40 && ![topCandidates containsObject:line]) [topCandidates addObject:line];
            else if (candidates.count < 64 && ![candidates containsObject:line]) [candidates addObject:line];
        }
    }
    // 若扫描触及上限，不据此恢复未扫描到的对象。
    BOOL complete = cursor == pending.count;
    double matchEnd = AMDiagClock();
    NSMutableSet<UIView *> *desired = [NSMutableSet set];
    NSMutableString *report = [NSMutableString stringWithFormat:@"AMapNoAds 0.5.7-rc3\n高德 %@\n扫描 %lu 个视图%s\n", [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?", (unsigned long)cursor, complete ? "" : " (有上限)"];
    for (NSString *key in keys) {
        if (AMRetiredBuiltIn(key)) continue;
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
        if (matches.count > 1) { debugAmbiguous++; AMDebugRuleStatus[ruleID] = @"歧义"; continue; }
        UIView *candidate = matches.firstObject;
        if (!candidate) {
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
        UICollectionView *collapseCollection=nil;
        NSIndexPath *collapseIndex=nil;
        UICollectionViewCell *collapseCell=AMCollectionCellAncestor(candidate, window, &collapseCollection, &collapseIndex);
        if (collapseCell && collapseCollection && collapseIndex) {
            NSValue *cellKey=[NSValue valueWithNonretainedObject:collapseCell];
            NSMutableDictionary *group=collapseGroups[cellKey];
            if (!group) {
                group=[@{@"collection":collapseCollection, @"index":collapseIndex, @"count":@0, @"covered":@0.0} mutableCopy];
                collapseGroups[cellKey]=group;
            }
            CGRect cellRect=[collapseCell convertRect:collapseCell.bounds toView:window];
            CGRect candidateRect=CGRectIntersection(AMRect(candidate, window), cellRect);
            CGFloat covered=CGRectIsNull(candidateRect)?0.0:CGRectGetWidth(candidateRect)*CGRectGetHeight(candidateRect);
            group[@"count"]=@([group[@"count"] unsignedIntegerValue]+1);
            group[@"covered"]=@([group[@"covered"] doubleValue]+covered);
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
    for (UIView *v in desired) {
        // 仅移除 17.06.0 已验证的底层地图组件，不动地图、导航容器或底栏数据。
        BOOL exactWidget = [[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] isEqualToString:@"17.06.0"] &&
            [NSStringFromClass(v.class) isEqualToString:@"WINAJXCombinedWidgetView"] &&
            [NSStringFromClass(v.superview.class) isEqualToString:@"MapWidgetContainerView"];
        if (exactWidget && [hits[@"orb"] containsObject:v] && AMFeatureEnabled(@"orb") && AMConfirmedRankOrb(v, window)) {
            AMRemoveWidget(v, @"orb");
        } else if (exactWidget && [hits[@"rightTop"] containsObject:v] && AMFeatureEnabled(@"rightTop") && AMConfirmedCombinedWidget(v, window)) {
            AMRemoveWidget(v, @"rightTop");
        } else if ([debugDetach objectForKey:v]) {
            AMRemoveWidget(v, [debugDetach objectForKey:v]);
        } else {
            AMSuppressView(v);
        }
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
    [report appendFormat:@"AI 原生事件钩子：item=%d bar=%d，实际拦截 %lu 次\n地图组件模型钩子：%d，推广过滤 %lu 次，点击拦截 %lu 次\n", AMAIItemHooks, AMAIBarHooks, (unsigned long)AMAIActionHits, AMWidgetModelHooks, (unsigned long)AMModelFilterHits, (unsigned long)AMWidgetActionHits];
    [report appendFormat:@"\n开屏钩子: %d/%d，拦截累计 %lu 次\n扫街榜 attach 累计: %lu 次\n窗口: %.0fx%.0f\n", AMSplashPresenterInstalled, AMSplashViewInstalled, (unsigned long)AMSplashHits, (unsigned long)AMOrbAttachHits, CGRectGetWidth(window.bounds), CGRectGetHeight(window.bounds)];
    if (complete) AMUpdateHomeFeedFold(window, debugTab, homeCollections);
    if ([debugTab isEqual:@0]) {
        [report appendFormat:@"首页折叠: %@｜候选列表 %lu\n",
            complete ? (AMHomeFoldDiagnosis ?: @"未采样") : @"扫描未完成，本轮未改折叠",
            (unsigned long)homeCollections.count];
    }
    AMApplyCollectionCollapseGroups(collapseGroups, window);
    [report appendFormat:@"布局级折叠: 累计 %lu 个 Cell，尺寸代理缺失 %lu 次\n",
        (unsigned long)AMDiagCollapsedCells, (unsigned long)AMDiagCollapseHookMisses];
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
    double elapsed = (AMDiagClock()-scanStart)*1000.0;
    AMDiagScanCount++;
    if (elapsed >= 100.0) AMDiagSlowScans++;
    AMDiagPeakMS = MAX(AMDiagPeakMS, elapsed);
    if (debugTab && eligibleCandidates.count) {
        NSUInteger nextBudget=ruleBudget;
        if (elapsed >= 180.0) nextBudget=AMRuleBudgetReduced;
        else if (elapsed <= 80.0 && ruleBudget < AMRuleBudgetDefault) nextBudget=AMRuleBudgetDefault;
        AMDiagRuleBudgetByTab[debugTab]=@(nextBudget);
    }
    NSString *summary = [NSString stringWithFormat:@"#%lu tab=%@ views=%lu complete=%d match=%.1fms total=%.1fms queueLate=%.1fms rules=%lu/%lu budget=%lu dedupe=%lu paused=%lu reopen=%lu replace=%lu gap=%lu",
        (unsigned long)AMDiagScanCount, debugTab ?: @"?", (unsigned long)cursor, complete, (matchEnd-scanStart)*1000.0, elapsed, AMDiagLastQueueDelayMS,
        (unsigned long)debugApplied,(unsigned long)eligibleCandidates.count,(unsigned long)ruleBudget,(unsigned long)runtimeDeduped,(unsigned long)runtimeBudgetSkipped,(unsigned long)diagReappeared,(unsigned long)diagReplaced,(unsigned long)diagOccupied];
    NSString *detail = [NSString stringWithFormat:@"自定义规则启用=%d；可见模块候选 cell=%lu image=%lu\n累计隐藏重开=%lu 实例变化=%lu 慢扫描(>=100ms)=%lu 峰值=%.1fms 调度延迟峰值=%.1fms\n本轮隐藏=%lu 恢复=%lu 规则移出=%lu 未隐藏=%lu 仍启用交互=%lu\n候选占位（非零隐藏框，待布局核实）=%lu；布局折叠累计=%lu，尺寸代理缺失=%lu\n%@\n规则定位（最多24条）:\n%@\n可见模块结构（最多16条）:\n%@",
        AMGet(@"customRulesEnabled", NO), (unsigned long)diagVisibleCells, (unsigned long)diagVisibleImages,
        (unsigned long)AMDiagHiddenReopens,(unsigned long)AMDiagReplacementCount,(unsigned long)AMDiagSlowScans,AMDiagPeakMS,AMDiagMaxQueueDelayMS,
        (unsigned long)(AMDiagSuppressed-beforeHide),(unsigned long)(AMDiagRestores-beforeRestore),(unsigned long)diagDetached,
        (unsigned long)diagStillVisible,(unsigned long)diagClickable,(unsigned long)diagOccupied,
        (unsigned long)AMDiagCollapsedCells,(unsigned long)AMDiagCollapseHookMisses,
        [diagGaps componentsJoinedByString:@"\n"],[diagRules componentsJoinedByString:@"\n"],[diagModules componentsJoinedByString:@"\n"]];
    AMDiagPublish(summary, detail);
    AMLastReport = [report copy];
    AMDiagLog(AMLastReport);
    AMDiagScanRunning = NO;
}

static void AMHideOrbOnAttach(UIView *view) {
    if (![NSThread isMainThread] || !view.window || !AMFeatureEnabled(@"orb") || view.hidden) return;
    AMOrbAttachHits++;
    AMSuppressView(view);
}

static NSString *AMDiagnosticReport(void) {
    return [NSString stringWithFormat:@"%@\n\n双指入口（本次启动）：安装 %lu 次，识别 %lu 次，点选模式拦下 %lu 次；最近一次：%@\n\n自动诊断（仅观察，不触发额外扫描）\n%@\n\n上一进程最后完成的快照（非崩溃堆栈）\n%@",
        AMLastReport ?: @"尚未扫描到宿主窗口；请返回主页后重试。",
        (unsigned long)AMDiagEntryInstalls, (unsigned long)AMDiagTwoFingerBegins,
        (unsigned long)AMDiagEntryProbeBlocks, AMDiagLastSettingsAttempt ?: @"未触发",
        AMDiagLatest ?: @"尚未采样。", AMDiagPreviousSession ?: @"无"];
}

static void AMScheduleScan(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ AMScheduleScan(); }); return;
    }
    if (AMScanQueued) return;
    AMScanQueued = YES;
    double queuedAt = AMDiagClock();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1200 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        AMScanQueued = NO;
        AMDiagLastQueueDelayMS = MAX(0.0, (AMDiagClock()-queuedAt)*1000.0-1200.0);
        AMDiagMaxQueueDelayMS = MAX(AMDiagMaxQueueDelayMS, AMDiagLastQueueDelayMS);
        AMRefreshEntrypoints();
    });
}

// ============ 分组设置面板：快照、应用、取消 ============
@interface AMRulesViewController : UITableViewController
@property(nonatomic, strong) NSArray<NSDictionary *> *rules;
@end
@implementation AMRulesViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"已保存规则";
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 68;
    self.rules = AMDebugSavedRules();
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.rules.count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [NSString stringWithFormat:@"%lu 条规则 · 点按分类，左滑恢复", (unsigned long)self.rules.count];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"rule"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"rule"];
    NSDictionary *rule = self.rules[indexPath.row];
    NSString *groupTitle = AMCategory(rule[@"group"])[@"title"];
    NSArray *pages = @[@"首页", @"探索", @"AI", @"打车", @"我的"];
    NSInteger tab = [rule[@"tab"] integerValue];
    NSString *page = tab >=0 && tab < 5 ? pages[tab] : @"未知页面";
    cell.textLabel.text = [NSString stringWithFormat:@"%@ · %@", page, groupTitle ?: [rule[@"path"] firstObject] ?: @"自定义"];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", [rule[@"scope"] isEqual:@"image"] ? @"图片" : [rule[@"scope"] isEqual:@"block"] ? @"区块" : @"组件", AMDebugRuleStatus[rule[@"id"]] ?: @"待扫描"];
    cell.detailTextLabel.numberOfLines = 2;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.imageView.image = [UIImage systemImageNamed:@"eye.slash"];
    cell.imageView.tintColor = UIColor.secondaryLabelColor;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= self.rules.count) return;
    NSDictionary *rule = self.rules[indexPath.row];
    NSString *ruleID = rule[@"id"];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"归类现有规则" message:@"不会修改原来的定位信息。" preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *section in AMCategories()) for (NSDictionary *item in section[@"items"]) {
        if (![item[@"tab"] isEqual:rule[@"tab"]]) continue;
        [menu addAction:[UIAlertAction actionWithTitle:item[@"title"] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            AMDebugAssignGroup(ruleID, item[@"group"]);
            self.rules = AMDebugSavedRules(); [tableView reloadData]; AMScheduleScan();
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"独立规则（不归类）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        AMDebugAssignGroup(ruleID, nil);
        self.rules = AMDebugSavedRules(); [tableView reloadData]; AMScheduleScan();
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    menu.popoverPresentationController.sourceView = cell ?: tableView;
    menu.popoverPresentationController.sourceRect = cell ? cell.bounds : tableView.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}
- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath { return YES; }
- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath { return @"恢复"; }
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.row >= self.rules.count) return;
    AMDebugRemoveSavedRule(self.rules[indexPath.row][@"id"]);
    self.rules = AMDebugSavedRules();
    [tableView reloadData];
    AMScheduleScan();
}
@end

@interface AMSettingsViewController : UITableViewController
- (void)debugRuleManager;
- (void)debugMenu;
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

    self.navigationItem.rightBarButtonItems = @[self.navigationItem.rightBarButtonItem, [[UIBarButtonItem alloc] initWithTitle:@"诊断" style:UIBarButtonItemStylePlain target:self action:@selector(diagnosticTapped)]];

    self.title = @"AMapNoAds";
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 66;
    NSMutableArray *sections = [NSMutableArray arrayWithArray:@[
        @{@"title": @"快速操作", @"items": @[
            @{@"action":@"batch", @"title":@"连续点选精简", @"detail":@"点一下隐藏并保存，支持图片、区块和撤销", @"icon":@"cursorarrow.click.2"},
            @{@"action":@"rules", @"title":@"管理自定义规则", @"detail":@"查看已保存组件，左滑恢复", @"icon":@"list.bullet.rectangle"},
            @{@"action":@"debug", @"title":@"诊断与高级调试", @"detail":@"实时预览、日志、恢复全部规则", @"icon":@"wrench.and.screwdriver"}
        ]},
        @{@"title": @"通用与外观", @"items": @[
            @{@"key": @"master", @"title": @"总开关", @"detail": @"关闭后本插件功能均停用", @"icon":@"power"},
            @{@"key": @"customRulesEnabled", @"title": @"启用已保存自定义规则", @"detail": @"恢复模式默认关闭；规则保留，开启后才应用", @"icon":@"shield"},
            @{@"key": @"splash", @"title": @"去开屏广告", @"detail": @"跳过启动时的开屏广告", @"icon":@"bolt.slash"},
            @{@"key": @"liquidGlass", @"title": @"液态玻璃", @"detail": @"设置与点选工具栏；旧系统使用模糊材质", @"icon":@"drop"},
            @{@"key": @"floatingEntry", @"title": @"悬浮设置入口", @"detail": @"可选备用入口；双指长按始终可打开设置", @"icon":@"hand.tap"}
        ]},
        @{@"title": @"内置精简", @"items": @[
            @{@"key": @"orb", @"title": @"隐藏扫街榜悬浮球", @"detail": @"优先移除已确认的悬浮组件", @"icon":@"eye.slash"},
            @{@"key": @"aiVoice", @"title": @"移除 AI 长按说话", @"detail": @"17.06.0 原生底栏自动重排", @"icon":@"mic.slash"},
            @{@"key": @"homeFeedCollapse", @"title": @"折叠首页首卡下方内容", @"detail": @"保留五图标快捷卡；仅在确认首页列表结构时生效", @"icon":@"rectangle.compress.vertical"}
        ]},
    ]];
    [sections addObjectsFromArray:AMCategories()];
    _sections = [sections copy];

    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];
    for (NSDictionary *section in _sections) for (NSDictionary *item in section[@"items"]) {
        NSString *key = item[@"key"] ?: item[@"group"];
        if (key.length) snapshot[key] = @(AMGet(key, AMDefault(key)));
    }
    _initial = [snapshot copy];
    _draft = [snapshot mutableCopy];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
    CGFloat w = CGRectGetWidth(self.tableView.bounds);
    if (w < 100) w = CGRectGetWidth(self.view.bounds);
    if (w < 100) return;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 98)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIVisualEffectView *glass = AMGlassSurface(CGRectMake(18, 8, w-36, 82), 22);
    glass.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:glass];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"map"]];
    icon.tintColor = UIColor.systemBlueColor;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.frame = CGRectMake(18, 21, 34, 34);
    [glass.contentView addSubview:icon];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(65, 12, w-36-77, 29)];
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    title.textColor = UIColor.labelColor;
    title.text = @"极简地图 · 0.5.7-rc3";
    [glass.contentView addSubview:title];
    UILabel *detail = [[UILabel alloc] initWithFrame:CGRectMake(65, 42, w-36-77, 32)];
    detail.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    detail.textColor = UIColor.secondaryLabelColor;
    detail.numberOfLines = 2;
    detail.text = [NSString stringWithFormat:@"高德 %@ · %lu 条自定义规则\n双指长按 0.8 秒打开", AMDebugVersion(), (unsigned long)AMDebugSavedRules().count];
    [glass.contentView addSubview:detail];
    self.tableView.tableHeaderView = header;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _sections.count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)section { return _sections[section][@"title"]; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section { return [_sections[section][@"items"] count]; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *item = _sections[ip.section][@"items"][ip.row];
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"amcell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"amcell"];
    cell.textLabel.text = item[@"title"];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.detailTextLabel.numberOfLines = 0;
    cell.textLabel.numberOfLines = 0;
    NSString *group = item[@"group"], *key = item[@"key"] ?: group;
    NSUInteger count = group ? AMCategoryRuleCount(group) : 0;
    cell.detailTextLabel.text = group ? (count ? [NSString stringWithFormat:@"%lu 条定位规则 · 点按可添加", (unsigned long)count] : @"尚未定位 · 点按配置") : item[@"detail"];
    cell.imageView.image = [UIImage systemImageNamed:item[@"icon"] ?: @"square.dashed"];
    cell.imageView.tintColor = group ? UIColor.secondaryLabelColor : UIColor.systemBlueColor;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    if (key.length && (!group || count)) {
        UISwitch *sw = [[UISwitch alloc] init];
        [sw addTarget:self action:@selector(swChanged:) forControlEvents:UIControlEventValueChanged];
        sw.tag = ip.section * 1000 + ip.row;
        sw.on = [_draft[key] boolValue];
        sw.accessibilityLabel = item[@"title"];
        cell.accessoryView = sw;
    } else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    cell.selectionStyle = (group || item[@"action"]) ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    return cell;
}
- (void)swChanged:(UISwitch *)sw {
    NSInteger section = sw.tag / 1000, row = sw.tag % 1000;
    if (section < 0 || section >= (NSInteger)_sections.count || row < 0 || row >= (NSInteger)[_sections[section][@"items"] count]) return;
    NSDictionary *item = _sections[section][@"items"][row];
    NSString *key = item[@"key"] ?: item[@"group"];
    if (key.length) _draft[key] = @(sw.on);
}
- (void)saveDraft {
    [_draft enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSNumber *value, BOOL *stop) {
        if (![_initial[key] isEqual:value]) AMSet(key, value.boolValue);
    }];
    _initial = [_draft copy];
}
- (void)launchProbeForGroup:(NSString *)group {
    if (![_draft[@"master"] boolValue]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"请先开启总开关" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"返回" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self saveDraft];
    if (group.length) AMSet(group, YES);
    UIWindow *window = self.view.window;
    [self dismissViewControllerAnimated:YES completion:^{
        if (group.length) AMBeginCategoryProbe(window, group);
        else AMBeginBatchProbe(window);
    }];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *item = _sections[ip.section][@"items"][ip.row];
    NSString *action = item[@"action"], *group = item[@"group"];
    if (group || [action isEqual:@"batch"]) { [self launchProbeForGroup:group]; return; }
    if ([action isEqual:@"rules"]) { [self debugRuleManager]; return; }
    if ([action isEqual:@"debug"]) { [self debugMenu]; return; }
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"进入点选时会应用当前设置；其余开关可通过右上角应用或取消。";
    if (section == 3) return @"以下分类需要在对应页面点选定位后才会出现独立开关，不会盲目移除未知控件。";
    return nil;
}
- (void)applyTapped {
    [self saveDraft];
    [self dismissViewControllerAnimated:YES completion:^{ AMRefreshEntrypoints(); AMScheduleScan(); }];
}

- (void)diagnosticTapped {
    NSString *report = AMDiagnosticReport();
    NSString *summary = AMDiagHistory.lastObject ?: @"尚未采样";
    NSString *message = [NSString stringWithFormat:@"%@\n\n自动日志：最近16轮、规则与模块定位、上一进程快照。点击复制诊断获取完整内容。", summary];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"自动诊断" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制诊断" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) { UIPasteboard.generalPasteboard.string = report; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"点选未隐藏控件" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        UIWindow *window = self.view.window;
        UIViewController *owner = self.navigationController ?: self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            UIViewController *presenting = owner.presentingViewController;
            if (presenting) [presenting dismissViewControllerAnimated:YES completion:^{ AMBeginTargetProbe(window, NO); }];
        });
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"实时调试工具" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self debugMenu]; });
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)debugRuleManager {
    AMRulesViewController *vc = [[AMRulesViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)debugMenu {
    NSString *message = [NSString stringWithFormat:@"已保存 %lu/%lu 条；%@。\n连续点选自动保存，无需逐项确认；暂停可切换页面。精确点选仍支持预览。请在静止状态调试。",
        (unsigned long)AMDebugSavedRules().count, (unsigned long)AMDebugRuleLimit, AMDebugPreview ? @"有未保存预览" : @"无未保存预览"];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"实时调试" message:message preferredStyle:UIAlertControllerStyleAlert];
    if (AMGet(@"master", YES)) {
        [menu addAction:[UIAlertAction actionWithTitle:@"连续点选隐藏（自动保存）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            UIWindow *window = self.view.window;
            UIViewController *owner = self.navigationController ?: self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                UIViewController *presenting = owner.presentingViewController;
                if (presenting) [presenting dismissViewControllerAnimated:YES completion:^{ AMBeginBatchProbe(window); }];
            });
        }]];
    }
    if (!AMDebugPreview && AMGet(@"master", YES)) {
        [menu addAction:[UIAlertAction actionWithTitle:@"精确点选并预览" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            UIWindow *window = self.view.window;
            UIViewController *owner = self.navigationController ?: self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                UIViewController *presenting = owner.presentingViewController;
                if (presenting) [presenting dismissViewControllerAnimated:YES completion:^{ AMBeginTargetProbe(window, YES); }];
            });
        }]];
    }
    if (AMDebugPreview) {
        if (AMDebugSavedRules().count < AMDebugRuleLimit) [menu addAction:[UIAlertAction actionWithTitle:@"保存当前预览规则" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            AMDebugSavePreview();
            [self dismissViewControllerAnimated:YES completion:^{ AMRefreshEntrypoints(); }];
        }]];
        [menu addAction:[UIAlertAction actionWithTitle:@"撤销当前预览" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            AMDebugPreview = nil; AMDebugPreviewTarget = nil;
            [self dismissViewControllerAnimated:YES completion:^{ AMRefreshEntrypoints(); }];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"复制调试 JSON（规则和底栏）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        UIPasteboard.generalPasteboard.string = AMDebugJSON();
    }]];
    if (AMDebugSavedRules().count) {
        [menu addAction:[UIAlertAction actionWithTitle:@"管理已保存规则" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self debugRuleManager]; });
        }]];
    }
    if (AMDebugSavedRules().count || AMDebugPreview) {
        [menu addAction:[UIAlertAction actionWithTitle:@"恢复全部自定义规则" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
            AMDebugPreview = nil; AMDebugPreviewTarget = nil;
            [NSUserDefaults.standardUserDefaults removeObjectForKey:AMDebugDefaultsKey];
            [AMDebugRuleTargets removeAllObjects];
            [self dismissViewControllerAnimated:YES completion:^{ AMRefreshEntrypoints(); }];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"返回" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:menu animated:YES completion:nil];
}

- (void)cancelTapped {
    [self dismissViewControllerAnimated:YES completion:^{ AMRefreshEntrypoints(); AMScheduleScan(); }];
}

@end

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
    NSMutableString *report = [NSMutableString stringWithFormat:@"AMapNoAds 0.5.7-rc3 智能点选诊断\n高德 %@\n窗口 %.0fx%.0f\n",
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

static void AMPresentSettings(UIWindow *window) {
    UIViewController *top = AMPresenter(window);
    if (!top || !top.viewIfLoaded.window) { AMDiagLastSettingsAttempt=@"没有可用页面"; return; }
    if (top.isBeingPresented || top.isBeingDismissed || top.presentedViewController) {
        AMDiagLastSettingsAttempt=@"页面正在切换或已弹出其他页面"; return;
    }
    if ([top isKindOfClass:UIAlertController.class]) { AMDiagLastSettingsAttempt=@"系统弹窗正在显示"; return; }
    if ([top isKindOfClass:AMSettingsViewController.class] || [top isKindOfClass:AMRulesViewController.class]) {
        AMDiagLastSettingsAttempt=@"已在插件设置内"; return;
    }
    AMDiagLastSettingsAttempt=@"已请求打开设置";
    AMScanWindow(window);
    AMSettingsViewController *vc = [[AMSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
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
    AMDiagTwoFingerBegins++;
    for (UIView *view in window.subviews) if ([view isKindOfClass:AMProbeOverlay.class]) {
        AMDiagEntryProbeBlocks++;
        AMDiagLastSettingsAttempt=@"点选模式正在使用";
        return;
    }
    AMPresentSettings(window);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}
@end

static void AMInstallOnWindowWithScan(UIWindow *win, BOOL scan) {
    if (!win || win.hidden || win.alpha < 0.01 || !win.rootViewController ||
        (!win.isKeyWindow && win.windowLevel != UIWindowLevelNormal) ||
        win.windowLevel >= UIWindowLevelAlert) return;
    if (win.windowScene && win.windowScene.activationState != UISceneActivationStateForegroundActive &&
        win.windowScene.activationState != UISceneActivationStateForegroundInactive) return;
    scan = scan && win.isKeyWindow;
    for (UIView *view in win.subviews) if ([view isKindOfClass:AMProbeOverlay.class]) {
        if (((AMProbeOverlay *)view).batchMode) {
            if (scan) AMScanWindow(win);
            if (win.subviews.lastObject != view) [win bringSubviewToFront:view];
        }
        return;
    }
    if (scan) {
        UIViewController *presenter = AMPresenter(win);
        if (![presenter isKindOfClass:AMSettingsViewController.class] &&
            ![presenter isKindOfClass:AMRulesViewController.class] &&
            ![presenter isKindOfClass:UIAlertController.class]) AMScanWindow(win);
    }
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
        AMDiagEntryInstalls++;
        NSLog(@"[AMapNoAds 0.5.7-rc3] settings gesture installed");
    }
    if (!win.isKeyWindow) return;
    AMFloatBall *ball = nil;
    for (UIView *v in win.subviews) {
        if ([v isKindOfClass:AMFloatBall.class]) { ball = (AMFloatBall *)v; break; }
    }
    if (!AMGet(@"floatingEntry", AMDefault(@"floatingEntry"))) { [ball removeFromSuperview]; return; }
    if (!ball) {
        CGFloat side = 46;
        CGRect safe = UIEdgeInsetsInsetRect(win.bounds, win.safeAreaInsets);
        ball = [[AMFloatBall alloc] initWithFrame:CGRectMake(MAX(CGRectGetMinX(safe), CGRectGetMaxX(safe)-side-12),
            CGRectGetMinY(safe)+96, side, side)];
        ball.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
        ball.backgroundColor = UIColor.clearColor;
        ball.layer.cornerRadius = side/2;
        UIVisualEffectView *surface = AMGlassSurface(ball.bounds, side/2);
        surface.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        surface.userInteractionEnabled = NO;
        [ball insertSubview:surface atIndex:0];
        ball.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        [ball setTitle:@"插件" forState:UIControlStateNormal];
        [ball setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
        ball.accessibilityLabel = @"AMapNoAds 插件设置";
        [ball addTarget:ball action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
        [ball addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:ball action:@selector(pan:)]];
        [win addSubview:ball];
        NSLog(@"[AMapNoAds 0.5.7-rc3] floating entry installed");
    }
    if (win.subviews.lastObject != ball) [win bringSubviewToFront:ball];
}

static void AMInstallOnWindow(UIWindow *win) {
    AMInstallOnWindowWithScan(win, YES);
}

static void AMRefreshEntryWindows(BOOL scan) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ AMRefreshEntryWindows(scan); });
        return;
    }
    if (!AMHostMatches()) return;
    if (scan) AMInstallLiveHooks();
    UIApplication *app = UIApplication.sharedApplication;
    id<UIApplicationDelegate> delegate = app.delegate;
    if ([delegate respondsToSelector:@selector(window)]) AMInstallOnWindowWithScan(delegate.window, scan);
    for (UIScene *scene in app.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            (scene.activationState != UISceneActivationStateForegroundActive &&
             scene.activationState != UISceneActivationStateForegroundInactive)) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) AMInstallOnWindowWithScan(window, scan);
    }
}

static void AMRefreshEntrypoints(void) {
    AMRefreshEntryWindows(YES);
}

// Entry repair does not run the view scan, even in batch probe mode.
static void AMRefreshEntryGesturesOnly(void) {
    AMRefreshEntryWindows(NO);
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

- (void)showVideoWithLocalPath:(id)path creative:(id)creative {
    if (AMFeatureEnabled(@"splash")) {
        AMSplashHits++;
        return;
    }
    %orig;
}
%end
%end

// ============ 只观察相关视图事件；隐藏交由统一匹配器 ============
@interface AJXLabel : UIView
@end
@interface AJXContainerView : UIView
@end
@interface AJXImageView : UIView
@end
@interface AJXAnimatedImageView : UIView
@end
@interface WINTabBar : UIView
@end
@interface WINTabBarSystemBar : UIView
@end
%group AM_AJXLabel
%hook AJXLabel
- (void)setAttributedString:(id)value {
    %orig;
    AMRememberAJXText(self, value);
    AMScheduleScan();
}
%end
%end
%group AM_AJXLabelText
%hook AJXLabel
- (void)setText:(id)value {
    %orig;
    AMRememberAJXText(self, value);
    AMScheduleScan();
}
%end
%end
%group AM_AJXContainerView
%hook AJXContainerView
- (void)setElement:(id)value {
    %orig;
    AMScheduleScan();
}
%end
%end
%group AM_AJXImageLoaded
%hook AJXImageView
- (void)loadSuccess:(BOOL)success loadInfo:(id)info {
    %orig;
    if (success && [NSThread isMainThread] && self.window && AMGet(@"master", YES) && AMDebugActiveRules().count)
        AMScheduleScan();
    else if (success && ![NSThread isMainThread]) {
        __weak UIView *weakView = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakView.window && AMGet(@"master", YES) && AMDebugActiveRules().count) AMScheduleScan();
        });
    }
}
%end
%end
%group AM_AJXImageAttach
%hook AJXAnimatedImageView
- (void)didMoveToWindow {
    %orig;
    if ([NSThread isMainThread] && self.window && AMGet(@"master", YES) && AMDebugActiveRules().count)
        AMScheduleScan();
}
%end
%end
%group AM_AICompactLayout
%hook WINTabBar
- (id)amap_resolvedButtonFramesForCount:(NSInteger)count {
    if (count == 5 && AMCompactActive(self)) return %orig((NSInteger)AMCompactState(self).visibleItems.count);
    return %orig;
}
- (CGRect)amapItemFrameAtIndex:(NSInteger)index totalCount:(NSInteger)count buttonFrames:(id)frames platter:(CGRect)platter {
    if (count == 5 && index >= 0 && index < 5 && AMCompactActive(self)) {
        AMCompactTabState *state = AMCompactState(self);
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
%group AM_WINTabBar
%hook WINTabBar
- (void)layoutSubviews {
    %orig;
    if ([NSThread isMainThread] && self.window) {
        AMApplyAITabLayers(self, self.window);
    }
    AMScheduleScan();
}
%end
%end
%group AM_WINTabBarSystemBar
%hook WINTabBarSystemBar
- (void)layoutSubviews {
    %orig;
    if ([NSThread isMainThread] && self.window && [NSStringFromClass(self.superview.class) isEqualToString:@"WINTabBar"])
        AMApplyAITabLayers(self.superview, self.window);
}
%end
%end
// 页面切换的异步 AJX 加载可能跨多个渲染周期，有限次复查，避免无限轮询。
static NSUInteger AMPageScanGeneration;
static void AMSchedulePageRescans(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ AMSchedulePageRescans(); }); return; }
    AMScheduleScan();
    NSUInteger generation = ++AMPageScanGeneration;
    if (!AMGet(@"master", YES)) return;
    if (!AMDebugActiveRules().count) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (generation == AMPageScanGeneration && AMGet(@"master", YES) && !AMDebugActiveRules().count)
                AMRefreshEntryGesturesOnly();
        });
        return;
    }
    for (NSNumber *delay in @[@0.15, @0.75, @1.6]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue*NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (generation == AMPageScanGeneration && AMGet(@"master", YES)) AMRefreshEntrypoints();
        });
    }
}
// 仅监听已经被本插件隐藏的视图重新显示；不全局强制拦截宿主的 hidden setter。
%group AM_DebugRebound
%hook UIView
- (void)setHidden:(BOOL)hidden {
    BOOL observe = !hidden && [NSThread isMainThread] && self.hidden && [AMHiddenViews objectForKey:self] != nil;
    %orig;
    if (observe && !self.hidden && [AMHiddenViews objectForKey:self]) AMDiagHiddenReopens++;
    // Only count visibility transitions; never schedule scans or re-hide from this hook.
}
%end
%end
// 点击结束后合并一次扫描，覆盖不触发控制器生命周期的 AJX 页面。
%group AM_TouchEvents
%hook UIWindow
- (void)sendEvent:(UIEvent *)event {
    %orig;
    if (event.type != UIEventTypeTouches || !self.isKeyWindow) return;
    for (UITouch *finger in event.allTouches) {
        if (finger.phase == UITouchPhaseEnded) { AMSchedulePageRescans(); break; }
    }
}
%end
%end
%group AM_PageEvents
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if ([NSThread isMainThread]) AMInstallOnWindowWithScan(self.viewIfLoaded.window, NO);
    AMSchedulePageRescans();
}
%end
%end
%group AM_AGenUIAMapOrbView
%hook AGenUIAMapOrbView
- (void)didMoveToWindow {
    %orig;
    AMHideOrbOnAttach(self);
    AMScheduleScan();
}
%end
%end
%group AM_AGenUIVideoChatStaticIslandView
%hook AGenUIVideoChatStaticIslandView
- (void)didMoveToWindow {
    %orig;
    AMHideOrbOnAttach(self);
    AMScheduleScan();
}
%end
%end
%group AM_WINAJXCombinedWidgetView
%hook WINAJXCombinedWidgetView
- (void)didMoveToWindow {
    %orig;
    AMScheduleScan();
}
%end
%end

@interface WINTabBarItem : UIView
@end
%group AM_AINativeItem
%hook WINTabBarItem
- (void)handleTouchDown { if (!AMBlockAIItem(self)) %orig; }
- (void)handleTouchUpInside { if (!AMBlockAIItem(self)) %orig; }
- (void)onLongPressAction:(id)gesture { if (!AMBlockAIItem(self)) %orig; }
- (void)singleClick:(id)gesture { if (!AMBlockAIItem(self)) %orig; }
- (void)doubleclick:(id)gesture { if (!AMBlockAIItem(self)) %orig; }
%end
%end
%group AM_AINativeBar
%hook WINTabBar
- (BOOL)gestureRecognizerShouldBegin:(id)gesture {
    if (([gesture isKindOfClass:UITapGestureRecognizer.class] || [gesture isKindOfClass:UILongPressGestureRecognizer.class]) &&
        AMBlockAIGesture(self, gesture)) return NO;
    return %orig;
}
- (void)handleTap:(id)gesture { if (!AMBlockAIGesture(self, gesture)) %orig; }
- (void)handleLongPress:(id)gesture { if (!AMBlockAIGesture(self, gesture)) %orig; }
- (void)handleDoubleTap:(id)gesture { if (!AMBlockAIGesture(self, gesture)) %orig; }
- (void)handleEggLongPress:(id)gesture { if (!AMBlockAIGesture(self, gesture)) %orig; }
- (void)selectItem:(id)item {
    if ([item isKindOfClass:UIView.class] && AMBlockAIItem(item)) return;
    %orig;
}
- (void)tabBar:(id)bar didSelectItem:(id)item {
    if (AMBlockSystemAISelection(self, bar, item)) return;
    %orig;
}
%end
%end
%group AM_WidgetModelActions
%hook WINAJXCombinedWidgetView
- (BOOL)shouldShowItemForModel:(id)model {
    if (AMBlockPromoModel(model)) { AMModelFilterHits++; return NO; }
    return %orig;
}
- (void)combinedItemClick:(id)item {
    if (AMBlockWidgetAction(self)) return;
    if (AMBlockPromoModel(AMReadObject(item, @"model"))) { AMWidgetActionHits++; return; }
    %orig;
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
- (void)viewWillAppear:(BOOL)animated {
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
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    AMInstallSettingsButton(self);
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
    if (!AMSplashViewInstalled && AMMethodMatches(NSClassFromString(@"WINSplashView"), @selector(showWithImageData:localPath:creative:), 'v', 3) && AMMethodMatches(NSClassFromString(@"WINSplashView"), @selector(showVideoWithLocalPath:creative:), 'v', 2)) {
        AMSplashViewInstalled = YES;
        %init(AM_WINSplashView);
    }
}

static BOOL AMExactMethodEncoding(Class cls, SEL sel, const char *encoding) {
    Method method = class_getInstanceMethod(cls, sel);
    return method && method_getTypeEncoding(method) && strcmp(method_getTypeEncoding(method), encoding) == 0;
}
static void AMInstallLiveHooks(void) {
    AMInstallSplashHooks();
    if ([AMDebugVersion() isEqualToString:@"17.06.0"]) {
        Class itemClass = NSClassFromString(@"WINTabBarItem");
        Class barClass = NSClassFromString(@"WINTabBar");
        Class widgetClass = NSClassFromString(@"WINAJXCombinedWidgetView");
        if (!AMAICompactHooks &&
            AMExactMethodEncoding(barClass, @selector(amap_resolvedButtonFramesForCount:), "@24@0:8q16") &&
            AMExactMethodEncoding(barClass, @selector(amapItemFrameAtIndex:totalCount:buttonFrames:platter:), "{CGRect={CGPoint=dd}{CGSize=dd}}72@0:8q16q24@32{CGRect={CGPoint=dd}{CGSize=dd}}40")) {
            %init(AM_AICompactLayout);
            AMAICompactHooks = YES;
        }
        if (!AMAIItemHooks && [itemClass isSubclassOfClass:UIView.class] &&
            AMMethodMatches(itemClass, @selector(handleTouchDown), 'v', 0) &&
            AMMethodMatches(itemClass, @selector(handleTouchUpInside), 'v', 0) &&
            AMMethodMatches(itemClass, @selector(onLongPressAction:), 'v', 1) &&
            AMMethodMatches(itemClass, @selector(singleClick:), 'v', 1) &&
            AMMethodMatches(itemClass, @selector(doubleclick:), 'v', 1)) {
            %init(AM_AINativeItem);
            AMAIItemHooks = YES;
        }
        if (!AMAIBarHooks && [barClass isSubclassOfClass:UIView.class] &&
            AMMethodMatches(barClass, @selector(gestureRecognizerShouldBegin:), 'B', 1) &&
            AMMethodMatches(barClass, @selector(handleTap:), 'v', 1) &&
            AMMethodMatches(barClass, @selector(handleLongPress:), 'v', 1) &&
            AMMethodMatches(barClass, @selector(handleDoubleTap:), 'v', 1) &&
            AMMethodMatches(barClass, @selector(handleEggLongPress:), 'v', 1) &&
            AMMethodMatches(barClass, @selector(selectItem:), 'v', 1) &&
            AMMethodMatches(barClass, @selector(tabBar:didSelectItem:), 'v', 2)) {
            %init(AM_AINativeBar);
            AMAIBarHooks = YES;
        }
        if (!AMWidgetModelHooks && [widgetClass isSubclassOfClass:UIView.class] &&
            AMMethodMatches(widgetClass, @selector(shouldShowItemForModel:), 'B', 1) &&
            AMMethodMatches(widgetClass, @selector(combinedItemClick:), 'v', 1)) {
            %init(AM_WidgetModelActions);
            AMWidgetModelHooks = YES;
        }
    }
    static BOOL label, labelText, container, tab, systemTab, page, orb, island, widget, touch, rebound;
    static BOOL imageLoaded, imageAttach;
    if ([AMDebugVersion() isEqualToString:@"17.06.0"]) {
        Class image = NSClassFromString(@"AJXImageView");
        Class animated = NSClassFromString(@"AJXAnimatedImageView");
        if (!imageLoaded && [image isSubclassOfClass:UIView.class] &&
            AMExactMethodEncoding(image, @selector(loadSuccess:loadInfo:), "v28@0:8B16@20")) {
            imageLoaded = YES; %init(AM_AJXImageLoaded);
        }
        if (!imageAttach && [animated isSubclassOfClass:UIView.class] &&
            AMExactMethodEncoding(animated, @selector(didMoveToWindow), "v16@0:8")) {
            imageAttach = YES; %init(AM_AJXImageAttach);
        }
    }
    if (!rebound) { rebound = YES; %init(AM_DebugRebound); }
    if (!label && AMMethodMatches(NSClassFromString(@"AJXLabel"), @selector(setAttributedString:), 'v', 1)) {
        label = YES;
        %init(AM_AJXLabel);
    }
    if (!labelText && AMMethodMatches(NSClassFromString(@"AJXLabel"), @selector(setText:), 'v', 1)) {
        labelText = YES;
        %init(AM_AJXLabelText);
    }
    if (!container && AMMethodMatches(NSClassFromString(@"AJXContainerView"), @selector(setElement:), 'v', 1)) {
        container = YES;
        %init(AM_AJXContainerView);
    }
    if (!tab && [NSClassFromString(@"WINTabBar") isSubclassOfClass:UIView.class]) {
        tab = YES;
        %init(AM_WINTabBar);
    }
    if (!systemTab && [NSClassFromString(@"WINTabBarSystemBar") isSubclassOfClass:UIView.class]) {
        systemTab = YES;
        %init(AM_WINTabBarSystemBar);
    }
    if (!touch) {
        touch = YES;
        %init(AM_TouchEvents);
    }
    if (!page) {
        page = YES;
        %init(AM_PageEvents);
    }
    if (!orb && [NSClassFromString(@"AGenUIAMapOrbView") isSubclassOfClass:UIView.class]) {
        orb = YES;
        %init(AM_AGenUIAMapOrbView);
    }
    if (!island && [NSClassFromString(@"AGenUIVideoChatStaticIslandView") isSubclassOfClass:UIView.class]) {
        island = YES;
        %init(AM_AGenUIVideoChatStaticIslandView);
    }
    if (!widget && [NSClassFromString(@"WINAJXCombinedWidgetView") isSubclassOfClass:UIView.class]) {
        widget = YES;
        %init(AM_WINAJXCombinedWidgetView);
    }
}

%ctor {
    NSLog(@"[AMapNoAds 0.5.7-rc3] dylib constructor, bundle=%@", NSBundle.mainBundle.bundleIdentifier);
    dispatch_async(dispatch_get_main_queue(), ^{ AMStartEntrypoints(); });
    if (!AMHostMatches()) return;
    AMInstallSplashHooks();
    if ([NSClassFromString(@"TASettingViewController") isSubclassOfClass:UIViewController.class]) {
        %init(AM_TASettingViewController);
    }
    if ([NSClassFromString(@"LTMSettingViewController") isSubclassOfClass:UIViewController.class]) {
        %init(AM_LTMSettingViewController);
    }
}
