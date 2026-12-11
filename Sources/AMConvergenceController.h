#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMConvergenceState) {
    AMConvergenceStateLearning = 0,
    AMConvergenceStateSettling,
    AMConvergenceStateStable,
    AMConvergenceStateRegressed,
};

FOUNDATION_EXPORT void AMConvergenceRecord(
    NSNumber * _Nullable tab,
    NSUInteger gapCount,
    NSUInteger reappearedCount,
    NSUInteger replacementCount,
    double scanMilliseconds,
    NSUInteger mutationCount
);
FOUNDATION_EXPORT AMConvergenceState AMConvergenceStateForTab(NSNumber * _Nullable tab);
FOUNDATION_EXPORT NSTimeInterval AMConvergenceRecommendedDelay(NSNumber * _Nullable tab);
FOUNDATION_EXPORT BOOL AMConvergenceCanUseLightScan(NSNumber * _Nullable tab);
FOUNDATION_EXPORT NSDictionary *AMConvergenceDiagnostics(NSNumber * _Nullable tab);
FOUNDATION_EXPORT NSString *AMConvergenceCompactSummary(NSNumber * _Nullable tab);
FOUNDATION_EXPORT void AMConvergenceReset(NSNumber * _Nullable tab);

NS_ASSUME_NONNULL_END
