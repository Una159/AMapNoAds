#import "AMPageConvergence.h"
#import <math.h>

static NSUInteger gEvaluated;
static NSUInteger gProtected;
static NSUInteger gCleanup;
static NSUInteger gPromoted;
static NSUInteger gRejected;

@implementation AMPageConvergenceDecision
@end

static BOOL AMFiniteRect(CGRect r) {
    return isfinite(r.origin.x) && isfinite(r.origin.y) &&
           isfinite(r.size.width) && isfinite(r.size.height) &&
           r.size.width>1.0 && r.size.height>1.0;
}

AMPageConvergenceDecision *AMPageConvergenceEvaluate(
    NSNumber *tab,
    UICollectionViewCell *cell,
    CGRect r,
    NSUInteger hits,
    CGFloat coverage,
    CGSize windowSize
) {
    AMPageConvergenceDecision *d=[AMPageConvergenceDecision new];
    d.reason=@"unknown";
    gEvaluated++;
    if (!tab || !cell || !AMFiniteRect(r) || windowSize.width<300 || windowSize.height<500) {
        gRejected++; d.reason=@"invalid"; return d;
    }

    NSInteger page=tab.integerValue;
    CGFloat widthRatio=CGRectGetWidth(r)/MAX(1.0,windowSize.width);

    if (page==0) {
        // Device evidence: the 0,605 440x133 quick-action card is product core.
        // Protect a tolerant band rather than one pixel-perfect frame.
        BOOL coreBand=widthRatio>=0.92 &&
            CGRectGetMinY(r)>=560 && CGRectGetMinY(r)<=690 &&
            CGRectGetHeight(r)>=105 && CGRectGetHeight(r)<=175;
        if (coreBand) {
            d.zone=AMPageConvergenceZoneProtectedCore;
            d.reason=@"home-core";
            gProtected++;
            return d;
        }

        // The cleanup region begins below the protected quick-action card.
        // Promotion still requires repeated rule evidence or high coverage.
        BOOL cleanup=CGRectGetMinY(r)>=735 && widthRatio>=0.42;
        if (cleanup) {
            d.zone=AMPageConvergenceZoneCleanup;
            d.allowCollapse=YES;
            d.promoteCell=(hits>=2 && coverage>=0.34) || coverage>=0.72;
            d.reason=d.promoteCell?@"home-promote":@"home-cleanup";
            gCleanup++; if (d.promoteCell) gPromoted++;
            return d;
        }
    }

    if (page==4) {
        // Mine page has no map canvas; repeated rules in the same card are
        // stronger evidence that the whole reusable module should collapse.
        BOOL reasonableCard=widthRatio>=0.45 && CGRectGetHeight(r)>=36 && CGRectGetHeight(r)<=520;
        if (reasonableCard) {
            d.zone=AMPageConvergenceZoneCleanup;
            d.allowCollapse=YES;
            d.promoteCell=(hits>=2 && coverage>=0.30) || (hits>=3 && coverage>=0.22) || coverage>=0.72;
            d.reason=d.promoteCell?@"mine-promote":@"mine-cleanup";
            gCleanup++; if (d.promoteCell) gPromoted++;
            return d;
        }
    }

    d.reason=@"outside-zone";
    gRejected++;
    return d;
}

NSDictionary *AMPageConvergenceDiagnostics(void) {
    return @{@"evaluated":@(gEvaluated),@"protected":@(gProtected),
             @"cleanup":@(gCleanup),@"promoted":@(gPromoted),@"rejected":@(gRejected)};
}

NSString *AMPageConvergenceCompactSummary(void) {
    NSDictionary *d=AMPageConvergenceDiagnostics();
    return [NSString stringWithFormat:@"eval=%@ protected=%@ cleanup=%@ promoted=%@ rejected=%@",
            d[@"evaluated"],d[@"protected"],d[@"cleanup"],d[@"promoted"],d[@"rejected"]];
}
