#import "AMRuleRuntime.h"
#include <math.h>
#import "AMRuleHealth.h"

static NSString *AMSafeString(id value) {
    return [value isKindOfClass:NSString.class] ? [(NSString *)value copy] : nil;
}

static NSArray *AMSafeArray(id value) {
    return [value isKindOfClass:NSArray.class] ? value : nil;
}

static NSNumber *AMSafeNumber(id value) {
    return [value isKindOfClass:NSNumber.class] ? value : nil;
}

static NSString *AMFirstPathClass(NSDictionary *rule) {
    NSArray *path=AMSafeArray(rule[@"path"]);
    NSString *first=AMSafeString(path.firstObject);
    return first.length ? first : nil;
}

static NSArray<NSNumber *> *AMQuantizedGeometry(NSDictionary *rule) {
    NSArray *geometry=AMSafeArray(rule[@"geometry"]);
    if (!geometry.count) return @[];
    NSMutableArray<NSNumber *> *result=[NSMutableArray arrayWithCapacity:MIN((NSUInteger)4, geometry.count)];
    for (NSUInteger i=0; i<MIN((NSUInteger)4, geometry.count); i++) {
        id raw=geometry[i];
        double value=[raw respondsToSelector:@selector(doubleValue)] ? [raw doubleValue] : 0.0;
        [result addObject:@(llround(value*100.0))];
    }
    return result;
}

NSString *AMRuleRuntimeKey(NSDictionary *rule) {
    if (![rule isKindOfClass:NSDictionary.class]) return @"invalid";
    NSString *first=AMFirstPathClass(rule) ?: @"";
    NSString *group=AMSafeString(rule[@"group"]) ?: @"-";
    NSString *scope=AMSafeString(rule[@"scope"]) ?: @"-";
    NSString *mode=AMSafeString(rule[@"mode"]) ?: @"hide";
    NSString *source=AMSafeString(rule[@"sourceKey"]) ?: @"-";
    NSNumber *tab=AMSafeNumber(rule[@"tab"]) ?: @(-1);
    NSArray *geometry=AMQuantizedGeometry(rule);
    return [NSString stringWithFormat:@"%@|%@|%@|%@|%@|%@|%@",
            tab, group, scope, mode, first, source, geometry];
}

NSInteger AMRuleRuntimePriority(NSDictionary *rule, NSString *previewRuleID) {
    if (![rule isKindOfClass:NSDictionary.class]) return NSIntegerMin/2;

    NSInteger priority=0;
    if ([rule[@"selectorVersion"] integerValue] >= 2) priority += 1000;
    if ([rule[@"stable"] isKindOfClass:NSDictionary.class]) priority += 300;
    if (AMSafeString(rule[@"sourceKey"]).length) priority += 120;
    if (AMSafeArray(rule[@"siblings"]).count) priority += 45;
    if ([rule[@"scrollAnchor"] isKindOfClass:NSDictionary.class]) priority += 35;

    NSInteger confidence=[rule[@"confidence"] integerValue];
    confidence=MAX(0, MIN(99, confidence));
    priority += confidence;

    NSString *mode=AMSafeString(rule[@"mode"]);
    if ([mode isEqualToString:@"detach"]) priority += 10;

    NSString *ruleID=AMSafeString(rule[@"id"]);
    if (ruleID.length) priority += AMRuleHealthPriorityAdjustment(ruleID);
    if (previewRuleID.length && [ruleID isEqualToString:previewRuleID]) priority += 5000;
    return priority;
}

@interface AMRuleRuntimePlan ()
@property(nonatomic, copy, readwrite) NSArray<NSDictionary *> *selectedRules;
@property(nonatomic, copy, readwrite) NSDictionary<NSString *, NSArray<NSDictionary *> *> *rulesByFirstClass;
@property(nonatomic, copy, readwrite) NSArray<NSDictionary *> *wildcardRules;
@property(nonatomic, readwrite) NSUInteger inputCount;
@property(nonatomic, readwrite) NSUInteger deduplicatedCount;
@property(nonatomic, readwrite) NSUInteger budgetSkippedCount;
@property(nonatomic, readwrite) NSUInteger indexedRuleCount;
@property(nonatomic, readwrite) NSUInteger wildcardRuleCount;
@end

@implementation AMRuleRuntimePlan

- (NSArray<NSDictionary *> *)rulesForClassName:(NSString *)className {
    if (!className.length) return self.wildcardRules;
    NSArray<NSDictionary *> *indexed=self.rulesByFirstClass[className];
    if (!indexed.count) return self.wildcardRules;
    if (!self.wildcardRules.count) return indexed;

    NSMutableArray<NSDictionary *> *merged=
        [NSMutableArray arrayWithCapacity:indexed.count+self.wildcardRules.count];
    [merged addObjectsFromArray:indexed];
    [merged addObjectsFromArray:self.wildcardRules];
    return merged;
}

@end

