#pragma once
#import <UIKit/UIKit.h>

@interface FLEXManager : NSObject
+ (instancetype)sharedManager;
- (void)showExplorerFromScene:(UIWindowScene *)scene;
- (void)hideExplorer;
- (BOOL)isHidden;
@end

static __weak FLEXManager *AMFocusedExplorer;
static BOOL AMFocusedAds(void) {
    return AMGet(@"master",YES) && AMGet(@"splash",YES);
}
static BOOL AMFocusedProtected(NSString *text) {
    for (NSString *token in @[@"安全",@"网络异常",@"网络风险",@"验证",@"登录",@"授权",@"权限",@"账户",@"账号",@"密码",@"风控",
        @"支付",@"付款",@"收款",@"钱包",@"交易",@"充值",@"提现",@"转账",@"退款",@"扣款",@"欠费",
        @"银行卡",@"余额",@"资金",@"现金",@"红包",@"账单",@"订单",@"行程",@"导航",@"路线",@"定位",
        @"驾驶",@"紧急",@"风险",@"异常",@"警告",@"过期",@"到期",@"已领取",@"已到账",@"已使用",
        @"兑换",@"核销",@"发票",@"保险",@"取消订单",@"救援",@"绑卡",@"免密",@"签约",@"续费"])
        if ([text containsString:token]) return YES;
    return NO;
}
static BOOL AMFocusedCoupon(UIAlertController *alert) {
    if (!AMGet(@"couponPrompts",NO) || alert.preferredStyle!=UIAlertControllerStyleAlert ||
        alert.textFields.count || alert.actions.count!=2 || !alert.presentingViewController ||
        alert.presentedViewController || alert.isBeingDismissed || !alert.title.length) return NO;
    if (![@[@"优惠券限时领取",@"领取优惠券",@"有优惠券待领取",@"新人优惠券",@"限时领券",
            @"送你优惠券",@"优惠券大礼包",@"打车优惠券待领取"] containsObject:alert.title]) return NO;
    if (AMFocusedProtected(alert.message ?: @"") || AMFocusedProtected(alert.title)) return NO;
    UIViewController *host=alert.presentingViewController;
    for (NSUInteger i=0;host && i<8;i++) {
        NSString *name=NSStringFromClass(host.class).lowercaseString;
        for (NSString *token in @[@"pay",@"wallet",@"order",@"trade",@"account",@"auth",@"security",
            @"login",@"route",@"drive",@"naviui",@"navigationpage",@"trip",@"coupon",@"cashier",@"flex"])
            if ([name containsString:token]) return NO;
        if (AMFocusedProtected(host.title ?: @"")) return NO;
        if ([host isKindOfClass:UINavigationController.class]) host=((UINavigationController *)host).topViewController;
        else if ([host isKindOfClass:UITabBarController.class]) host=((UITabBarController *)host).selectedViewController;
        else break;
    }
    BOOL close=NO, claim=NO;
    for (UIAlertAction *action in alert.actions) {
        if (!action.title.length || !action.enabled || action.style==UIAlertActionStyleDestructive) return NO;
        if ([@[@"关闭",@"暂不领取",@"以后再说",@"下次再说",@"暂不需要",@"不用了"] containsObject:action.title]) close=YES;
        if ([@[@"立即领取",@"去领券",@"免费领取",@"立即领券",@"去领取"] containsObject:action.title]) claim=YES;
    }
    return close && claim;
}
static BOOL AMFocusedPromotion(id model) {
    if (!model || !AMFocusedAds() || ![NSStringFromClass([model class]) isEqual:@"WINWidgetViewItemModel"]) return NO;
    BOOL marked=NO;
    for (NSString *field in @[@"text",@"titleText",@"widgetDescription"]) {
        id value=AMReadObject(model,field);
        if (!value) continue;
        if (![value isKindOfClass:NSString.class] || AMFocusedProtected(value)) return NO;
        if ([@[@"广告",@"商业推广",@"赞助广告",@"广告推广"] containsObject:value]) marked=YES;
    }
    return marked;
}

