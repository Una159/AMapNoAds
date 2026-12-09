#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>

// ============ 日志 ============
static BOOL const kLogEnabled = NO;      // 观察日志：真机排查时改 YES
#define AMLog(fmt, ...) do { if (kLogEnabled) NSLog(@"[AMapNoAds] " fmt, ##__VA_ARGS__); } while (0)

// ============ 运行时类声明（仅供编译器；真实类在 AMap 主二进制内） ============
@interface TASettingViewController : UIViewController
@end
@interface LTMSettingViewController : UIViewController
@end
@interface WINSplashScreenPresenter : NSObject
@end
@interface WINSplashView : UIView
@end

// ============ 开关持久化 ============
// 写在高德进程的 NSUserDefaults，用唯一前缀避免与高德自己的 key 冲突。
static NSString *AMKey(NSString *k) {
    return [NSString stringWithFormat:@"amapnoads.%@", k];
}

static BOOL AMGet(NSString *k, BOOL def) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:AMKey(k)];
    return v ? [v boolValue] : def;
}

static void AMSet(NSString *k, BOOL val) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setBool:val forKey:AMKey(k)];
    [d synchronize];
}

// ============ 插件设置面板 ============
@interface AMSettingsViewController : UITableViewController
@end

@implementation AMSettingsViewController {
    NSArray<NSDictionary *> *_items;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"AMapNoAds 设置";
    // 要新增「隐藏某个功能/页面」：在下面加一项 + 写对应 hook 即可。
    _items = @[
        @{@"key": @"master", @"title": @"总开关", @"detail": @"关闭后本插件所有功能失效"},
        @{@"key": @"splash", @"title": @"去开屏广告", @"detail": @"跳过启动时的开屏广告"},
    ];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return _items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"amcell";
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:cid];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        [sw addTarget:self action:@selector(swChanged:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
    }
    NSDictionary *item = _items[ip.row];
    c.textLabel.text = item[@"title"];
    c.detailTextLabel.text = item[@"detail"];
    UISwitch *sw = (UISwitch *)c.accessoryView;
    sw.tag = ip.row;
    sw.on = AMGet(item[@"key"], YES);
    return c;
}

- (void)swChanged:(UISwitch *)sw {
    NSDictionary *item = _items[sw.tag];
    AMSet(item[@"key"], sw.on);
    AMLog(@"开关 %@ -> %d", item[@"key"], sw.on);
}

@end

// ============ 去开屏广告 ============
// 主拦截点：presenter 把开屏视图加到窗口前拦下（最干净）。
// 返回 void、参数全是对象，签名与原始方法一致，不破坏 ABI。
%hook WINSplashScreenPresenter
- (void)addSplashViewForResource:(id)resource creative:(id)creative sessionId:(id)sessionId {
    if (AMGet(@"master", YES) && AMGet(@"splash", YES)) {
        return;
    }
    %orig;
}
%end

// 兜底：即便视图已上屏，也不渲染广告内容。
%hook WINSplashView
- (void)showWithImageData:(id)data localPath:(id)path creative:(id)creative {
    if (AMGet(@"master", YES) && AMGet(@"splash", YES)) {
        return;
    }
    %orig;
}

- (void)showVideoWithLocalPath:(id)path creative:(id)creative {
    if (AMGet(@"master", YES) && AMGet(@"splash", YES)) {
        return;
    }
    %orig;
}
%end

// ============ 设置入口：挂在原生设置页导航栏右侧 ============
%hook TASettingViewController
- (void)viewDidLoad {
    %orig;
    if (!self.navigationItem.rightBarButtonItem) {
        UIBarButtonItem *btn = [[UIBarButtonItem alloc] initWithTitle:@"插件"
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(am_openSettings)];
        self.navigationItem.rightBarButtonItem = btn;
    }
}

%new
- (void)am_openSettings {
    AMSettingsViewController *vc = [[AMSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped];
    [self.navigationController pushViewController:vc animated:YES];
}
%end

%hook LTMSettingViewController
- (void)viewDidLoad {
    %orig;
    if (!self.navigationItem.rightBarButtonItem) {
        UIBarButtonItem *btn = [[UIBarButtonItem alloc] initWithTitle:@"插件"
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(am_openSettings)];
        self.navigationItem.rightBarButtonItem = btn;
    }
}

%new
- (void)am_openSettings {
    AMSettingsViewController *vc = [[AMSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped];
    [self.navigationController pushViewController:vc animated:YES];
}
%end

%ctor {
    %init;
}
