#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface AMLightScanResult : NSObject
@property(nonatomic) BOOL valid;
@property(nonatomic) BOOL needsFullScan;
@property(nonatomic) NSUInteger checkedRules;
@property(nonatomic) NSUInteger aliveTargets;
@property(nonatomic) NSUInteger staleTargets;
@property(nonatomic) NSUInteger reopenedTargets;
@property(nonatomic) NSUInteger criticalWidgets;
@end

FOUNDATION_EXPORT AMLightScanResult *AMLightScanEvaluate(
    UIWindow *window,
    NSNumber * _Nullable tab,
    NSArray<NSDictionary *> *rules,
    NSMapTable<NSString *, UIView *> *boundTargets,
    BOOL (^matchesRule)(UIView *, NSDictionary *, NSNumber * _Nullable),
    BOOL (^isPluginHidden)(UIView *)
);
FOUNDATION_EXPORT NSDictionary *AMLightScanDiagnostics(void);
FOUNDATION_EXPORT NSString *AMLightScanCompactSummary(void);

NS_ASSUME_NONNULL_END
