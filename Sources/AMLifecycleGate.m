#import "AMLifecycleGate.h"

static BOOL gInstalled=NO;
static BOOL gRuntimeActive=YES;

static NSUInteger gGeneration=1;
static NSUInteger gBackgroundSkips=0;
static NSUInteger gStaleSkips=0;

static NSUInteger gResignEvents=0;
static NSUInteger gBackgroundEvents=0;
static NSUInteger gActiveEvents=0;

static AMLifecycleActivationHandler gActivationHandler=nil;

static void AMRunOnMain(dispatch_block_t block) {
    if ([NSThread isMainThread]) block();
    else dispatch_async(dispatch_get_main_queue(), block);
}

static void AMAdvanceGeneration(void) {
    if (gGeneration == NSUIntegerMax) gGeneration=1;
    else gGeneration++;
}

void AMLifecycleInstall(
    AMLifecycleActivationHandler didBecomeActive
) {
    AMRunOnMain(^{
        gActivationHandler=[didBecomeActive copy];

        if (gInstalled) return;
        gInstalled=YES;

        UIApplicationState state=
            UIApplication.sharedApplication.applicationState;

        gRuntimeActive=(state == UIApplicationStateActive);

        NSNotificationCenter *center=
            NSNotificationCenter.defaultCenter;

        [center
            addObserverForName:UIApplicationWillResignActiveNotification
            object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(__unused NSNotification *note) {
                gRuntimeActive=NO;
                gResignEvents++;
                AMAdvanceGeneration();
            }
        ];

        [center
            addObserverForName:UIApplicationDidEnterBackgroundNotification
            object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(__unused NSNotification *note) {
                gRuntimeActive=NO;
                gBackgroundEvents++;
                AMAdvanceGeneration();
            }
        ];

        [center
            addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil
            queue:NSOperationQueue.mainQueue
            usingBlock:^(__unused NSNotification *note) {
                gRuntimeActive=YES;
                gActiveEvents++;
                AMAdvanceGeneration();

                AMLifecycleActivationHandler handler=
                    gActivationHandler;

                if (handler) handler();
            }
        ];
    });
}

BOOL AMLifecycleCanRunUIWork(void) {
    if (![NSThread isMainThread]) return NO;
    if (!gRuntimeActive) return NO;

    return UIApplication.sharedApplication.applicationState ==
        UIApplicationStateActive;
}

NSUInteger AMLifecycleGeneration(void) {
    return gGeneration;
}

void AMLifecycleRecordBackgroundSkip(void) {
    if (gBackgroundSkips < NSUIntegerMax)
        gBackgroundSkips++;
}

void AMLifecycleRecordStaleSkip(void) {
    if (gStaleSkips < NSUIntegerMax)
        gStaleSkips++;
}

NSUInteger AMLifecycleBackgroundSkipCount(void) {
    return gBackgroundSkips;
}

NSUInteger AMLifecycleStaleSkipCount(void) {
    return gStaleSkips;
}

NSDictionary *AMLifecycleDiagnostics(void) {
    return @{
        @"installed": @(gInstalled),
        @"active": @(gRuntimeActive),
        @"generation": @(gGeneration),
        @"backgroundSkips": @(gBackgroundSkips),
        @"staleSkips": @(gStaleSkips),
        @"resignEvents": @(gResignEvents),
        @"backgroundEvents": @(gBackgroundEvents),
        @"activeEvents": @(gActiveEvents),
        @"applicationState":
            @(UIApplication.sharedApplication.applicationState)
    };
}
