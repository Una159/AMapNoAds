#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMMutationRiskLevel) {
    AMMutationRiskLevelLow = 0,
    AMMutationRiskLevelMedium = 1,
    AMMutationRiskLevelHigh = 2,
    AMMutationRiskLevelBlocked = 3,
};

@interface AMMutationDecision : NSObject
@property(nonatomic, readonly) BOOL allowed;
@property(nonatomic, readonly) BOOL insideReusableCell;
@property(nonatomic, readonly) BOOL containsProtectedStructure;
@property(nonatomic, readonly) BOOL nearFullscreen;
@property(nonatomic, readonly) AMMutationRiskLevel riskLevel;
@property(nonatomic, copy, readonly) NSString *reason;
@property(nonatomic, readonly) CGRect windowRect;
@end

FOUNDATION_EXPORT BOOL AMMutationInsideReusableCell(
    UIView *view,
    UIWindow *window
);

FOUNDATION_EXPORT BOOL AMMutationContainsProtectedStructure(
    UIView *view,
    UIWindow *window,
    NSUInteger nodeBudget
);

FOUNDATION_EXPORT BOOL AMMutationIsNearFullscreen(
    UIView *view,
    UIWindow *window
);

FOUNDATION_EXPORT AMMutationDecision *AMMutationEvaluateAutoHide(
    UIView *view,
    UIWindow *window,
    NSInteger confidence
);

FOUNDATION_EXPORT NSString *AMMutationRiskName(
    AMMutationRiskLevel level
);

NS_ASSUME_NONNULL_END
