#pragma once

// Process only mounted AJX trees. Keep per-window state for reversible changes.
static char AMExtraState, AMExtraPending;
static NSIndexSet *AMExtraEnabled;
static NSHashTable<UIWindow *> *AMExtraWindows;

static BOOL AMExtraAJX(UIView *v) {
    return [NSStringFromClass(v.class) hasPrefix:@"AJX"];
}
static void AMExtraApply(UIWindow *win) {
    NSMapTable<UIView *,NSArray *> *state=objc_getAssociatedObject(win,&AMExtraState);
    for (UIView *v in state.keyEnumerator) {
        NSArray *s=[state objectForKey:v];
        if ([s[0] boolValue]) v.hidden=NO;
        else if (CGRectEqualToRect(v.frame,[s[2] CGRectValue])) v.frame=[s[1] CGRectValue];
    }
    [state removeAllObjects];
    if (!AMExtraEnabled.count || win.hidden) return;
    if (!state) {
        state=[NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(win,&AMExtraState,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGFloat w=win.bounds.size.width, h=win.bounds.size.height;
    if (w<300 || h<w) return;
    NSMutableArray<UIView *> *nodes=[NSMutableArray arrayWithObject:win];
    NSMutableDictionary<NSString *,NSMutableArray<UIView *> *> *labels=[NSMutableDictionary dictionary];
    for (NSUInteger i=0;i<nodes.count && i<6000;i++) {
        UIView *v=nodes[i];
        if (v.hidden || v.alpha<0.01 || [v isKindOfClass:AMInlineSettingsRow.class]) continue;
        [nodes addObjectsFromArray:v.subviews];
        if (!AMExtraAJX(v) && !([v isKindOfClass:UILabel.class] && AMExtraAJX(v.superview))) continue;
        if (v.bounds.size.height>100 || (v.subviews.count && ![v isKindOfClass:UILabel.class] &&
            ![NSStringFromClass(v.class) containsString:@"Label"])) continue;
        NSString *t=AMRowString(v);
        if (!t.length || t.length>50) continue;
        if ([t isEqualToString:@"AI长按说话"]) t=@"长按说话";
        if ([t hasPrefix:@"扫街榜"]) t=@"扫街榜";
        if ([t containsString:@"全景地图"] && [t containsString:@"上线"]) t=@"全景地图推广";
        if ([t hasPrefix:@"跟着"] && [t containsString:@"出发"]) t=@"个性化卡片";
        if ([t isEqualToString:@"每日签到得里程"]) t=@"会员专属里程活动";
        if ([t isEqualToString:@"天天领现金"] || [t isEqualToString:@"高德超划算"]) t=@"活动推荐栏";
        if ([t isEqualToString:@"VIP客服"] || [t isEqualToString:@"免取消费"]) t=@"会员卡片";
        if (!labels[t]) labels[t]=[NSMutableArray array];
        [labels[t] addObject:v];
    }
    NSMutableSet<UIView *> *hide=[NSMutableSet set];
    // Require independent sibling evidence before using geometry for icon-only buttons.
    BOOL ride=labels[@"你要去哪儿"] || (labels[@"顺风车"] && labels[@"企业用车"]);
    BOOL mine=labels[@"待评价"] && (labels[@"钱包卡券"] || labels[@"借钱"]);
    for (NSUInteger tag=AMExtraEnabled.firstIndex;tag!=NSNotFound;tag=[AMExtraEnabled indexGreaterThanIndex:tag]) {
        NSString *title=AMExtraGroups()[tag/100-3][tag%100+1];
        if (tag>=400 && tag<600 && !ride) continue;
        if (tag>=600 && !mine) continue;
        if ((tag==602 || tag==603) && labels[@"设置"].count && labels[@"足迹设置"].count) continue;
        if ((tag>=409 && tag<=411) || tag>=612) {
            BOOL side=tag<600;
            for (UIView *v in nodes) {
                if (!AMExtraAJX(v) || v.hidden || v.bounds.size.width>50 || v.bounds.size.width<30) continue;
                CGRect f=[v convertRect:v.bounds toView:win];
                if (f.size.height<30 || f.size.height>50 || fabs(f.size.width-f.size.height)>8) continue;
                if (side ? (fabs(CGRectGetMidX(f)-(w-25))>5 || f.origin.y>210) :
                    (f.origin.y<win.safeAreaInsets.top-6 || f.origin.y>win.safeAreaInsets.top+22)) continue;
                UIView *p=v.superview;
                if ((side && (p.bounds.size.width>54 || p.bounds.size.height<98 || p.bounds.size.height>152)) ||
                    (!side && (p.bounds.size.width<116 || p.bounds.size.width>170 || p.bounds.size.height>55 || CGRectGetMaxX([p convertRect:p.bounds toView:win])<w-24))) continue;
                NSMutableArray<UIView *> *buttons=[NSMutableArray array];
                for (UIView *b in p.subviews)
                    if (AMExtraAJX(b) && b.bounds.size.width>=29 && b.bounds.size.width<=50 &&
                        b.bounds.size.height>=29 && b.bounds.size.height<=50) [buttons addObject:b];
                if (buttons.count!=3) continue;
                [buttons sortUsingComparator:^NSComparisonResult(UIView *a,UIView *b) {
                    return [@(side?a.frame.origin.y:a.frame.origin.x) compare:@(side?b.frame.origin.y:b.frame.origin.x)];
                }];
                [hide addObject:buttons[tag-(side?409:612)]];
            }
            continue;
        }
        for (UIView *leaf in labels[title]) {
            CGFloat minW=0,maxW=w+2,minH=0,maxH=0;
            NSArray *anchors=nil;
            if (tag==300) { minW=34; maxW=78; minH=34; maxH=88; }
            else if (tag<400) { minW=w*.13; maxW=w*.27; minH=44; maxH=82; anchors=@[@"首页",@"我的",@"探索",@"打车"]; }
            else if (tag<402) { minW=w*.36; maxW=w*.52; minH=32; maxH=68; anchors=@[@"回家",@"上班"]; }
            else if (tag<409) { minW=w*.15; maxW=w*.29; minH=55; maxH=96; anchors=@[@"顺风车",@"秒送",@"企业用车",@"助老打车",@"福利中心",@"包时用车"]; }
            else if (tag==504 || tag==505) { minW=w*.35; maxW=w*.52; minH=125; maxH=205; }
            else if (tag==602 || tag==603) { minW=w*.28; maxW=w*.52; minH=37; maxH=56; anchors=@[@"语音包",@"车标"]; }
            else if (tag>=604 && tag<=608) { minW=w*.15; maxW=w*.24; minH=45; maxH=85; anchors=@[@"订单",@"收藏",@"待评价",@"钱包卡券",@"借钱"]; }
            else {
                minW=w*.8;
                switch (tag) {
                    case 500: minH=180; maxH=380; break;
                    case 501: minH=165; maxH=230; break;
                    case 502: minH=100; maxH=150; break;
                    case 503: minH=270; maxH=350; break;
                    case 600: minH=92; maxH=170; break;
                    case 601: case 609: minH=92; maxH=125; break;
                    case 610: minH=82; maxH=160; break;
                    case 611: minH=70; maxH=100; break;
                    default: continue;
                }
            }
            for (UIView *v=leaf;v && v!=win;v=v.superview) {
                CGSize z=v.bounds.size;
                if (z.height>maxH+1 || z.width>maxW+1) break;
                if (z.width<minW || z.height<minH || !AMExtraAJX(v) || v.hidden) continue;
                CGRect f=[v convertRect:v.bounds toView:win];
                if ((tag==602 || tag==603) && v.superview.bounds.size.width>w*.57) continue;
                if (tag==300 && (f.origin.x<w*.72 || f.origin.y>h*.52)) continue;
                if (tag>300 && tag<400 && CGRectGetMaxY(f)<h-105) continue;
                if (anchors) {
                    BOOL paired=NO;
                    for (NSString *other in anchors) {
                        if ([title isEqualToString:other]) continue;
                        for (UIView *b in labels[other])
                            if ([b isDescendantOfView:v.superview] && ![b isDescendantOfView:v]) paired=YES;
                    }
                    if (!paired) continue;
                }
                [hide addObject:v];
                break;
            }
        }
    }
    NSMutableSet<UIView *> *parents=[NSMutableSet set];
    for (UIView *v in hide) {
        if (!v.superview || v.hidden) continue;
        [state setObject:@[@YES] forKey:v];
        v.hidden=YES;
        [parents addObject:v.superview];
    }
    for (UIView *p in parents) {
        if (!AMExtraAJX(p) || p.hidden || [p isKindOfClass:UIScrollView.class] ||
            [p isKindOfClass:UIStackView.class]) continue;
        NSMutableArray<UIView *> *items=[NSMutableArray array];
        BOOL vertical=YES, horizontal=YES;
        for (UIView *v in p.subviews) {
            if ((v.hidden && ![hide containsObject:v]) || CGRectIsEmpty(v.frame)) continue;
            if (!AMExtraAJX(v) || !CGAffineTransformIsIdentity(v.transform)) { vertical=horizontal=NO; break; }
            if (v.frame.size.width<p.bounds.size.width*.78) vertical=NO;
            if (v.frame.size.height<p.bounds.size.height*.72) horizontal=NO;
            [items addObject:v];
        }
        if ((!vertical && !horizontal) || items.count<2) continue;
        [items sortUsingComparator:^NSComparisonResult(UIView *a,UIView *b) {
            return [@(vertical?a.frame.origin.y:a.frame.origin.x) compare:@(vertical?b.frame.origin.y:b.frame.origin.x)];
        }];
        CGFloat last=-1;
        BOOL safe=YES;
        NSUInteger visible=0;
        for (UIView *v in items) {
            if ((vertical?v.frame.origin.y:v.frame.origin.x)<last-1) safe=NO;
            last=vertical?CGRectGetMaxY(v.frame):CGRectGetMaxX(v.frame);
            if (!v.hidden) visible++;
        }
        if (!safe || !visible || visible==items.count) continue;
        CGFloat offset=0;
        NSUInteger slot=0;
        for (NSUInteger i=0;i<items.count;i++) {
            UIView *v=items[i];
            if (v.hidden) {
                if (vertical && i+1<items.count) offset+=items[i+1].frame.origin.y-v.frame.origin.y;
                continue;
            }
            CGRect f=v.frame;
            if (vertical) f.origin.y-=offset;
            else f.origin.x=(slot++ +0.5)*p.bounds.size.width/visible-f.size.width/2;
            if (CGRectEqualToRect(f,v.frame)) continue;
            [state setObject:@[@NO,[NSValue valueWithCGRect:v.frame],[NSValue valueWithCGRect:f]] forKey:v];
            v.frame=f;
        }
    }
}

static void AMExtraQueue(UIWindow *win) {
    if (!win || objc_getAssociatedObject(win,&AMExtraPending)) return;
    objc_setAssociatedObject(win,&AMExtraPending,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIWindow *weakWin=win;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,180*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        UIWindow *current=weakWin;
        if (!current) return;
        [UIView performWithoutAnimation:^{ AMExtraApply(current); }];
        objc_setAssociatedObject(current,&AMExtraPending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}
static void AMExtraRefresh(void) {
    NSMutableIndexSet *enabled=[NSMutableIndexSet indexSet];
    for (NSUInteger i=0;i<AMExtraGroups().count;i++) {
        for (NSUInteger j=1;j<AMExtraGroups()[i].count;j++) {
            NSUInteger tag=(i+3)*100+j-1;
            if (AMGet(AMExtraKey(tag),NO)) [enabled addIndex:tag];
        }
    }
    AMExtraEnabled=enabled;
    for (UIWindow *win in AMExtraWindows.allObjects) AMExtraQueue(win);
}
static void AMExtraAttached(UIWindow *win) {
    if (!win) return;
    if (!AMExtraWindows) AMExtraWindows=[NSHashTable weakObjectsHashTable];
    if (![AMExtraWindows containsObject:win]) [AMExtraWindows addObject:win];
    if (AMExtraEnabled.count) AMExtraQueue(win);
}
