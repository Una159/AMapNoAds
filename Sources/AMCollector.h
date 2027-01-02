#pragma once
#import <zlib.h>
static NSString *AMRowString(UIView *v);

// ZIP STORE. iOS targets are little-endian. All paths are generated ASCII.
static void AMC16(NSMutableData *d,uint16_t n){ [d appendBytes:&n length:2]; }
static void AMC32(NSMutableData *d,uint32_t n){ [d appendBytes:&n length:4]; }
static NSData *AMCArchive(NSDictionary<NSString *,NSData *> *files) {
    NSMutableData *out=[NSMutableData data], *dir=[NSMutableData data];
    for (NSString *key in files) {
        NSData *name=[key dataUsingEncoding:NSASCIIStringEncoding], *body=files[key];
        uint32_t offset=(uint32_t)out.length;
        uint32_t crc=(uint32_t)crc32(0,(const Bytef *)body.bytes,(uInt)body.length);
        AMC32(out,0x04034b50);
        AMC32(dir,0x02014b50); AMC16(dir,20);
        for (NSMutableData *dest in @[out,dir]) {
            AMC16(dest,20); AMC16(dest,0); AMC16(dest,0);
            AMC16(dest,0); AMC16(dest,33);
            AMC32(dest,crc); AMC32(dest,body.length); AMC32(dest,body.length);
            AMC16(dest,name.length); AMC16(dest,0);
        }
        AMC16(dir,0); AMC16(dir,0); AMC16(dir,0); AMC32(dir,0); AMC32(dir,offset);
        [dir appendData:name]; [out appendData:name]; [out appendData:body];
    }
    uint32_t start=(uint32_t)out.length;
    [out appendData:dir]; AMC32(out,0x06054b50); AMC16(out,0); AMC16(out,0);
    AMC16(out,files.count); AMC16(out,files.count); AMC32(out,dir.length);
    AMC32(out,start); AMC16(out,0);
    return out;
}

static BOOL AMCPrivate(UIView *v) {
    NSString *s=NSStringFromClass(v.class);
    return [v isKindOfClass:UITextField.class] || [v isKindOfClass:UITextView.class] ||
        [s containsString:@"Keyboard"] || [s containsString:@"WebView"] ||
        [s containsString:@"Password"] || [s containsString:@"Payment"] ||
        [s containsString:@"Login"] || [s containsString:@"Secure"];
}
static NSString *AMCShort(NSString *s) {
    if (![s isKindOfClass:NSString.class] || !s.length) return @"";
    if (s.length>80 || [s rangeOfString:@"[0-9]{4,}|@|https?://" options:NSRegularExpressionSearch].location!=NSNotFound)
        return @"[redacted]";
    return s;
}
// Tab controls are outline-only. Never hide the navigation surface for preview.
static BOOL AMCTabItem(UIView *v, UIWindow *w) {
    NSString *name=NSStringFromClass(v.class);
    if (![name isEqualToString:@"WINTabBarItem"] && ![name hasSuffix:@"TabBarButton"]) return NO;
    CGRect r=AMRect(v,w);
    if (r.size.width<32 || r.size.width>w.bounds.size.width*.36 || r.size.height<24 ||
        r.size.height>108 || CGRectGetMidY(r)<w.bounds.size.height-145) return NO;
    for (UIView *p=v.superview;p && p!=w;p=p.superview)
        if ([NSStringFromClass(p.class) isEqualToString:@"WINTabBar"]) return YES;
    return NO;
}
static BOOL AMCPickable(UIView *v,UIWindow *w) {
    if (!w || !v || v.window!=w || AMCPrivate(v)) return NO;
    if (AMCTabItem(v,w) || AMDebugSafeTarget(v,w)) return YES;
    CGRect r=AMRect(v,w);
    return [NSStringFromClass(v.class) hasPrefix:@"AJX"] && ![v isKindOfClass:UIScrollView.class] &&
        AMUsableRect(r,w) && r.size.height>=10 && r.size.height<=w.bounds.size.height*0.48 &&
        r.size.width>=10 && r.size.width<=w.bounds.size.width+1;
}
static NSDictionary *AMCNode(UIView *v,BOOL detail) {
    NSMutableDictionary *n=[@{@"class":NSStringFromClass(v.class),@"frame":NSStringFromCGRect(v.frame),
        @"index":@(v.superview ? [v.superview.subviews indexOfObjectIdenticalTo:v] : 0),
        @"children":@(v.subviews.count)} mutableCopy];
    if ([v isKindOfClass:UIScrollView.class]) {
        UIScrollView *scroll=(UIScrollView *)v;
        n[@"offset"]=NSStringFromCGPoint(scroll.contentOffset);
        n[@"contentSize"]=NSStringFromCGSize(scroll.contentSize);
        n[@"paging"]=@(scroll.pagingEnabled);
    }
    if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class]) {
        for (UIView *p=v.superview;p;p=p.superview) {
            NSIndexPath *ip=nil;
            if ([p isKindOfClass:UICollectionView.class] && [v isKindOfClass:UICollectionViewCell.class])
                ip=[(UICollectionView *)p indexPathForCell:(UICollectionViewCell *)v];
            if ([p isKindOfClass:UITableView.class] && [v isKindOfClass:UITableViewCell.class])
                ip=[(UITableView *)p indexPathForCell:(UITableViewCell *)v];
            if (ip) { n[@"item"]=@[@(ip.section),@(ip.item)]; break; }
        }
    }
    if (detail) {
        n[@"id"]=AMCShort(v.accessibilityIdentifier);
        n[@"text"]=AMCShort(AMRowString(v));
        n[@"label"]=AMCShort(v.accessibilityLabel);
        n[@"source"]=AMDebugSourceKeyMode(v,NO) ?: @"";
    }
    return n;
}

