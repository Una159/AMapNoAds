#import "AMCollectionCollapse.h"
#import <objc/runtime.h>

static NSMapTable<
    UICollectionView *,
    NSMutableSet<NSIndexPath *> *
> *gCollapsedItems;

static NSMutableDictionary<
    NSString *,
    NSValue *
> *gDelegateOriginalIMPs;

static NSMutableSet<NSString *> *
    gDelegateHookedClasses;

static NSMutableDictionary<
    NSString *,
    NSValue *
> *gLayoutItemOriginalIMPs;

static NSMutableSet<NSString *> *
    gLayoutHookedClasses;

static NSUInteger gCandidates;
static NSUInteger gEligible;
static NSUInteger gApplied;
static NSUInteger gDelegateHooks;
static NSUInteger gLayoutHooks;
static NSUInteger gHookMisses;
static NSUInteger gInvalidations;
static NSUInteger gRejectedProtected;
static NSUInteger gRejectedCoverage;
static NSUInteger gRejectedGeometry;
static NSUInteger gRestored;
static NSUInteger gReconciliations;

@implementation AMCollapseCandidate
@end

static NSMutableSet<NSIndexPath *> *
AMCollapsedSet(
    UICollectionView *collection,
    BOOL create
) {
    if (!collection) return nil;

    if (!gCollapsedItems && create) {
        gCollapsedItems=
            [NSMapTable weakToStrongObjectsMapTable];
    }

    NSMutableSet *set=
        [gCollapsedItems objectForKey:collection];

    if (!set && create) {
        set=[NSMutableSet set];

        [gCollapsedItems
            setObject:set
            forKey:collection];
    }

    return set;
}

static UICollectionViewCell *
AMFindCell(
    UIView *view,
    UIWindow *window
) {
    if (!view || !window) return nil;

    NSUInteger depth=0;

    for (
        UIView *cursor=view;
        cursor &&
        cursor!=window &&
        depth<48;
        cursor=cursor.superview,
        depth++
    ) {
        if (
            [cursor isKindOfClass:
                UICollectionViewCell.class]
        ) {
            return (UICollectionViewCell *)cursor;
        }

        if (
            [cursor isKindOfClass:
                UITableViewCell.class]
        ) {
            return nil;
        }
    }

    return nil;
}

static UICollectionView *
AMFindCollection(
    UICollectionViewCell *cell,
    UIWindow *window
) {
    if (!cell || !window) return nil;

    NSUInteger depth=0;

    for (
        UIView *cursor=cell.superview;
        cursor &&
        cursor!=window &&
        depth<32;
        cursor=cursor.superview,
        depth++
    ) {
        if (
            [cursor isKindOfClass:
                UICollectionView.class]
        ) {
            return (UICollectionView *)cursor;
        }
    }

    return nil;
}

static CGRect AMSafeWindowRect(
    UIView *view,
    UIWindow *window
) {
    if (!view || !window)
        return CGRectNull;

    @try {
        return [view
            convertRect:view.bounds
            toView:window];
    }
    @catch (__unused NSException *exception) {
        return CGRectNull;
    }
}

static BOOL AMValidRect(
    CGRect rect
) {
    if (CGRectIsNull(rect))
        return NO;

    if (CGRectIsInfinite(rect))
        return NO;

    if (CGRectIsEmpty(rect))
        return NO;

    return
        CGRectGetWidth(rect)>0.5 &&
        CGRectGetHeight(rect)>0.5;
}

static BOOL AMProtectedIndexPath(
    UICollectionView *collection,
    NSIndexPath *indexPath
) {
    if (!collection || !indexPath)
        return YES;

    // Never collapse a section header/footer through the item path.
    // The engine only receives actual cell index paths.
    if (indexPath.section < 0 ||
        indexPath.item < 0)
        return YES;

    // The native bottom tab is not a collection view today, but this
    // fail-closed class check protects future host implementations.
    NSString *collectionName=
        NSStringFromClass(collection.class);

    if (
        [collectionName containsString:@"TabBar"] ||
        [collectionName containsString:@"Navigation"] ||
        [collectionName containsString:@"MapView"]
    ) {
        return YES;
    }

    return NO;
}

