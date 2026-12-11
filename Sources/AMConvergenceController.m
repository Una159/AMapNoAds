#import "AMConvergenceController.h"

static const NSUInteger kWindow=8;

@interface AMConvergenceTab : NSObject
@property(nonatomic) NSUInteger scans;
@property(nonatomic) NSUInteger stableStreak;
@property(nonatomic) NSUInteger regressions;
@property(nonatomic) NSUInteger lightEligible;
@property(nonatomic) AMConvergenceState state;
@property(nonatomic,strong) NSMutableArray<NSDictionary *> *recent;
@end
@implementation AMConvergenceTab
- (instancetype)init { if ((self=[super init])) { _recent=[NSMutableArray arrayWithCapacity:kWindow]; _state=AMConvergenceStateLearning; } return self; }
@end

static NSMutableDictionary<NSNumber *,AMConvergenceTab *> *gTabs;
static AMConvergenceTab *gUnknown;

static AMConvergenceTab *AMCT(NSNumber *tab, BOOL create) {
    if (![tab isKindOfClass:NSNumber.class]) {
        if (!gUnknown && create) gUnknown=[AMConvergenceTab new];
        return gUnknown;
    }
    if (!gTabs && create) gTabs=[NSMutableDictionary dictionary];
    AMConvergenceTab *t=gTabs[tab];
    if (!t && create) { t=[AMConvergenceTab new]; gTabs[tab]=t; }
    return t;
}

void AMConvergenceRecord(NSNumber *tab, NSUInteger gap, NSUInteger reopen, NSUInteger replace, double ms, NSUInteger mutations) {
    AMConvergenceTab *t=AMCT(tab,YES);
    t.scans++;
    BOOL clean=(gap==0 && reopen==0 && replace==0);
    BOOL healthyTime=(ms<120.0);
    BOOL stable=clean && healthyTime;
    BOOL regressed=(t.state==AMConvergenceStateStable && !clean);

    if (stable) t.stableStreak++;
    else t.stableStreak=0;

    if (regressed) { t.regressions++; t.state=AMConvergenceStateRegressed; }
    else if (t.stableStreak>=4) t.state=AMConvergenceStateStable;
    else if (t.stableStreak>=2) t.state=AMConvergenceStateSettling;
    else t.state=AMConvergenceStateLearning;

    if (t.state==AMConvergenceStateStable) t.lightEligible++;
    [t.recent addObject:@{@"gap":@(gap),@"reopen":@(reopen),@"replace":@(replace),@"ms":@(ms),@"mutations":@(mutations)}];
    if (t.recent.count>kWindow) [t.recent removeObjectAtIndex:0];
}

AMConvergenceState AMConvergenceStateForTab(NSNumber *tab) { return AMCT(tab,NO).state; }

NSTimeInterval AMConvergenceRecommendedDelay(NSNumber *tab) {
    switch (AMConvergenceStateForTab(tab)) {
        case AMConvergenceStateStable: return 2.8;
        case AMConvergenceStateSettling: return 1.8;
        case AMConvergenceStateRegressed: return 0.65;
        default: return 1.2;
    }
}

BOOL AMConvergenceCanUseLightScan(NSNumber *tab) {
    AMConvergenceTab *t=AMCT(tab,NO);
    return t && t.state==AMConvergenceStateStable && t.stableStreak>=4;
}

NSDictionary *AMConvergenceDiagnostics(NSNumber *tab) {
    AMConvergenceTab *t=AMCT(tab,NO);
    if (!t) return @{};
    return @{@"scans":@(t.scans),@"state":@(t.state),@"stableStreak":@(t.stableStreak),
             @"regressions":@(t.regressions),@"lightEligible":@(t.lightEligible),
             @"delay":@(AMConvergenceRecommendedDelay(tab))};
}

NSString *AMConvergenceCompactSummary(NSNumber *tab) {
    NSDictionary *d=AMConvergenceDiagnostics(tab);
    if (!d.count) return @"state=learning";
    NSArray *names=@[@"learning",@"settling",@"stable",@"regressed"];
    NSInteger i=[d[@"state"] integerValue];
    NSString *name=(i>=0 && i<(NSInteger)names.count)?names[i]:@"unknown";
    return [NSString stringWithFormat:@"state=%@ streak=%@ regressions=%@ delay=%.2fs light=%d",
            name,d[@"stableStreak"],d[@"regressions"],[d[@"delay"] doubleValue],AMConvergenceCanUseLightScan(tab)];
}

void AMConvergenceReset(NSNumber *tab) {
    if ([tab isKindOfClass:NSNumber.class]) [gTabs removeObjectForKey:tab];
    else gUnknown=nil;
}
