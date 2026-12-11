#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMPreflightStatus) {
    AMPreflightStatusReady = 0,
    AMPreflightStatusWarning,
    AMPreflightStatusUnsupported,
};

@interface AMPreflightResult : NSObject
@property(nonatomic) AMPreflightStatus status;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSArray<NSString *> *checks;
@end

FOUNDATION_EXPORT AMPreflightResult *AMPreflightEvaluate(
    NSString *hostVersion,
    BOOL hostMatched,
    BOOL lifecycleActive,
    BOOL hasNativeTabBar,
    NSUInteger savedRules,
    NSString *safetySummary
);
FOUNDATION_EXPORT NSString *AMPreflightCompactSummary(AMPreflightResult *result);

NS_ASSUME_NONNULL_END