@class AMCaptureSession;
static AMCaptureSession *AMCaptureActive;
static CGRect AMCBarFrame(UIWindow *window, CGFloat y) {
    CGRect safe=UIEdgeInsetsInsetRect(window.bounds,window.safeAreaInsets);
    CGFloat low=CGRectGetMinY(safe)+4;
    CGFloat high=MAX(low,CGRectGetMaxY(safe)-88-68);
    return CGRectMake(CGRectGetMinX(safe)+6,MAX(low,MIN(high,y)),MAX(0,CGRectGetWidth(safe)-12),68);
}
@interface AMCaptureToolbar : UIStackView
@end
@implementation AMCaptureToolbar
- (void)layoutSubviews {
    [super layoutSubviews];
    UIWindow *w=self.window;
    if (w && self.superview==w) {
        CGRect desired=AMCBarFrame(w,self.frame.origin.y);
        if (!CGRectEqualToRect(desired,self.frame)) self.frame=desired;
    }
}
- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self setNeedsLayout];
}
@end
@interface AMCaptureSession : NSObject
@property(nonatomic,weak) UIWindow *host;
@property(nonatomic,weak) UIView *target;
@property(nonatomic,weak) UIView *preview;
@property(nonatomic,strong) UIStackView *bar;
@property(nonatomic,strong) UIView *shield;
@property(nonatomic,strong) UIView *outline;
@property(nonatomic,strong) NSMutableArray *records;
@property(nonatomic,strong) NSMutableDictionary *files;
@property(nonatomic,strong) NSMutableSet *seen;
@property(nonatomic,strong) NSMutableArray *pages;
@property(nonatomic) BOOL outlineOnly;
@property(nonatomic,copy) NSString *feedback;
@property(nonatomic) BOOL busy;
@property(nonatomic) BOOL recording;
- (void)start:(UIWindow *)w;
- (void)stop;

- (void)position:(BOOL)top;
- (void)share;
- (void)selectView:(UIView *)v automatic:(BOOL)automatic;
@end

