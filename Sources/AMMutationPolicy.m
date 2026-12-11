#import "AMMutationPolicy.h"

static NSString *AMClassName(id object) {
    if (!object) return @"";
    NSString *name=NSStringFromClass([object class]);
    return [name isKindOfClass:NSString.class] ? name : @"";
}

static BOOL AMNameContainsAny(
    NSString *name,
    NSArray<NSString *> *tokens
) {
    if (!name.length) return NO;

    for (NSString *token in tokens) {
        if ([name rangeOfString:token].location !=
            NSNotFound) {
            return YES;
        }
    }

    return NO;
}

static CGRect AMWindowRect(
    UIView *view,
    UIWindow *window
) {
    if (!view || !window) return CGRectNull;

    @try {
        return [view convertRect:view.bounds
                          toView:window];
    }
    @catch (__unused NSException *exception) {
        return CGRectNull;
    }
}

static BOOL AMRectUsable(
    CGRect rect,
    UIWindow *window
) {
    if (!window) return NO;
    if (CGRectIsNull(rect)) return NO;
    if (CGRectIsInfinite(rect)) return NO;
    if (CGRectIsEmpty(rect)) return NO;

    return CGRectIntersectsRect(
        rect,
        window.bounds
    );
}

static BOOL AMProtectedByConcreteClass(
    UIView *view
) {
    if (!view) return YES;

    if ([view isKindOfClass:UIWindow.class])
        return YES;

    if ([view isKindOfClass:UIScrollView.class])
        return YES;

    if ([view isKindOfClass:UITabBar.class])
        return YES;

    if ([view isKindOfClass:UINavigationBar.class])
        return YES;

    return NO;
}

static BOOL AMProtectedByName(
    NSString *name
) {
    static NSArray<NSString *> *tokens;
    static dispatch_once_t onceToken;

    dispatch_once(&onceToken, ^{
        tokens=@[
            @"MapView",
            @"MapWidgetContainer",
            @"TabBar",
            @"Navigation",
            @"Transition",
            @"RootView",
            @"Window",
            @"AMProbeOverlay",
            @"AMAIDeadZone",
            @"AMFloatBall",
            @"AMSettings"
        ];
    });

    return AMNameContainsAny(name,tokens);
}

static BOOL AMExplicitRootLikeClass(
    NSString *name
) {
    static NSSet<NSString *> *blocked;
    static dispatch_once_t onceToken;

    dispatch_once(&onceToken, ^{
        blocked=[NSSet setWithArray:@[
            @"WINRootView",
            @"AJXWINView",
            @"WINMultiStyleRootView",
            @"NMMoveContentView",
            @"AMCommonContentBackgroundView",
            @"UILayoutContainerView",
            @"UINavigationTransitionView",
            @"UIViewControllerWrapperView"
        ]];
    });

    return [blocked containsObject:name ?: @""];
}

BOOL AMMutationInsideReusableCell(
    UIView *view,
    UIWindow *window
) {
    if (!view || !window) return NO;

    NSUInteger depth=0;

    for (
        UIView *cursor=view;
        cursor && cursor!=window && depth<48;
        cursor=cursor.superview, depth++
    ) {
        if (
            [cursor isKindOfClass:
                UICollectionViewCell.class]
        ) {
            return YES;
        }

        if (
            [cursor isKindOfClass:
                UITableViewCell.class]
        ) {
            return YES;
        }

        NSString *name=AMClassName(cursor);

        if (
            [name rangeOfString:@"Cell"].location !=
            NSNotFound
        ) {
            return YES;
        }
    }

    return NO;
}

BOOL AMMutationContainsProtectedStructure(
    UIView *view,
    UIWindow *window,
    NSUInteger nodeBudget
) {
    if (!view || !window) return YES;

    if (AMProtectedByConcreteClass(view))
        return YES;

    NSString *rootName=AMClassName(view);

    if (AMProtectedByName(rootName))
        return YES;

    nodeBudget=
        MAX((NSUInteger)16,nodeBudget);

    NSMutableArray<UIView *> *queue=
        [NSMutableArray arrayWithArray:
            view.subviews ?: @[]];

    for (
        NSUInteger index=0;
        index<queue.count &&
        index<nodeBudget;
        index++
    ) {
        UIView *child=queue[index];

        if (!child) continue;

        if (AMProtectedByConcreteClass(child))
            return YES;

        NSString *name=AMClassName(child);

        if (AMProtectedByName(name))
            return YES;

        if (child.subviews.count) {
            NSUInteger remaining=
                nodeBudget>queue.count
                ? nodeBudget-queue.count
                : 0;

            if (remaining) {
                NSUInteger take=
                    MIN(
                        remaining,
                        child.subviews.count
                    );

                for (NSUInteger i=0;i<take;i++) {
                    [queue addObject:
                        child.subviews[i]];
                }
            }
        }
    }

    // If traversal itself exceeds the bounded budget, fail closed.
    return queue.count >= nodeBudget;
}

