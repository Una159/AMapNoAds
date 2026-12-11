#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMReleaseGateState) {
    AMReleaseGateStateObserve = 0,
    AMReleaseGateStateReady,
    AMReleaseGateStateBlocked,
};

@interface AMReleaseGateResult : NSObject
@property(nonatomic) AMReleaseGateState state;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSArray<NSString *> *checks;
@end

FOUNDATION_EXPORT AMReleaseGateResult *AMReleaseGateEvaluate(
    BOOL preflightReady,
    NSInteger safetyMode,
    NSDictionary * _Nullable convergence,
    NSDictionary * _Nullable lightScan,
    NSDictionary * _Nullable ruleHealth,
    NSUInteger residualGaps,
    double peakScanMS
);
FOUNDATION_EXPORT NSString *AMReleaseGateCompactSummary(AMReleaseGateResult *result);

NS_ASSUME_NONNULL_END