static NSComparisonResult AMCompareRules(
    NSDictionary *a,
    NSDictionary *b,
    NSString *previewRuleID
) {
    NSInteger pa=AMRuleRuntimePriority(a, previewRuleID);
    NSInteger pb=AMRuleRuntimePriority(b, previewRuleID);
    if (pa>pb) return NSOrderedAscending;
    if (pa<pb) return NSOrderedDescending;

    NSString *ida=AMSafeString(a[@"id"]) ?: @"";
    NSString *idb=AMSafeString(b[@"id"]) ?: @"";
    return [ida compare:idb options:NSLiteralSearch];
}

AMRuleRuntimePlan *AMRuleRuntimeBuildPlan(
    NSArray<NSDictionary *> *rules,
    NSUInteger budget,
    NSMutableDictionary<NSString *, NSString *> *states,
    NSString *previewRuleID
) {
    AMRuleRuntimePlan *plan=[AMRuleRuntimePlan new];
    if (![rules isKindOfClass:NSArray.class]) rules=@[];
    if (![states isKindOfClass:NSMutableDictionary.class])
        states=[NSMutableDictionary dictionary];

    plan.inputCount=rules.count;
    budget=MAX((NSUInteger)1, budget);

    // Runtime dedupe is intentionally non-destructive. Saved data is untouched.
    // Newer/stable/high-confidence selectors win over legacy equivalents.
    NSMutableDictionary<NSString *, NSDictionary *> *bestByKey=
        [NSMutableDictionary dictionary];
    NSMutableArray<NSDictionary *> *unique=[NSMutableArray array];
    NSUInteger deduped=0;

    for (id raw in [rules reverseObjectEnumerator]) {
        if (![raw isKindOfClass:NSDictionary.class]) continue;

        NSDictionary *rule=(NSDictionary *)raw;
        NSString *key=AMRuleRuntimeKey(rule);
        NSDictionary *existing=bestByKey[key];

        if (!existing) {
            bestByKey[key]=rule;
            [unique addObject:rule];
            continue;
        }

        deduped++;
        NSDictionary *loser=rule;

        if (AMRuleRuntimePriority(rule, previewRuleID) >
            AMRuleRuntimePriority(existing, previewRuleID)) {
            loser=existing;
            NSUInteger idx=[unique indexOfObjectIdenticalTo:existing];
            if (idx != NSNotFound) unique[idx]=rule;
            bestByKey[key]=rule;
        }

        NSString *loserID=AMSafeString(loser[@"id"]);
        if (loserID.length) states[loserID]=@"运行时重复";
    }

    [unique sortUsingComparator:^NSComparisonResult(
        NSDictionary *a,
        NSDictionary *b
    ) {
        return AMCompareRules(a,b,previewRuleID);
    }];

    NSUInteger skipped=0;
    if (unique.count > budget) {
        for (NSUInteger i=budget; i<unique.count; i++) {
            NSString *ruleID=AMSafeString(unique[i][@"id"]);
            if (ruleID.length) states[ruleID]=@"页面预算暂停";
            skipped++;
        }

        [unique removeObjectsInRange:
            NSMakeRange(budget, unique.count-budget)];
    }

    // Compile a first-class index. Normal rules have path[0]. Malformed/legacy
    // rules remain in a small wildcard bucket to keep migration non-destructive.
    NSMutableDictionary<
        NSString *,
        NSMutableArray<NSDictionary *> *
    > *mutableIndex=[NSMutableDictionary dictionary];

    NSMutableArray<NSDictionary *> *wildcards=[NSMutableArray array];
    NSUInteger indexedCount=0;

    for (NSDictionary *rule in unique) {
        NSString *first=AMFirstPathClass(rule);

        if (!first.length) {
            [wildcards addObject:rule];
            continue;
        }

        NSMutableArray<NSDictionary *> *bucket=mutableIndex[first];

        if (!bucket) {
            bucket=[NSMutableArray array];
            mutableIndex[first]=bucket;
        }

        [bucket addObject:rule];
        indexedCount++;
    }

    NSMutableDictionary<
        NSString *,
        NSArray<NSDictionary *> *
    > *frozenIndex=
        [NSMutableDictionary dictionaryWithCapacity:mutableIndex.count];

    [mutableIndex enumerateKeysAndObjectsUsingBlock:^(
        NSString *key,
        NSMutableArray<NSDictionary *> *bucket,
        BOOL *stop
    ) {
        frozenIndex[key]=[bucket copy];
    }];

    plan.selectedRules=[unique copy];
    plan.rulesByFirstClass=[frozenIndex copy];
    plan.wildcardRules=[wildcards copy];
    plan.deduplicatedCount=deduped;
    plan.budgetSkippedCount=skipped;
    plan.indexedRuleCount=indexedCount;
    plan.wildcardRuleCount=wildcards.count;

    return plan;
}

NSDictionary *AMRuleRuntimePlanDiagnostics(AMRuleRuntimePlan *plan) {
    if (!plan) return @{};

    return @{
        @"input": @(plan.inputCount),
        @"selected": @(plan.selectedRules.count),
        @"deduped": @(plan.deduplicatedCount),
        @"budgetSkipped": @(plan.budgetSkippedCount),
        @"indexed": @(plan.indexedRuleCount),
        @"wildcards": @(plan.wildcardRuleCount),
        @"classBuckets": @(plan.rulesByFirstClass.count)
    };
}
