// Adapted from DBDebugToolkit DBGridOverlayView (MIT), revision c3ed02a0fddc2f8b814a1f94f62ad26a8816af4e.
// Source: https://github.com/dbukowski/DBDebugToolkit
// Adaptation: symmetric grid confined to a manually captured plugin-owned panel;
// no top-level overlay, runtime enumeration, persistent capture, or host access.
/*
Copyright (c) 2016 Dariusz Bukowski <dariusz.m.bukowski@gmail.com>

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.

*/
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

@interface AMPanelGrid : UIView
@property(nonatomic,strong) UIImage *panelImage;
@property(nonatomic) CGFloat spacing;
@end
@implementation AMPanelGrid
- (void)drawRect:(CGRect)rect {
    [super drawRect:rect];
    UIImage *image=self.panelImage;
    if (!image || image.size.width<=0 || image.size.height<=0) return;
    CGRect bounds=self.bounds;
    CGFloat factor=MIN(CGRectGetWidth(bounds)/image.size.width,CGRectGetHeight(bounds)/image.size.height);
    if (!(factor>0)) return;
    CGRect canvas=CGRectMake((CGRectGetWidth(bounds)-image.size.width*factor)/2,
                             (CGRectGetHeight(bounds)-image.size.height*factor)/2,
                             image.size.width*factor,image.size.height*factor);
    [image drawInRect:canvas];
    if (self.spacing<=0) return;
    CGContextRef context=UIGraphicsGetCurrentContext();
    if (!context) return;
    CGContextSaveGState(context);
    CGContextClipToRect(context,canvas);
    CGContextSetFillColorWithColor(context,[UIColor.systemBlueColor colorWithAlphaComponent:0.60].CGColor);
    CGFloat step=MAX(1.0,self.spacing*factor);
    CGFloat lineWidth=1.0/MAX(1.0,self.contentScaleFactor);
    // Symmetric edge-aligned lines adapted from DBGridOverlayView's drawRect.
    NSInteger horizontal=(NSInteger)(CGRectGetWidth(canvas)/(2*step));
    NSInteger vertical=(NSInteger)(CGRectGetHeight(canvas)/(2*step));
    for (NSInteger i=1;i<=horizontal;i++) {
        CGContextFillRect(context,CGRectMake(CGRectGetMinX(canvas)+i*step-lineWidth,CGRectGetMinY(canvas),lineWidth,CGRectGetHeight(canvas)));
        CGContextFillRect(context,CGRectMake(CGRectGetMaxX(canvas)-i*step,CGRectGetMinY(canvas),lineWidth,CGRectGetHeight(canvas)));
    }
    for (NSInteger i=1;i<=vertical;i++) {
        CGContextFillRect(context,CGRectMake(CGRectGetMinX(canvas),CGRectGetMinY(canvas)+i*step-lineWidth,CGRectGetWidth(canvas),lineWidth));
        CGContextFillRect(context,CGRectMake(CGRectGetMinX(canvas),CGRectGetMaxY(canvas)-i*step,CGRectGetWidth(canvas),lineWidth));
    }
    CGContextRestoreGState(context);
}
@end

@interface AMPanelGridPage : UIViewController
@property(nonatomic,strong) UIImage *panelImage;
@property(nonatomic,copy) NSString *measurementText;
@property(nonatomic,strong) AMPanelGrid *grid;
@end
@implementation AMPanelGridPage
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"面板布局测量";
    self.view.backgroundColor=UIColor.systemBackgroundColor;
    UILabel *info=[UILabel new];
    info.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    info.adjustsFontForContentSizeCategory=YES;
    info.numberOfLines=0;
    info.textColor=UIColor.secondaryLabelColor;
    info.text=self.measurementText;
    UISegmentedControl *spacing=[[UISegmentedControl alloc] initWithItems:@[@"关闭网格",@"8 pt",@"16 pt",@"24 pt"]];
    spacing.selectedSegmentIndex=0;
    [spacing addTarget:self action:@selector(updateGrid:) forControlEvents:UIControlEventValueChanged];
    self.grid=[AMPanelGrid new];
    self.grid.panelImage=self.panelImage;
    self.grid.contentMode=UIViewContentModeRedraw;
    self.grid.opaque=YES;
    self.grid.backgroundColor=UIColor.secondarySystemBackgroundColor;
    self.grid.accessibilityLabel=@"插件面板布局快照";
    self.grid.isAccessibilityElement=YES;
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[info,spacing,self.grid]];
    stack.axis=UILayoutConstraintAxisVertical;
    stack.spacing=12;
    stack.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:stack];
    UILayoutGuide *guide=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:guide.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor constant:-12]
    ]];
    [info setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [spacing setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
}
- (void)updateGrid:(UISegmentedControl *)sender {
    const CGFloat steps[]={0,8,16,24};
    NSInteger index=sender.selectedSegmentIndex;
    self.grid.spacing=(index>=0 && index<4)?steps[index]:0;
    [self.grid setNeedsDisplay];
}
- (void)closePage { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

// Call only from a known, plugin-owned settings view controller, by explicit user action.
// Captures that controller's visible view only. No screen, window, or host traversal.
static void AMOpenPanelGrid(UIViewController *owner) {
    UIView *panel=owner.viewIfLoaded;
    if (!panel || !panel.window || owner.presentedViewController) return;
    CGSize size=panel.bounds.size;
    if (!(size.width>0 && size.height>0) || size.width>4096 || size.height>4096) return;
    UIEdgeInsets safe=panel.safeAreaInsets;
    UIGraphicsImageRendererFormat *format=[UIGraphicsImageRendererFormat defaultFormat];
    format.scale=1;
    format.opaque=YES;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    NSTimeInterval started=NSProcessInfo.processInfo.systemUptime;
    UIImage *image=[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.systemBackgroundColor setFill];
        UIRectFill((CGRect){CGPointZero,size});
        [panel drawViewHierarchyInRect:(CGRect){CGPointZero,size} afterScreenUpdates:NO];
    }];
    NSTimeInterval elapsed=(NSProcessInfo.processInfo.systemUptime-started)*1000;
    AMPanelGridPage *page=[AMPanelGridPage new];
    page.panelImage=image;
    page.measurementText=[NSString stringWithFormat:@"此插件面板 · %.0f × %.0f pt\n安全区：上 %.0f / 下 %.0f / 左 %.0f / 右 %.0f pt\n快照耗时 %.1f ms（不是帧率）；网格间距以原面板 pt 为单位。仅内存保留本次快照。",size.width,size.height,safe.top,safe.bottom,safe.left,safe.right,elapsed];
    if(owner.navigationController) {
        [owner.navigationController pushViewController:page animated:YES];
    } else {
        page.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:page action:@selector(closePage)];
        [owner presentViewController:[[UINavigationController alloc] initWithRootViewController:page] animated:YES completion:nil];
    }
}
