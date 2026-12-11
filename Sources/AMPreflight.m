#import "AMPreflight.h"

@implementation AMPreflightResult
@end

AMPreflightResult *AMPreflightEvaluate(NSString *version, BOOL host, BOOL active, BOOL tab, NSUInteger rules, NSString *safety) {
    AMPreflightResult *r=[AMPreflightResult new];
    NSMutableArray *checks=[NSMutableArray array];
    BOOL supported=[version isEqualToString:@"17.06.0"];
    [checks addObject:[NSString stringWithFormat:@"宿主=%@",host?@"ok":@"fail"]];
    [checks addObject:[NSString stringWithFormat:@"版本=%@%@",version?:@"?",supported?@"":@" (未验证)"]];
    [checks addObject:[NSString stringWithFormat:@"生命周期=%@",active?@"active":@"inactive"]];
    [checks addObject:[NSString stringWithFormat:@"原生底栏=%@",tab?@"found":@"pending"]];
    [checks addObject:[NSString stringWithFormat:@"保存规则=%lu",(unsigned long)rules]];
    if (safety.length) [checks addObject:[@"安全=" stringByAppendingString:safety]];
    if (!host) { r.status=AMPreflightStatusUnsupported; r.title=@"宿主不匹配"; }
    else if (!supported) { r.status=AMPreflightStatusWarning; r.title=@"版本尚未验证"; }
    else if (!active) { r.status=AMPreflightStatusWarning; r.title=@"等待前台运行"; }
    else { r.status=AMPreflightStatusReady; r.title=@"RC 自检通过"; }
    r.checks=checks;
    return r;
}
NSString *AMPreflightCompactSummary(AMPreflightResult *r) {
    if (!r) return @"preflight unavailable";
    return [NSString stringWithFormat:@"%@｜%@",r.title,[r.checks componentsJoinedByString:@" · "]];
}
