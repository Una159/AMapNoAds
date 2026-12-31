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
    for (NSString *token in @[@"安全",@"验证",@"登录",@"授权",@"权限",@"账户",@"账号",@"密码",@"风控",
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

@interface AMFocusedPanel : UITableViewController
@end
@implementation AMFocusedPanel
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"AMapNoAds";
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(am_closePanel)];
}
- (void)am_closePanel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.tableView reloadData]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return 2; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return section==0 ? 2 : 1; }
- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section { return section==0 ? @"清理" : @"调试"; }
- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return section==0 ? @"仅处理开屏、明确标记的广告和可关闭的领券推广。" : @"仅本次运行有效。点选控件前请避开账户和支付页面。";
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSInteger index=path.section==1 ? 2 : path.row;
    cell.textLabel.text=@[@"全局去广告",@"屏蔽优惠券弹窗",@"FLEX 调试器"][index];
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    UISwitch *toggle=[UISwitch new];
    toggle.tag=index;
    toggle.accessibilityLabel=cell.textLabel.text;
    FLEXManager *manager=AMFocusedExplorer;
    toggle.on=index==0 ? AMFocusedAds() : index==1 ? AMGet(@"couponPrompts",NO) : (manager && !manager.isHidden);
    [toggle addTarget:self action:@selector(am_toggle:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView=toggle;
    return cell;
}
- (void)am_toggle:(UISwitch *)sender {
    if (sender.tag==0) { AMSet(@"master",sender.on); AMSet(@"splash",sender.on); return; }
    if (sender.tag==1) { AMSet(@"couponPrompts",sender.on); return; }
    if (!sender.on) { [AMFocusedExplorer hideExplorer]; AMFocusedExplorer=nil; return; }
    UIWindowScene *scene=self.view.window.windowScene;
    if (!scene) { sender.on=NO; return; }
    FLEXManager *manager=[FLEXManager sharedManager];
    [manager showExplorerFromScene:scene];
    sender.on=manager && !manager.isHidden;
    if (sender.on) AMFocusedExplorer=manager;
}
@end
