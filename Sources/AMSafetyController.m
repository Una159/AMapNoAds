#import "AMSafetyController.h"

static AMSafetyMode gMode;
static NSUInteger gSlowStreak,gHealthyStreak,gDegradedEntries,gRecoveryEntries;
static double gPeak;

void AMSafetyRecordScan(double ms, NSUInteger gaps, NSUInteger regressions) {
    gPeak=MAX(gPeak,ms);
    BOOL severe=ms>=220.0;
    BOOL slow=ms>=160.0;
    BOOL healthy=ms<=95.0 && gaps==0;

    if (slow) gSlowStreak++; else gSlowStreak=0;
    if (healthy) gHealthyStreak++; else gHealthyStreak=0;

    if (gMode==AMSafetyModeNormal && (severe || gSlowStreak>=2 || regressions>=3)) {
        gMode=AMSafetyModeDegraded; gDegradedEntries++; gHealthyStreak=0; return;
    }
    if (gMode==AMSafetyModeDegraded && gHealthyStreak>=3) {
        gMode=AMSafetyModeRecovery; gRecoveryEntries++; gHealthyStreak=0; return;
    }
    if (gMode==AMSafetyModeRecovery) {
        if (severe || gSlowStreak>=2) {
            gMode=AMSafetyModeDegraded; gDegradedEntries++; gHealthyStreak=0;
        } else if (gHealthyStreak>=4) {
            gMode=AMSafetyModeNormal; gHealthyStreak=0;
        }
    }
}

AMSafetyMode AMSafetyCurrentMode(void) { return gMode; }
BOOL AMSafetyAllowsCustomRules(void) { return gMode!=AMSafetyModeDegraded; }
BOOL AMSafetyAllowsAggressiveCollapse(void) { return gMode==AMSafetyModeNormal; }
NSUInteger AMSafetyRuleBudget(NSUInteger normal) {
    if (gMode==AMSafetyModeDegraded) return MIN(normal,(NSUInteger)6);
    if (gMode==AMSafetyModeRecovery) return MIN(normal,(NSUInteger)10);
    return normal;
}
NSDictionary *AMSafetyDiagnostics(void) {
    return @{@"mode":@(gMode),@"slowStreak":@(gSlowStreak),@"healthyStreak":@(gHealthyStreak),
             @"degradedEntries":@(gDegradedEntries),@"recoveryEntries":@(gRecoveryEntries),@"peak":@(gPeak)};
}
NSString *AMSafetyCompactSummary(void) {
    NSDictionary *d=AMSafetyDiagnostics();
    NSArray *names=@[@"normal",@"degraded",@"recovery"];
    NSInteger i=[d[@"mode"] integerValue];
    return [NSString stringWithFormat:@"mode=%@ slow=%@ healthy=%@ degraded=%@ recovery=%@ peak=%.1fms",
        (i>=0&&i<(NSInteger)names.count)?names[i]:@"unknown",d[@"slowStreak"],d[@"healthyStreak"],
        d[@"degradedEntries"],d[@"recoveryEntries"],[d[@"peak"] doubleValue]];
}
void AMSafetyReset(void) { gMode=AMSafetyModeNormal; gSlowStreak=0; gHealthyStreak=0; gPeak=0; }
