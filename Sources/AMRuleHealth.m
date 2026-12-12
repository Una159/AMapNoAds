#import "AMRuleHealth.h"

static const NSUInteger kRuleLimit=256;
static const NSUInteger kWindow=12;

@interface AMRuleHealthRecord : NSObject
@property(nonatomic) NSUInteger seenScans;
@property(nonatomic) NSUInteger uniqueHits;
@property(nonatomic) NSUInteger misses;
@property(nonatomic) NSUInteger ambiguous;
@property(nonatomic) NSUInteger replacements;
@property(nonatomic) NSUInteger reappears;
@property(nonatomic) NSUInteger lastScan;
@property(nonatomic, strong) NSMutableArray<NSNumber *> *recent;
@end
@implementation AMRuleHealthRecord
- (instancetype)init { if ((self=[super init])) _recent=[NSMutableArray arrayWithCapacity:kWindow]; return self; }
@end

static NSMutableDictionary<NSString *,AMRuleHealthRecord *> *gRecords;
static NSUInteger gScan;
static NSUInteger gEvictions;

static AMRuleHealthRecord *AMRH(NSString *ruleID, BOOL create) {
    if (!ruleID.length) return nil;
    if (!gRecords && create) gRecords=[NSMutableDictionary dictionary];
    AMRuleHealthRecord *r=gRecords[ruleID];
    if (!r && create) {
        if (gRecords.count>=kRuleLimit) {
            NSString *oldest=nil; NSUInteger scan=NSUIntegerMax;
            for (NSString *key in gRecords) {
                AMRuleHealthRecord *candidate=gRecords[key];
                if (candidate.lastScan<scan) { scan=candidate.lastScan; oldest=key; }
            }
            if (oldest) { [gRecords removeObjectForKey:oldest]; gEvictions++; }
        }
        r=[AMRuleHealthRecord new]; gRecords[ruleID]=r;
    }
    return r;
}

void AMRuleHealthBeginScan(void) { gScan++; }

void AMRuleHealthRecord(NSString *ruleID, NSUInteger matches, BOOL replaced, BOOL reappeared) {
    AMRuleHealthRecord *r=AMRH(ruleID,YES);
    if (!r) return;
    r.seenScans++; r.lastScan=gScan;
    NSInteger sample=0;
    if (matches==1) { r.uniqueHits++; sample=2; }
    else if (matches==0) { r.misses++; sample=0; }
    else { r.ambiguous++; sample=-2; }
    if (replaced) { r.replacements++; sample-=1; }
    if (reappeared) { r.reappears++; sample-=1; }
    [r.recent addObject:@(sample)];
    if (r.recent.count>kWindow) [r.recent removeObjectAtIndex:0];
}

AMRuleHealthState AMRuleHealthStateForRule(NSString *ruleID) {
    AMRuleHealthRecord *r=AMRH(ruleID,NO);
    if (!r || r.recent.count<3) return AMRuleHealthStateUnknown;
    NSUInteger ambiguous=0, hits=0, misses=0, unstableSamples=0;
    for (NSNumber *n in r.recent) {
        if (n.integerValue<0) ambiguous++;
        if (n.integerValue<=1 && n.integerValue!=0) unstableSamples++;
        if (n.integerValue>=2) hits++;
        else if (n.integerValue==0) misses++;
    }
    // Health is deliberately windowed: old replacements/reappears decay out so
    // a rule can recover after the host UI stabilizes.
    if (ambiguous>=2) return AMRuleHealthStateAmbiguous;
    if (unstableSamples>=3 && hits<r.recent.count*2/3) return AMRuleHealthStateUnstable;
    if (hits>=MAX((NSUInteger)3,r.recent.count*2/3)) return AMRuleHealthStateHealthy;
    if (misses>=MAX((NSUInteger)4,r.recent.count*3/4)) return AMRuleHealthStateDormant;
    return AMRuleHealthStateUnknown;
}

NSInteger AMRuleHealthPriorityAdjustment(NSString *ruleID) {
    switch (AMRuleHealthStateForRule(ruleID)) {
        case AMRuleHealthStateHealthy: return 180;
        case AMRuleHealthStateUnstable: return -140;
        case AMRuleHealthStateAmbiguous: return -260;
        case AMRuleHealthStateDormant: return -90;
        default: return 0;
    }
}

NSDictionary *AMRuleHealthDiagnostics(void) {
    NSUInteger healthy=0,unstable=0,ambiguous=0,dormant=0,unknown=0;
    for (NSString *key in gRecords) {
        switch (AMRuleHealthStateForRule(key)) {
            case AMRuleHealthStateHealthy: healthy++; break;
            case AMRuleHealthStateUnstable: unstable++; break;
            case AMRuleHealthStateAmbiguous: ambiguous++; break;
            case AMRuleHealthStateDormant: dormant++; break;
            default: unknown++; break;
        }
    }
    return @{@"scan":@(gScan),@"tracked":@(gRecords.count),@"healthy":@(healthy),
             @"unstable":@(unstable),@"ambiguous":@(ambiguous),@"dormant":@(dormant),
             @"unknown":@(unknown),@"evictions":@(gEvictions)};
}

NSString *AMRuleHealthCompactSummary(void) {
    NSDictionary *d=AMRuleHealthDiagnostics();
    return [NSString stringWithFormat:@"tracked=%@ healthy=%@ unstable=%@ ambiguous=%@ dormant=%@",
            d[@"tracked"],d[@"healthy"],d[@"unstable"],d[@"ambiguous"],d[@"dormant"]];
}