AMCollapseCandidate *AMCollapseCandidateCreate(
    UIView *target,
    UIWindow *window
) {
    UICollectionViewCell *cell=
        AMFindCell(target,window);

    if (!cell) return nil;

    UICollectionView *collection=
        AMFindCollection(cell,window);

    if (!collection) return nil;

    NSIndexPath *indexPath=
        [collection indexPathForCell:cell];

    if (!indexPath) return nil;

    AMCollapseCandidate *candidate=
        [AMCollapseCandidate new];

    candidate.collectionView=collection;
    candidate.cell=cell;
    candidate.indexPath=indexPath;
    candidate.unionRect=CGRectNull;

    CGRect cellRect=
        AMSafeWindowRect(cell,window);

    if (AMValidRect(cellRect)) {
        candidate.cellArea=
            MAX(
                1.0,
                CGRectGetWidth(cellRect) *
                CGRectGetHeight(cellRect)
            );
    } else {
        candidate.cellArea=1.0;
    }

    gCandidates++;
    return candidate;
}

void AMCollapseCandidateAccumulate(
    AMCollapseCandidate *candidate,
    UIView *matchedView,
    UIWindow *window
) {
    if (!candidate ||
        !matchedView ||
        !window)
        return;

    UICollectionViewCell *cell=
        candidate.cell;

    if (!cell ||
        cell.window!=window)
        return;

    CGRect cellRect=
        AMSafeWindowRect(cell,window);

    CGRect viewRect=
        AMSafeWindowRect(matchedView,window);

    if (!AMValidRect(cellRect) ||
        !AMValidRect(viewRect)) {
        gRejectedGeometry++;
        return;
    }

    CGRect intersection=
        CGRectIntersection(
            cellRect,
            viewRect
        );

    if (!AMValidRect(intersection))
        return;

    candidate.ruleHitCount++;

    if (CGRectIsNull(candidate.unionRect)) {
        candidate.unionRect=intersection;
    } else {
        candidate.unionRect=
            CGRectUnion(
                candidate.unionRect,
                intersection
            );
    }

    // Keep the summed area as a diagnostic only. Eligibility uses the
    // union rectangle to avoid double-counting nested AJX containers.
    candidate.coveredArea +=
        CGRectGetWidth(intersection) *
        CGRectGetHeight(intersection);
}

BOOL AMCollapseCandidateFinalize(
    AMCollapseCandidate *candidate
) {
    if (!candidate ||
        !candidate.collectionView ||
        !candidate.cell ||
        !candidate.indexPath) {
        return NO;
    }

    if (
        AMProtectedIndexPath(
            candidate.collectionView,
            candidate.indexPath
        )
    ) {
        candidate.eligible=NO;
        candidate.reason=@"protected";
        gRejectedProtected++;
        return NO;
    }

    CGFloat unionArea=0.0;

    if (AMValidRect(candidate.unionRect)) {
        unionArea=
            CGRectGetWidth(candidate.unionRect) *
            CGRectGetHeight(candidate.unionRect);
    }

    candidate.coverageRatio=
        MIN(
            1.0,
            unionArea /
            MAX(1.0,candidate.cellArea)
        );

    // Multiple rules often point at nested layers of the same AJX module.
    // Union coverage avoids treating those nested hits as independent area.
    BOOL strongSingle=
        candidate.ruleHitCount==1 &&
        candidate.coverageRatio>=0.82;

    BOOL strongMulti=
        candidate.ruleHitCount>=2 &&
        candidate.coverageRatio>=0.66;

    BOOL broadMulti=
        candidate.ruleHitCount>=3 &&
        candidate.coverageRatio>=0.52;

    candidate.eligible=
        strongSingle ||
        strongMulti ||
        broadMulti;

    if (!candidate.eligible) {
        candidate.reason=@"coverage";
        gRejectedCoverage++;
        return NO;
    }

    candidate.reason=@"eligible";
    gEligible++;
    return YES;
}