static BOOL AMOptionalUpgradeAlert(UIAlertController *alert) {
    if (!AMGet(@"optionalAppUpdate",NO) || alert.preferredStyle != UIAlertControllerStyleAlert ||
        alert.actions.count != 2 || alert.textFields.count || alert.isBeingDismissed ||
        alert.presentedViewController || !alert.presentingViewController) return NO;
    NSString *body = [NSString stringWithFormat:@"%@ %@", alert.title ?: @"", alert.message ?: @""];
    if (AMFocusedProtected(body) || ![body containsString:@"高德地图"] ||
        !([body containsString:@"新版本"] || [body containsString:@"版本更新"] ||
          [body containsString:@"版本升级"] || [body containsString:@"新版高德地图"])) return NO;
    for (NSString *token in @[@"强制",@"必须",@"安全",@"无法继续",@"停止服务",@"离线",@"地图数据",
                                @"地图包",@"语音包",@"车机",@"固件",@"资源包",@"导航数据",@"插件"])
        if ([body containsString:token]) return NO;
    UIViewController *host = alert.presentingViewController;
    for (NSUInteger i=0; host && i<8; i++) {
        NSString *name = NSStringFromClass(host.class).lowercaseString;
        if (AMFocusedProtected(host.title ?: @"") || [name containsString:@"login"] ||
            [name containsString:@"account"] || [name containsString:@"payment"] ||
            [name containsString:@"setting"] || [name containsString:@"about"] ||
            [name containsString:@"version"] || [name containsString:@"upgrade"] ||
            [name containsString:@"update"] || [host.title containsString:@"设置"] ||
            [host.title containsString:@"关于"] || [host.title containsString:@"检查更新"]) return NO;
        UIViewController *child = nil;
        if ([host isKindOfClass:UINavigationController.class])
            child = ((UINavigationController *)host).topViewController;
        else if ([host isKindOfClass:UITabBarController.class])
            child = ((UITabBarController *)host).selectedViewController;
        if (!child || child == host) break;
        host = child;
    }
    BOOL later = NO, upgrade = NO;
    for (UIAlertAction *action in alert.actions) {
        if (!action.enabled || !action.title.length || action.style == UIAlertActionStyleDestructive) return NO;
        if ([@[@"稍后再说",@"以后再说",@"暂不更新",@"暂不升级",@"下次再说",@"稍后提醒",@"以后再提醒"] containsObject:action.title]) later = YES;
        if ([@[@"立即更新",@"立即升级",@"去更新",@"去升级",@"马上更新",@"前往更新"] containsObject:action.title]) upgrade = YES;
    }
    return later && upgrade;
}

enum { AMNavigationSection = 12, AMPlacesSection = 13 };
static NSArray<NSString *> *AMHideTitles(void) {
    return @[@"全部导航设置",@"账号与安全",@"足迹设置",@"常去地点管理",@"手机车机互联",@"停车支付助手",
             @"通用",@"简体中文/Language",@"消息通知",@"存储空间",@"帮助与反馈",@"关于高德地图",
             @"导航（整个模块）",@"地点与足迹（整个模块）"];
}
static NSString *AMHideKey(NSUInteger index) {
    return @[@"hideNavigationLink",@"hideAccountRow",@"hideFootprints",@"hidePlaces",@"hideCarLink",@"hideParking",
             @"hideGeneral",@"hideLanguage",@"hideNotifications",@"hideStorage",@"hideHelp",@"hideAbout",
             @"hideNavigationSection",@"hidePlacesSection"][index];
}