BOOL AMMutationIsNearFullscreen(
    UIView *view,
    UIWindow *window
) {
    CGRect rect=AMWindowRect(view,window);

    if (!AMRectUsable(rect,window))
        return YES;

    CGFloat windowWidth=
        MAX(1.0,CGRectGetWidth(window.bounds));

    CGFloat windowHeight=
        MAX(1.0,CGRectGetHeight(window.bounds));

    CGFloat widthRatio=
        CGRectGetWidth(rect)/windowWidth;

    CGFloat heightRatio=
        CGRectGetHeight(rect)/windowHeight;

    if (
        widthRatio>0.92 &&
        heightRatio>0.52
    ) {
        return YES;
    }

    if (CGRectGetHeight(rect)>560.0)
        return YES;

    return NO;
}

NSString *AMMutationRiskName(
    AMMutationRiskLevel level
) {
    switch (level) {
        case AMMutationRiskLevelLow:
            return @"低";
        case AMMutationRiskLevelMedium:
            return @"中";
        case AMMutationRiskLevelHigh:
            return @"高";
        case AMMutationRiskLevelBlocked:
        default:
            return @"禁止";
    }
}

@interface AMMutationDecision ()

@property(nonatomic, readwrite) BOOL allowed;
@property(nonatomic, readwrite)
    BOOL insideReusableCell;
@property(nonatomic, readwrite)
    BOOL containsProtectedStructure;
@property(nonatomic, readwrite)
    BOOL nearFullscreen;
@property(nonatomic, readwrite)
    AMMutationRiskLevel riskLevel;
@property(nonatomic, copy, readwrite)
    NSString *reason;
@property(nonatomic, readwrite)
    CGRect windowRect;

@end

@implementation AMMutationDecision
@end

static AMMutationDecision *AMDecision(
    BOOL allowed,
    BOOL insideCell,
    BOOL protectedStructure,
    BOOL nearFullscreen,
    AMMutationRiskLevel risk,
    NSString *reason,
    CGRect rect
) {
    AMMutationDecision *decision=
        [AMMutationDecision new];

    decision.allowed=allowed;
    decision.insideReusableCell=insideCell;
    decision.containsProtectedStructure=
        protectedStructure;
    decision.nearFullscreen=nearFullscreen;
    decision.riskLevel=risk;
    decision.reason=reason ?: @"";
    decision.windowRect=rect;

    return decision;
}

AMMutationDecision *AMMutationEvaluateAutoHide(
    UIView *view,
    UIWindow *window,
    NSInteger confidence
) {
    if (!view || !window) {
        return AMDecision(
            NO,
            NO,
            YES,
            YES,
            AMMutationRiskLevelBlocked,
            @"无有效视图或窗口",
            CGRectNull
        );
    }

    CGRect rect=AMWindowRect(view,window);

    if (!AMRectUsable(rect,window)) {
        return AMDecision(
            NO,
            NO,
            YES,
            YES,
            AMMutationRiskLevelBlocked,
            @"目标几何无效",
            rect
        );
    }

    NSString *name=AMClassName(view);

    if (
        AMProtectedByConcreteClass(view) ||
        AMProtectedByName(name) ||
        AMExplicitRootLikeClass(name)
    ) {
        return AMDecision(
            NO,
            NO,
            YES,
            YES,
            AMMutationRiskLevelBlocked,
            @"受保护的页面/导航/地图结构",
            rect
        );
    }

    BOOL insideCell=
        AMMutationInsideReusableCell(
            view,
            window
        );

    if (insideCell) {
        return AMDecision(
            NO,
            YES,
            NO,
            NO,
            AMMutationRiskLevelBlocked,
            @"位于复用 Cell 内，交给布局级策略",
            rect
        );
    }

    BOOL containsProtected=
        AMMutationContainsProtectedStructure(
            view,
            window,
            160
        );

    if (containsProtected) {
        return AMDecision(
            NO,
            NO,
            YES,
            NO,
            AMMutationRiskLevelBlocked,
            @"内部包含滚动/地图/导航等保护结构",
            rect
        );
    }

    BOOL nearFullscreen=
        AMMutationIsNearFullscreen(
            view,
            window
        );

    if (nearFullscreen) {
        return AMDecision(
            NO,
            NO,
            NO,
            YES,
            AMMutationRiskLevelBlocked,
            @"目标接近整页容器",
            rect
        );
    }

    CGFloat widthRatio=
        CGRectGetWidth(rect)/
        MAX(1.0,CGRectGetWidth(window.bounds));

    CGFloat heightRatio=
        CGRectGetHeight(rect)/
        MAX(1.0,CGRectGetHeight(window.bounds));

    if (
        widthRatio>1.01 ||
        heightRatio>0.28 ||
        CGRectGetHeight(rect)>260.0
    ) {
        return AMDecision(
            NO,
            NO,
            NO,
            NO,
            AMMutationRiskLevelHigh,
            @"模块尺寸超过自动隐藏安全范围",
            rect
        );
    }

    if (confidence<58) {
        return AMDecision(
            NO,
            NO,
            NO,
            NO,
            AMMutationRiskLevelHigh,
            @"识别置信度不足",
            rect
        );
    }

    if (confidence<82) {
        return AMDecision(
            NO,
            NO,
            NO,
            NO,
            AMMutationRiskLevelMedium,
            @"仅允许诊断，不自动修改",
            rect
        );
    }

    return AMDecision(
        YES,
        NO,
        NO,
        NO,
        confidence>=90
            ? AMMutationRiskLevelLow
            : AMMutationRiskLevelMedium,
        @"通过自动隐藏安全策略",
        rect
    );
}