static CGSize AMDelegateSizeHook(
    id delegate,
    SEL command,
    UICollectionView *collection,
    UICollectionViewLayout *layout,
    NSIndexPath *indexPath
) {
    NSString *className=
        NSStringFromClass([delegate class]);

    IMP original=
        (IMP)[gDelegateOriginalIMPs[
            className
        ] pointerValue];

    CGSize size=CGSizeZero;

    if (original) {
        size=
            ((CGSize (*)(
                id,
                SEL,
                UICollectionView *,
                UICollectionViewLayout *,
                NSIndexPath *
            ))original)(
                delegate,
                command,
                collection,
                layout,
                indexPath
            );
    } else if (
        [layout isKindOfClass:
            UICollectionViewFlowLayout.class]
    ) {
        size=
            ((UICollectionViewFlowLayout *)
                layout).itemSize;
    }

    NSMutableSet *collapsed=
        AMCollapsedSet(collection,NO);

    if ([collapsed containsObject:indexPath]) {
        size.height=0.5;
    }

    return size;
}

static BOOL AMInstallDelegateBackend(
    UICollectionView *collection
) {
    id delegate=collection.delegate;

    if (!delegate) return NO;

    Class cls=[delegate class];
    NSString *name=NSStringFromClass(cls);

    if (
        [gDelegateHookedClasses
            containsObject:name]
    ) {
        return YES;
    }

    SEL selector=
        @selector(
            collectionView:
            layout:
            sizeForItemAtIndexPath:
        );

    Method method=
        class_getInstanceMethod(
            cls,
            selector
        );

    if (!method)
        return NO;

    IMP original=
        method_getImplementation(method);

    const char *types=
        method_getTypeEncoding(method);

    // Materialize inherited implementations on the concrete host class
    // before replacing them. This avoids changing UIKit superclass behavior.
    class_addMethod(
        cls,
        selector,
        original,
        types
    );

    method=
        class_getInstanceMethod(
            cls,
            selector
        );

    if (!method)
        return NO;

    if (!gDelegateOriginalIMPs)
        gDelegateOriginalIMPs=
            [NSMutableDictionary dictionary];

    if (!gDelegateHookedClasses)
        gDelegateHookedClasses=
            [NSMutableSet set];

    gDelegateOriginalIMPs[name]=
        [NSValue valueWithPointer:
            (const void *)
            method_getImplementation(method)];

    method_setImplementation(
        method,
        (IMP)AMDelegateSizeHook
    );

    [gDelegateHookedClasses
        addObject:name];

    gDelegateHooks++;
    return YES;
}

static UICollectionView *
AMCollectionForLayout(
    UICollectionViewLayout *layout
) {
    if (!layout) return nil;

    // Public UICollectionViewLayout API.
    return layout.collectionView;
}

static UICollectionViewLayoutAttributes *
AMLayoutItemHook(
    UICollectionViewLayout *layout,
    SEL command,
    NSIndexPath *indexPath
) {
    NSString *className=
        NSStringFromClass(layout.class);

    IMP original=
        (IMP)[gLayoutItemOriginalIMPs[
            className
        ] pointerValue];

    UICollectionViewLayoutAttributes *attributes=
        nil;

    if (original) {
        attributes=
            ((UICollectionViewLayoutAttributes *(*)(
                id,
                SEL,
                NSIndexPath *
            ))original)(
                layout,
                command,
                indexPath
            );
    }

    UICollectionView *collection=
        AMCollectionForLayout(layout);

    NSMutableSet *collapsed=
        AMCollapsedSet(collection,NO);

    if (
        !attributes ||
        ![collapsed containsObject:indexPath]
    ) {
        return attributes;
    }

    // Never mutate a host layout's cached attributes object in place.
    UICollectionViewLayoutAttributes *copy=
        [attributes copy];

    CGRect frame=copy.frame;
    frame.size.height=0.5;
    copy.frame=frame;
    copy.alpha=0.0;

    return copy;
}