static NSArray<NSArray<NSString *> *> *AMExtraGroups(void) {
    static NSArray *groups;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        groups=@[@[@"地图与底栏",@"扫街榜",@"探索",@"长按说话",@"打车"],
                 @[@"打车快捷入口",@"回家",@"上班",@"顺风车",@"企业用车",@"秒送",@"出境用车",@"福利中心",@"包时用车",@"助老打车",@"右侧头像",@"右侧券",@"右侧企",@"地图左下提示条"],
                 @[@"打车活动",@"活动专区",@"出行优惠套餐",@"会员卡片",@"会员专属里程活动",@"限时秒杀",@"里程抽奖",@"出行无忧横幅",@"打车轮播推广"],
                 @[@"我的页面",@"足迹",@"个性化卡片",@"语音包",@"车标",@"订单",@"收藏",@"待评价",@"钱包卡券",@"借钱",@"全景地图推广",@"达人任务",@"活动推荐栏",@"消息",@"添加好友",@"高德超划算"]];
    });
    return groups;
}
static NSString *AMExtraKey(NSInteger tag) {
    return [NSString stringWithFormat:@"hideModule.%ld",(long)tag];
}
static void AMExtraRefresh(void);

@interface AMFocusedPanel : UITableViewController
@property(nonatomic,weak) UIAlertAction *am_phraseConfirm;
@end
@implementation AMFocusedPanel
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"人民的高德";
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(am_closePanel)];
}
- (void)am_phraseChanged:(UITextField *)field {
    self.am_phraseConfirm.enabled=[field.text isEqualToString:AMUsagePhrase];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (AMUsageAccepted() || self.presentedViewController || !self.view.window) return;
    NSString *message=[NSString stringWithFormat:@"本插件免费，仅供个人学习与研究。禁止倒卖或用于商业用途。请在下载后 24 小时内卸载。\n\n请输入「%@」后继续使用。",AMUsagePhrase];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"人民的高德" message:message preferredStyle:UIAlertControllerStyleAlert];
    alert.modalInPresentation=YES;
    __weak AMFocusedPanel *weakSelf=self;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder=@"请输入上方文字";
        field.clearButtonMode=UITextFieldViewModeWhileEditing;
        [field addTarget:weakSelf action:@selector(am_phraseChanged:) forControlEvents:UIControlEventEditingChanged];
    }];
    UITextField *input=alert.textFields.firstObject;
    UIAlertAction *confirm=[UIAlertAction actionWithTitle:@"验证并继续" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        AMFocusedPanel *panel=weakSelf;
        if (![input.text isEqualToString:AMUsagePhrase]) { [panel am_closePanel]; return; }
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:AMUsageKey];
        panel.tableView.userInteractionEnabled=YES;
        [panel.tableView reloadData];
        AMExtraRefresh();
        [NSNotificationCenter.defaultCenter postNotificationName:@"AMSettingsVisibilityChanged" object:nil];
    }];
    self.am_phraseConfirm=confirm;
    confirm.enabled=NO;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *action) {
        [weakSelf am_closePanel];
    }]];
    [alert addAction:confirm];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)am_closePanel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; self.tableView.userInteractionEnabled=AMUsageAccepted(); [self.tableView reloadData]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return AMUsageAccepted() ? 3+AMExtraGroups().count : 0; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { if (section>=3) return AMExtraGroups()[section-3].count-1; return section==0 ? 3 : section==1 ? (NSInteger)AMHideTitles().count : 2; }
- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section { if (section>=3) return AMExtraGroups()[section-3][0]; return section==0 ? @"清理" : section==1 ? @"隐藏设置项" : @"调试"; }
- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    if (section==0) return @"仅处理明确的广告、领券推广和可选版本更新。保留登录、支付与安全提示。";
    if (section==1) return @"开启后隐藏高德设置首页的对应项目。关闭可恢复。仅改变入口显示，原功能和数据不变。";
    if (section>=3) return section==3 ? @"仅隐藏入口。关闭开关可恢复，部分页面需重新进入。" : nil;
    NSString *build=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"?";
    return [NSString stringWithFormat:@"高德 %@（%@）\n已挂载接口：开屏 %d/3 · 推广组件 %@ · 设置入口 %@\n挂载不代表已拦截。采集器独立运行。点选后可选上级，点浏览继续滑动。最多 60 条，关闭即丢弃。导出含局部截图和文字，请避开敏感页面，分享前检查。",
        AMDebugVersion(),build,(int)AMSplashPresenterInstalled+(int)AMImageSplashReady+(int)AMVideoSplashReady,
        AMWidgetReady ? @"已挂载" : @"未挂载",(AMTAReady || AMLTMReady) ? @"已挂载" : @"双指长按备用"];
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    if (path.section>=3) {
        NSString *title=AMExtraGroups()[path.section-3][path.row+1];
        cell.textLabel.text=title;
        cell.selectionStyle=UITableViewCellSelectionStyleNone;
        UISwitch *control=[UISwitch new];
        control.tag=100*path.section+path.row;
        control.on=AMGet(AMExtraKey(control.tag),NO);
        control.accessibilityLabel=title;
        [control addTarget:self action:@selector(am_toggle:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=control;
        return cell;
    }
    if (path.section==2 && path.row==1) {
        UISwitch *control=[UISwitch new];
        control.on=AMCaptureActive!=nil;
        control.accessibilityLabel=@"控件采集器";
        cell.textLabel.text=control.accessibilityLabel;
        cell.selectionStyle=UITableViewCellSelectionStyleNone;
        [control addTarget:self action:@selector(am_capture:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=control;
        return cell;
    }
    NSInteger index=path.section==2 ? 3 : path.section==1 ? 4+path.row : path.row;
    cell.textLabel.text=index>=4 ? AMHideTitles()[index-4] : @[@"全局去广告",@"屏蔽优惠券弹窗",@"屏蔽更新提示",@"FLEX 调试器"][index];
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    UISwitch *toggle=[UISwitch new];
    toggle.tag=index;
    toggle.accessibilityLabel=cell.textLabel.text;
    FLEXManager *manager=AMFocusedExplorer;
    toggle.on=index>=4 ? AMGet(AMHideKey(index-4),NO) : index==0 ? AMFocusedAds() : index==1 ? AMGet(@"couponPrompts",NO) : index==2 ? AMGet(@"optionalAppUpdate",NO) : (manager && !manager.isHidden);
    [toggle addTarget:self action:@selector(am_toggle:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView=toggle;
    return cell;
}
- (void)am_capture:(UISwitch *)sender {
    if (!sender.on) { [AMCaptureActive stop]; return; }
    UIWindow *window=self.view.window;
    [self dismissViewControllerAnimated:YES completion:^{ [[AMCaptureSession new] start:window]; }];
}
- (void)am_toggle:(UISwitch *)sender {
    if (sender.tag>=300) { AMSet(AMExtraKey(sender.tag),sender.on); AMExtraRefresh(); return; }
    if (sender.tag>=4 && sender.tag<4+(NSInteger)AMHideTitles().count) {
        AMSet(AMHideKey(sender.tag-4),sender.on);
        [NSNotificationCenter.defaultCenter postNotificationName:@"AMSettingsVisibilityChanged" object:nil];
        return;
    }
    if (sender.tag==0) { AMSet(@"master",sender.on); AMSet(@"splash",sender.on); return; }
    if (sender.tag==1) { AMSet(@"couponPrompts",sender.on); return; }
    if (sender.tag==2) { AMSet(@"optionalAppUpdate",sender.on); return; }
    if (!sender.on) { [AMFocusedExplorer hideExplorer]; AMFocusedExplorer=nil; return; }
    UIWindowScene *scene=self.view.window.windowScene;
    if (!scene) { sender.on=NO; return; }
    FLEXManager *manager=[FLEXManager sharedManager];
    [manager showExplorerFromScene:scene];
    sender.on=manager && !manager.isHidden;
    if (sender.on) AMFocusedExplorer=manager;
}
@end
