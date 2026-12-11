#import "AMReleaseGate.h"

@implementation AMReleaseGateResult
@end

AMReleaseGateResult *AMReleaseGateEvaluate(BOOL preflight, NSInteger safety, NSDictionary *conv, NSDictionary *light, NSDictionary *health, NSUInteger gaps, double peak) {
    AMReleaseGateResult *r=[AMReleaseGateResult new];
    NSMutableArray *checks=[NSMutableArray array];
    NSUInteger streak=[conv[@"stableStreak"] unsignedIntegerValue];
    NSUInteger regressions=[conv[@"regressions"] unsignedIntegerValue];
    NSUInteger escalated=[light[@"escalated"] unsignedIntegerValue];
    NSUInteger accepted=[light[@"accepted"] unsignedIntegerValue];
    NSUInteger ambiguous=[health[@"ambiguous"] unsignedIntegerValue];
    NSUInteger unstable=[health[@"unstable"] unsignedIntegerValue];

    [checks addObject:[NSString stringWithFormat:@"预检=%@",preflight?@"通过":@"未通过"]];
    [checks addObject:[NSString stringWithFormat:@"安全模式=%ld",(long)safety]];
    [checks addObject:[NSString stringWithFormat:@"收敛 streak=%lu regressions=%lu",(unsigned long)streak,(unsigned long)regressions]];
    [checks addObject:[NSString stringWithFormat:@"轻量扫描 accepted=%lu escalated=%lu",(unsigned long)accepted,(unsigned long)escalated]];
    [checks addObject:[NSString stringWithFormat:@"规则 ambiguous=%lu unstable=%lu",(unsigned long)ambiguous,(unsigned long)unstable]];
    [checks addObject:[NSString stringWithFormat:@"残留 gap=%lu peak=%.1fms",(unsigned long)gaps,peak]];

    BOOL hardBlock=!preflight || safety==1 || gaps>0 || peak>=220.0;
    BOOL ready=!hardBlock && safety==0 && streak>=4 && regressions<=1 && ambiguous==0 && unstable<=1 && (accepted>0 || !light.count);
    if (hardBlock) { r.state=AMReleaseGateStateBlocked; r.title=@"阻塞 Stable"; }
    else if (ready) { r.state=AMReleaseGateStateReady; r.title=@"可进入 Stable 验收"; }
    else { r.state=AMReleaseGateStateObserve; r.title=@"继续观察"; }
    r.checks=checks;
    return r;
}
NSString *AMReleaseGateCompactSummary(AMReleaseGateResult *r) {
    if (!r) return @"release-gate unavailable";
    return [NSString stringWithFormat:@"%@｜%@",r.title,[r.checks componentsJoinedByString:@" · "]];
}
