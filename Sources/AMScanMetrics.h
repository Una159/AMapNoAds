#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSUInteger AMScanMetricsBudgetForTab(
    NSNumber * _Nullable tab,
    NSUInteger defaultBudget
);

FOUNDATION_EXPORT void AMScanMetricsRecord(
    NSNumber * _Nullable tab,
    double elapsedMilliseconds,
    NSUInteger viewCount,
    NSUInteger candidateRuleCount,
    NSUInteger evaluatedRuleCount,
    NSUInteger defaultBudget,
    NSUInteger reducedBudget,
    double reduceThresholdMilliseconds,
    double restoreThresholdMilliseconds
);

FOUNDATION_EXPORT NSDictionary *AMScanMetricsSnapshot(
    NSNumber * _Nullable tab
);

FOUNDATION_EXPORT NSString *AMScanMetricsCompactSummary(
    NSNumber * _Nullable tab
);

FOUNDATION_EXPORT void AMScanMetricsReset(void);

NS_ASSUME_NONNULL_END
