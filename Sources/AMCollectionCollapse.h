#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMCollapseBackend) {
    AMCollapseBackendNone = 0,
    AMCollapseBackendDelegateSize = 1,
    AMCollapseBackendLayoutAttributes = 2,
};

@interface AMCollapseCandidate : NSObject
@property(nonatomic, weak) UICollectionView *collectionView;
@property(nonatomic, weak) UICollectionViewCell *cell;
@property(nonatomic, copy) NSIndexPath *indexPath;
@property(nonatomic) NSUInteger ruleHitCount;
@property(nonatomic) CGFloat coveredArea;
@property(nonatomic) CGRect unionRect;
@property(nonatomic) CGFloat cellArea;
@property(nonatomic) CGFloat coverageRatio;
@property(nonatomic) BOOL eligible;
@property(nonatomic) AMCollapseBackend backend;
@property(nonatomic, copy) NSString *reason;
@end

FOUNDATION_EXPORT AMCollapseCandidate * _Nullable AMCollapseCandidateCreate(
    UIView *target,
    UIWindow *window
);

FOUNDATION_EXPORT void AMCollapseCandidateAccumulate(
    AMCollapseCandidate *candidate,
    UIView *matchedView,
    UIWindow *window
);

FOUNDATION_EXPORT BOOL AMCollapseCandidateFinalize(
    AMCollapseCandidate *candidate
);

FOUNDATION_EXPORT BOOL AMCollapseApplyCandidate(
    AMCollapseCandidate *candidate
);

FOUNDATION_EXPORT void AMCollapseReconcileCandidates(
    NSArray<AMCollapseCandidate *> *candidates,
    UIWindow *window
);

FOUNDATION_EXPORT NSDictionary *AMCollapseDiagnostics(void);
FOUNDATION_EXPORT NSString *AMCollapseCompactSummary(void);

NS_ASSUME_NONNULL_END
