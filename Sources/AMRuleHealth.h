#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMRuleHealthState) {
    AMRuleHealthStateUnknown = 0,
    AMRuleHealthStateHealthy,
    AMRuleHealthStateUnstable,
    AMRuleHealthStateAmbiguous,
    AMRuleHealthStateDormant,
};

FOUNDATION_EXPORT void AMRuleHealthBeginScan(void);
FOUNDATION_EXPORT void AMRuleHealthRecord(
    NSString *ruleID,
    NSUInteger matchCount,
    BOOL replacedTarget,
    BOOL reappearedTarget
);
FOUNDATION_EXPORT NSInteger AMRuleHealthPriorityAdjustment(NSString *ruleID);
FOUNDATION_EXPORT AMRuleHealthState AMRuleHealthStateForRule(NSString *ruleID);
FOUNDATION_EXPORT NSDictionary *AMRuleHealthDiagnostics(void);
FOUNDATION_EXPORT NSString *AMRuleHealthCompactSummary(void);

NS_ASSUME_NONNULL_END
