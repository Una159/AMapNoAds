#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class AMCollapseCandidate;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMPageConvergenceZone) {
    AMPageConvergenceZoneUnknown = 0,
    AMPageConvergenceZoneProtectedCore,
    AMPageConvergenceZoneCleanup,
};

@interface AMPageConvergenceDecision : NSObject
@property(nonatomic) AMPageConvergenceZone zone;
@property(nonatomic) BOOL allowCollapse;
@property(nonatomic) BOOL promoteCell;
@property(nonatomic, copy) NSString *reason;
@end

FOUNDATION_EXPORT AMPageConvergenceDecision *AMPageConvergenceEvaluate(
    NSNumber * _Nullable tab,
    UICollectionViewCell *cell,
    CGRect cellRectInWindow,
    NSUInteger ruleHitCount,
    CGFloat coverageRatio,
    CGSize windowSize
);
FOUNDATION_EXPORT NSDictionary *AMPageConvergenceDiagnostics(void);
FOUNDATION_EXPORT NSString *AMPageConvergenceCompactSummary(void);

NS_ASSUME_NONNULL_END
