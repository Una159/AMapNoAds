#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMSafetyMode) {
    AMSafetyModeNormal = 0,
    AMSafetyModeDegraded,
    AMSafetyModeRecovery,
};

FOUNDATION_EXPORT void AMSafetyRecordScan(double milliseconds, NSUInteger gapCount, NSUInteger regressions);
FOUNDATION_EXPORT AMSafetyMode AMSafetyCurrentMode(void);
FOUNDATION_EXPORT BOOL AMSafetyAllowsCustomRules(void);
FOUNDATION_EXPORT BOOL AMSafetyAllowsAggressiveCollapse(void);
FOUNDATION_EXPORT NSUInteger AMSafetyRuleBudget(NSUInteger normalBudget);
FOUNDATION_EXPORT NSDictionary *AMSafetyDiagnostics(void);
FOUNDATION_EXPORT NSString *AMSafetyCompactSummary(void);
FOUNDATION_EXPORT void AMSafetyReset(void);

NS_ASSUME_NONNULL_END
