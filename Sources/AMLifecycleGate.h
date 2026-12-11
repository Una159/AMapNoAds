#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^AMLifecycleActivationHandler)(void);

FOUNDATION_EXPORT void AMLifecycleInstall(
    AMLifecycleActivationHandler _Nullable didBecomeActive
);
FOUNDATION_EXPORT BOOL AMLifecycleCanRunUIWork(void);
FOUNDATION_EXPORT NSUInteger AMLifecycleGeneration(void);

FOUNDATION_EXPORT void AMLifecycleRecordBackgroundSkip(void);
FOUNDATION_EXPORT void AMLifecycleRecordStaleSkip(void);

FOUNDATION_EXPORT NSUInteger AMLifecycleBackgroundSkipCount(void);
FOUNDATION_EXPORT NSUInteger AMLifecycleStaleSkipCount(void);

FOUNDATION_EXPORT NSDictionary *AMLifecycleDiagnostics(void);

NS_ASSUME_NONNULL_END