static BOOL AMInstallLayoutBackend(
    UICollectionView *collection
) {
    UICollectionViewLayout *layout=
        collection.collectionViewLayout;

    if (!layout) return NO;

    Class cls=layout.class;
    NSString *name=NSStringFromClass(cls);

    // Never hook UIKit's base classes globally. We only patch a concrete
    // host layout subclass that already implements item attributes itself.
    if (
        cls==UICollectionViewLayout.class ||
        cls==UICollectionViewFlowLayout.class
    ) {
        return NO;
    }

    if (
        [gLayoutHookedClasses
            containsObject:name]
    ) {
        return YES;
    }

    SEL selector=
        @selector(
            layoutAttributesForItemAtIndexPath:
        );

    Method method=
        class_getInstanceMethod(
            cls,
            selector
        );

    if (!method)
        return NO;

    Method own=
        class_getInstanceMethod(
            cls,
            selector
        );

    if (!own)
        return NO;

    IMP implementation=
        method_getImplementation(method);

    const char *types=
        method_getTypeEncoding(method);

    class_addMethod(
        cls,
        selector,
        implementation,
        types
    );

    method=
        class_getInstanceMethod(
            cls,
            selector
        );

    if (!method)
        return NO;

    if (!gLayoutItemOriginalIMPs)
        gLayoutItemOriginalIMPs=
            [NSMutableDictionary dictionary];

    if (!gLayoutHookedClasses)
        gLayoutHookedClasses=
            [NSMutableSet set];

    gLayoutItemOriginalIMPs[name]=
        [NSValue valueWithPointer:
            (const void *)
            method_getImplementation(method)];

    method_setImplementation(
        method,
        (IMP)AMLayoutItemHook
    );

    [gLayoutHookedClasses
        addObject:name];

    gLayoutHooks++;
    return YES;
}

static AMCollapseBackend AMEnsureBackend(
    UICollectionView *collection
) {
    if (!collection)
        return AMCollapseBackendNone;

    if (AMInstallDelegateBackend(collection))
        return AMCollapseBackendDelegateSize;

    if (AMInstallLayoutBackend(collection))
        return AMCollapseBackendLayoutAttributes;

    gHookMisses++;
    return AMCollapseBackendNone;
}

BOOL AMCollapseApplyCandidate(
    AMCollapseCandidate *candidate
) {
    if (!candidate)
        return NO;

    if (!candidate.eligible &&
        !AMCollapseCandidateFinalize(candidate))
        return NO;

    UICollectionView *collection=
        candidate.collectionView;

    NSIndexPath *indexPath=
        candidate.indexPath;

    if (!collection || !indexPath)
        return NO;

    AMCollapseBackend backend=
        AMEnsureBackend(collection);

    candidate.backend=backend;

    if (backend==AMCollapseBackendNone) {
        candidate.reason=
            @"no-backend";
        return NO;
    }

    NSMutableSet *set=
        AMCollapsedSet(collection,YES);

    BOOL inserted=
        ![set containsObject:indexPath];

    [set addObject:indexPath];

    if (inserted)
        gApplied++;

    [collection.collectionViewLayout
        invalidateLayout];

    [collection setNeedsLayout];

    gInvalidations++;
    candidate.reason=
        backend==AMCollapseBackendDelegateSize
        ? @"delegate-size"
        : @"layout-attributes";

    return YES;
}

