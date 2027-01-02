#pragma once
static char AMExtraState, AMExtraPending, AMExtraDirty;
static NSIndexSet *AMExtraEnabled;
static NSHashTable<UIWindow *> *AMExtraWindows;

static BOOL AMExtraAJX(UIView *v) {
    return [NSStringFromClass(v.class) hasPrefix:@"AJX"];
}
static BOOL AMExtraItem(UIView *v) {
    return [NSStringFromClass(v.class) isEqualToString:@"WINTabBarItem"];
}

// Native controls may be nested below the system bar. Keep these changes
// separate from the AJX page pass and restore only views hidden here.
static NSHashTable<UIView *> *AMLiveHosts, *AMLiveHidden, *AMNativeHidden;
static BOOL AMLiveAds;
static NSUInteger AMVisibilityGeneration;
static NSHashTable<UIView *> *AMFeedCards;
static char AMLivePending, AMFeedChecked;
static void AMLiveSet(UIView *v,BOOL hide) {
    if (!v) return;
    BOOL ours=[AMLiveHidden containsObject:v];
    if (hide && !v.hidden) {
        if (!AMLiveHidden) AMLiveHidden=[NSHashTable weakObjectsHashTable];
        [AMLiveHidden addObject:v];
        v.hidden=YES;
    } else if (ours && !hide) {
        [AMLiveHidden removeObject:v];
        v.hidden=NO;
    }
}
static void AMNativeSet(UIView *v,BOOL hide) {
    if (!hide && ![AMNativeHidden containsObject:v]) return;
    AMLiveSet(v,hide);
    if (!AMNativeHidden) AMNativeHidden=[NSHashTable weakObjectsHashTable];
    if (hide && [AMLiveHidden containsObject:v]) [AMNativeHidden addObject:v];
    else [AMNativeHidden removeObject:v];
}
static void AMLiveTrack(UIView *v) {
    if (!AMLiveHosts) AMLiveHosts=[NSHashTable weakObjectsHashTable];
    [AMLiveHosts addObject:v];
}
// Use the original slots for recognition even after moving the remaining controls.
static char AMTabPlacement;
static NSHashTable<UIView *> *AMMovedTabs;
static CGFloat AMTabOriginalX(UIView *item, UIWindow *win) {
    NSArray *saved=objc_getAssociatedObject(item,&AMTabPlacement);
    CGFloat x=CGRectGetMidX(AMRect(item,win));
    if (saved && fabs(item.center.x-[saved[1] doubleValue])<.5 &&
        fabs(win.bounds.size.width-[saved[2] doubleValue])<.5) return [saved[3] doubleValue];
    for (UIView *parent=item.superview;parent && parent!=win;parent=parent.superview) {
        NSArray *outer=objc_getAssociatedObject(parent,&AMTabPlacement);
        if (outer && fabs(parent.center.x-[outer[1] doubleValue])<.5 &&
            fabs(win.bounds.size.width-[outer[2] doubleValue])<.5)
            return x+[outer[3] doubleValue]-CGRectGetMidX(AMRect(parent,win));
    }
    return x;
}
static void AMResetTabPositions(void) {
    for (UIView *v in AMMovedTabs.allObjects) {
        NSArray *saved=objc_getAssociatedObject(v,&AMTabPlacement);
        if (saved && fabs(v.center.x-[saved[1] doubleValue])<.5)
            v.center=CGPointMake([saved[0] doubleValue],v.center.y);
        objc_setAssociatedObject(v,&AMTabPlacement,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [AMMovedTabs removeAllObjects];
}
static void AMDistributeTabs(NSArray<UIView *> *items, UIWindow *win) {
    CGFloat w=win.bounds.size.width;
    if (w<=0) return;
    CGFloat left=w,right=0;
    for (UIView *v in items) {
        CGFloat x=AMTabOriginalX(v,win);
        left=MIN(left,x); right=MAX(right,x);
    }
    if (left<0 || left>w*.19 || right<w*.81 || right>w) return;
    NSUInteger visibleCount=5-[AMExtraEnabled countOfIndexesInRange:NSMakeRange(301,3)];
    for (UIView *v in items) {
        CGFloat x=AMTabOriginalX(v,win);
        NSInteger k=lround((x-left)*4/(right-left));
        if (k<0 || k>4 || (k>0 && k<4 && [AMExtraEnabled containsIndex:300+k])) continue;
        if (fabs(x-(left+k*(right-left)/4))>w*.05) continue;
        BOOL nested=NO;
        for (UIView *p=v.superview;p && p!=win;p=p.superview)
            if ([items containsObject:p]) { nested=YES; break; }
        if (nested || v.superview.bounds.size.width<w*.65) continue;
        NSUInteger slot=k ? (NSUInteger)k-[AMExtraEnabled countOfIndexesInRange:NSMakeRange(301,k-1)] : 0;
        CGFloat pitch=(right-left)/4;
        CGFloat target=left-pitch*.5+pitch*5*(slot+.5)/visibleCount;
        CGPoint center=[v.superview convertPoint:v.center toView:win];
        if (fabs(center.x-target)<.5) continue;
        CGPoint dest=[v.superview convertPoint:CGPointMake(target,center.y) fromView:win];
        CGFloat old=[v.superview convertPoint:CGPointMake(x,center.y) fromView:win].x;
        objc_setAssociatedObject(v,&AMTabPlacement,@[@(old),@(dest.x),@(w),@(x)],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!AMMovedTabs) AMMovedTabs=[NSHashTable weakObjectsHashTable];
        [AMMovedTabs addObject:v];
        v.center=CGPointMake(dest.x,v.center.y);
    }
}
static void AMLiveBar(UIView *bar) {
    UIWindow *win=bar.window;
    if (!win) return;
    AMLiveTrack(bar);
    if (AMCompactState(bar).updating) return;
    if (AMAICompactHooks && (AMCompactState(bar) || [AMExtraEnabled intersectsIndexesInRange:NSMakeRange(301,3)])) {
        AMSyncCompactTab(bar,win);
        if (AMCompactActive(bar) || AMCompactState(bar).updating) return;
    }
    if (![AMExtraEnabled intersectsIndexesInRange:NSMakeRange(301,3)]) return;
    CGFloat w=win.bounds.size.width;
    NSMutableArray<UIView *> *nodes=[NSMutableArray arrayWithObject:bar];
    NSMutableArray<UIView *> *tabs=[NSMutableArray array];
    NSMutableArray<UIView *> *system=[NSMutableArray array];
    for (NSUInteger i=0;i<nodes.count && i<96;i++) {
        UIView *v=nodes[i];
        NSString *cls=NSStringFromClass(v.class);
        if (AMExtraItem(v) || [cls isEqualToString:@"UITabBarButton"] || [cls isEqualToString:@"_UITabBarButton"]) {
            CGRect f=AMRect(v,win);
            if (f.size.width>=w*.10 && f.size.width<=w*.32 && f.size.height>=28 &&
                f.size.height<=120 && CGRectGetMidY(f)>win.bounds.size.height-145)
                [(AMExtraItem(v)?tabs:system) addObject:v];
        }
        if (v.subviews.count<=24) [nodes addObjectsFromArray:v.subviews];
    }
    // A split native/system row can have fewer than five items in either layer.
    NSMutableIndexSet *slots=[NSMutableIndexSet indexSet];
    NSArray<UIView *> *both=[tabs arrayByAddingObjectsFromArray:system];
    for (UIView *item in both) {
        CGFloat x=AMTabOriginalX(item,win)/MAX(w,1);
        if (x>0 && x<1 && fabs(x*5-floor(x*5)-.5)<.32)
            [slots addIndex:(NSUInteger)(x*5)];
    }
    if (slots.count==5) {
        AMDistributeTabs(both,win);
        for (UIView *item in both) {
            CGFloat x=AMTabOriginalX(item,win)/MAX(w,1);
            if (x>=.2 && x<.8 && fabs(x*5-floor(x*5)-.5)<.32)
                AMNativeSet(item,[AMExtraEnabled containsIndex:300+(NSUInteger)(x*5)]);
        }
        return;
    }
    for (NSArray<UIView *> *group in @[tabs,system]) {
        if (group.count!=5) continue;
        NSArray<UIView *> *sorted=[group sortedArrayUsingComparator:^NSComparisonResult(UIView *a,UIView *b){
            return [@(AMTabOriginalX(a,win)) compare:@(AMTabOriginalX(b,win))];
        }];
        BOOL valid=YES;
        for (NSUInteger k=0;k<5;k++)
            if (fabs(AMTabOriginalX(sorted[k],win)-w*(k+.5)/5)>w*.093) valid=NO;
        if (valid) AMDistributeTabs(sorted,win);
        if (valid) for (NSUInteger k=1;k<=3;k++) AMNativeSet(sorted[k],[AMExtraEnabled containsIndex:300+k]);
    }
}
static void AMLiveOrb(UIView *widget) {
    if (!widget.window) return;
    AMLiveTrack(widget);
    AMNativeSet(widget,[AMExtraEnabled containsIndex:300] && AMConfirmedRankOrb(widget,widget.window));
}
static void AMExtraQueue(UIWindow *win);
static char AMFeedLastText;
static BOOL AMFeedBadge(NSString *text) {
    if (!text.length || text.length>16 || ![text containsString:@"广"]) return NO;
    text=[[text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsJoinedByString:@""];
    return [text isEqualToString:@"广告"] || [text isEqualToString:@"赞助推广"] || [text isEqualToString:@"付费推广"] || [text isEqualToString:@"商业推广"] ||
           [text isEqualToString:@"赞助广告"] || [text isEqualToString:@"广告推广"];
}
static void AMFeedInspect(UIView *card) {
    if (!card.window || !AMLiveAds) return;
    BOOL found=NO, blocked=NO;
    NSMutableArray<UIView *> *nodes=[NSMutableArray arrayWithObject:card];
    for (NSUInteger i=0;i<nodes.count && i<128;i++) {
        UIView *v=nodes[i];
        if (v!=card && (v.hidden || v.alpha<0.01)) continue;
        if (v!=card && [v isKindOfClass:UIScrollView.class]) continue;
        if ([v isKindOfClass:UITextField.class] || [v isKindOfClass:UITextView.class] ||
            [v isKindOfClass:AMInlineSettingsRow.class]) { blocked=YES; break; }
        if ([v isKindOfClass:UILabel.class] || AMExtraAJX(v)) {
            NSString *t=AMRowString(v);
            if (AMFeedBadge(t)) found=YES;
            if (t.length && t.length<=80 && AMFocusedProtected(t)) { blocked=YES; break; }
        }
        if (nodes.count+v.subviews.count>128) { blocked=YES; break; }
        [nodes addObjectsFromArray:v.subviews];
    }
    if (![AMNativeHidden containsObject:card])
        AMLiveSet(card,found && !blocked);
}
static void AMFeedQueue(UIView *card) {
    if (!AMLiveAds || !card.window || objc_getAssociatedObject(card,&AMLivePending) ||
        [AMNativeHidden containsObject:card]) return;
    CGSize z=card.bounds.size;
    CGFloat w=card.window.bounds.size.width;
    if (z.width<w*.30 || z.width>w+2 || z.height<58 || z.height>560) {
        AMLiveSet(card,NO); return;
    }
    if (!AMFeedCards) AMFeedCards=[NSHashTable weakObjectsHashTable];
    [AMFeedCards addObject:card];
    objc_setAssociatedObject(card,&AMLivePending,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakCard=card;
    dispatch_async(dispatch_get_main_queue(),^{
        UIView *v=weakCard;
        if (!v) return;
        objc_setAssociatedObject(v,&AMLivePending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!v.window || !AMLiveAds) return;
        for (UIScrollView *list in AMSettingsLists.allObjects)
            if ([v isDescendantOfView:list]) { AMLiveSet(v,NO); return; }
        AMFeedInspect(v);
    });
}
static void AMFeedFirstLayout(UIView *card) {
    if (!card.window || CGRectIsEmpty(card.bounds)) return;
    NSNumber *stamp=objc_getAssociatedObject(card,&AMFeedChecked);
    CFAbsoluteTime now=CFAbsoluteTimeGetCurrent();
    if (stamp && now-stamp.doubleValue<0.35) return;
    NSNumber *ticket=@(now);
    objc_setAssociatedObject(card,&AMFeedChecked,ticket,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    AMFeedQueue(card);
    if (stamp) return;
    __weak UIView *weakCard=card;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        UIView *v=weakCard;
        if (v && objc_getAssociatedObject(v,&AMFeedChecked)==ticket) AMFeedQueue(v);
    });
}
static void AMFeedLabelLayout(UIView *label) {
    if (!label.window || (!AMLiveAds && !AMExtraEnabled.count)) return;
    NSString *value=AMRowString(label);
    BOOL badge=AMFeedBadge(value);
    if (!badge && AMExtraEnabled.count && value.length && value.length<90 &&
        ![value isEqual:objc_getAssociatedObject(label,&AMFeedLastText)]) {
        objc_setAssociatedObject(label,&AMFeedLastText,value,OBJC_ASSOCIATION_COPY_NONATOMIC);
        for (NSString *key in @[@"年度出行报告",@"全景地图",@"抢先用",@"猜你喜欢",@"编辑资料",@"待评价",@"里程活动",@"签到得里程",@"限时秒杀",@"里程抽奖",@"赠送好友",@"你要去哪",@"帮人叫车",@"达人任务",@"天天领现金",@"活动专区",@"出行优惠套餐"]) {
            if ([value containsString:key]) { AMExtraQueue(label.window); break; }
        }
    }
    if (!AMLiveAds) return;
    if (!badge && AMLiveHidden.count<=AMNativeHidden.count) return;
    UIView *child=label;
    for (NSUInteger i=0;i<20 && child.superview;i++) {
        UIView *parent=child.superview;
        if ([AMLiveHidden containsObject:child] && ![AMNativeHidden containsObject:child]) { AMFeedQueue(child); return; }
        if ([parent isKindOfClass:UICollectionViewCell.class]) {
            if (badge) AMFeedQueue(((UICollectionViewCell *)parent).contentView); return;
        }
        if ([parent isKindOfClass:UITableViewCell.class]) {
            if (badge) AMFeedQueue(((UITableViewCell *)parent).contentView); return;
        }
        // Inner AJX masonry tiles need not have a native reusable cell.
        if (badge && AMExtraAJX(child) && ![child isKindOfClass:UIScrollView.class]) {
            CGFloat w=label.window.bounds.size.width;
            CGSize z=child.bounds.size;
            if (z.width>=w*.31 && z.width<=w*.56 && z.height>=88 && z.height<=560 &&
                (parent.bounds.size.width>z.width*1.35 || parent.bounds.size.height>z.height+48)) {
                AMFeedQueue(child); return;
            }
        }
        if ([parent isKindOfClass:UIScrollView.class]) {
            if (AMExtraAJX(child) && badge && child.bounds.size.width>=label.window.bounds.size.width*.30 && child.bounds.size.height>=58 && child.bounds.size.height<=560) { AMFeedQueue(child); return; }
            if (badge && parent.bounds.size.height<400) { child=parent; continue; }
            return;
        }
        child=parent;
    }
}

static char AMLayoutParentKey;
static id AMLayoutParentIdentity(UIView *parent) {
    if (!parent) return nil;
    id token=objc_getAssociatedObject(parent,&AMLayoutParentKey);
    if (!token) {
        token=[NSObject new];
        objc_setAssociatedObject(parent,&AMLayoutParentKey,token,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return token;
}
static BOOL AMExtraOwned(NSMapTable *state,UIView *v) {
    return [[(NSArray *)[state objectForKey:v] firstObject] boolValue];
}
// Promote only wrappers that fit the same card, never a screen or a list.
static UIView *AMExtraShell(UIView *v, CGFloat limit) {
    for (NSUInteger i=0;i<4;i++) {
        UIView *p=v.superview;
        if (!AMExtraAJX(p) || [p isKindOfClass:UIScrollView.class] ||
            p.bounds.size.height>limit || p.bounds.size.height<v.bounds.size.height-1 ||
            p.bounds.size.width>v.bounds.size.width+42 || p.bounds.size.width<v.bounds.size.width-1) break;
        BOOL other=NO;
        for (UIView *b in p.subviews) {
            if (b==v || b.hidden || b.bounds.size.height<6 || b.bounds.size.width<6) continue;
            if (!CGRectIntersectsRect(b.frame,v.frame)) { other=YES; break; }
        }
        if (other) break;
        v=p;
    }
    return v;
}
static char AMProfileFeedContext, AMProfileGridOwner;
static BOOL AMProfileFeedHeader(UIView *header, NSDictionary *labels) {
    for (UIView *host=header.superview;host && host!=header.window;host=host.superview) {
        if (![host isKindOfClass:UIScrollView.class] && !AMExtraAJX(host)) continue;
        NSHashTable *known=objc_getAssociatedObject(host,&AMProfileFeedContext);
        if ([known containsObject:header]) return YES;
        for (NSString *key in @[@"编辑资料",@"年度出行报告",@"达人任务",@"钱包卡券",@"待评价",@"全景地图推广"]) {
            for (UIView *anchor in labels[key]) {
                if (anchor.window!=header.window || ![anchor isDescendantOfView:host]) continue;
                if (CGRectGetMidY(AMRect(anchor,header.window))>=CGRectGetMidY(AMRect(header,header.window))) continue;
                if (!known) {
                    known=[NSHashTable weakObjectsHashTable];
                    objc_setAssociatedObject(host,&AMProfileFeedContext,known,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                [known addObject:header];
                return YES;
            }
        }
    }
    return NO;
}
static void AMExtraApply(UIWindow *win,NSArray<UIView *> *nodes,
                         NSDictionary<NSString *,NSMutableArray<UIView *> *> *labels,
                         NSMapTable<UIView *,NSArray *> *state) {
    CGFloat w=win.bounds.size.width, h=win.bounds.size.height;
    NSMutableSet<UIView *> *hide=[NSMutableSet set];
    if ([AMExtraEnabled containsIndex:616]) {
        for (UIView *v in state.keyEnumerator) {
            id parent=objc_getAssociatedObject(v,&AMProfileGridOwner);
            if (!parent || !AMExtraOwned(state,v)) continue;
            if (v.window==win && parent==AMLayoutParentIdentity(v.superview) &&
                ([NSStringFromClass(v.class) containsString:@"Waterfall"] ||
                 ([v isKindOfClass:UICollectionView.class] && ((UICollectionView *)v).numberOfSections==1)))
                [hide addObject:v];
            else objc_setAssociatedObject(v,&AMProfileGridOwner,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    // Match individual tab branches even with custom wrappers or four tabs.
    if ([AMExtraEnabled intersectsIndexesInRange:NSMakeRange(301,3)]) {
        NSArray<NSString *> *names=@[@"首页",@"探索",@"长按说话",@"打车",@"我的"];
        for (NSUInteger k=1;k<=3;k++) {
            if (![AMExtraEnabled containsIndex:300+k]) continue;
            for (UIView *leaf in labels[names[k]]) {
                CGRect r=AMRect(leaf,win);
                if (leaf.window!=win || CGRectGetMidY(r)<h-128 || CGRectGetMidY(r)>h ||
                    fabs(CGRectGetMidX(r)/MAX(w,1)-(k+.5)/5)>.16) continue;
                UIView *branch=nil;
                for (UIView *p=leaf;p && p!=win;p=p.superview) {
                    CGSize z=p.bounds.size;
                    if (z.height>145 || [p isKindOfClass:UIScrollView.class]) break;
                    if (z.width>=w*.075 && z.width<=w*.32 && z.height>=30 && z.height<=105)
                        branch=p;
                    NSString *cls=NSStringFromClass(p.class);
                    if (AMExtraItem(p) || [cls hasSuffix:@"TabBarButton"]) {
                        if (z.width<=w*.34 && z.height<=110) AMNativeSet(p,YES);
                        break;
                    }
                    if (!branch || z.width<w*.65 || z.height<34) continue;
                    BOOL paired=NO;
                    for (NSString *name in @[@"首页",@"我的"]) {
                        for (UIView *anchor in labels[name]) {
                            if ([anchor isDescendantOfView:p] && ![anchor isDescendantOfView:branch] &&
                                fabs(CGRectGetMidY(AMRect(anchor,win))-CGRectGetMidY(r))<32) paired=YES;
                        }
                    }
                    if (paired || [cls containsString:@"TabBar"]) AMNativeSet(branch,YES);
                    break;
                }
            }
        }
    }
    BOOL ride=labels[@"会员专属里程活动"] || labels[@"打车轮播推广"] || labels[@"你要去哪儿"] || labels[@"高德打车"] || (labels[@"顺风车"] && labels[@"企业用车"]) ||
              (labels[@"帮人叫车"] && labels[@"接送机"]);
    BOOL mine=labels[@"全景地图推广"] || (labels[@"待评价"] && (labels[@"钱包卡券"] || labels[@"借钱"])) ||
              labels[@"编辑资料"] || labels[@"年度出行报告"] || (labels[@"达人任务"] && labels[@"足迹"]);
    for (UIView *p in nodes) {
        if (p.window!=win || (p.hidden && !AMExtraOwned(state,p))) continue;
        CGSize z=p.bounds.size;
        if (ride && [AMExtraEnabled containsIndex:507] && AMExtraAJX(p) &&
            fabs(z.width-w+16)<5 && fabs(z.height-102)<5) {
            for (UIView *member in labels[@"会员卡片"]) {
                if (member.window!=win) continue;
                CGRect box=[member convertRect:member.bounds toView:p];
                if (box.origin.y>z.height && box.origin.y<z.height+138 &&
                    [member isDescendantOfView:p.superview]) {
                    [hide addObject:AMExtraShell(p,128)]; break;
                }
            }
        }
        if (!ride || !AMExtraAJX(p) || z.width<32 || z.width>48 || z.height<110 || z.height>136) continue;
        CGRect r=[p convertRect:p.bounds toView:win];
        if (fabs(CGRectGetMidX(r)-(w-25))<6 && fabs(r.origin.y-win.safeAreaInsets.top-8)<18 &&
            [AMExtraEnabled containsIndexesInRange:NSMakeRange(409,3)]) [hide addObject:p];
    }
    for (NSUInteger tag=AMExtraEnabled.firstIndex;tag!=NSNotFound;tag=[AMExtraEnabled indexGreaterThanIndex:tag]) {
        NSString *title=AMExtraGroups()[tag/100-3][tag%100+1];
        if (tag==616) {
            for (UIView *header in labels[title]) {
                if (header.window!=win || (!AMProfileFeedHeader(header,labels) && !mine)) continue;
                UIView *row=nil;
                for (UIView *p=header;p && p!=win;p=p.superview) {
                    if ([p isKindOfClass:UIScrollView.class] || p.bounds.size.height>90) break;
                    if (AMExtraAJX(p) && p.bounds.size.width>w*.72) row=p;
                }
                if (!row) continue;
                UIView *group=row.superview;
                if ([group isKindOfClass:UICollectionView.class]) {
                    // Never hide a mixed profile list containing the account header.
                    UICollectionView *grid=(UICollectionView *)group;
                    if (grid.numberOfSections==1 && grid.bounds.size.width>w*.76 &&
                        grid.bounds.size.height>110 && row.frame.origin.y<32 &&
                        row.frame.origin.y>=0 && grid.bounds.size.height<h*.85) {
                        objc_setAssociatedObject(grid,&AMProfileGridOwner,AMLayoutParentIdentity(grid.superview),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        [hide addObject:grid];
                    }
                    continue;
                }
                if (!AMExtraAJX(group) || [group isKindOfClass:UIScrollView.class]) continue;
                // AJX may render two columns directly, without a UICollectionView.
                BOOL leftColumn=NO,rightColumn=NO,onlyTiles=YES;
                if (row.frame.origin.y>=0 && row.frame.origin.y<28 && group.subviews.count<=80) {
                    for (UIView *tile in group.subviews) {
                        if (tile==row || tile.bounds.size.height<6) continue;
                        CGFloat tw=tile.bounds.size.width;
                        if (!AMExtraAJX(tile) || tw<w*.32 || tw>w*.53 ||
                            tile.frame.origin.y<CGRectGetMaxY(row.frame)-2 ||
                            tile.bounds.size.height<70 || [tile isKindOfClass:AMInlineSettingsRow.class]) {
                            onlyTiles=NO; break;
                        }
                        if (CGRectGetMidX(tile.frame)<group.bounds.size.width*.45) leftColumn=YES;
                        if (CGRectGetMidX(tile.frame)>group.bounds.size.width*.55) rightColumn=YES;
                    }
                    if (onlyTiles && leftColumn && rightColumn) { [hide addObject:group]; continue; }
                }
                CGFloat bottom=CGRectGetMaxY(row.frame);
                for (UIView *item in group.subviews) {
                    if (item==row || fabs(CGRectGetMinY(item.frame)-bottom)>32 ||
                        item.bounds.size.width<w*.76 || item.bounds.size.height<100) continue;
                    if (![item isKindOfClass:UICollectionView.class] &&
                        ![NSStringFromClass(item.class) containsString:@"Waterfall"]) continue;
                    objc_setAssociatedObject(item,&AMProfileGridOwner,AMLayoutParentIdentity(group),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [hide addObject:item]; [hide addObject:row];
                }
                // Dedicated feed wrapper with its title first and grid below.
                if (row.frame.origin.y>=0 && row.frame.origin.y<24 && group.bounds.size.height>160 &&
                    group.subviews.count>=2 && group.subviews.count<=4) {
                    BOOL grid=NO, safe=YES;
                    for (UIView *item in group.subviews) {
                        if (item==row || item.bounds.size.height<6) continue;
                        if (item.frame.origin.y<bottom-2 || item.bounds.size.width<w*.76 ||
                            (!AMExtraAJX(item) && ![item isKindOfClass:UICollectionView.class])) safe=NO;
                        if (item.bounds.size.height>=100) grid=YES;
                    }
                    if (safe && grid) [hide addObject:group];
                }
            }
            continue;
        }
        if (tag>=400 && tag<600 && !ride) continue;
        if (tag>=600 && !mine) continue;
        if ((tag==602 || tag==603) && labels[@"设置"].count && labels[@"足迹设置"].count) continue;
        if ((tag>=409 && tag<=411) || (tag>=612 && tag<=613)) {
            BOOL side=tag<600;
            for (UIView *v in nodes) {
                if (v.window!=win || !AMExtraAJX(v) || (v.hidden && !AMExtraOwned(state,v)) || v.bounds.size.width>50 || v.bounds.size.width<30) continue;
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
        NSArray *matches=labels[title];
        if (tag==611) matches=[(matches ?: @[]) arrayByAddingObjectsFromArray:labels[@"高德超划算"] ?: @[]];
        for (UIView *leaf in matches) {
            if (leaf.window!=win) continue;
            CGFloat minW=0,maxW=w+2,minH=0,maxH=0;
            NSArray *anchors=nil;
            if (tag==300) { minW=34; maxW=78; minH=34; maxH=88; }
            else if (tag<400) { minW=w*.13; maxW=w*.27; minH=44; maxH=82; anchors=@[@"首页",@"我的",@"探索",@"打车"]; }
            else if (tag<402) { minW=w*.36; maxW=w*.52; minH=32; maxH=68; anchors=@[@"回家",@"上班"]; }
            else if (tag<409) { minW=w*.15; maxW=w*.29; minH=55; maxH=96; anchors=@[@"顺风车",@"秒送",@"企业用车",@"助老打车",@"福利中心",@"包时用车"]; }
            else if (tag==412) { minW=120; maxW=w*.55; minH=32; maxH=52; }
            else if (tag==614) { minW=72; maxW=w*.30; minH=65; maxH=95; }
            else if (tag==504 || tag==505) { minW=w*.35; maxW=w*.52; minH=125; maxH=205; }
            else if (tag==602 || tag==603) { minW=w*.28; maxW=w*.52; minH=37; maxH=56; anchors=@[@"语音包",@"车标"]; }
            else if (tag>=604 && tag<=608) { minW=w*.15; maxW=w*.24; minH=45; maxH=85; anchors=@[@"订单",@"收藏",@"待评价",@"钱包卡券",@"借钱"]; }
            else {
                minW=w*.8;
                switch (tag) {
                    case 500: minH=180; maxH=380; break;
                    case 501: minH=165; maxH=230; break;
                    case 502: minH=100; maxH=150; break;
                    case 503: minH=130; maxH=480; break;
                    case 506: minH=56; maxH=92; break;
                    case 507: minH=48; maxH=175; break;
                    case 600: minH=92; maxH=170; break;
                    case 601: minH=92; maxH=125; break;
                    case 609: minH=48; maxH=174; break;
                    case 610: minH=82; maxH=160; break;
                    case 611: minH=70; maxH=118; break;
                    case 615: minH=44; maxH=210; break;
                    default: continue;
                }
            }
            for (UIView *v=leaf;v && v!=win;v=v.superview) {
                CGSize z=v.bounds.size;
                if (z.height>maxH+1 || z.width>maxW+1) {
                    if ((tag==611 || tag==507 || tag==609 || tag==615) && z.height<=maxH+1) continue;
                    break;
                }
                if (z.width<minW || z.height<minH || (!AMExtraAJX(v) && !((tag==611 || tag==507 || tag==609 || tag==615) && [v isKindOfClass:UIScrollView.class] && ((UIScrollView *)v).contentSize.height<=z.height+2)) || (v.hidden && !AMExtraOwned(state,v))) continue;
                CGRect f=[v convertRect:v.bounds toView:win];
                if ((tag==602 || tag==603) && v.superview.bounds.size.width>w*.57) continue;
                if (tag==300 && (f.origin.x<w*.72 || f.origin.y>h*.52)) continue;
                if (tag>300 && tag<400) {
                    if (CGRectGetMaxY(f)<h-105) continue;
                    BOOL nativeTab=NO;
                    for (UIView *ancestor=v;ancestor && ancestor!=win;ancestor=ancestor.superview)
                        if (AMExtraItem(ancestor)) { nativeTab=YES; break; }
                    if (nativeTab) continue;
                }
                if (tag==412 && (f.origin.x>22 || f.origin.y<h*.19 || f.origin.y>h*.78)) continue;
                if (anchors) {
                    BOOL paired=NO;
                    for (NSString *other in anchors) {
                        if ([title isEqualToString:other]) continue;
                        for (UIView *b in labels[other])
                            if ([b isDescendantOfView:v.superview] && ![b isDescendantOfView:v]) paired=YES;
                    }
                    if (!paired) continue;
                }
                if (tag==615 || tag==412 || tag==502 || tag==506 || tag==507 || tag==600 || tag==601 || (tag>=609 && tag<=611))
                    v=AMExtraShell(v,maxH+16);
                [hide addObject:v];
                break;
            }
        }
    }
    // Collapse complete rows including their dividers and page dots.
    for (NSUInteger level=0;level<3;level++) {
        BOOL added=NO;
        for (UIView *v in hide.allObjects) {
            UIView *p=v.superview;
            if (!AMExtraAJX(p) || [hide containsObject:p] || [p isKindOfClass:UIScrollView.class] ||
                p.bounds.size.width<w*.76 || p.bounds.size.height>205 || p.subviews.count>16 ||
                (p.hidden && !AMExtraOwned(state,p))) continue;
            CGFloat covered=0;
            BOOL keep=NO;
            for (UIView *b in p.subviews) {
                if ([hide containsObject:b]) { covered+=b.bounds.size.width; continue; }
                if ((b.hidden && !AMExtraOwned(state,b)) || b.alpha<0.01 || b.bounds.size.height<9 || b.bounds.size.width<5) continue;
                keep=YES; break;
            }
            if (!keep && covered>=p.bounds.size.width*.66) { [hide addObject:p]; added=YES; }
        }
        if (!added) break;
    }
    // Exclude settings lists and their wrappers from unrelated page rules.
    if (hide.count) for (UIScrollView *list in AMSettingsLists.allObjects) {
        if (list.window!=win) continue;
        for (UIView *v in hide.allObjects)
            if ([v isDescendantOfView:list] || [list isDescendantOfView:v]) [hide removeObject:v];
    }
    BOOL changed=NO;
    for (UIView *v in state.keyEnumerator) {
        NSArray *saved=[state objectForKey:v];
        if (AMExtraOwned(state,v) && ![hide containsObject:v]) { changed=YES; break; }
        if (saved.count==5 && (saved[3]!=AMLayoutParentIdentity(v.superview) ||
            !CGSizeEqualToSize([saved[4] CGSizeValue],v.superview.bounds.size) ||
            (!CGRectEqualToRect(v.frame,[saved[1] CGRectValue]) &&
             !CGRectEqualToRect(v.frame,[saved[2] CGRectValue])))) { changed=YES; break; }
    }
    for (UIView *v in hide) if (!AMExtraOwned(state,v) || !v.hidden) { changed=YES; break; }
    if (!changed) {
        for (UIView *v in state.keyEnumerator) {
            NSArray *s=[state objectForKey:v];
            if (s.count==5 && CGRectEqualToRect(v.frame,[s[1] CGRectValue])) v.frame=[s[2] CGRectValue];
        }
        return;
    }
    for (UIView *v in state.keyEnumerator) {
        NSArray *s=[state objectForKey:v];
        if ([s[0] boolValue]) {
            if (![hide containsObject:v]) {
                objc_setAssociatedObject(v,&AMProfileGridOwner,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (![AMLiveHidden containsObject:v]) v.hidden=NO;
            }
        } else if (s.count==5 && s[3]==AMLayoutParentIdentity(v.superview) && CGRectEqualToRect(v.frame,[s[2] CGRectValue])) v.frame=[s[1] CGRectValue];
    }
    [state removeAllObjects];
    NSMutableSet<UIView *> *parents=[NSMutableSet set];
    for (UIView *v in hide) {
        if (!v.superview || v.window!=win) continue;
        [state setObject:@[@YES] forKey:v];
        if (!v.hidden) v.hidden=YES;
        [parents addObject:v.superview];
    }
    for (UIView *p in parents) {
        if (!AMExtraAJX(p) || p.hidden || [p isKindOfClass:UIScrollView.class] ||
            [p isKindOfClass:UIStackView.class]) continue;
        NSMutableArray<UIView *> *items=[NSMutableArray array];
        BOOL vertical=YES, horizontal=YES;
        for (UIView *v in p.subviews) {
            if ((v.hidden && ![hide containsObject:v]) || CGRectIsEmpty(v.frame)) continue;
            if (v.bounds.size.height<8 && !v.userInteractionEnabled) continue;
            if ((!AMExtraAJX(v) && ![v isKindOfClass:UIScrollView.class]) || !CGAffineTransformIsIdentity(v.transform)) { vertical=horizontal=NO; break; }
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
            [state setObject:@[@NO,[NSValue valueWithCGRect:v.frame],[NSValue valueWithCGRect:f],AMLayoutParentIdentity(p),[NSValue valueWithCGSize:p.bounds.size]] forKey:v];
            v.frame=f;
        }
    }
}

static void AMExtraQueue(UIWindow *win);
static void AMExtraSlice(UIWindow *win,NSMutableArray<UIView *> *nodes,NSUInteger start,
                         NSMutableDictionary<NSString *,NSMutableArray<UIView *> *> *labels,
                         NSMutableArray<UIView *> *candidates, NSUInteger generation) {
    if (generation!=AMVisibilityGeneration) {
        objc_setAssociatedObject(win,&AMExtraPending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        AMExtraQueue(win);
        return;
    }
    NSMapTable<UIView *,NSArray *> *state=objc_getAssociatedObject(win,&AMExtraState);
    if (!state) {
        state=[NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(win,&AMExtraState,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL busy=[NSRunLoop.mainRunLoop.currentMode isEqualToString:UITrackingRunLoopMode];
    NSUInteger i=start;
    CFAbsoluteTime deadline=CFAbsoluteTimeGetCurrent()+0.0015;
    if (!AMExtraEnabled.count && !AMLiveAds) { [nodes removeAllObjects]; [labels removeAllObjects]; [candidates removeAllObjects]; }
    if ((AMExtraEnabled.count || AMLiveAds) && (win.hidden || win.bounds.size.width>win.bounds.size.height)) {
        objc_setAssociatedObject(win,&AMExtraPending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    while (!busy && i<nodes.count && i<start+300 && CFAbsoluteTimeGetCurrent()<deadline) {
        UIView *v=nodes[i++];
        if ((v.hidden && !AMExtraOwned(state,v)) || v.alpha<0.01 || [v isKindOfClass:AMInlineSettingsRow.class] ||
            (v!=win && v.window!=win)) continue;
        if ([v isKindOfClass:UITableView.class]) {
            if (AMLiveAds && ![AMSettingsLists containsObject:(UIScrollView *)v] &&
                ![(id)((UITableView *)v).dataSource isKindOfClass:AMFocusedPanel.class])
                for (UITableViewCell *cell in ((UITableView *)v).visibleCells) AMFeedFirstLayout(cell.contentView);
            continue;
        }
        if (AMLiveAds && [v isKindOfClass:UICollectionViewCell.class])
            AMFeedFirstLayout(((UICollectionViewCell *)v).contentView);
        if (AMLiveAds && v.bounds.size.width>=win.bounds.size.width*.31 &&
            v.bounds.size.width<=win.bounds.size.width*.56 && v.bounds.size.height>=88 &&
            v.bounds.size.height<=560 && v.superview.bounds.size.width>v.bounds.size.width*1.35 &&
            AMExtraAJX(v) && ![v isKindOfClass:UIScrollView.class]) AMFeedFirstLayout(v);
        if ([v isKindOfClass:UIScrollView.class] && ((UIScrollView *)v).decelerating && v.window==win) {
            busy=YES; i--; break;
        }
        if ([NSStringFromClass(v.class) isEqualToString:@"WINTabBar"]) AMLiveBar(v);
        [nodes addObjectsFromArray:v.subviews];
        CGSize size=v.bounds.size;
        if ((size.width>=29 && size.width<=54 && size.height>=29 && size.height<=152) ||
            (size.width>win.bounds.size.width*.73 && size.height>=45 && size.height<=107 && (v.subviews.count>=5 || size.height>=97)))
            [candidates addObject:v];
        BOOL tabControl=([v isKindOfClass:UIControl.class] || AMExtraItem(v)) && v.bounds.size.height<=100 && CGRectGetMidY(AMRect(v,win))>win.bounds.size.height-130;
        if (!AMExtraAJX(v) && ![v isKindOfClass:UILabel.class] && ![v isKindOfClass:UIButton.class] && !tabControl) continue;
        if (v.bounds.size.height>210 || (!tabControl && ![v isKindOfClass:UIButton.class] && v.subviews.count && ![v isKindOfClass:UILabel.class] &&
            ![NSStringFromClass(v.class) containsString:@"Label"])) continue;
        NSString *t=AMRowString(v);
        if (!t.length && [v isKindOfClass:UIButton.class]) t=((UIButton *)v).currentTitle;
        if (!t.length || t.length>96) continue;
        if (AMLiveAds && t.length<=16 && [t containsString:@"广"] && AMFeedBadge(t)) AMFeedLabelLayout(v);
        if ([t containsString:@"猜你喜欢"] && t.length<=12) t=@"猜你喜欢";
        if (t.length<=18 && [AMExtraEnabled containsIndex:302] &&
            ([t containsString:@"长按说话"] || [t isEqualToString:@"AI"] || [t isEqualToString:@"Ai"]))
            t=@"长按说话";
        if ([t containsString:@"你要去哪"]) t=@"你要去哪儿";
        if ([t containsString:@"年度出行报告"]) t=@"年度出行报告";
        if ([t containsString:@"编辑资料"]) t=@"编辑资料";
        if ([t isEqualToString:@"AI长按说话"] || [t isEqualToString:@"按住说话"] || [t isEqualToString:@"长按对话"] || [t isEqualToString:@"AI\n长按说话"]) t=@"长按说话";
        if ([t hasPrefix:@"扫街榜"] || [t hasPrefix:@"高德扫街榜"]) t=@"扫街榜";
        if ([t containsString:@"全景地图"] || [t isEqualToString:@"抢先用"] || [t containsString:@"沉浸体验噜"]) t=@"全景地图推广";
        if ([t hasPrefix:@"出行无忧"] || [t containsString:@"异地特权生效"]) t=@"出行无忧横幅";
        if ([t hasPrefix:@"包车游"] || [t hasPrefix:@"双旦超划算"] || [t hasPrefix:@"国际接送机"] ||
            [t containsString:@"出行预备"] || [t containsString:@"出行预告"] || [t containsString:@"赠送好友"]) t=@"打车轮播推广";
        if ([t containsString:@"建议后排落座"] || [t isEqualToString:@"实名认证"]) t=@"地图左下提示条";
        if ([t hasPrefix:@"跟着"] && [t containsString:@"出发"]) t=@"个性化卡片";
        if ([t containsString:@"每日签到得里程"] || [t containsString:@"会员专属里程活动"]) t=@"会员专属里程活动";
        if ([t isEqualToString:@"天天领现金"]) t=@"活动推荐栏";
        if ([t isEqualToString:@"VIP客服"] || [t isEqualToString:@"免取消费"]) t=@"会员卡片";
        if (!labels[t]) labels[t]=[NSMutableArray array];
        [labels[t] addObject:v];
    }
    if (busy || i<nodes.count) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(busy?110:12)*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            AMExtraSlice(win,nodes,i,labels,candidates,generation);
        });
        return;
    }
    [UIView performWithoutAnimation:^{ AMExtraApply(win,candidates,labels,state); }];
    objc_setAssociatedObject(win,&AMExtraPending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (objc_getAssociatedObject(win,&AMExtraDirty)) AMExtraQueue(win);
}
static void AMExtraQueue(UIWindow *win) {
    if (!win) return;
    if (objc_getAssociatedObject(win,&AMExtraPending)) {
        objc_setAssociatedObject(win,&AMExtraDirty,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    objc_setAssociatedObject(win,&AMExtraPending,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIWindow *weakWin=win;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,140*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        UIWindow *current=weakWin;
        if (!current) return;
        objc_setAssociatedObject(current,&AMExtraDirty,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        AMExtraSlice(current,[NSMutableArray arrayWithObject:current],0,[NSMutableDictionary dictionary],[NSMutableArray array],AMVisibilityGeneration);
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
    BOOL tabsChanged=NO;
    for (NSUInteger tag=301;tag<=303;tag++)
        if ([AMExtraEnabled containsIndex:tag]!=[enabled containsIndex:tag]) tabsChanged=YES;
    BOOL rankChanged=[AMExtraEnabled containsIndex:300]!=[enabled containsIndex:300];
    if (tabsChanged) AMResetTabPositions();
    AMVisibilityGeneration++;
    AMExtraEnabled=enabled;
    BOOL wasLive=AMLiveAds;
    AMLiveAds=AMFocusedAds();
    if (AMLiveAds && !wasLive)
        for (UIView *card in AMFeedCards.allObjects) if (card.window) AMFeedQueue(card);
    for (UIView *v in AMLiveHidden.allObjects) {
        if ([AMNativeHidden containsObject:v]) {
            BOOL orb=[NSStringFromClass(v.class) isEqualToString:@"WINAJXCombinedWidgetView"];
            if (orb ? rankChanged : tabsChanged) AMNativeSet(v,NO);
        } else if (!AMLiveAds) AMLiveSet(v,NO);
    }
    for (UIView *host in AMLiveHosts.allObjects) {
        if ([NSStringFromClass(host.class) isEqualToString:@"WINTabBar"]) {
            if (tabsChanged) AMLiveBar(host);
        } else if (rankChanged) AMLiveOrb(host);
    }
    for (UIWindow *win in AMExtraWindows.allObjects) AMExtraQueue(win);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!AMLiveAds && !AMExtraEnabled.count) return;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *win in ((UIWindowScene *)scene).windows)
                if (win.isKeyWindow && ![AMExtraWindows containsObject:win]) AMExtraQueue(win);
        }
    });
}
static void AMExtraAttached(UIView *card) {
    UIWindow *win=card.window;
    if (!win || win.windowLevel!=UIWindowLevelNormal || [NSStringFromClass(win.class) hasPrefix:@"FLEX"]) return;
    if (!AMExtraWindows) AMExtraWindows=[NSHashTable weakObjectsHashTable];
    if (![AMExtraWindows containsObject:win]) [AMExtraWindows addObject:win];
    if (AMLiveAds && [AMLiveHidden containsObject:card] && ![AMNativeHidden containsObject:card]) AMFeedQueue(card);
    CGSize z=card.bounds.size;
    CGFloat width=win.bounds.size.width;
    if (AMLiveAds && z.width>=width*.31 && z.width<=width*.56 && z.height>=88 &&
        z.height<=560 && card.superview.bounds.size.width>z.width*1.35 && AMExtraAJX(card) &&
        ![card isKindOfClass:UIScrollView.class]) AMFeedFirstLayout(card);
    if (!AMExtraEnabled.count) return;
    // A feed tile is handled locally. Do not start a window pass for every reused tile.
    if (z.width>=width*.31 && z.width<=width*.56 && z.height>=88 && z.height<=560 &&
        card.superview.bounds.size.width>z.width*1.35 &&
        ![AMExtraEnabled intersectsIndexesInRange:NSMakeRange(400,300)]) return;
    if (!CGRectIsEmpty(card.bounds) && (z.width<30 || z.height<26)) return;
    if (objc_getAssociatedObject(win,&AMExtraPending)) {
        if (z.width>=win.bounds.size.width*.72 && z.height>=45)
            objc_setAssociatedObject(win,&AMExtraDirty,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    AMExtraQueue(win);
}
