#import "AMMutationPlan.h"
#include <stdint.h>

@implementation AMMutationIntent
@end

@interface AMMutationPlan ()
@property(nonatomic, readwrite) NSArray<AMMutationIntent *> *intents;
@property(nonatomic, readwrite) NSUInteger inputCount;
@property(nonatomic, readwrite) NSUInteger deduplicatedCount;
@property(nonatomic, readwrite) NSUInteger detachCount;
@property(nonatomic, readwrite) NSUInteger suppressCount;
@end

@implementation AMMutationPlan
@end

static NSInteger AMIntentPriority(
    AMMutationAction action,
    NSString *reason
) {
    NSInteger score=
        action==AMMutationActionDetach
        ? 1000
        : 100;

    if ([reason hasPrefix:@"exact:"])
        score += 500;

    if ([reason hasPrefix:@"rule:"])
        score += 100;

    return score;
}

static AMMutationIntent *AMIntent(
    UIView *view,
    AMMutationAction action,
    NSString *reason
) {
    if (!view) return nil;

    AMMutationIntent *intent=
        [AMMutationIntent new];

    intent.view=view;
    intent.action=action;
    intent.reason=reason ?: @"unknown";
    intent.priority=
        AMIntentPriority(
            action,
            intent.reason
        );

    return intent;
}

AMMutationPlan *AMMutationPlanBuild(
    NSSet<UIView *> *desiredViews,
    NSMapTable<UIView *, NSString *> *detachReasons,
    NSMapTable<UIView *, NSString *> *exactDetachReasons
) {
    AMMutationPlan *plan=
        [AMMutationPlan new];

    NSMutableDictionary<
        NSValue *,
        AMMutationIntent *
    > *byView=
        [NSMutableDictionary dictionary];

    NSUInteger input=0;

    for (UIView *view in desiredViews) {
        if (!view) continue;

        input++;

        NSString *ruleReason=
            [detachReasons objectForKey:view];

        AMMutationAction action=
            ruleReason.length
            ? AMMutationActionDetach
            : AMMutationActionSuppress;

        NSString *reason=
            ruleReason.length
            ? [@"rule:" stringByAppendingString:ruleReason]
            : @"desired";

        NSString *exactReason=[exactDetachReasons objectForKey:view];
        if (exactReason.length) {
            action=AMMutationActionDetach;
            reason=[@"exact:" stringByAppendingString:exactReason];
        }

        AMMutationIntent *candidate=
            AMIntent(
                view,
                action,
                reason
            );

        NSValue *key=
            [NSValue valueWithNonretainedObject:view];

        AMMutationIntent *existing=
            byView[key];

        if (
            !existing ||
            candidate.priority >
            existing.priority
        ) {
            byView[key]=candidate;
        }
    }

    NSArray<AMMutationIntent *> *intents=
        [byView.allValues
            sortedArrayUsingComparator:
            ^NSComparisonResult(
                AMMutationIntent *a,
                AMMutationIntent *b
            ) {
                if (a.priority>b.priority)
                    return NSOrderedAscending;

                if (a.priority<b.priority)
                    return NSOrderedDescending;

                uintptr_t pa=
                    (uintptr_t)(__bridge void *)a.view;

                uintptr_t pb=
                    (uintptr_t)(__bridge void *)b.view;

                if (pa<pb)
                    return NSOrderedAscending;

                if (pa>pb)
                    return NSOrderedDescending;

                return NSOrderedSame;
            }];

    NSUInteger detach=0;
    NSUInteger suppress=0;

    for (AMMutationIntent *intent in intents) {
        if (
            intent.action==
            AMMutationActionDetach
        ) {
            detach++;
        } else {
            suppress++;
        }
    }

    plan.intents=intents;
    plan.inputCount=input;
    plan.deduplicatedCount=
        input>=intents.count
        ? input-intents.count
        : 0;
    plan.detachCount=detach;
    plan.suppressCount=suppress;

    return plan;
}

NSString *AMMutationPlanCompactSummary(
    AMMutationPlan *plan
) {
    if (!plan) return @"plan=nil";

    return [NSString stringWithFormat:
        @"input=%lu intents=%lu dedupe=%lu detach=%lu suppress=%lu",
        (unsigned long)plan.inputCount,
        (unsigned long)plan.intents.count,
        (unsigned long)plan.deduplicatedCount,
        (unsigned long)plan.detachCount,
        (unsigned long)plan.suppressCount
    ];
}