void AMCollapseReconcileCandidates(
    NSArray<AMCollapseCandidate *> *candidates,
    UIWindow *window
) {
    if (![candidates isKindOfClass:NSArray.class] || !window)
        return;

    gReconciliations++;

    NSMapTable<
        UICollectionView *,
        NSMutableSet<NSIndexPath *> *
    > *desired=
        [NSMapTable weakToStrongObjectsMapTable];

    NSMutableSet<UICollectionView *> *touched=
        [NSMutableSet set];

    for (AMCollapseCandidate *candidate in candidates) {
        if (
            ![candidate isKindOfClass:AMCollapseCandidate.class] ||
            !candidate.collectionView ||
            candidate.collectionView.window!=window
        ) {
            continue;
        }

        if (!candidate.eligible &&
            !AMCollapseCandidateFinalize(candidate)) {
            continue;
        }

        UICollectionView *collection=
            candidate.collectionView;

        NSIndexPath *indexPath=
            candidate.indexPath;

        if (!indexPath)
            continue;

        AMCollapseBackend backend=
            AMEnsureBackend(collection);

        candidate.backend=backend;

        if (backend==AMCollapseBackendNone) {
            candidate.reason=@"no-backend";
            continue;
        }

        NSMutableSet *wanted=
            [desired objectForKey:collection];

        if (!wanted) {
            wanted=[NSMutableSet set];
            [desired setObject:wanted forKey:collection];
        }

        [wanted addObject:indexPath];
        [touched addObject:collection];

        NSMutableSet *current=
            AMCollapsedSet(collection,YES);

        if (![current containsObject:indexPath]) {
            [current addObject:indexPath];
            gApplied++;
        }

        candidate.reason=
            backend==AMCollapseBackendDelegateSize
            ? @"delegate-size"
            : @"layout-attributes";
    }

    // Reconcile every live collection previously touched by the engine.
    // This is what makes rule disable/tab switches/cell reuse reversible.
    for (UICollectionView *collection in gCollapsedItems.keyEnumerator.allObjects) {
        if (!collection || collection.window!=window)
            continue;

        NSMutableSet *current=
            AMCollapsedSet(collection,NO);

        NSMutableSet *wanted=
            [desired objectForKey:collection];

        if (!wanted)
            wanted=[NSMutableSet set];

        NSMutableSet *obsolete=
            [current mutableCopy];

        [obsolete minusSet:wanted];

        if (obsolete.count) {
            [current minusSet:obsolete];
            gRestored += obsolete.count;
            [touched addObject:collection];
        }
    }

    // One invalidation per changed/live collection per scan.
    for (UICollectionView *collection in touched) {
        [collection.collectionViewLayout invalidateLayout];
        [collection setNeedsLayout];
        gInvalidations++;
    }
}

NSDictionary *AMCollapseDiagnostics(void) {
    return @{
        @"candidates": @(gCandidates),
        @"eligible": @(gEligible),
        @"applied": @(gApplied),
        @"delegateHooks": @(gDelegateHooks),
        @"layoutHooks": @(gLayoutHooks),
        @"hookMisses": @(gHookMisses),
        @"invalidations": @(gInvalidations),
        @"rejectedProtected":
            @(gRejectedProtected),
        @"rejectedCoverage":
            @(gRejectedCoverage),
        @"rejectedGeometry":
            @(gRejectedGeometry),
        @"restored": @(gRestored),
        @"reconciliations": @(gReconciliations)
    };
}

NSString *AMCollapseCompactSummary(void) {
    NSDictionary *d=
        AMCollapseDiagnostics();

    return [NSString stringWithFormat:
        @"candidate=%@ eligible=%@ applied=%@ "
         "delegate=%@ layout=%@ miss=%@ "
         "coverageReject=%@ restored=%@ reconcile=%@",
        d[@"candidates"],
        d[@"eligible"],
        d[@"applied"],
        d[@"delegateHooks"],
        d[@"layoutHooks"],
        d[@"hookMisses"],
        d[@"rejectedCoverage"],
        d[@"restored"],
        d[@"reconciliations"]
    ];
}
