#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AMMutationAction) {
    AMMutationActionSuppress = 0,
    AMMutationActionDetach = 1,
};

@interface AMMutationIntent : NSObject
@property(nonatomic, weak) UIView *view;
@property(nonatomic) AMMutationAction action;
@property(nonatomic, copy) NSString *reason;
@property(nonatomic) NSInteger priority;
@end

@interface AMMutationPlan : NSObject
@property(nonatomic, readonly) NSArray<AMMutationIntent *> *intents;
@property(nonatomic, readonly) NSUInteger inputCount;
@property(nonatomic, readonly) NSUInteger deduplicatedCount;
@property(nonatomic, readonly) NSUInteger detachCount;
@property(nonatomic, readonly) NSUInteger suppressCount;
@end

FOUNDATION_EXPORT AMMutationPlan *AMMutationPlanBuild(
    NSSet<UIView *> *desiredViews,
    NSMapTable<UIView *, NSString *> *detachReasons,
    NSMapTable<UIView *, NSString *> *exactDetachReasons
);

FOUNDATION_EXPORT NSString *AMMutationPlanCompactSummary(
    AMMutationPlan *plan
);

NS_ASSUME_NONNULL_END