@implementation AMCaptureSession
- (UIButton *)button:(NSInteger)i { return (UIButton *)self.bar.arrangedSubviews[i]; }
- (void)refresh {
    [[self button:0] setTitle:self.shield.hidden ? @"点选" : @"浏览" forState:UIControlStateNormal];
    [[self button:2] setTitle:self.preview ? @"撤销" : @"预览" forState:UIControlStateNormal];
    [[self button:3] setTitle:[NSString stringWithFormat:@"导出%lu",(unsigned long)self.records.count] forState:UIControlStateNormal];
    [self button:3].enabled=!self.busy && self.records.count>0;
    [self button:1].enabled=[self button:2].enabled=!self.shield.hidden && self.target!=nil;
    BOOL ready=!self.busy && !self.shield.hidden && self.target && self.preview==self.target && self.records.count<60;
    [[self button:6] setTitle:ready ? @"记录" : (self.records.count>=60 ? @"已满" : (self.feedback ?: (self.target ? @"先预览" : @"未选中"))) forState:UIControlStateNormal];
    [self button:6].enabled=ready;
}
- (void)restore {
    if (!self.outlineOnly) self.preview.hidden=NO;
    self.outlineOnly=NO;
    self.outline.layer.borderColor=UIColor.systemOrangeColor.CGColor;
    self.preview=nil;
    self.outline.hidden=YES;
}
- (void)stop {
    [self restore];

    [self.bar removeFromSuperview]; [self.shield removeFromSuperview];
    if (AMCaptureActive==self) AMCaptureActive=nil;
}
- (void)start:(UIWindow *)w {
    [AMCaptureActive stop];
    if (!w) return;
    AMCaptureActive=self;
    self.host=w;
    self.records=[NSMutableArray array]; self.pages=[NSMutableArray array];
    self.files=[NSMutableDictionary dictionary]; self.seen=[NSMutableSet set];
    self.shield=[[UIView alloc] initWithFrame:w.bounds];
    self.shield.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    self.shield.hidden=YES;
    [self.shield addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pick:)]];
    [w addSubview:self.shield];
    self.outline=[UIView new]; self.outline.userInteractionEnabled=NO;
    self.outline.layer.borderWidth=2; self.outline.layer.borderColor=UIColor.systemOrangeColor.CGColor;
    [self.shield addSubview:self.outline];
    self.bar=[AMCaptureToolbar new]; self.bar.distribution=UIStackViewDistributionFillEqually;
    self.bar.backgroundColor=UIColor.secondarySystemBackgroundColor; self.bar.layer.cornerRadius=14;
    for (NSString *title in @[@"点选",@"上级",@"预览",@"导出",@"换边",@"关闭",@"未选中"]) {
        UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
        b.tag=self.bar.arrangedSubviews.count; b.titleLabel.font=[UIFont systemFontOfSize:14];
        b.titleLabel.adjustsFontSizeToFitWidth=YES;
        [b setTitle:title forState:UIControlStateNormal]; [b addTarget:self action:@selector(act:) forControlEvents:UIControlEventTouchUpInside];
        [self.bar addArrangedSubview:b];
    }
    // Reserve a drag surface independent of the enabled state of the seven buttons.
    self.bar.insetsLayoutMarginsFromSafeArea=NO;
    self.bar.layoutMarginsRelativeArrangement=YES;
    self.bar.layoutMargins=UIEdgeInsetsMake(22,0,0,0);
    UIView *handle=[[UIView alloc] initWithFrame:CGRectMake(0,0,1,22)];
    handle.accessibilityLabel=@"上下拖动采集器";
    [self.bar addSubview:handle];
    handle.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[
        [handle.topAnchor constraintEqualToAnchor:self.bar.topAnchor],
        [handle.leadingAnchor constraintEqualToAnchor:self.bar.leadingAnchor],
        [handle.trailingAnchor constraintEqualToAnchor:self.bar.trailingAnchor],
        [handle.heightAnchor constraintEqualToConstant:22]
    ]];
    UIView *grip=[UIView new];
    grip.translatesAutoresizingMaskIntoConstraints=NO;
    grip.userInteractionEnabled=NO;
    grip.backgroundColor=UIColor.secondaryLabelColor;
    grip.layer.cornerRadius=2;
    [handle addSubview:grip];
    [NSLayoutConstraint activateConstraints:@[
        [grip.widthAnchor constraintEqualToConstant:44],
        [grip.heightAnchor constraintEqualToConstant:4],
        [grip.centerXAnchor constraintEqualToAnchor:handle.centerXAnchor],
        [grip.centerYAnchor constraintEqualToAnchor:handle.centerYAnchor]
    ]];
    UIPanGestureRecognizer *drag=[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragBar:)];
    drag.cancelsTouchesInView=YES;
    [self.bar addGestureRecognizer:drag];
    [w addSubview:self.bar]; [self position:YES]; [self refresh];
    // Capture only after the user has visually confirmed the selection.
}
- (void)position:(BOOL)top {
    UIWindow *w=self.host;
    if (!w) return;
    self.bar.frame=AMCBarFrame(w,top ? -CGFLOAT_MAX : CGFLOAT_MAX);
    self.bar.autoresizingMask=UIViewAutoresizingFlexibleWidth|(top?UIViewAutoresizingFlexibleBottomMargin:UIViewAutoresizingFlexibleTopMargin);
}
- (void)dragBar:(UIPanGestureRecognizer *)pan {
    UIWindow *w=self.host;
    if (!w || self.bar.superview!=w) return;
    CGRect f=self.bar.frame;
    CGFloat y=f.origin.y+[pan translationInView:w].y;
    self.bar.frame=AMCBarFrame(w,y);
    [pan setTranslation:CGPointZero inView:w];
}
- (UIView *)hit:(UIView *)v point:(CGPoint)pt {
    if (v==self.bar || v==self.shield || v.hidden || v.alpha<0.01 ||
        !CGRectContainsPoint(v.bounds,[v convertPoint:pt fromView:self.host])) return nil;
    if (AMCPrivate(v)) return v;
    if ([NSStringFromClass(v.class) hasSuffix:@"TransparentView"]) return nil;
    for (UIView *child in v.subviews.reverseObjectEnumerator) {
        UIView *match=[self hit:child point:pt];
        if (match) return match;
    }
    return AMCPickable(v,self.host) ? v : nil;
}
- (void)pick:(UITapGestureRecognizer *)tap {
    [self restore];
    self.target=nil; self.feedback=@"未命中";
    [self selectView:[self hit:self.host point:[tap locationInView:self.host]] automatic:NO];
}
- (void)selectView:(UIView *)v automatic:(BOOL)automatic {
    UIWindow *w=self.host;
    if (!self.recording) { self.target=nil; self.outline.hidden=YES; }
    [self refresh];
    if (!w || !v || v.window!=w || !AMCPickable(v,w)) return;
    if (!self.recording) {
        for (UIView *p=v;p && p!=w;p=p.superview) if (AMCPrivate(p)) return;
        if (self.shield.hidden || CGRectIsEmpty(v.bounds)) return;
        self.target=v; self.feedback=nil;
        self.outline.frame=[v convertRect:v.bounds toView:self.shield];
        self.outline.hidden=NO;
        [self refresh]; return;
    }
    NSMutableArray *chain=[NSMutableArray array], *nodes=[NSMutableArray array];
    for (UIView *p=v;p;p=p.superview) {
        if (AMCPrivate(p)) return;
        [chain addObject:AMCNode(p,NO)];
    }
    NSMutableArray<UIView *> *todo=[NSMutableArray arrayWithObject:v];
    NSMutableArray *parents=[NSMutableArray arrayWithObject:@(-1)];
    BOOL truncated=NO;
    for (NSUInteger i=0;i<todo.count;i++) {
        UIView *child=todo[i];
        if (AMCPrivate(child)) return;
        [nodes addObject:@{@"parent":parents[i],@"view":AMCNode(child,YES)}];
        for (UIView *sub in child.subviews) {
            if (todo.count>=64) { truncated=YES; break; }
            [todo addObject:sub]; [parents addObject:@(i)];
        }
    }
    CGRect r=AMRect(v,w);
    CGSize size=v.bounds.size;
    if (CGRectIsEmpty(r) || !isfinite(size.width) || !isfinite(size.height) ||
        size.width<1 || size.height<1 || size.width>w.bounds.size.width*1.2 || size.height>w.bounds.size.height ||
        (r.size.width>=w.bounds.size.width*0.85 && r.size.height>=w.bounds.size.height*0.8)) return;
    NSString *page=AMDebugOwner(v);
    if (!self.shield.hidden) {
        self.target=v; self.feedback=nil;
        self.outline.frame=[v convertRect:v.bounds toView:self.shield];
        self.outline.hidden=NO;
        [self refresh];
    }
    if (!self.recording || automatic || self.records.count>=60) return;
    NSDictionary *data=@{@"imageHash":@([v isKindOfClass:UIImageView.class] ? ((UIImageView *)v).image.hash : 0),@"page":page,@"chain":chain,@"tree":nodes,@"truncated":@(truncated),
        @"windowFrame":NSStringFromCGRect(r),@"normalized":AMDebugGeometry(v,w)};
    NSData *identity=[NSJSONSerialization dataWithJSONObject:data options:NSJSONWritingSortedKeys error:NULL];
    if (!identity) return;
    if ([self.seen containsObject:identity]) { self.feedback=@"已记录"; return; }
    [self.seen addObject:identity];
    if (![self.pages containsObject:page]) [self.pages addObject:page];
    NSString *path=[NSString stringWithFormat:@"page-%lu/%03lu",(unsigned long)[self.pages indexOfObject:page]+1,(unsigned long)self.records.count+1];
    NSMutableDictionary *entry=[data mutableCopy];
    entry[@"automatic"]=@(automatic);
    entry[@"time"]=@(NSDate.date.timeIntervalSince1970);
    if (!truncated && !automatic) {
        UIGraphicsImageRendererFormat *fmt=[UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale=MIN(2.0,480.0/MAX(size.width,size.height));
        UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt];
        NSData *jpg=[renderer JPEGDataWithCompressionQuality:0.76 actions:^(UIGraphicsImageRendererContext *ctx){
            CGContextTranslateCTM(ctx.CGContext,-v.bounds.origin.x,-v.bounds.origin.y);
            [v.layer renderInContext:ctx.CGContext];
        }];
        if (jpg.length) {
            NSString *file=[path stringByAppendingString:@".jpg"];
            self.files[file]=jpg; entry[@"image"]=file;
        }
    }
    if (AMCTabItem(v,w)) {
        NSMutableArray *peers=[NSMutableArray array];
        for (UIView *peer in v.superview.subviews) {
            if (peers.count>=12) break;
            if (AMCPrivate(peer) || !AMCTabItem(peer,w)) continue;
            [peers addObject:@{@"class":NSStringFromClass(peer.class),@"rect":NSStringFromCGRect(AMRect(peer,w)),
                @"hidden":@(peer.hidden),@"interactive":@(peer.userInteractionEnabled)}];
        }
        entry[@"tabPeers"]=peers;
        entry[@"previewMode"]=@"outline";
    }
    entry[@"group"]=path;
    [self.records addObject:[entry copy]];
    self.feedback=@"已记录";
    [self refresh];
}
- (void)act:(UIButton *)b {
    if (self.busy) return;
    UIView *v=self.target;
    switch (b.tag) {
        case 0:
            [self restore]; self.shield.hidden=!self.shield.hidden;
            self.target=nil; self.feedback=nil;
            break;
        case 1:
            [self restore]; [self selectView:v.superview automatic:NO]; break;
        case 2:
            if (self.preview) { [self restore]; self.outline.hidden=NO; }
            else if (v && !v.hidden && v.window==self.host && AMCTabItem(v,self.host)) {
                self.preview=v; self.outlineOnly=YES;
                self.outline.frame=[v convertRect:v.bounds toView:self.shield];
                self.outline.layer.borderColor=UIColor.systemGreenColor.CGColor;
                self.outline.hidden=NO;
            }
            else if (v && !v.hidden && v.window==self.host && AMCPickable(v,self.host) &&
                     !AMDebugContainsProtectedStructure(v,self.host)) {
                self.preview=v; v.hidden=YES; self.outline.hidden=YES;
            }
            else self.feedback=@"受保护";
            break;
        case 3: [self share]; break;
        case 4: [self position:CGRectGetMidY(self.bar.frame)>CGRectGetMidY(self.host.bounds)]; break;
        case 5: [self stop]; return;
        case 6:
            if (v && self.preview==v && !self.shield.hidden && v.window==self.host) {
                [self restore];
                self.recording=YES;
                [self selectView:v automatic:NO];
                self.recording=NO;
                if (!self.feedback) self.feedback=@"未保存";
            }
            break;
    }
    [self refresh];
}
- (void)share {
    [self restore]; self.shield.hidden=YES;
    self.busy=YES; [self refresh];
    NSDictionary *manifest=@{@"version":AMDebugVersion() ?: @"",@"screen":NSStringFromCGRect(self.host.bounds),
        @"pages":[self.pages copy],@"records":[self.records copy]};
    NSMutableDictionary *files=[self.files mutableCopy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSData *json=[NSJSONSerialization dataWithJSONObject:manifest options:NSJSONWritingPrettyPrinted error:NULL];
        files[@"manifest.json"]=json;
        NSString *name=[NSString stringWithFormat:@"AMap-%@.zip",NSUUID.UUID.UUIDString];
        NSURL *url=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
        BOOL ok=json && [AMCArchive(files) writeToURL:url options:NSDataWritingAtomic|NSDataWritingFileProtectionComplete error:NULL];
        dispatch_async(dispatch_get_main_queue(),^{
            UIViewController *top=AMPresenter(self.host);
            if (!ok || AMCaptureActive!=self || !top.viewIfLoaded.window || top.presentedViewController) {
                [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
                self.busy=NO; [self refresh];
                [[self button:3] setTitle:@"重试" forState:UIControlStateNormal]; return;
            }
            UIActivityViewController *sheet=[[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
            sheet.popoverPresentationController.sourceView=self.bar;
            sheet.popoverPresentationController.sourceRect=self.bar.bounds;
            sheet.completionWithItemsHandler=^(UIActivityType type,BOOL done,NSArray *items,NSError *error){
                [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
                self.busy=NO;
                if (done) [self stop]; else [self refresh];
            };
            [top presentViewController:sheet animated:YES completion:nil];
        });
    });
}
@end
