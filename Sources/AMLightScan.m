#import "AMLightScan.h"

static NSUInteger gRuns,gAccepted,gEscalated,gChecked,gStale,gReopened;

@implementation AMLightScanResult
@end

AMLightScanResult *AMLightScanEvaluate(
    UIWindow *window,
    NSNumber *tab,
    NSArray<NSDictionary *> *rules,
    NSMapTable<NSString *,UIView *> *boundTargets,
    BOOL (^matchesRule)(UIView *,NSDictionary *,NSNumber *),
    BOOL (^isPluginHidden)(UIView *)
) {
    AMLightScanResult *r=[AMLightScanResult new];
    gRuns++;
    if (!window || !matchesRule || !isPluginHidden) { r.needsFullScan=YES; gEscalated++; return r; }
    r.valid=YES;

    for (NSDictionary *rule in rules) {
        NSString *ruleID=[rule[@"id"] isKindOfClass:NSString.class]?rule[@"id"]:nil;
        if (!ruleID.length) continue;
        r.checkedRules++; gChecked++;
        UIView *view=[boundTargets objectForKey:ruleID];
        if (!view || view.window!=window || !matchesRule(view,rule,tab)) {
            r.staleTargets++; gStale++;
            continue;
        }
        r.aliveTargets++;
        if (!isPluginHidden(view)) { r.reopenedTargets++; gReopened++; }
    }

    // Stable mode is deliberately strict: any missing/reopened target is enough
    // to fall back to the full scanner, so light mode never becomes a blind spot.
    r.needsFullScan=(r.staleTargets>0 || r.reopenedTargets>0);
    if (r.needsFullScan) gEscalated++; else gAccepted++;
    return r;
}

NSDictionary *AMLightScanDiagnostics(void) {
    return @{@"runs":@(gRuns),@"accepted":@(gAccepted),@"escalated":@(gEscalated),
             @"checked":@(gChecked),@"stale":@(gStale),@"reopened":@(gReopened)};
}
NSString *AMLightScanCompactSummary(void) {
    NSDictionary *d=AMLightScanDiagnostics();
    return [NSString stringWithFormat:@"runs=%@ accepted=%@ escalated=%@ checked=%@ stale=%@ reopened=%@",
            d[@"runs"],d[@"accepted"],d[@"escalated"],d[@"checked"],d[@"stale"],d[@"reopened"]];
}
