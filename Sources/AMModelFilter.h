#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMModelFilterReason) {
    AMModelFilterReasonNone = 0,
    AMModelFilterReasonInvitePromotion,
    AMModelFilterReasonRankPromotion,
    AMModelFilterReasonGenericPromotion,
};

@interface AMModelFilterDecision : NSObject
@property(nonatomic) BOOL blocked;
@property(nonatomic) AMModelFilterReason reason;
@property(nonatomic, copy) NSString *reasonName;
@property(nonatomic, copy) NSString *matchedField;
@end

FOUNDATION_EXPORT AMModelFilterDecision *AMModelFilterEvaluate(
    id model,
    NSString *hostVersion,
    BOOL inviteEnabled,
    BOOL rankEnabled,
    BOOL genericPromotionEnabled
);

FOUNDATION_EXPORT NSDictionary *AMModelFilterDiagnostics(void);
FOUNDATION_EXPORT NSString *AMModelFilterCompactSummary(void);

NS_ASSUME_NONNULL_END
