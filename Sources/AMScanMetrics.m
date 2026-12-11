#import "AMScanMetrics.h"
#include <math.h>

static const NSUInteger kHistoryLimit=32;

@interface AMScanTabMetrics : NSObject

@property(nonatomic) NSUInteger budget;
@property(nonatomic) NSUInteger scans;
@property(nonatomic) NSUInteger slowScans;

@property(nonatomic) NSUInteger reducedTransitions;
@property(nonatomic) NSUInteger restoredTransitions;

@property(nonatomic) NSUInteger peakViews;
@property(nonatomic) NSUInteger peakCandidateRules;
@property(nonatomic) NSUInteger peakEvaluatedRules;

@property(nonatomic) double peakMS;
@property(nonatomic) double ewmaMS;

@property(nonatomic, strong)
    NSMutableArray<NSNumber *> *recentMS;

@end

@implementation AMScanTabMetrics

- (instancetype)init {
    if ((self=[super init])) {
        _recentMS=
            [NSMutableArray arrayWithCapacity:kHistoryLimit];
    }
    return self;
}

@end

static NSMutableDictionary<
    NSNumber *,
    AMScanTabMetrics *
> *gTabs;

static AMScanTabMetrics *gUnknown;

static AMScanTabMetrics *AMMetricsForTab(
    NSNumber *tab,
    BOOL create
) {
    if (![tab isKindOfClass:NSNumber.class]) {
        if (!gUnknown && create)
            gUnknown=[AMScanTabMetrics new];
        return gUnknown;
    }

    if (!gTabs && create)
        gTabs=[NSMutableDictionary dictionary];

    AMScanTabMetrics *metrics=gTabs[tab];

    if (!metrics && create) {
        metrics=[AMScanTabMetrics new];
        gTabs[tab]=metrics;
    }

    return metrics;
}

static double AMPercentile(
    NSArray<NSNumber *> *values,
    double percentile
) {
    if (!values.count) return 0.0;

    NSArray<NSNumber *> *sorted=
        [values sortedArrayUsingSelector:@selector(compare:)];

    double p=MAX(0.0, MIN(1.0, percentile));
    NSUInteger index=
        (NSUInteger)floor(
            p*(double)(sorted.count-1)
        );

    return sorted[index].doubleValue;
}

NSUInteger AMScanMetricsBudgetForTab(
    NSNumber *tab,
    NSUInteger defaultBudget
) {
    AMScanTabMetrics *metrics=
        AMMetricsForTab(tab, YES);

    if (!metrics.budget)
        metrics.budget=
            MAX((NSUInteger)1,defaultBudget);

    return metrics.budget;
}

void AMScanMetricsRecord(
    NSNumber *tab,
    double elapsedMilliseconds,
    NSUInteger viewCount,
    NSUInteger candidateRuleCount,
    NSUInteger evaluatedRuleCount,
    NSUInteger defaultBudget,
    NSUInteger reducedBudget,
    double reduceThresholdMilliseconds,
    double restoreThresholdMilliseconds
) {
    AMScanTabMetrics *metrics=
        AMMetricsForTab(tab, YES);

    if (!metrics.budget)
        metrics.budget=
            MAX((NSUInteger)1,defaultBudget);

    elapsedMilliseconds=
        MAX(0.0, elapsedMilliseconds);

    metrics.scans++;

    metrics.peakMS=
        MAX(metrics.peakMS,elapsedMilliseconds);

    metrics.peakViews=
        MAX(metrics.peakViews,viewCount);

    metrics.peakCandidateRules=
        MAX(metrics.peakCandidateRules,candidateRuleCount);

    metrics.peakEvaluatedRules=
        MAX(metrics.peakEvaluatedRules,evaluatedRuleCount);

    metrics.ewmaMS=
        metrics.scans == 1
        ? elapsedMilliseconds
        : metrics.ewmaMS*0.82 +
          elapsedMilliseconds*0.18;

    [metrics.recentMS
        addObject:@(elapsedMilliseconds)];

    if (metrics.recentMS.count > kHistoryLimit)
        [metrics.recentMS removeObjectAtIndex:0];

    if (elapsedMilliseconds >= 100.0)
        metrics.slowScans++;

    NSUInteger next=metrics.budget;

    if (
        elapsedMilliseconds >=
            reduceThresholdMilliseconds &&
        candidateRuleCount > reducedBudget
    ) {
        next=MAX((NSUInteger)1,reducedBudget);
    } else if (
        elapsedMilliseconds <=
            restoreThresholdMilliseconds &&
        metrics.budget < defaultBudget
    ) {
        // Do not immediately rebound to a larger rule budget after one
        // healthy scan. Require a healthy short-window p95 as well.
        double p95=
            AMPercentile(metrics.recentMS,0.95);

        if (
            p95 <=
            restoreThresholdMilliseconds*1.25
        ) {
            next=MAX(
                (NSUInteger)1,
                defaultBudget
            );
        }
    }

    if (next != metrics.budget) {
        if (next < metrics.budget)
            metrics.reducedTransitions++;
        else
            metrics.restoredTransitions++;

        metrics.budget=next;
    }
}

NSDictionary *AMScanMetricsSnapshot(
    NSNumber *tab
) {
    AMScanTabMetrics *m=
        AMMetricsForTab(tab, NO);

    if (!m) return @{};

    return @{
        @"budget": @(m.budget),
        @"scans": @(m.scans),
        @"slowScans": @(m.slowScans),
        @"peakMS": @(m.peakMS),
        @"ewmaMS": @(m.ewmaMS),
        @"p50MS":
            @(AMPercentile(m.recentMS,0.50)),
        @"p95MS":
            @(AMPercentile(m.recentMS,0.95)),
        @"peakViews": @(m.peakViews),
        @"peakCandidateRules":
            @(m.peakCandidateRules),
        @"peakEvaluatedRules":
            @(m.peakEvaluatedRules),
        @"reducedTransitions":
            @(m.reducedTransitions),
        @"restoredTransitions":
            @(m.restoredTransitions),
        @"recentSampleCount":
            @(m.recentMS.count)
    };
}

NSString *AMScanMetricsCompactSummary(
    NSNumber *tab
) {
    NSDictionary *s=
        AMScanMetricsSnapshot(tab);

    if (!s.count)
        return @"metrics=none";

    return [NSString stringWithFormat:
        @"budget=%@ scans=%@ ewma=%.1fms "
         "p95=%.1fms peak=%.1fms slow=%@ "
         "down=%@ up=%@",
        s[@"budget"],
        s[@"scans"],
        [s[@"ewmaMS"] doubleValue],
        [s[@"p95MS"] doubleValue],
        [s[@"peakMS"] doubleValue],
        s[@"slowScans"],
        s[@"reducedTransitions"],
        s[@"restoredTransitions"]
    ];
}

void AMScanMetricsReset(void) {
    [gTabs removeAllObjects];
    gTabs=nil;
    gUnknown=nil;
}
