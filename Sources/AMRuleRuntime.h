#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface AMRuleRuntimePlan : NSObject
@property(nonatomic, copy, readonly) NSArray<NSDictionary *> *selectedRules;
@property(nonatomic, copy, readonly) NSDictionary<NSString *, NSArray<NSDictionary *> *> *rulesByFirstClass;
@property(nonatomic, copy, readonly) NSArray<NSDictionary *> *wildcardRules;
@property(nonatomic, readonly) NSUInteger inputCount;
@property(nonatomic, readonly) NSUInteger deduplicatedCount;
@property(nonatomic, readonly) NSUInteger budgetSkippedCount;
@property(nonatomic, readonly) NSUInteger indexedRuleCount;
@property(nonatomic, readonly) NSUInteger wildcardRuleCount;
- (NSArray<NSDictionary *> *)rulesForClassName:(NSString *)className;
@end

FOUNDATION_EXPORT NSString *AMRuleRuntimeKey(NSDictionary *rule);
FOUNDATION_EXPORT NSInteger AMRuleRuntimePriority(NSDictionary *rule, NSString * _Nullable previewRuleID);
FOUNDATION_EXPORT AMRuleRuntimePlan *AMRuleRuntimeBuildPlan(
    NSArray<NSDictionary *> *rules,
    NSUInteger budget,
    NSMutableDictionary<NSString *, NSString *> *states,
    NSString * _Nullable previewRuleID
);
FOUNDATION_EXPORT NSDictionary *AMRuleRuntimePlanDiagnostics(AMRuleRuntimePlan *plan);

NS_ASSUME_NONNULL_END
