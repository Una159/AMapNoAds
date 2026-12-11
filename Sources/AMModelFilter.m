#import "AMModelFilter.h"
#import <objc/runtime.h>
#import <objc/message.h>

static NSUInteger gEvaluated;
static NSUInteger gBlocked;
static NSUInteger gInviteBlocked;
static NSUInteger gRankBlocked;
static NSUInteger gGenericBlocked;
static NSUInteger gRejectedClass;
static NSUInteger gRejectedVersion;

@implementation AMModelFilterDecision
@end

static id AMMFReadObject(id object, NSString *name) {
    if (!object || !name.length) return nil;
    SEL selector=NSSelectorFromString(name);
    Method method=class_getInstanceMethod(object_getClass(object),selector);
    if (!method || method_getNumberOfArguments(method)!=2) return nil;
    char type[16]={0};
    method_getReturnType(method,type,sizeof(type));
    if (type[0]!='@') return nil;
    @try {
        return ((id (*)(id,SEL))objc_msgSend)(object,selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *AMMFText(id value) {
    if ([value isKindOfClass:NSAttributedString.class])
        value=[(NSAttributedString *)value string];
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *text=[(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length || text.length>256) return nil;
    for (NSString *invisible in @[@"\u200B",@"\u200C",@"\u200D",@"\uFEFF"])
        text=[text stringByReplacingOccurrencesOfString:invisible withString:@""];
    return [[text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsJoinedByString:@""];
}

static BOOL AMMFExact(NSString *text, NSArray<NSString *> *terms) {
    if (!text.length) return NO;
    for (NSString *term in terms) {
        NSString *normalized=AMMFText(term);
        if ([text isEqualToString:normalized]) return YES;
    }
    return NO;
}

static BOOL AMMFContainsPromotionToken(NSString *text) {
    if (!text.length || text.length>96) return NO;
    NSArray *tokens=@[@"广告",@"推广",@"赞助",@"领券",@"优惠券",@"新人礼",@"限时福利",@"现金奖励",@"邀请有礼"];
    for (NSString *token in tokens)
        if ([text containsString:token]) return YES;
    return NO;
}

AMModelFilterDecision *AMModelFilterEvaluate(
    id model,
    NSString *hostVersion,
    BOOL inviteEnabled,
    BOOL rankEnabled,
    BOOL genericPromotionEnabled
) {
    AMModelFilterDecision *decision=[AMModelFilterDecision new];
    decision.reasonName=@"allow";
    decision.matchedField=@"";
    gEvaluated++;

    if (![hostVersion isEqualToString:@"17.06.0"]) {
        gRejectedVersion++;
        return decision;
    }
    if (![NSStringFromClass([model class]) isEqualToString:@"WINWidgetViewItemModel"]) {
        gRejectedClass++;
        return decision;
    }

    NSArray *invite=@[@"邀请赚现金",@"邀请好友赚现金",@"推荐司机你赚现金",@"推荐司机，你赚现金",@"推荐司机赚现金",@"邀请有礼",@"邀请好友领现金"];
    NSArray *rank=@[@"扫街榜2026",@"扫街榜 2026",@"高德扫街榜"];
    NSArray *fields=@[@"text",@"titleText",@"widgetDescription"];

    for (NSString *field in fields) {
        NSString *text=AMMFText(AMMFReadObject(model,field));
        if (!text.length) continue;
        if (inviteEnabled && AMMFExact(text,invite)) {
            decision.blocked=YES;
            decision.reason=AMModelFilterReasonInvitePromotion;
            decision.reasonName=@"invite";
            decision.matchedField=field;
            gBlocked++; gInviteBlocked++;
            return decision;
        }
        if (rankEnabled && AMMFExact(text,rank)) {
            decision.blocked=YES;
            decision.reason=AMModelFilterReasonRankPromotion;
            decision.reasonName=@"rank";
            decision.matchedField=field;
            gBlocked++; gRankBlocked++;
            return decision;
        }
        if (genericPromotionEnabled && AMMFContainsPromotionToken(text)) {
            decision.blocked=YES;
            decision.reason=AMModelFilterReasonGenericPromotion;
            decision.reasonName=@"promotion";
            decision.matchedField=field;
            gBlocked++; gGenericBlocked++;
            return decision;
        }
    }
    return decision;
}

NSDictionary *AMModelFilterDiagnostics(void) {
    return @{
        @"evaluated":@(gEvaluated),@"blocked":@(gBlocked),
        @"invite":@(gInviteBlocked),@"rank":@(gRankBlocked),
        @"generic":@(gGenericBlocked),@"classReject":@(gRejectedClass),
        @"versionReject":@(gRejectedVersion)
    };
}

NSString *AMModelFilterCompactSummary(void) {
    NSDictionary *d=AMModelFilterDiagnostics();
    return [NSString stringWithFormat:@"eval=%@ blocked=%@ invite=%@ rank=%@ generic=%@",
        d[@"evaluated"],d[@"blocked"],d[@"invite"],d[@"rank"],d[@"generic"]];
}
