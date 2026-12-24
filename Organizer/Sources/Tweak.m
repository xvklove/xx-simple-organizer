#import "JBOCore.h"
#import "JBOListController.h"
#import <objc/runtime.h>
#import "JBOLayout.h"
#import "JBOPlacement.h"
#import "JBOAnchor.h"
#import "JBOControls.h"
#import "JBOSettingsController.h"
#import <substrate.h>
#import <os/log.h>
#import <mach-o/dyld.h>
#import "LurosBootstrap.h"
#import <CoreImage/CoreImage.h>
#import <spawn.h>
#import <unistd.h>
#import <sys/wait.h>
#import <errno.h>
extern char **environ;

#ifndef LUROS_PACKAGE_ID
#define LUROS_PACKAGE_ID "com.xx.simpleorganizer"
#endif
#ifndef LUROS_BUILD_ID
#define LUROS_BUILD_ID "dev"
#endif

static os_log_t JBOLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create(LUROS_PACKAGE_ID, "tweak"); });
    return log;
}

static BOOL JBOHasActiveCategories(void) {
    JBOControls *controls=JBOControls.sharedControls;
    return controls.effectivePluginsEnabled || controls.effectiveApplicationsEnabled;
}

// Network header, with the account footer retained as fallback. No new rows.
@interface JBOEntryRow : UIView
@property(nonatomic, strong) UIControl *button;
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic) UIEdgeInsets entryInsets;
@property(nonatomic) JBOFit fit;
@property(nonatomic,weak) UITableView *sourceTable;
@property(nonatomic) CGFloat tableWidth;
@property(nonatomic, strong) UIImageView *iconView;
@property(nonatomic, strong) UITableViewCell *accessoryRow;
@property(nonatomic, strong) UIView *divider;
@property(nonatomic, strong) UIView *joinFill;
@property(nonatomic, strong) UIView *rightFill;
@property(nonatomic) BOOL joined;
@property(nonatomic) BOOL applications;
@property(nonatomic) BOOL firstRow;
@property(nonatomic) BOOL lastRow;
@property(nonatomic) BOOL flush;
- (instancetype)initWithTarget:(id)target applications:(BOOL)apps;
- (CGFloat)desiredHeightForWidth:(CGFloat)width;
- (JBOEntryLayout)entryLayoutForWidth:(CGFloat)width;
- (void)refreshFonts;
- (void)refreshAppearance;
@end
@implementation JBOEntryRow
- (instancetype)initWithTarget:(id)target applications:(BOOL)apps {
    if ((self=[super initWithFrame:CGRectMake(0,0,390,80)])) {
        self.applications=apps;
        self.backgroundColor=UIColor.clearColor;
        self.button=[UIControl new]; self.button.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
        self.button.layer.cornerRadius=10; self.button.layer.cornerCurve=kCACornerCurveContinuous;
        self.button.clipsToBounds=YES;
        [self.button addTarget:target action:NSSelectorFromString(apps ? @"jboOpenApplications" : @"jboOpenOrganizer") forControlEvents:UIControlEventTouchUpInside];
        [self.button addTarget:self action:@selector(pressBegan) forControlEvents:UIControlEventTouchDown|UIControlEventTouchDragEnter];
        [self.button addTarget:self action:@selector(pressEnded) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside|UIControlEventTouchCancel|UIControlEventTouchDragExit];
        self.button.isAccessibilityElement=YES; self.button.accessibilityLabel=@"插件归类";
        self.button.accessibilityHint=apps ? @"打开应用收藏、排序与名称图标管理" : @"打开插件收藏、排序与名称图标管理"; self.button.accessibilityTraits=UIAccessibilityTraitButton;
        self.titleLabel=[UILabel new]; self.titleLabel.text=@"插件归类";
        self.titleLabel.adjustsFontForContentSizeCategory=YES; self.titleLabel.numberOfLines=0;
        self.titleLabel.textColor=UIColor.labelColor; self.titleLabel.textAlignment=NSTextAlignmentNatural;
        self.iconView=[UIImageView new];
        self.iconView.tintColor=UIColor.systemIndigoColor;
        self.iconView.contentMode=UIViewContentModeScaleAspectFit; self.iconView.layer.cornerRadius=6.5;
        self.iconView.layer.cornerCurve=kCACornerCurveContinuous; self.iconView.clipsToBounds=YES;
        // Use UIKit's disclosure accessory, not a fitted SF Symbol.
        self.accessoryRow=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        self.accessoryRow.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        self.accessoryRow.backgroundConfiguration=[UIBackgroundConfiguration clearConfiguration];
        self.accessoryRow.backgroundColor=UIColor.clearColor;
        self.accessoryRow.insetsLayoutMarginsFromSafeArea=NO;
        self.accessoryRow.preservesSuperviewLayoutMargins=NO;
        self.accessoryRow.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(0,20,0,20);
        self.accessoryRow.accessibilityElementsHidden=YES;
        self.divider=[UIView new]; self.divider.backgroundColor=UIColor.separatorColor;
        self.joinFill=[UIView new]; self.joinFill.userInteractionEnabled=NO; self.joinFill.hidden=YES;
        self.joinFill.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
        [self addSubview:self.joinFill];
        self.rightFill=[UIView new]; self.rightFill.userInteractionEnabled=NO; self.rightFill.hidden=YES;
        self.rightFill.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
        [self addSubview:self.rightFill];
        for (UIView *v in @[self.accessoryRow,self.iconView,self.titleLabel,self.divider]) { v.userInteractionEnabled=NO; v.isAccessibilityElement=NO; [self.button addSubview:v]; }
        [self refreshFonts]; [self refreshAppearance];
        [self addSubview:self.button];
    }
    return self;
}
- (void)refreshAppearance {
    JBOStore *store=self.applications ? [JBOStore applicationStore] : [JBOStore sharedStore];
    NSString *name=store.entryDisplayName;
    if (![self.titleLabel.text isEqualToString:name]) self.titleLabel.text=name;
    self.button.accessibilityLabel=name;
    UIImage *image=store.entryIcon;
    if (self.iconView.image!=image) self.iconView.image=image;
    self.iconView.hidden=store.entryIconHidden;
}
- (void)refreshFonts {
    self.titleLabel.font=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:[UIFont systemFontOfSize:17 weight:UIFontWeightRegular]
        compatibleWithTraitCollection:self.traitCollection];
}
- (void)pressBegan { self.button.backgroundColor=UIColor.tertiarySystemGroupedBackgroundColor; }
- (void)pressEnded { self.button.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor; }
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (![previous.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory]) [self refreshFonts];
    [self setNeedsLayout];
}
- (JBOEntryLayout)entryLayoutForWidth:(CGFloat)width {
    if (self.joined && self.fit.row>0) {
        JBOFit m=self.fit;
        BOOL rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
        CGFloat dx=(self.tableWidth-width)/2;
        UITableView *table=self.sourceTable;
        if (table && [self isDescendantOfView:table] && fabs(width-self.bounds.size.width)<0.01)
            dx=[self convertPoint:CGPointZero toView:table].x-table.bounds.origin.x;
        CGFloat l=m.left-dx,r=m.right-(self.tableWidth-width-dx);
        JBOEntryLayout g=JBOFitMake(width,l,r,m,1,rtl,self.iconView.hidden);
        CGFloat h=[self.titleLabel sizeThatFits:CGSizeMake(g.textWidth,CGFLOAT_MAX)].height;
        return JBOFitMake(width,l,r,m,h,rtl,self.iconView.hidden);
    }
    CGFloat left=JBORowInset(self.tableWidth,width,self.entryInsets.left);
    CGFloat right=JBORowInset(self.tableWidth,width,self.entryInsets.right);
    JBOEntryLayout layout=JBOEntryLayoutMake(width,left,right,1,
        self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft,self.iconView.hidden);
    CGFloat titleHeight=[self.titleLabel sizeThatFits:CGSizeMake(layout.textWidth,CGFLOAT_MAX)].height;
    return JBOEntryLayoutMake(width,left,right,titleHeight,
        self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft,self.iconView.hidden);
}
- (CGFloat)desiredHeightForWidth:(CGFloat)width {
    JBOEntryLayout layout=[self entryLayoutForWidth:width];
    return layout.height;
}
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat w=self.bounds.size.width;
    JBOEntryLayout layout=[self entryLayoutForWidth:w];
    self.button.layer.maskedCorners=(self.firstRow ? (kCALayerMinXMinYCorner|kCALayerMaxXMinYCorner) : 0) |
        (self.lastRow && !(self.joined && self.flush) ? (kCALayerMinXMaxYCorner|kCALayerMaxXMaxYCorner) : 0);
    self.button.frame=CGRectMake(layout.x,0,layout.width,layout.height);
    self.iconView.frame=CGRectMake(layout.iconX,layout.iconY,JBOIconSide,JBOIconSide);
    self.titleLabel.frame=CGRectMake(layout.textX,layout.textY,layout.textWidth,layout.titleHeight);
    self.accessoryRow.frame=self.button.bounds;
    BOOL rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat pixel=1.0/MAX(1.0,self.traitCollection.displayScale);
    CGFloat lead=rtl ? layout.width-layout.textX-layout.textWidth : layout.textX;
    CGFloat margin=self.joined && self.fit.row>0 ? self.fit.pad : 20;
    self.accessoryRow.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(0,margin,0,margin);
    self.divider.backgroundColor=self.sourceTable.separatorColor ?: UIColor.separatorColor;
    self.divider.hidden=self.lastRow && !(self.joined && self.flush);
    self.joinFill.hidden=!self.lastRow || !self.joined || !self.flush;
    self.divider.frame=CGRectMake(rtl ? 0 : lead,layout.height-pixel,MAX(0,layout.width-lead),pixel);
    // Back the two rounded shoulders, never cover an icon or intercept a tap.
    self.rightFill.hidden=self.joinFill.hidden;
    self.joinFill.frame=CGRectMake(layout.x,layout.height,15,15);
    self.rightFill.frame=CGRectMake(layout.x+layout.width-15,layout.height,15,15);
}
@end

@interface JBOHeader : UIView
@property(nonatomic,strong) JBOEntryRow *plugins;
@property(nonatomic,strong) JBOEntryRow *apps;
@property(nonatomic) UIEdgeInsets entryInsets;
@property(nonatomic) JBOFit fit;
@property(nonatomic,weak) UITableView *sourceTable;
@property(nonatomic) CGFloat tableWidth;
@property(nonatomic) BOOL joined;
@end
@implementation JBOHeader
- (instancetype)initWithTarget:(id)target {
    if ((self=[super initWithFrame:CGRectZero])) {
        self.plugins=[[JBOEntryRow alloc] initWithTarget:target applications:NO];
        self.apps=[[JBOEntryRow alloc] initWithTarget:target applications:YES];
        [self addSubview:self.plugins]; [self addSubview:self.apps];
    }
    return self;
}
- (void)refreshFonts { [self.plugins refreshFonts]; [self.apps refreshFonts]; }
- (void)refreshAppearance { [self.plugins refreshAppearance]; [self.apps refreshAppearance]; }
- (void)syncRows {
    JBOControls *controls=JBOControls.sharedControls;
    self.plugins.hidden=!controls.effectivePluginsEnabled;
    self.apps.hidden=!controls.effectiveApplicationsEnabled;
    self.plugins.firstRow=YES; self.plugins.lastRow=self.apps.hidden;
    self.apps.firstRow=self.plugins.hidden; self.apps.lastRow=YES;
    self.plugins.fit=self.apps.fit=self.fit;
    self.plugins.sourceTable=self.apps.sourceTable=self.sourceTable;
    self.plugins.tableWidth=self.apps.tableWidth=self.tableWidth;
    self.plugins.entryInsets=self.apps.entryInsets=self.entryInsets;
    self.plugins.joined=self.apps.joined=self.joined;
}
- (CGFloat)desiredHeightForWidth:(CGFloat)width {
    [self syncRows];
    CGFloat plugins=self.plugins.hidden ? 0 : [self.plugins desiredHeightForWidth:width];
    CGFloat apps=self.apps.hidden ? 0 : [self.apps desiredHeightForWidth:width];
    if (self.plugins.hidden && self.apps.hidden) return 0;
    return plugins+apps+(self.joined ? 0 : 20);
}
- (void)layoutSubviews {
    [super layoutSubviews]; [self syncRows];
    CGFloat w=self.bounds.size.width, y=self.joined ? 0 : 12;
    CGFloat first=self.plugins.hidden ? 0 : [self.plugins desiredHeightForWidth:w];
    self.plugins.frame=CGRectMake(0,y,w,first);
    self.apps.frame=CGRectMake(0,y+first,w,self.apps.hidden ? 0 : [self.apps desiredHeightForWidth:w]);
    [self.plugins setNeedsLayout]; [self.apps setNeedsLayout];
}
@end

@interface JBOSectionFooter : UIView
@property(nonatomic, strong) UIView *nativeFooter;
@property(nonatomic, strong) JBOHeader *entryCard;
@property(nonatomic) CGFloat nativeHeight;
@end
@implementation JBOSectionFooter
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat width=self.bounds.size.width;
    CGFloat nativeHeight=MAX(0,self.nativeHeight);
    if (self.nativeFooter) self.nativeFooter.frame=CGRectMake(0,0,width,nativeHeight);
    CGFloat cardY=nativeHeight;
    CGFloat actual=[self.entryCard desiredHeightForWidth:width];
    if (self.entryCard.joined) cardY=self.bounds.size.height-actual;
    self.entryCard.frame=CGRectMake(0,cardY,width,actual);
}
@end

static UITableView *JBORootTable(PSListController *root) {
    if ([root respondsToSelector:@selector(table)]) { id t=root.table; if ([t isKindOfClass:UITableView.class]) return t; }
    if ([root respondsToSelector:@selector(tableView)]) { id t=root.tableView; if ([t isKindOfClass:UITableView.class]) return t; }
    if ([root.view isKindOfClass:UITableView.class]) return (UITableView *)root.view;
    return nil;
}
@interface JBOPlacementState : NSObject
@property(nonatomic, copy) NSArray *snapshot;
@property(nonatomic) NSInteger section;
@property(nonatomic) BOOL joined;
@property(nonatomic) CGFloat nativeHeight;
@property(nonatomic) CGFloat lastHeight;
@property(nonatomic, strong) JBOHeader *card;
@property(nonatomic) BOOL updating;
@property(nonatomic,weak) UITableViewCell *sample;
@property(nonatomic) BOOL pending;
@property(nonatomic,strong) PSSpecifier *anchor;
@property(nonatomic) int anchorRank;
@property(nonatomic) NSUInteger revision;
@property(nonatomic) NSInteger confirmedSection;
@property(nonatomic) BOOL dirty;
@property(nonatomic) BOOL attempted;
@property(nonatomic) NSUInteger retries;
@property(nonatomic) BOOL retryScheduled;
@property(nonatomic) NSUInteger controlsRevision;
@property(nonatomic) BOOL controlsReloadScheduled;
@property(nonatomic) NSUInteger pluginsRevision;
@property(nonatomic) NSUInteger applicationsRevision;
@end
@implementation JBOPlacementState
@end
static char JBOPlacementKey;
static JBOPlacementState *JBOState(id owner) {
    JBOPlacementState *state=objc_getAssociatedObject(owner,&JBOPlacementKey);
    if (!state) {
        state=[JBOPlacementState new]; state.confirmedSection=-1;
        state.controlsRevision=JBOControls.sharedControls.revision;
        state.pluginsRevision=JBOCatalog.sharedCatalog.revision;
        state.applicationsRevision=JBOCatalog.applicationCatalog.revision;
        objc_setAssociatedObject(owner,&JBOPlacementKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}
static JBORole JBOReadRole(id value) {
    if (object_isClass(value)) value=NSStringFromClass((Class)value);
    if (![value isKindOfClass:NSString.class]) return JBOUnknown;
    return JBORoleForToken([(NSString *)value UTF8String]);
}
#import "JBOAnchorUI.h"
static void JBORecordPlacement(id owner,NSArray *specs) {
    if (![specs isKindOfClass:NSArray.class]) return;
    JBOPlacementState *state=JBOState(owner);
    BOOL had=state.snapshot!=nil;
    BOOL changed=![state.snapshot isEqualToArray:specs];
    JBOPlacement p=JBOPlacementStart(); int best=0; NSInteger hint=-1;
    PSSpecifier *winner=nil;
    for (id obj in specs) {
        if (![obj isKindOfClass:PSSpecifier.class]) continue;
        PSSpecifier *spec=obj;
        JBORole role=JBOReadRole(spec.identifier);
        (void)JBOPlacementStep(&p,spec.cellType==PSGroupCell,role);
        int rank=JBOSpecRank(spec);
        if (rank>best) { best=rank; hint=p.group; winner=spec; }
        if (best==JBOFlight) break;
    }
    changed=changed || state.anchor!=winner || state.anchorRank!=best;
    if (!changed) return;
    state.snapshot=[specs copy]; state.revision++; state.retries=0; state.confirmedSection=-1;
    state.anchor=winner; state.anchorRank=best; state.sample=nil;
    if (!had) {
        state.section=best ? hint : JBOPlacementSection(p,0);
        state.joined=best>0;
    } else if (!best) {
        state.section=JBOPlacementSection(p,0); state.joined=NO;
    }
    // Keep the last actual mapping until the async identity pass. Never
    // overwrite it with a counted group number after a dynamic update.
    state.dirty=had; state.attempted=NO;
    JBOSetContact(state.card,NO);
}
static JBOHeader *JBOEntryCardForTable(UITableView *table,id target,JBOPlacementState *state) {
    if (!state.card) state.card=[[JBOHeader alloc] initWithTarget:target];
    JBOHeader *card=state.card;
    if (card.joined!=state.joined) { card.joined=state.joined; [card setNeedsLayout]; }
    CGFloat width=table.bounds.size.width;
    UIEdgeInsets safe=table.safeAreaInsets;
    card.sourceTable=table;
    if (state.joined && (card.fit.row<1 || card.tableWidth!=width || !UIEdgeInsetsEqualToEdgeInsets(card.entryInsets,safe))) {
        CGFloat l=MAX(safe.left,table.layoutMargins.left),r=MAX(safe.right,table.layoutMargins.right);
        if (l<8 || r<8 || l+r>width-155) { l=safe.left+16; r=safe.right+16; }
        CGFloat pad=MIN(20,MAX(16,MIN(l,r)));
        CGFloat fallbackRow = NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 17 ? 45.0 : 44.0;
        CGFloat rowH = (table.rowHeight>=44 && table.rowHeight<=90) ? table.rowHeight : fallbackRow;
        JBOFit initial={l,r,pad,pad+44,rowH};
        card.fit=initial; [card setNeedsLayout];
    }
    if (card.tableWidth!=width || !UIEdgeInsetsEqualToEdgeInsets(card.entryInsets,safe)) {
        card.tableWidth=width; card.entryInsets=safe; [card setNeedsLayout];
    }
    return card;
}
// No row lookups in sizing or layout callbacks. Sample only after UIKit has
// laid out the actual network cell, then adjust the cached header once on change.
static void JBOQueueFit(PSListController *root, UITableView *table, JBOPlacementState *state) {
    if (!JBOHasActiveCategories() || !state.snapshot || state.pending) return;
    state.pending=YES;
    __weak PSListController *owner=root;
    __weak UITableView *list=table;
    dispatch_async(dispatch_get_main_queue(), ^{
        state.pending=NO;
        UITableView *t=list; PSListController *host=owner;
        if (!host || !t || !JBOHasActiveCategories()) return;
        UITableViewCell *cell=JBOReconcile(host,t,state); JBOHeader *card=state.card;
        if (!cell || !state.joined || !card) return;
        CGFloat w=t.bounds.size.width;
        if (fabs(card.tableWidth-w)>0.5 || w<180) return;
        CGRect box=[cell convertRect:cell.bounds toView:t];
        CGFloat h=box.size.height;
        if (h<38 || h>140 || box.size.width<160) return;
        CGFloat l=CGRectGetMinX(box)-t.bounds.origin.x,r=w-l-box.size.width;
        UIView *bg=cell.backgroundView;
        if (bg && [bg isDescendantOfView:cell] && bg.bounds.size.width>160 && bg.bounds.size.width<box.size.width-1) {
            CGRect b=[bg convertRect:bg.bounds toView:t];
            l=CGRectGetMinX(b)-t.bounds.origin.x; r=w-l-b.size.width;
        }
        if (l<6 || r<6) { l=t.layoutMargins.left; r=t.layoutMargins.right; }
        if (l<6 || r<6 || w-l-r<155) return;
        BOOL rtl=t.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
        CGFloat pad=MIN(20,MAX(16,MIN(l,r)));
        UIImageView *icon=cell.imageView;
        if (icon && icon.image && [icon isDescendantOfView:cell] && icon.bounds.size.width>15) {
            CGRect k=[icon convertRect:icon.bounds toView:t];
            CGFloat d=rtl ? CGRectGetMaxX(t.bounds)-r-CGRectGetMaxX(k) : CGRectGetMinX(k)-t.bounds.origin.x-l;
            if (d>=9 && d<=26) pad=d;
        }
        CGFloat title=pad+45;
        UILabel *label=cell.textLabel;
        if (label && [label isDescendantOfView:cell] && label.bounds.size.width>1) {
            CGRect k=[label convertRect:label.bounds toView:t];
            CGFloat d=rtl ? CGRectGetMaxX(t.bounds)-r-CGRectGetMaxX(k) : CGRectGetMinX(k)-t.bounds.origin.x-l;
            if (d>=pad+32 && d<=pad+64) title=d;
        }
        JBOFit prev=card.fit;
        if (fabs(prev.left-l)<0.2 && fabs(prev.right-r)<0.2 && fabs(prev.pad-pad)<0.2 &&
            fabs(prev.title-title)<0.2 && fabs(prev.row-h)<0.2) return;
        JBOFit m={l,r,pad,title,h}; card.fit=m; [card setNeedsLayout];
        CGFloat newHeight=[card desiredHeightForWidth:w];
        if (state.lastHeight>0 && fabs(newHeight-state.lastHeight)>0.3 && !t.isEditing) {
            state.lastHeight=newHeight;
            JBOSetContact(card,NO);
            state.updating=YES;
            @try { [UIView performWithoutAnimation:^{ [t beginUpdates]; [t endUpdates]; }]; }
            @finally { state.updating=NO; }
            JBORetryFit(host,t,state);
        }
    });
}
// Coalesce control/catalog changes outside delegate/layout stacks. Full reload
// restores both zero-height cells and UIKit's cached native row heights.
static BOOL JBOCatalogReloadNeeded(JBOPlacementState *state) {
    return state.controlsRevision!=JBOControls.sharedControls.revision ||
        state.pluginsRevision!=JBOCatalog.sharedCatalog.revision ||
        state.applicationsRevision!=JBOCatalog.applicationCatalog.revision;
}
static BOOL JBOCatalogRootVisible(PSListController *root) {
    return root.isViewLoaded && root.view.window &&
        (!root.navigationController || root.navigationController.topViewController==root);
}
static void JBOInstallEntryFooter(PSListController *, BOOL);
static void JBOQueueControlsReload(PSListController *root,UITableView *table,JBOPlacementState *state) {
    if (state.controlsReloadScheduled) return;
    state.controlsReloadScheduled=YES;
    __weak PSListController *owner=root;
    __weak UITableView *list=table;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        state.controlsReloadScheduled=NO;
        PSListController *host=owner; UITableView *t=list;
        if (!host || !t || !JBOCatalogRootVisible(host) || JBORootTable(host)!=t) return;
        if (!JBOCatalogReloadNeeded(state)) return;
        if (state.updating || t.hasUncommittedUpdates || t.isTracking || t.isDragging || t.isDecelerating) {
            JBOQueueControlsReload(host,t,state); return;
        }
        state.controlsRevision=JBOControls.sharedControls.revision;
        state.pluginsRevision=JBOCatalog.sharedCatalog.revision;
        state.applicationsRevision=JBOCatalog.applicationCatalog.revision;
        JBOSetContact(state.card,NO);
        [state.card removeFromSuperview];
        if ([t.tableHeaderView isKindOfClass:JBOSectionFooter.class])
            t.tableHeaderView=((JBOSectionFooter *)t.tableHeaderView).nativeFooter;
        state.lastHeight=0; state.nativeHeight=0;
        state.dirty=JBOHasActiveCategories(); state.attempted=NO; state.retries=0;
        state.updating=YES;
        @try { [UIView performWithoutAnimation:^{ [t reloadData]; }]; }
        @finally { state.updating=NO; }
        JBOInstallEntryFooter(host,YES);
    });
}
// Refresh only outside table delegates.
static void JBOInstallEntryFooter(PSListController *root, BOOL returning) {
    if (!NSThread.isMainThread || !root.isViewLoaded) return;
    JBOPlacementState *state=JBOState(root);
    if (state.updating || !state.snapshot) return;
    UITableView *table=JBORootTable(root); if (!table || table.bounds.size.width<1) return;
    if (JBOCatalogReloadNeeded(state)) {
        JBOQueueControlsReload(root,table,state); return;
    }
    if (!JBOHasActiveCategories()) {
        JBOSetContact(state.card,NO); state.card.hidden=YES;
        if ([table.tableHeaderView isKindOfClass:JBOSectionFooter.class])
            table.tableHeaderView=((JBOSectionFooter *)table.tableHeaderView).nativeFooter;
        return;
    }
    state.card.hidden=NO;
    state.updating=YES;
    @try {
        UIView *top=table.tableHeaderView;
        JBOSectionFooter *wrap=[top isKindOfClass:JBOSectionFooter.class] ? (JBOSectionFooter *)top : nil;
        JBOHeader *card=JBOEntryCardForTable(table,root,state);
        JBOQueueFit(root,table,state);
        if (returning) { [card refreshFonts]; [card refreshAppearance]; [card setNeedsLayout]; }
        CGFloat width=table.bounds.size.width;
        CGFloat h=[card desiredHeightForWidth:width];
        if (state.section>=0) {
            if (wrap) table.tableHeaderView=wrap.nativeFooter;
            // Remeasure a changed custom name only after returning from the editor.
            if (returning && state.lastHeight>0 && fabs(state.lastHeight-h)>0.5 && !table.hasUncommittedUpdates) {
                state.lastHeight=h; state.dirty=YES;
            }
            return;
        }
        BOOL fresh=wrap==nil;
        if (fresh) {
            wrap=[JBOSectionFooter new]; wrap.nativeFooter=top; wrap.entryCard=card;
            if (top) [wrap addSubview:top];
            [wrap addSubview:card];
        }
        wrap.nativeHeight=MAX(0,wrap.nativeFooter.bounds.size.height);
        CGFloat height=h+wrap.nativeHeight;
        if (fresh || fabs(wrap.bounds.size.height-height)>0.5 || fabs(wrap.bounds.size.width-width)>0.5) {
            wrap.frame=CGRectMake(0,0,width,height);
            table.tableHeaderView=wrap;
        }
    } @finally { state.updating=NO; }
}

#import "JBOCatalogUI.h"

static char JBOSpecifierClassKey;
static int JBOSpecifierClass(PSSpecifier *spec) {
    NSNumber *cached=objc_getAssociatedObject(spec,&JBOSpecifierClassKey);
    if (cached) return cached.intValue;
    int cls=0;
    if (JBOIsPluginSpecifier(spec)) cls=1;
    else if (JBOIsApplicationSpecifier(spec)) cls=2;
    objc_setAssociatedObject(spec,&JBOSpecifierClassKey,@(cls),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return cls;
}
static BOOL JBOConcealsRootRow(PSListController *root, NSIndexPath *path) {
    if (!path) return NO;
    PSSpecifier *spec=[root specifierAtIndexPath:path];
    if (![spec isKindOfClass:PSSpecifier.class]) return NO;
    JBOControls *controls=JBOControls.sharedControls;
    BOOL plugins=controls.effectivePluginsEnabled;
    BOOL apps=controls.effectiveApplicationsEnabled;
    if (plugins && [[JBOCatalog sharedCatalog] isConcealedSpecifier:spec]) return YES;
    if (apps && [[JBOCatalog applicationCatalog] isConcealedSpecifier:spec]) return YES;
    // PreferenceLoader may append plugin rows after the first catalog capture;
    // hide them immediately so they never flash before the organizer card.
    if (!plugins && !apps) return NO;
    int cls=JBOSpecifierClass(spec);
    return (plugins && cls==1) || (apps && cls==2);
}
// Never query UITableView row counts or section geometry from layout delegates.
// Use the recorded section; never search native rows inside a sizing delegate.
// it never changes the Settings specifier array or row indices.

static void JBOUpdateRootCellDetail(UITableViewCell *cell, PSSpecifier *spec);
static NSString *JBOStorageUsageValue(void);
static NSString *JBOWiFiCurrentSSID;
static NSString *JBOWiFiPrefix;

#pragma mark - Native identity hook

static NSArray *(*JBOOrigSpecifiersFromEntry)(id, SEL, NSDictionary *, NSString *, NSString *) = NULL;
static NSArray *JBOHookedSpecifiersFromEntry(id self, SEL _cmd, NSDictionary *entry, NSString *source, NSString *title) {
    NSArray *native = JBOOrigSpecifiersFromEntry ? JBOOrigSpecifiersFromEntry(self, _cmd, entry, source, title) : nil;
    Class rootClass = NSClassFromString(@"PSUIPrefsListController");
    if (rootClass && [self isKindOfClass:rootClass] && NSThread.isMainThread)
        return [[JBOCatalog sharedCatalog] captureNativeSpecifiers:native entry:entry sourcePath:source title:title owner:(PSListController *)self];
    return native;
}

#pragma mark - Root hooks

static PSSpecifier *(*JBOOrigSpecifierAtIndexPath)(id, SEL, NSIndexPath *) = NULL;
static PSSpecifier *JBOHookedSpecifierAtIndexPath(id self, SEL _cmd, NSIndexPath *path) {
    PSSpecifier *specifier = JBOOrigSpecifierAtIndexPath ? JBOOrigSpecifierAtIndexPath(self, _cmd, path) : nil;
    [[JBOCatalog sharedCatalog] observeNativeSpecifier:specifier owner:(PSListController *)self];
    return specifier;
}

static NSMutableArray *(*JBOOrigRootSpecifiers)(id, SEL) = NULL;
static NSMutableArray *JBOHookedRootSpecifiers(id self, SEL _cmd) {
    NSMutableArray *specs = JBOOrigRootSpecifiers ? JBOOrigRootSpecifiers(self, _cmd) : nil;
    if (NSThread.isMainThread) {
        // Build the catalog first so the placement state records the current
        // revisions; otherwise cold start schedules a delayed full reload.
        [[JBOCatalog sharedCatalog] receiveRootSpecifiers:specs owner:(PSListController *)self];
        JBORecordPlacement(self, specs);
    }
    return specs;
}

static CGFloat (*JBOOrigHeightForRow)(id, SEL, UITableView *, NSIndexPath *) = NULL;
static CGFloat JBOHookedHeightForRow(id self, SEL _cmd, UITableView *table, NSIndexPath *path) {
    if (JBOConcealsRootRow((PSListController *)self, path)) return 0;
    return JBOOrigHeightForRow ? JBOOrigHeightForRow(self, _cmd, table, path) : (table ? table.rowHeight : 44);
}

static CGFloat (*JBOOrigEstimatedHeightForRow)(id, SEL, UITableView *, NSIndexPath *) = NULL;
static CGFloat JBOHookedEstimatedHeightForRow(id self, SEL _cmd, UITableView *table, NSIndexPath *path) {
    if (JBOConcealsRootRow((PSListController *)self, path)) return 0;
    return JBOOrigEstimatedHeightForRow ? JBOOrigEstimatedHeightForRow(self, _cmd, table, path) : UITableViewAutomaticDimension;
}

static UITableViewCell *(*JBOOrigCellForRow)(id, SEL, UITableView *, NSIndexPath *) = NULL;
static UITableViewCell *JBOHookedCellForRow(id self, SEL _cmd, UITableView *table, NSIndexPath *path) {
    UITableViewCell *cell = JBOOrigCellForRow ? JBOOrigCellForRow(self, _cmd, table, path) : nil;
    BOOL concealed = JBOConcealsRootRow((PSListController *)self, path);
    JBOPlacementState *placement = JBOState(self);
    if (placement.sample == cell) placement.sample = nil;
    JBOQueueFit((PSListController *)self, table, placement);
    cell.hidden = concealed; cell.accessibilityElementsHidden = concealed;
    @try {
        PSSpecifier *spec = [(PSListController *)self specifierAtIndexPath:path];
        JBOUpdateRootCellDetail(cell, spec);
    } @catch (NSException *e) {}
    return cell;
}

static void (*JBOOrigRootWillDisplay)(id, SEL, UITableView *, UITableViewCell *, NSIndexPath *) = NULL;
static void JBORootWillDisplayHook(id self, SEL _cmd, UITableView *table, UITableViewCell *cell, NSIndexPath *path) {
    if (JBOOrigRootWillDisplay) JBOOrigRootWillDisplay(self, _cmd, table, cell, path);
    @try {
        PSSpecifier *spec = [(PSListController *)self specifierAtIndexPath:path];
        JBOUpdateRootCellDetail(cell, spec);
    } @catch (NSException *e) {}
}

static CGFloat (*JBOOrigHeightForHeader)(id, SEL, UITableView *, NSInteger) = NULL;
static CGFloat JBOHookedHeightForHeader(id self, SEL _cmd, UITableView *table, NSInteger section) {
    CGFloat original = JBOOrigHeightForHeader ? JBOOrigHeightForHeader(self, _cmd, table, section) : UITableViewAutomaticDimension;
    JBOPlacementState *state = JBOState(self);
    if (!state.joined || !state.snapshot || !JBOHasActiveCategories() || section != state.section) return original;
    state.nativeHeight = isfinite(original) && original > 0 ? original : 17.5;
    JBOHeader *card = JBOEntryCardForTable(table, self, state);
    state.lastHeight = [card desiredHeightForWidth:table.bounds.size.width];
    return state.nativeHeight + state.lastHeight;
}

static UIView *(*JBOOrigViewForHeader)(id, SEL, UITableView *, NSInteger) = NULL;
static UIView *JBOHookedViewForHeader(id self, SEL _cmd, UITableView *table, NSInteger section) {
    UIView *native = JBOOrigViewForHeader ? JBOOrigViewForHeader(self, _cmd, table, section) : nil;
    JBOPlacementState *state = JBOState(self);
    if (!state.joined || !state.snapshot || !JBOHasActiveCategories() || section != state.section) return native;
    JBOHeader *card = JBOEntryCardForTable(table, self, state);
    JBOSetContact(card, NO);
    JBOSectionFooter *footer = [JBOSectionFooter new];
    footer.clipsToBounds = NO; footer.backgroundColor = UIColor.clearColor; footer.nativeFooter = native; footer.entryCard = card;
    footer.nativeHeight = state.nativeHeight;
    if (native) [footer addSubview:native];
    [footer addSubview:card];
    CGFloat width = table.bounds.size.width;
    footer.frame = CGRectMake(0, 0, width, footer.nativeHeight + [card desiredHeightForWidth:width]);
    return footer;
}

static CGFloat (*JBOOrigHeightForFooter)(id, SEL, UITableView *, NSInteger) = NULL;
static CGFloat JBOHookedHeightForFooter(id self, SEL _cmd, UITableView *table, NSInteger section) {
    CGFloat original = JBOOrigHeightForFooter ? JBOOrigHeightForFooter(self, _cmd, table, section) : UITableViewAutomaticDimension;
    JBOPlacementState *state = JBOState(self);
    if (state.joined || !state.snapshot || !JBOHasActiveCategories() || section != state.section) return original;
    state.nativeHeight = isfinite(original) && original > 0 ? original : 0;
    JBOHeader *card = JBOEntryCardForTable(table, self, state);
    state.lastHeight = [card desiredHeightForWidth:table.bounds.size.width];
    return state.nativeHeight + state.lastHeight;
}

static UIView *(*JBOOrigViewForFooter)(id, SEL, UITableView *, NSInteger) = NULL;
static UIView *JBOHookedViewForFooter(id self, SEL _cmd, UITableView *table, NSInteger section) {
    UIView *native = JBOOrigViewForFooter ? JBOOrigViewForFooter(self, _cmd, table, section) : nil;
    JBOPlacementState *state = JBOState(self);
    if (state.joined || !state.snapshot || !JBOHasActiveCategories() || section != state.section) return native;
    JBOHeader *card = JBOEntryCardForTable(table, self, state);
    JBOSetContact(card, NO);
    JBOSectionFooter *footer = [JBOSectionFooter new];
    footer.backgroundColor = UIColor.clearColor; footer.nativeFooter = native; footer.entryCard = card;
    footer.nativeHeight = state.nativeHeight;
    if (native) [footer addSubview:native];
    [footer addSubview:card];
    CGFloat width = table.bounds.size.width;
    footer.frame = CGRectMake(0, 0, width, footer.nativeHeight + [card desiredHeightForWidth:width]);
    return footer;
}

static void (*JBOOrigViewWillAppear)(id, SEL, BOOL) = NULL;
static void JBOHookedViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (JBOOrigViewWillAppear) JBOOrigViewWillAppear(self, _cmd, animated);
    (void)JBOGetCatalogMonitor((PSListController *)self);
    JBOInstallEntryFooter((PSListController *)self, YES);
}

static void (*JBOOrigViewDidAppear)(id, SEL, BOOL) = NULL;
static void JBOHookedViewDidAppear(id self, SEL _cmd, BOOL animated) {
    if (JBOOrigViewDidAppear) JBOOrigViewDidAppear(self, _cmd, animated);
    [[JBOCatalog sharedCatalog] receiveRootSpecifiers:[(PSListController *)self specifiers] owner:(PSListController *)self];
    [JBOGetCatalogMonitor((PSListController *)self) start];
    JBOInstallEntryFooter((PSListController *)self, NO);
}

static void (*JBOOrigViewWillDisappear)(id, SEL, BOOL) = NULL;
static void JBOHookedViewWillDisappear(id self, SEL _cmd, BOOL animated) {
    [JBOGetCatalogMonitor((PSListController *)self) stop];
    if (JBOOrigViewWillDisappear) JBOOrigViewWillDisappear(self, _cmd, animated);
}

static void (*JBOOrigViewDidLayoutSubviews)(id, SEL) = NULL;
static void JBOHookedViewDidLayoutSubviews(id self, SEL _cmd) {
    if (JBOOrigViewDidLayoutSubviews) JBOOrigViewDidLayoutSubviews(self, _cmd);
    JBOInstallEntryFooter((PSListController *)self, NO);
}

static void (*JBOOrigDidSelectRow)(id, SEL, UITableView *, NSIndexPath *) = NULL;
static void JBOHookedDidSelectRow(id self, SEL _cmd, UITableView *table, NSIndexPath *path) {
    PSListController *root = (PSListController *)self;
    PSSpecifier *specifier = [root specifierAtIndexPath:path];
    if (JBOIsControlsSpecifier(specifier)) {
        [table deselectRowAtIndexPath:path animated:YES];
        JBOSettingsController *controller = [JBOSettingsController new];
        controller.parentController = root; controller.rootController = root.rootController;
        [root showController:controller];
        return;
    }
    if (JBOOrigDidSelectRow) JBOOrigDidSelectRow(self, _cmd, table, path);
}

static void JBONewOpenOrganizer(id self, SEL _cmd) {
    if (!JBOControls.sharedControls.effectivePluginsEnabled) return;
    PSListController *root = (PSListController *)self;
    [[JBOCatalog sharedCatalog] receiveRootSpecifiers:[root specifiers] owner:root];
    JBOListController *controller = [JBOListController new];
    controller.parentController = root; controller.rootController = root.rootController;
    [root showController:controller];
}

static void JBONewOpenApplications(id self, SEL _cmd) {
    if (!JBOControls.sharedControls.effectiveApplicationsEnabled) return;
    PSListController *root = (PSListController *)self;
    [[JBOCatalog sharedCatalog] receiveRootSpecifiers:[root specifiers] owner:root];
    JBOListController *controller = [JBOListController new];
    controller.applications = YES;
    controller.parentController = root; controller.rootController = root.rootController;
    [root showController:controller];
}

#pragma mark - 通用页储存空间行

static NSString *const JBOStorageSpecID = @"com.xx.simpleorganizer.storage";
static int JBOLastStorageOn = -1;

static BOOL JBOIsChineseLocale(void) {
    NSArray *langs = NSLocale.preferredLanguages;
    if (langs.count) {
        id first = langs.firstObject;
        if ([first isKindOfClass:NSString.class]) return [first hasPrefix:@"zh"];
    }
    return NO;
}

static NSString *JBOFormatByteCount(unsigned long long bytes) {
    NSByteCountFormatter *formatter = [NSByteCountFormatter new];
    formatter.countStyle = NSByteCountFormatterCountStyleDecimal;
    formatter.allowedUnits = NSByteCountFormatterUseGB | NSByteCountFormatterUseMB;
    formatter.includesUnit = YES;
    formatter.includesCount = YES;
    return [formatter stringFromByteCount:(long long)bytes];
}

static void JBOStorageBytes(unsigned long long *outTotal, unsigned long long *outUsed) {
    unsigned long long total = 0, avail = 0;
    @try {
        NSURL *url = [NSURL fileURLWithPath:@"/"];
        NSArray *keys = @[NSURLVolumeTotalCapacityKey, NSURLVolumeAvailableCapacityForImportantUsageKey];
        NSDictionary *vals = [url resourceValuesForKeys:keys error:NULL];
        id t = vals[NSURLVolumeTotalCapacityKey];
        id a = vals[NSURLVolumeAvailableCapacityForImportantUsageKey];
        if ([t isKindOfClass:NSNumber.class]) total = [t unsignedLongLongValue];
        if ([a isKindOfClass:NSNumber.class]) avail = [a unsignedLongLongValue];
    } @catch (NSException *e) {}
    if (total == 0) {
        @try {
            NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfFileSystemForPath:@"/" error:NULL];
            id t = attrs[NSFileSystemSize];
            id f = attrs[NSFileSystemFreeSize];
            if ([t isKindOfClass:NSNumber.class]) total = [t unsignedLongLongValue];
            if ([f isKindOfClass:NSNumber.class]) avail = [f unsignedLongLongValue];
        } @catch (NSException *e) {}
    }
    if (avail > total) avail = total;
    if (outTotal) *outTotal = total;
    if (outUsed) *outUsed = total - avail;
}

static NSString *JBOStorageUsageValue(void) {
    unsigned long long total = 0, used = 0;
    JBOStorageBytes(&total, &used);
    if (total == 0) return JBOIsChineseLocale() ? @"无法读取" : @"Unavailable";
    NSString *u = JBOFormatByteCount(used);
    NSString *t = JBOFormatByteCount(total);
    if (JBOIsChineseLocale()) return [NSString stringWithFormat:@"已用 %@ / 共 %@", u, t];
    return [NSString stringWithFormat:@"Used %@ / %@", u, t];
}

static NSString *JBOStorageUsageLabel(void) {
    return JBOIsChineseLocale() ? @"储存空间使用情况" : @"Storage Usage";
}

static const NSInteger JBORootDetailTag = 0x4A53;
static const NSInteger JBORootWiFiPrefixTag = 0x4A54;

static CGFloat JBORootAccessoryLeft(UITableViewCell *cell, CGFloat fallback) {
    CGFloat right = fallback;
    @try {
        UIView *acc = cell.accessoryView;
        if (acc && acc.superview) {
            CGRect r = [acc convertRect:acc.bounds toView:cell.contentView];
            if (r.size.width > 1.0) right = MIN(right, r.origin.x - 4.0);
        }
        CGFloat cw = cell.contentView.bounds.size.width;
        for (UIView *sub in cell.subviews) {
            if (sub == cell.contentView || sub.hidden) continue;
            CGFloat sw = sub.bounds.size.width;
            if (sw < 4.0 || sw > 40.0) continue;
            CGRect r = [sub convertRect:sub.bounds toView:cell.contentView];
            if (r.origin.x > cw * 0.5 && r.origin.x < cw + 24.0) {
                right = MIN(right, r.origin.x - 4.0);
            }
        }
    } @catch (NSException *e) {}
    return right;
}

static void JBOUpdateRootCellDetail(UITableViewCell *cell, PSSpecifier *spec) {
    if (![cell isKindOfClass:UITableViewCell.class] || !NSThread.isMainThread) return;
    NSString *ident = spec.identifier;
    BOOL isGeneral = [ident isEqualToString:@"General"];
    BOOL isWiFi = [ident isEqualToString:@"WIFI"];
    CGFloat w = cell.contentView.bounds.size.width;
    CGFloat h = cell.contentView.bounds.size.height;

    // 无线局域网行：WiFi 名称作为右侧详情，下面用一半字号显示 WiFi 代际与信道。
    UILabel *wifiSmall = [cell.contentView viewWithTag:JBORootWiFiPrefixTag];
    BOOL wifiOn = isWiFi && JBOControls.sharedControls.wifiInfoEnabled &&
        JBOWiFiCurrentSSID.length && JBOWiFiPrefix.length;
    if (!wifiOn) {
        if (wifiSmall) wifiSmall.hidden = YES;
    } else {
        UILabel *detail = nil;
        @try { detail = cell.detailTextLabel; } @catch (NSException *e) {}
        BOOL match = detail && [detail isDescendantOfView:cell.contentView] &&
            [detail.text isEqualToString:JBOWiFiCurrentSSID];
        if (!match) {
            if (wifiSmall) wifiSmall.hidden = YES;
        } else {
            if (!wifiSmall) {
                wifiSmall = [UILabel new];
                wifiSmall.tag = JBORootWiFiPrefixTag;
                wifiSmall.backgroundColor = UIColor.clearColor;
                wifiSmall.textAlignment = NSTextAlignmentRight;
                wifiSmall.numberOfLines = 1;
                wifiSmall.adjustsFontSizeToFitWidth = YES;
                wifiSmall.minimumScaleFactor = 0.7;
                wifiSmall.userInteractionEnabled = NO;
                wifiSmall.isAccessibilityElement = YES;
                [cell.contentView addSubview:wifiSmall];
            }
            wifiSmall.hidden = NO;
            wifiSmall.text = JBOWiFiPrefix;
            wifiSmall.accessibilityLabel = JBOWiFiPrefix;
            CGFloat nameSize = detail.font.pointSize > 1.0 ? detail.font.pointSize : 17.0;
            wifiSmall.font = [UIFont systemFontOfSize:MAX(7.5, nameSize * 0.5) weight:UIFontWeightSemibold];
            wifiSmall.textColor = UIColor.secondaryLabelColor;
            CGFloat right = JBORootAccessoryLeft(cell, w - 4.0);
            CGFloat detailH = ceil(detail.font.lineHeight);
            if (detailH < 12.0) detailH = 20.5;
            CGSize sz = [wifiSmall sizeThatFits:CGSizeMake(220.0, 20.0)];
            CGFloat lw = MIN(MAX(20.0, right - 16.0), sz.width + 1.0);
            CGFloat lh = MAX(9.0, ceil(sz.height));
            CGFloat x = right - lw;
            CGFloat y = h * 0.5 + detailH * 0.5 - 1.0;
            if (y + lh > h - 0.5) y = h - lh - 0.5;
            if (y < 0) y = 0;
            if (x < 16.0) x = 16.0;
            wifiSmall.frame = CGRectMake(x, y, lw, lh);
        }
    }

    // 通用行：储存空间已用 / 总计，缩小后贴近右侧箭头。
    UILabel *label = [cell.contentView viewWithTag:JBORootDetailTag];
    BOOL on = isGeneral && JBOControls.sharedControls.storageUsageEnabled;
    if (!on) {
        if (label) label.hidden = YES;
        return;
    }
    if (!label) {
        label = [UILabel new];
        label.tag = JBORootDetailTag;
        label.backgroundColor = UIColor.clearColor;
        label.textAlignment = NSTextAlignmentRight;
        label.font = [UIFont systemFontOfSize:8.5 weight:UIFontWeightSemibold];
        label.textColor = UIColor.secondaryLabelColor;
        label.numberOfLines = 1;
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.7;
        label.userInteractionEnabled = NO;
        label.isAccessibilityElement = YES;
        [cell.contentView addSubview:label];
    }
    label.hidden = NO;
    label.text = JBOStorageUsageValue();
    label.accessibilityLabel = label.text;

    CGFloat left = 80.0;
    CGFloat right = JBORootAccessoryLeft(cell, w - 4.0);
    @try {
        UILabel *tl = cell.textLabel;
        if (tl && [tl isDescendantOfView:cell.contentView]) {
            CGRect r = [tl convertRect:tl.bounds toView:cell.contentView];
            if (r.size.width > 1.0) {
                CGFloat tw = 0;
                if (tl.text.length) tw = [tl sizeThatFits:CGSizeMake(CGFLOAT_MAX, r.size.height)].width;
                left = r.origin.x + MIN(tw, r.size.width) + 6.0;
            }
        }
    } @catch (NSException *e) {}
    CGFloat maxW = right - left;
    if (maxW < 40.0) {
        label.hidden = YES;
        return;
    }
    CGSize sz = [label sizeThatFits:CGSizeMake(maxW, h)];
    CGFloat lw = MIN(maxW, sz.width + 1.0);
    CGFloat lh = MIN(h, MAX(9.0, ceil(sz.height)));
    label.frame = CGRectMake(right - lw, (h - lh) / 2.0, lw, lh);
}

static PSSpecifier *JBOMakeStorageSpecifier(void) {
    PSSpecifier *spec = [PSSpecifier preferenceSpecifierNamed:JBOStorageUsageLabel()
                                                        target:nil
                                                           set:NULL
                                                           get:NULL
                                                        detail:nil
                                                          cell:PSTitleValueCell
                                                          edit:nil];
    spec.identifier = JBOStorageSpecID;
    [spec setProperty:JBOStorageSpecID forKey:@"id"];
    [spec setProperty:JBOStorageUsageValue() forKey:@"value"];
    return spec;
}

static NSArray *JBOApplyStorageRow(NSArray *result) {
    if (![result isKindOfClass:NSArray.class] || !NSThread.isMainThread) return result;
    BOOL want = JBOControls.sharedControls.storageUsageEnabled;
    BOOL immutable = ![result isKindOfClass:NSMutableArray.class];
    NSMutableArray *arr = immutable ? [result mutableCopy] : (NSMutableArray *)result;

    PSSpecifier *ours = nil;
    NSUInteger oursIdx = NSNotFound;
    for (NSUInteger i = 0; i < arr.count; i++) {
        id s = arr[i];
        if (![s isKindOfClass:PSSpecifier.class]) continue;
        if ([((PSSpecifier *)s).identifier isEqualToString:JBOStorageSpecID]) {
            ours = s; oursIdx = i; break;
        }
    }
    if (!want) {
        if (ours) {
            [arr removeObjectAtIndex:oursIdx];
            return immutable ? arr : result;
        }
        return result;
    }
    if (ours) {
        [ours setProperty:JBOStorageUsageValue() forKey:@"value"];
        return immutable ? arr : result;
    }

    PSSpecifier *spec = JBOMakeStorageSpecifier();
    NSUInteger insertAt = NSNotFound;
    for (NSUInteger i = 0; i < arr.count; i++) {
        id s = arr[i];
        if (![s isKindOfClass:PSSpecifier.class]) continue;
        if ([((PSSpecifier *)s).identifier isEqualToString:@"STORAGE_MGMT"]) { insertAt = i + 1; break; }
    }
    if (insertAt == NSNotFound) {
        for (NSUInteger i = 0; i < arr.count; i++) {
            id s = arr[i];
            if (![s isKindOfClass:PSSpecifier.class]) continue;
            if ([((PSSpecifier *)s).identifier isEqualToString:@"STORAGE_MGMT_GROUP"]) { insertAt = i + 1; break; }
        }
    }
    if (insertAt == NSNotFound) insertAt = arr.count > 1 ? 1 : arr.count;
    if (insertAt > arr.count) insertAt = arr.count;
    [arr insertObject:spec atIndex:insertAt];
    return immutable ? arr : result;
}

static id (*JBOOrigGeneralSpecifiers)(id, SEL) = NULL;
static id JBOHookedGeneralSpecifiers(id self, SEL _cmd) {
    id result = JBOOrigGeneralSpecifiers ? JBOOrigGeneralSpecifiers(self, _cmd) : nil;
    @try {
        if (NSThread.isMainThread) JBOLastStorageOn = JBOControls.sharedControls.storageUsageEnabled ? 1 : 0;
        return JBOApplyStorageRow(result);
    } @catch (NSException *e) {
        return result;
    }
}

static void (*JBOOrigGeneralWillAppear)(id, SEL, BOOL) = NULL;
static void JBOHookedGeneralWillAppear(id self, SEL _cmd, BOOL animated) {
    if (JBOOrigGeneralWillAppear) JBOOrigGeneralWillAppear(self, _cmd, animated);
    @try {
        if (!NSThread.isMainThread) return;
        BOOL on = JBOControls.sharedControls.storageUsageEnabled;
        if (JBOLastStorageOn == -1) {
            (void)[self specifiers];
            on = JBOControls.sharedControls.storageUsageEnabled;
        }
        if ((int)on != JBOLastStorageOn) {
            id arr = nil;
            @try { arr = [self valueForKey:@"_specifiers"]; } @catch (NSException *e) {}
            if ([arr isKindOfClass:NSArray.class]) {
                id updated = JBOApplyStorageRow(arr);
                if (updated != arr) {
                    @try { [self setValue:updated forKey:@"_specifiers"]; } @catch (NSException *e) {}
                }
            }
            if ([self respondsToSelector:@selector(reloadSpecifiers)]) [self reloadSpecifiers];
            JBOLastStorageOn = on ? 1 : 0;
        }
    } @catch (NSException *e) {}
}

#pragma mark - 无线局域网 WiFi 代际与信道

@interface JBOWFNetworkScanRecord : NSObject
- (NSString *)ssid;
- (NSString *)SSID;
- (NSString *)networkName;
- (unsigned int)phyMode;
- (id)channel;
- (NSData *)ieData;
- (NSData *)informationElementData;
- (NSDictionary *)attributes;
- (NSDictionary *)properties;
- (NSInteger)securityMode;
- (BOOL)isOpen;
@end

static char JBONetworkSSIDKey;
static NSString *JBONetworkSSID(id network) {
    if (!network) return nil;
    id cached = objc_getAssociatedObject(network, &JBONetworkSSIDKey);
    if ([cached isKindOfClass:NSString.class] && [(NSString *)cached length]) return (NSString *)cached;
    NSString *result = nil;
    @try {
        if ([network respondsToSelector:@selector(ssid)]) {
            id s = [(JBOWFNetworkScanRecord *)network ssid];
            if ([s isKindOfClass:NSString.class] && [(NSString *)s length]) result = s;
        }
        if (!result.length && [network respondsToSelector:@selector(SSID)]) {
            id s = [(JBOWFNetworkScanRecord *)network SSID];
            if ([s isKindOfClass:NSString.class] && [(NSString *)s length]) result = s;
        }
        if (!result.length && [network respondsToSelector:@selector(networkName)]) {
            id s = [(JBOWFNetworkScanRecord *)network networkName];
            if ([s isKindOfClass:NSString.class] && [(NSString *)s length]) result = s;
        }
    } @catch (NSException *e) {}
    if (result.length) objc_setAssociatedObject(network, &JBONetworkSSIDKey, result, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

static BOOL JBONetworkIsOpen(id network) {
    if (!network) return NO;
    @try {
        if ([network respondsToSelector:@selector(isOpen)]) return [(JBOWFNetworkScanRecord *)network isOpen];
        if ([network respondsToSelector:@selector(securityMode)]) return [(JBOWFNetworkScanRecord *)network securityMode] == 0;
    } @catch (NSException *e) {}
    return NO;
}

@interface JBOWFChannelLike : NSObject
- (unsigned long long)channel;
- (BOOL)is6GHz;
@end

@interface JBOWFAirportViewController : NSObject
- (id)currentNetwork;
- (NSIndexPath *)_currentNetworkCellIndexPath;
@end

@interface JBOWFNetworkListCell : NSObject
- (void)setTitle:(NSString *)title;
- (NSString *)title;
- (UILabel *)nameLabel;
@end

@interface JBOWFWiFiStateMonitor : NSObject
- (id)currentNetwork;
@end

static NSString *JBOWiFiCurrentSSID = nil;
static NSString *JBOWiFiPrefix = nil;
static NSInteger JBOWiFiSecurityMode = 0;
static NSString *JBOPrefixForNetwork(id network);

// WiFiEnhancer 的协议代际判断：优先解析真实 IE 能力位（HT/VHT/HE），
// 拿不到 IE 时再看 Apple80211 的 PHYMode 能力位掩码（N=8, AC=16, AX=32）。
static BOOL JBOIEList(const uint8_t *p, NSUInteger n, NSUInteger start,
                      BOOL *outHT, BOOL *outVHT, BOOL *outHE) {
    NSUInteger i = start;
    while (i + 2 <= n) {
        uint8_t eid = p[i];
        uint8_t len = p[i + 1];
        if (i + 2 + (NSUInteger)len > n) return NO;
        const uint8_t *body = p + i + 2;
        if (eid == 45) {
            *outHT = YES;
        } else if (eid == 191) {
            *outVHT = YES;
        } else if (eid == 255 && len >= 1 && body[0] == 35) {
            *outHE = YES;
        }
        i += 2 + (NSUInteger)len;
    }
    return i == n;
}

static void JBOScanIEs(NSData *data, BOOL *ht, BOOL *vht, BOOL *he) {
    if (![data isKindOfClass:NSData.class] || data.length < 4) return;
    const uint8_t *p = (const uint8_t *)data.bytes;
    NSUInteger n = data.length;
    BOOL a = NO, b = NO, c = NO;
    if (JBOIEList(p, n, 0, &a, &b, &c)) {
        *ht = *ht || a; *vht = *vht || b; *he = *he || c;
        return;
    }
    a = b = c = NO;
    if (JBOIEList(p, n, 12, &a, &b, &c)) {
        *ht = *ht || a; *vht = *vht || b; *he = *he || c;
    }
}

static NSString *JBOWiFiGenerationString(id network, unsigned int phy, unsigned long long channel) {
    BOOL ht = NO, vht = NO, he = NO;
    @try {
        NSData *ie = nil;
        if ([network respondsToSelector:@selector(ieData)]) {
            id v = [(JBOWFNetworkScanRecord *)network ieData];
            if ([v isKindOfClass:NSData.class]) ie = v;
        }
        if (!ie && [network respondsToSelector:@selector(informationElementData)]) {
            @try {
                id v = [(JBOWFNetworkScanRecord *)network informationElementData];
                if ([v isKindOfClass:NSData.class]) ie = v;
            } @catch (NSException *e) {}
        }
        if (!ie) {
            @try { id v = [network valueForKey:@"ieData"]; if ([v isKindOfClass:NSData.class]) ie = v; } @catch (NSException *e) {}
        }
        if (!ie) {
            @try {
                id attr = [(JBOWFNetworkScanRecord *)network attributes];
                if ([attr isKindOfClass:NSDictionary.class]) {
                    id v = attr[@"ieData"] ?: attr[@"IE"] ?: attr[@"ie"] ?: attr[@"informationElementData"];
                    if ([v isKindOfClass:NSData.class]) ie = v;
                }
            } @catch (NSException *e) {}
        }
        if (!ie) {
            @try {
                id props = [(JBOWFNetworkScanRecord *)network properties];
                if ([props isKindOfClass:NSDictionary.class]) {
                    id v = props[@"ieData"] ?: props[@"IE"] ?: props[@"ie"] ?: props[@"informationElementData"];
                    if ([v isKindOfClass:NSData.class]) ie = v;
                }
            } @catch (NSException *e) {}
        }
        if (ie) JBOScanIEs(ie, &ht, &vht, &he);
        if (!he && !vht && !ht) {
            if (phy & 32) he = YES;
            else if (phy & 16) vht = YES;
            else if (phy & 8) ht = YES;
        }
        if (he) return channel > 177 ? @"WiFi6E" : @"WiFi6";
        if (vht) return @"WiFi5";
        if (ht) return @"WiFi4";
    } @catch (NSException *e) {}
    return nil;
}

static NSCache *JBOWiFiGenCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 128; });
    return cache;
}

static char JBONetworkPrefixKey;
static NSString *JBOPrefixForNetwork(id network) {
    if (!network) return nil;
    id cached = objc_getAssociatedObject(network, &JBONetworkPrefixKey);
    if (cached) return cached == NSNull.null ? nil : (NSString *)cached;
    NSString *result = nil;
    @try {
        unsigned int phy = 0;
        if ([network respondsToSelector:@selector(phyMode)]) phy = [(JBOWFNetworkScanRecord *)network phyMode];
        unsigned long long chNum = 0;
        if ([network respondsToSelector:@selector(channel)]) {
            id chObj = [(JBOWFNetworkScanRecord *)network channel];
            if (chObj) {
                if ([chObj respondsToSelector:@selector(channel)]) chNum = [(JBOWFChannelLike *)chObj channel];
                else if ([chObj respondsToSelector:@selector(unsignedLongLongValue)]) chNum = [(NSNumber *)chObj unsignedLongLongValue];
            }
        }
        NSString *ssid = JBONetworkSSID(network);
        NSString *genKey = [NSString stringWithFormat:@"%@|%u|%llu", ssid ?: @"", phy, chNum];
        NSCache *genCache = JBOWiFiGenCache();
        id genCached = [genCache objectForKey:genKey];
        NSString *gen = nil;
        if (genCached) {
            gen = (genCached == NSNull.null) ? nil : (NSString *)genCached;
        } else {
            gen = JBOWiFiGenerationString(network, phy, chNum);
            [genCache setObject:gen ?: NSNull.null forKey:genKey];
        }
        BOOL zh = JBOIsChineseLocale();
        NSMutableString *p = [NSMutableString string];
        if (gen.length) [p appendString:gen];
        if (chNum > 0) {
            if (p.length) [p appendString:@" · "];
            if (zh) [p appendFormat:@"信道%llu", chNum];
            else [p appendFormat:@"Ch %llu", chNum];
        }
        result = p.length ? [p copy] : nil;
    } @catch (NSException *e) {
        result = nil;
    }
    objc_setAssociatedObject(network, &JBONetworkPrefixKey, result ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

static void JBORefreshWiFiPasswordsAsync(BOOL force);
static void JBOInvalidatePasswordCache(void);
static void JBOPrewarmQRForCurrentNetwork(void);
static void JBOResetQRPrewarm(void);

static void JBOWalkForWiFiCells(UIView *view, Class cellClass) {
    if (!view) return;
    if ([view isKindOfClass:cellClass]) [view setNeedsLayout];
    for (UIView *sub in view.subviews) JBOWalkForWiFiCells(sub, cellClass);
}

static void JBORefreshVisibleWiFiCells(void) {
    if (!NSThread.isMainThread) return;
    Class cellClass = objc_getClass("WFNetworkListCell");
    if (!cellClass) return;
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        JBOWalkForWiFiCells(window, cellClass);
    }
}

static void JBOUpdateWiFiFromNetwork(id network) {
    NSString *ssid = nil;
    NSString *prefix = nil;
    NSInteger securityMode = 0;
    @try {
        if (network && NSThread.isMainThread && JBOControls.sharedControls.wifiInfoEnabled) {
            if ([network respondsToSelector:@selector(ssid)]) {
                id s = [(JBOWFNetworkScanRecord *)network ssid];
                if ([s isKindOfClass:NSString.class] && [(NSString *)s length]) ssid = s;
            }
            if (!ssid.length) ssid = JBONetworkSSID(network);
            if (ssid.length) {
                if ([network respondsToSelector:@selector(securityMode)]) securityMode = [(JBOWFNetworkScanRecord *)network securityMode];
                else if (JBONetworkIsOpen(network)) securityMode = 0;
                else securityMode = 4;
                prefix = JBOPrefixForNetwork(network);
            }
        }
    } @catch (NSException *e) {
        ssid = nil; prefix = nil; securityMode = 0;
    }
    JBOWiFiCurrentSSID = ssid;
    JBOWiFiPrefix = prefix;
    JBOWiFiSecurityMode = securityMode;
    if (ssid.length) {
        JBORefreshWiFiPasswordsAsync(NO);
        JBOPrewarmQRForCurrentNetwork();
    }
    JBORefreshVisibleWiFiCells();
}

static void JBORefreshWiFiPasswordsAsync(BOOL force) {
    static NSTimeInterval lastDump = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!force && lastDump > 0 && now - lastDump < 30.0) return;
    lastDump = now;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *binary = JBOJBPath(@"/usr/bin/jbowifihelper");
        if (!binary.length || ![[NSFileManager defaultManager] fileExistsAtPath:binary]) return;
        const char *path = binary.fileSystemRepresentation;
        const char *args[] = { path, "dump", NULL };
        pid_t pid = -1;
        posix_spawn_file_actions_t actions;
        posix_spawn_file_actions_init(&actions);
        posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
        int rc = posix_spawn(&pid, path, &actions, NULL, (char *const *)args, environ);
        posix_spawn_file_actions_destroy(&actions);
        if (rc != 0 || pid <= 0) return;
        int status = 0;
        for (NSInteger waited = 0; waited < 8000; waited += 100) {
            pid_t r = waitpid(pid, &status, WNOHANG);
            if (r == pid || (r < 0 && errno == ECHILD)) break;
            usleep(100 * 1000);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            JBOInvalidatePasswordCache();
            JBOResetQRPrewarm();
            JBOPrewarmQRForCurrentNetwork();
        });
    });
}

static NSString *JBOWiFiPasswordsPath(void) {
    return @"/var/mobile/Library/Application Support/com.xx.simpleorganizer/wifi_passwords.plist";
}

static NSDictionary *JBOPasswordCache = nil;
static NSTimeInterval JBOPasswordCacheTime = 0;

static NSLock *JBOPasswordLock(void) {
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSLock new]; });
    return lock;
}

static void JBOInvalidatePasswordCache(void) {
    NSLock *lock = JBOPasswordLock();
    [lock lock];
    JBOPasswordCache = nil;
    JBOPasswordCacheTime = 0;
    [lock unlock];
}

static NSString *JBOWiFiPasswordForSSID(NSString *ssid) {
    if (!ssid.length) return nil;
    NSLock *lock = JBOPasswordLock();
    [lock lock];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!JBOPasswordCache || now - JBOPasswordCacheTime > 60.0) {
        JBOPasswordCache = [NSDictionary dictionaryWithContentsOfFile:JBOWiFiPasswordsPath()];
        JBOPasswordCacheTime = now;
    }
    id value = [JBOPasswordCache isKindOfClass:NSDictionary.class] ? JBOPasswordCache[ssid] : nil;
    NSString *result = [value isKindOfClass:NSString.class] ? value : nil;
    [lock unlock];
    return result;
}

static void JBOSpawnWiFiHelperDumpSync(void) {
    NSString *binary = JBOJBPath(@"/usr/bin/jbowifihelper");
    if (!binary.length || ![[NSFileManager defaultManager] fileExistsAtPath:binary]) return;
    const char *path = binary.fileSystemRepresentation;
    const char *args[] = { path, "dump", NULL };
    pid_t pid = -1;
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
    int rc = posix_spawn(&pid, path, &actions, NULL, (char *const *)args, environ);
    posix_spawn_file_actions_destroy(&actions);
    if (rc != 0 || pid <= 0) return;
    int status = 0;
    for (NSInteger waited = 0; waited < 8000; waited += 100) {
        pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid || (r < 0 && errno == ECHILD)) break;
        usleep(100 * 1000);
    }
}

static NSString *JBOQREscape(NSString *s) {
    if (!s.length) return @"";
    NSMutableString *o = [NSMutableString stringWithCapacity:s.length + 8];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '\\' || c == ';' || c == ',' || c == ':' || c == '"') [o appendString:@"\\"];
        [o appendFormat:@"%C", c];
    }
    return o;
}

static NSString *JBOQRPayload(NSString *ssid, NSString *password, NSInteger securityMode) {
    NSString *type = @"WPA";
    if (!password.length && securityMode == 0) type = @"nopass";
    else if (securityMode == 1 || securityMode == 6) type = @"WEP";
    return [NSString stringWithFormat:@"WIFI:T:%@;S:%@;P:%@;H:false;;",
            type, JBOQREscape(ssid ?: @""), JBOQREscape(password ?: @"")];
}

static NSCache *JBOQRBaseCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 16; });
    return cache;
}

static CIContext *JBOQRContext(void) {
    static CIContext *context;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ context = [CIContext contextWithOptions:nil]; });
    return context;
}

static UIImage *JBOQRBaseImageForPayload(NSString *payload) {
    if (!payload.length) return nil;
    NSCache *baseCache = JBOQRBaseCache();
    UIImage *base = [baseCache objectForKey:payload];
    if (base) return base;
    NSData *data = [payload dataUsingEncoding:NSUTF8StringEncoding];
    CIFilter *filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    if (!filter) return nil;
    [filter setValue:data forKey:@"inputMessage"];
    [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *ci = filter.outputImage;
    if (!ci) return nil;
    CGImageRef cg = [JBOQRContext() createCGImage:ci fromRect:ci.extent];
    if (!cg) return nil;
    base = [UIImage imageWithCGImage:cg scale:1.0 orientation:UIImageOrientationUp];
    CGImageRelease(cg);
    if (base) [baseCache setObject:base forKey:payload];
    return base;
}

static UIImage *JBOQRImageForPayload(NSString *payload, CGFloat size) {
    if (!payload.length || size < 4) return nil;
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 32; });
    NSString *cacheKey = [NSString stringWithFormat:@"%.0f|%@", size, payload];
    UIImage *cachedImage = [cache objectForKey:cacheKey];
    if (cachedImage) return cachedImage;
    UIImage *raw = JBOQRBaseImageForPayload(payload);
    if (!raw) return nil;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size)];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor whiteColor] setFill];
        UIRectFill(CGRectMake(0, 0, size, size));
        CGFloat pad = MAX(1.0, size * 0.05);
        CGFloat side = size - pad * 2;
        CGContextSetInterpolationQuality(ctx.CGContext, kCGInterpolationNone);
        [raw drawInRect:CGRectMake(pad, pad, side, side)];
    }];
    if (image) [cache setObject:image forKey:cacheKey];
    return image;
}

static NSString *JBOLastQRPrewarmKey = nil;

static void JBOResetQRPrewarm(void) {
    JBOLastQRPrewarmKey = nil;
}

static void JBOPrewarmQRForCurrentNetwork(void) {
    if (!NSThread.isMainThread) return;
    NSString *ssid = JBOWiFiCurrentSSID;
    if (!ssid.length) return;
    NSInteger mode = JBOWiFiSecurityMode;
    NSString *key = [NSString stringWithFormat:@"%@|%ld", ssid, (long)mode];
    if ([JBOLastQRPrewarmKey isEqualToString:key]) return;
    JBOLastQRPrewarmKey = [key copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *pass = JBOWiFiPasswordForSSID(ssid);
        if (!pass.length && mode != 0) return;
        NSString *payload = JBOQRPayload(ssid, pass ?: @"", mode);
        if (payload.length) JBOQRBaseImageForPayload(payload);
    });
}

@interface JBOWiFiQRViewController : UIViewController
@property (nonatomic, copy) NSString *ssid;
@property (nonatomic, copy) NSString *payload;
@end

@implementation JBOWiFiQRViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    self.view.accessibilityViewIsModal = YES;

    UIView *card = [UIView new];
    card.backgroundColor = UIColor.secondarySystemBackgroundColor;
    card.layer.cornerRadius = 18;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:card];

    UILabel *title = [UILabel new];
    title.text = @"WiFi 二维码";
    title.font = [UIFont boldSystemFontOfSize:18];
    title.textAlignment = NSTextAlignmentCenter;
    title.accessibilityTraits = UIAccessibilityTraitHeader;

    UILabel *name = [UILabel new];
    name.text = self.ssid.length ? [NSString stringWithFormat:@"当前网络：%@", self.ssid] : @"当前网络";
    name.font = [UIFont systemFontOfSize:14];
    name.textColor = UIColor.secondaryLabelColor;
    name.textAlignment = NSTextAlignmentCenter;
    name.numberOfLines = 1;
    name.lineBreakMode = NSLineBreakByTruncatingMiddle;

    UIImage *qr = nil;
    if (self.payload.length && [JBOQRBaseCache() objectForKey:self.payload]) {
        qr = JBOQRImageForPayload(self.payload, 230);
    }
    UIImageView *qrView = [[UIImageView alloc] initWithImage:qr];
    qrView.contentMode = UIViewContentModeScaleAspectFit;
    qrView.backgroundColor = UIColor.whiteColor;
    qrView.layer.cornerRadius = 8;
    qrView.layer.cornerCurve = kCACornerCurveContinuous;
    qrView.clipsToBounds = YES;
    qrView.isAccessibilityElement = YES;
    qrView.accessibilityLabel = @"WiFi 连接二维码";
    [qrView.widthAnchor constraintEqualToConstant:230].active = YES;
    [qrView.heightAnchor constraintEqualToConstant:230].active = YES;
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.color = UIColor.systemGrayColor;
    spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [qrView addSubview:spinner];
    [spinner.centerXAnchor constraintEqualToAnchor:qrView.centerXAnchor].active = YES;
    [spinner.centerYAnchor constraintEqualToAnchor:qrView.centerYAnchor].active = YES;
    if (!qr) [spinner startAnimating]; else spinner.hidden = YES;

    UILabel *hint = [UILabel new];
    hint.text = @"用其他手机扫描二维码即可自动连接当前 WiFi";
    hint.font = [UIFont systemFontOfSize:13];
    hint.textColor = UIColor.secondaryLabelColor;
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 0;

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [close addTarget:self action:@selector(jboClose) forControlEvents:UIControlEventTouchUpInside];
    [close.heightAnchor constraintEqualToConstant:42].active = YES;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[title, name, qrView, hint, close]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];

    UIControl *backdrop = [[UIControl alloc] initWithFrame:CGRectZero];
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    [backdrop addTarget:self action:@selector(jboClose) forControlEvents:UIControlEventTouchUpInside];
    [self.view insertSubview:backdrop belowSubview:card];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [backdrop.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [backdrop.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [card.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:300],
        [card.widthAnchor constraintLessThanOrEqualToAnchor:safe.widthAnchor constant:-24],
        [card.heightAnchor constraintLessThanOrEqualToAnchor:safe.heightAnchor constant:-24],
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20],
        [name.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [hint.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [close.widthAnchor constraintEqualToAnchor:stack.widthAnchor]
    ]];
    if (!qr && self.payload.length) {
        __weak typeof(self) weakSelf = self;
        NSString *payload = self.payload;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            JBOQRBaseImageForPayload(payload);
            dispatch_async(dispatch_get_main_queue(), ^{
                JBOWiFiQRViewController *host = weakSelf;
                if (!host) return;
                UIImage *image = JBOQRImageForPayload(host.payload, 230);
                if (image) {
                    qrView.image = image;
                    [spinner stopAnimating];
                    spinner.hidden = YES;
                }
            });
        });
    }
}
- (void)jboClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

@interface JBOWiFiQRPresenter : NSObject
+ (instancetype)shared;
- (void)jboQRTapped:(UIButton *)sender;
@end

@implementation JBOWiFiQRPresenter
+ (instancetype)shared {
    static JBOWiFiQRPresenter *presenter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ presenter = [self new]; });
    return presenter;
}
- (void)jboQRTapped:(UIButton *)sender {
    NSString *ssid = JBOWiFiCurrentSSID;
    if (!ssid.length) return;
    UIResponder *responder = sender;
    UIViewController *host = nil;
    while (responder) {
        if ([responder isKindOfClass:UIViewController.class]) { host = (UIViewController *)responder; break; }
        responder = responder.nextResponder;
    }
    if (!host) return;
    NSInteger mode = JBOWiFiSecurityMode;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *pass = JBOWiFiPasswordForSSID(ssid);
        if (!pass.length && mode != 0) {
            JBOSpawnWiFiHelperDumpSync();
            JBOInvalidatePasswordCache();
            pass = JBOWiFiPasswordForSSID(ssid);
        }
        NSString *finalPass = pass ?: @"";
        NSString *payload = JBOQRPayload(ssid, finalPass, mode);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (mode != 0 && !finalPass.length) {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"未能读取 WiFi 密码"
                    message:@"无法生成可自动连接的二维码，请稍后重试。" preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
                [host presentViewController:alert animated:YES completion:nil];
                return;
            }
            JBOWiFiQRViewController *vc = [JBOWiFiQRViewController new];
            vc.ssid = ssid;
            vc.payload = payload;
            vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
            vc.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
            [host presentViewController:vc animated:YES completion:nil];
        });
    });
}
@end

static const NSInteger JBOSmallQRButtonTag = 0x4A51;
static const NSInteger JBOSmallPrefixLabelTag = 0x4A52;
static void JBOSetQRButtonImage(UIButton *button, UIImage *image, CGFloat qr);
static void JBOSetQRButtonPlaceholder(UIButton *button, CGFloat qr);
static char JBOCellIsCurrentKey;
static char JBOCellPrefixKey;
static char JBOCellSignalViewKey;
static char JBOCellLockViewKey;
static char JBOCellNameViewKey;

static void JBOUpdateSmallQRForCell(id cell) {
    if (![cell isKindOfClass:UITableViewCell.class] || !NSThread.isMainThread) return;
    UITableViewCell *c = (UITableViewCell *)cell;
    BOOL enabled = JBOControls.sharedControls.wifiInfoEnabled;
    BOOL isCurrent = [objc_getAssociatedObject(cell, &JBOCellIsCurrentKey) boolValue];
    NSString *prefix = objc_getAssociatedObject(cell, &JBOCellPrefixKey);
    if (![prefix isKindOfClass:NSString.class]) prefix = nil;
    if (enabled && !isCurrent && JBOWiFiCurrentSSID.length) {
        NSString *title = nil;
        @try { if ([cell respondsToSelector:@selector(title)]) title = [(JBOWFNetworkListCell *)cell title]; } @catch (NSException *e) {}
        if (!title.length) { @try { title = c.textLabel.text; } @catch (NSException *e) {} }
        if (title.length && [title isEqualToString:JBOWiFiCurrentSSID]) {
            isCurrent = YES;
            objc_setAssociatedObject(cell, &JBOCellIsCurrentKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!prefix.length) {
                prefix = JBOWiFiPrefix;
                if (prefix.length) objc_setAssociatedObject(cell, &JBOCellPrefixKey, prefix, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
    }

    UIView *signal = objc_getAssociatedObject(cell, &JBOCellSignalViewKey);
    if (signal && !signal.superview) signal = nil;
    if (!signal) {
        for (NSString *key in @[@"signalImageView", @"_signalImageView", @"_barsImageView", @"signalView", @"_wifiImageView"]) {
            @try { id v = [cell valueForKey:key]; if ([v isKindOfClass:UIView.class]) { signal = (UIView *)v; break; } } @catch (NSException *e) {}
        }
        if (signal) objc_setAssociatedObject(cell, &JBOCellSignalViewKey, signal, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *lock = objc_getAssociatedObject(cell, &JBOCellLockViewKey);
    if (lock && !lock.superview) lock = nil;
    if (!lock) {
        for (NSString *key in @[@"lockImageView", @"_lockImageView", @"_lockView", @"_secureImageView", @"_lockIconView"]) {
            @try { id v = [cell valueForKey:key]; if ([v isKindOfClass:UIView.class]) { lock = (UIView *)v; break; } } @catch (NSException *e) {}
        }
        if (lock) objc_setAssociatedObject(cell, &JBOCellLockViewKey, lock, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *nameView = objc_getAssociatedObject(cell, &JBOCellNameViewKey);
    if (nameView && !nameView.superview) nameView = nil;
    if (!nameView) {
        for (NSString *key in @[@"nameLabel", @"_nameLabel"]) {
            @try { id v = [cell valueForKey:key]; if ([v isKindOfClass:UIView.class]) { nameView = (UIView *)v; break; } } @catch (NSException *e) {}
        }
        if (nameView) objc_setAssociatedObject(cell, &JBOCellNameViewKey, nameView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    CGFloat w = c.contentView.bounds.size.width;
    CGFloat h = c.contentView.bounds.size.height;

    // 小号「WiFi5 · 信道48」，直接放在 WiFi 名称下面，字号为名称的一半。
    UILabel *small = [c.contentView viewWithTag:JBOSmallPrefixLabelTag];
    if (!enabled || !prefix.length) {
        small.hidden = YES;
    } else {
        if (!small) {
            small = [UILabel new];
            small.tag = JBOSmallPrefixLabelTag;
            small.backgroundColor = UIColor.clearColor;
            small.textAlignment = NSTextAlignmentLeft;
            small.numberOfLines = 1;
            small.adjustsFontSizeToFitWidth = YES;
            small.minimumScaleFactor = 0.7;
            small.userInteractionEnabled = NO;
            [c.contentView addSubview:small];
        }
        small.hidden = NO;
        CGFloat nameSize = 17.0;
        if ([nameView isKindOfClass:UILabel.class]) {
            UILabel *nl = (UILabel *)nameView;
            if (nl.font.pointSize > 1.0) nameSize = nl.font.pointSize;
        }
        CGFloat targetFontSize = MAX(7.5, nameSize * 0.5);
        if (![small.text isEqualToString:prefix] || fabs(small.font.pointSize - targetFontSize) > 0.01) {
            small.text = prefix;
            small.font = [UIFont systemFontOfSize:targetFontSize weight:UIFontWeightSemibold];
            small.textColor = UIColor.secondaryLabelColor;
        }

        CGFloat right = w - 6.0;
        if (lock && lock.superview && !lock.hidden && lock.bounds.size.width > 0) {
            CGRect lr = [lock convertRect:lock.bounds toView:c.contentView];
            right = lr.origin.x - 4.0;
        } else if (signal && signal.superview) {
            CGRect sr = [signal convertRect:signal.bounds toView:c.contentView];
            right = sr.origin.x - 4.0;
        }
        CGFloat x = 16.0;
        CGFloat y = h - 12.0;
        if (nameView && nameView.superview) {
            CGRect nr = [nameView convertRect:nameView.bounds toView:c.contentView];
            x = nr.origin.x;
            y = CGRectGetMaxY(nr) - 1.0;
        }
        CGSize sz = [small sizeThatFits:CGSizeMake(200.0, 20.0)];
        CGFloat lh = MIN(h, MAX(9.0, ceil(sz.height)));
        if (y + lh > h - 0.5) y = h - lh - 0.5;
        if (y < 0) y = 0;
        CGFloat maxW = right - x;
        if (maxW < 20.0) {
            small.hidden = YES;
        } else {
            CGFloat lw = MIN(maxW, sz.width + 1.0);
            small.frame = CGRectMake(x, y, lw, lh);
        }
    }

    // 当前网络：二维码按钮放在锁图标前面（左侧），并异步生成图像避免主线程卡顿。
    UIButton *button = [c.contentView viewWithTag:JBOSmallQRButtonTag];
    if (!isCurrent || !enabled || !JBOWiFiCurrentSSID.length || !signal || !signal.superview) {
        button.hidden = YES;
        return;
    }
    CGRect sigRect = [signal convertRect:signal.bounds toView:c.contentView];
    CGFloat qr = 15.0;
    CGFloat x = 0.0, y = 0.0;
    BOOL placed = NO;
    if (lock && lock.superview && !lock.hidden && lock.bounds.size.width > 0) {
        CGRect lr = [lock convertRect:lock.bounds toView:c.contentView];
        if (lr.size.height > 4.0) qr = MIN(16.0, MAX(12.0, round(lr.size.height)));
        CGFloat gap = 8.0;
        if (sigRect.size.width > 1.0 && sigRect.origin.x > lr.origin.x) {
            CGFloat natural = sigRect.origin.x - CGRectGetMaxX(lr);
            if (natural >= 2.0 && natural <= 12.0) gap = natural;
        }
        CGFloat centerY = lr.origin.y + lr.size.height / 2.0;
        if (sigRect.size.width > 1.0) {
            centerY = (centerY + sigRect.origin.y + sigRect.size.height / 2.0) / 2.0;
        }
        x = lr.origin.x - gap - qr;
        y = centerY - qr / 2.0;
        placed = YES;
    }
    if (!placed) {
        if (sigRect.size.height > 4.0) qr = MIN(16.0, MAX(12.0, round(sigRect.size.height)));
        CGFloat gap = 8.0;
        x = sigRect.origin.x - gap - qr;
        y = sigRect.origin.y + (sigRect.size.height - qr) / 2.0;
    }
    if (x < 24.0) x = 24.0;
    if (y < 1.0) y = 1.0;
    if (y + qr > h - 1.0) y = h - qr - 1.0;
    if (!button) {
        button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = JBOSmallQRButtonTag;
        button.backgroundColor = UIColor.clearColor;
        button.accessibilityLabel = @"WiFi 二维码";
        button.imageView.contentMode = UIViewContentModeScaleAspectFit;
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
        button.contentVerticalAlignment = UIControlContentVerticalAlignmentFill;
        [button addTarget:[JBOWiFiQRPresenter shared] action:@selector(jboQRTapped:) forControlEvents:UIControlEventTouchUpInside];
        [c.contentView addSubview:button];
    }
    button.hidden = NO;
    button.frame = CGRectMake(x, y, qr, qr);

    NSString *pass = JBOWiFiPasswordForSSID(JBOWiFiCurrentSSID);
    NSInteger mode = JBOWiFiSecurityMode;
    NSString *payload = (pass.length || mode == 0) ? JBOQRPayload(JBOWiFiCurrentSSID, pass ?: @"", mode) : nil;
    NSString *stateKey = payload.length
        ? [NSString stringWithFormat:@"%lu|%.0f", (unsigned long)payload.hash, qr]
        : [NSString stringWithFormat:@"none|%.0f", qr];
    if (button.imageView.image && [button.accessibilityIdentifier isEqualToString:stateKey]) return;
    button.accessibilityIdentifier = stateKey;
    if (!payload.length) {
        JBOSetQRButtonPlaceholder(button, qr);
        return;
    }
    UIImage *base = [JBOQRBaseCache() objectForKey:payload];
    if (!base) base = JBOQRBaseImageForPayload(payload);
    if (base) {
        UIImage *image = JBOQRImageForPayload(payload, qr);
        if (image) JBOSetQRButtonImage(button, image, qr);
        else JBOSetQRButtonPlaceholder(button, qr);
    } else {
        JBOSetQRButtonPlaceholder(button, qr);
    }
    button.accessibilityLabel = @"WiFi 二维码";
}

static void JBOSetQRButtonImage(UIButton *button, UIImage *image, CGFloat qr) {
    if (!button || !image) return;
    [button setImage:image forState:UIControlStateNormal];
    button.tintColor = nil;
    button.backgroundColor = UIColor.whiteColor;
    button.layer.cornerRadius = 2.0;
    button.clipsToBounds = YES;
}

static void JBOSetQRButtonPlaceholder(UIButton *button, CGFloat qr) {
    if (!button) return;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:qr * 0.9 weight:UIImageSymbolWeightMedium];
    [button setImage:[UIImage systemImageNamed:@"qrcode" withConfiguration:config] forState:UIControlStateNormal];
    button.tintColor = UIColor.secondaryLabelColor;
    button.backgroundColor = UIColor.clearColor;
    button.layer.cornerRadius = 0;
    button.clipsToBounds = NO;
}
static void (*JBOOrigCellSetTitle)(id, SEL, NSString *) = NULL;
static void JBOHookedCellSetTitle(id self, SEL _cmd, NSString *title) {
    if (JBOOrigCellSetTitle) JBOOrigCellSetTitle(self, _cmd, title);
    @try {
        BOOL enabled = NSThread.isMainThread && JBOControls.sharedControls.wifiInfoEnabled;
        BOOL current = enabled && [title isKindOfClass:NSString.class] && title.length &&
            JBOWiFiCurrentSSID.length && [title isEqualToString:JBOWiFiCurrentSSID];
        BOOL oldCurrent = [objc_getAssociatedObject(self, &JBOCellIsCurrentKey) boolValue];
        BOOL changed = (oldCurrent != current);
        if (changed) {
            objc_setAssociatedObject(self, &JBOCellIsCurrentKey, @(current), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (current && JBOWiFiPrefix.length) {
            NSString *oldPrefix = objc_getAssociatedObject(self, &JBOCellPrefixKey);
            if (![oldPrefix isEqualToString:JBOWiFiPrefix]) {
                objc_setAssociatedObject(self, &JBOCellPrefixKey, JBOWiFiPrefix, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                changed = YES;
            }
        }
        if (changed) [self setNeedsLayout];
    } @catch (NSException *e) {}
}

static char JBOWiFiNetworkMapKey;
static id JBONetworkForTitle(id controller, NSString *title) {
    if (!title.length) return nil;
    id all = nil;
    @try { all = [controller valueForKey:@"allNetworks"]; } @catch (NSException *e) {}
    NSArray *allArr = [all isKindOfClass:NSArray.class] ? (NSArray *)all : nil;
    NSDictionary *cached = objc_getAssociatedObject(controller, &JBOWiFiNetworkMapKey);
    if (cached && allArr && cached[@"array"] == allArr &&
        [cached[@"count"] unsignedIntegerValue] == allArr.count) {
        return cached[@"map"][title];
    }
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"allNetworks", @"infraNetworks", @"knownNetworks", @"popularNetworks", @"unconfiguredNetworks", @"adhocNetworks"]) {
        @try {
            id arr = [controller valueForKey:key];
            if (![arr isKindOfClass:NSArray.class]) continue;
            for (id n in (NSArray *)arr) {
                NSString *s = JBONetworkSSID(n);
                if (s.length && !map[s]) map[s] = n;
            }
        } @catch (NSException *e) {}
    }
    if (allArr) {
        NSDictionary *wrapper = @{@"array": allArr, @"count": @(allArr.count), @"map": map};
        objc_setAssociatedObject(controller, &JBOWiFiNetworkMapKey, wrapper, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return map[title];
}

static UITableViewCell *(*JBOOrigWiFiCellForRow)(id, SEL, UITableView *, NSIndexPath *) = NULL;
static UITableViewCell *JBOHookedWiFiCellForRow(id self, SEL _cmd, UITableView *table, NSIndexPath *path) {
    UITableViewCell *cell = JBOOrigWiFiCellForRow ? JBOOrigWiFiCellForRow(self, _cmd, table, path) : nil;
    @try {
        if (!cell || !NSThread.isMainThread) return cell;
        id net = nil;
        @try {
            id curPath = [(JBOWFAirportViewController *)self _currentNetworkCellIndexPath];
            if (curPath && [curPath isEqual:path]) net = [(JBOWFAirportViewController *)self currentNetwork];
        } @catch (NSException *e) {}
        NSString *title = nil;
        @try {
            if ([cell respondsToSelector:@selector(title)]) title = [(JBOWFNetworkListCell *)cell title];
        } @catch (NSException *e) {}
        if (!title.length) {
            @try { title = [(UITableViewCell *)cell textLabel].text; } @catch (NSException *e) {}
        }
        if (!net && title.length) net = JBONetworkForTitle(self, title);
        NSString *prefix = net ? JBOPrefixForNetwork(net) : nil;
        BOOL isCurrent = NO;
        if (net && JBOWiFiCurrentSSID.length) {
            NSString *s = JBONetworkSSID(net);
            if (s.length && [s isEqualToString:JBOWiFiCurrentSSID]) isCurrent = YES;
        }
        if (!prefix.length && isCurrent) prefix = JBOWiFiPrefix;
        if (!net && title.length && JBOWiFiCurrentSSID.length && [title isEqualToString:JBOWiFiCurrentSSID]) {
            isCurrent = YES;
            if (!prefix.length) prefix = JBOWiFiPrefix;
        }
        objc_setAssociatedObject(cell, &JBOCellIsCurrentKey, @(isCurrent), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(cell, &JBOCellPrefixKey, prefix, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell setNeedsLayout];
    } @catch (NSException *e) {}
    return cell;
}

static void (*JBOOrigCellLayoutSubviews)(id, SEL) = NULL;
static void JBOHookedCellLayoutSubviews(id self, SEL _cmd) {
    if (JBOOrigCellLayoutSubviews) JBOOrigCellLayoutSubviews(self, _cmd);
    @try { JBOUpdateSmallQRForCell(self); } @catch (NSException *e) {}
}

// 设置根页「无线局域网」行的右侧详情由 PSUIPrefsListController 的 wifiNetwork: 返回。
// 在原来的 WiFi 名字前加上「WiFi5 · 信道48  」。
static id (*JBOOrigWiFiNetworkGetter)(id, SEL, id) = NULL;
static id JBOHookedWiFiNetworkGetter(id self, SEL _cmd, id specifier) {
    id value = JBOOrigWiFiNetworkGetter ? JBOOrigWiFiNetworkGetter(self, _cmd, specifier) : nil;
    @try {
        if (!NSThread.isMainThread || !JBOControls.sharedControls.wifiInfoEnabled) return value;
        if (![value isKindOfClass:NSString.class] || ![(NSString *)value length]) return value;

        // 设置根页自带 WiFi 状态监视器，里面的 currentNetwork 就是当前网络的 WFNetworkScanRecord。
        id net = nil;
        @try {
            id monitor = [self valueForKey:@"_wifiStateMonitor"];
            if ([monitor respondsToSelector:@selector(currentNetwork)]) net = [(JBOWFWiFiStateMonitor *)monitor currentNetwork];
        } @catch (NSException *e) {}
        if (!net) {
            @try {
                Class clientClass = NSClassFromString(@"WFClient");
                if (clientClass && [clientClass respondsToSelector:@selector(sharedInstance)]) {
                    id client = [clientClass performSelector:@selector(sharedInstance)];
                    id iface = [client valueForKey:@"interface"];
                    if ([iface respondsToSelector:@selector(currentNetwork)]) net = [iface currentNetwork];
                }
            } @catch (NSException *e) {}
        }
        if (net) JBOUpdateWiFiFromNetwork(net);

        NSString *ssid = (NSString *)value;
        // 只返回 WiFi 名称，WiFi 代际与信道由根页单元格下方的小字显示。
        if (JBOWiFiPrefix.length && JBOWiFiCurrentSSID.length && [ssid isEqualToString:JBOWiFiCurrentSSID]) {
            return ssid;
        }
    } @catch (NSException *e) {}
    return value;
}

static void (*JBOOrigSetCurrentNetwork)(id, SEL, id) = NULL;
static void JBOHookedSetCurrentNetwork(id self, SEL _cmd, id network) {
    if (JBOOrigSetCurrentNetwork) JBOOrigSetCurrentNetwork(self, _cmd, network);
    JBOUpdateWiFiFromNetwork(network);
}

static void (*JBOOrigSetCurrentNetwork3)(id, SEL, id, id, unsigned long long) = NULL;
static void JBOHookedSetCurrentNetwork3(id self, SEL _cmd, id network, id previous, unsigned long long reason) {
    if (JBOOrigSetCurrentNetwork3) JBOOrigSetCurrentNetwork3(self, _cmd, network, previous, reason);
    @try {
        id cur = [(JBOWFAirportViewController *)self currentNetwork];
        JBOUpdateWiFiFromNetwork(cur ?: network);
    } @catch (NSException *e) {
        JBOUpdateWiFiFromNetwork(network);
    }
}

#pragma mark - Hook installation

static BOOL JBOGeneralHooksInstalled = NO;
static void JBOEnsureGeneralHooks(void) {
    if (JBOGeneralHooksInstalled) return;
    Class general = objc_getClass("PSGGeneralController");
    if (!general) return;
    JBOGeneralHooksInstalled = YES;
    MSHookMessageEx(general, @selector(specifiers), (IMP)JBOHookedGeneralSpecifiers, (IMP *)&JBOOrigGeneralSpecifiers);
    MSHookMessageEx(general, @selector(viewWillAppear:), (IMP)JBOHookedGeneralWillAppear, (IMP *)&JBOOrigGeneralWillAppear);
    os_log(JBOLog(), "LurosGeneralHook installed");
}

static BOOL JBOWiFiHooksInstalled = NO;
static BOOL JBOWiFiGetterHooksInstalled = NO;
static void JBOEnsureWiFiHooks(void) {
    if (!JBOWiFiHooksInstalled) {
        Class cell = objc_getClass("WFNetworkListCell");
        Class vc = objc_getClass("WFAirportViewController");
        if (cell && vc) {
            JBOWiFiHooksInstalled = YES;
            MSHookMessageEx(cell, @selector(setTitle:), (IMP)JBOHookedCellSetTitle, (IMP *)&JBOOrigCellSetTitle);
            MSHookMessageEx(cell, @selector(layoutSubviews), (IMP)JBOHookedCellLayoutSubviews, (IMP *)&JBOOrigCellLayoutSubviews);
            MSHookMessageEx(vc, @selector(tableView:cellForRowAtIndexPath:), (IMP)JBOHookedWiFiCellForRow, (IMP *)&JBOOrigWiFiCellForRow);
            MSHookMessageEx(vc, @selector(setCurrentNetwork:), (IMP)JBOHookedSetCurrentNetwork, (IMP *)&JBOOrigSetCurrentNetwork);
            MSHookMessageEx(vc, @selector(setCurrentNetwork:previousNetwork:reason:), (IMP)JBOHookedSetCurrentNetwork3, (IMP *)&JBOOrigSetCurrentNetwork3);
            os_log(JBOLog(), "LurosWiFiHook installed");
        }
    }
    if (!JBOWiFiGetterHooksInstalled) {
        Class root = objc_getClass("PSUIPrefsListController");
        if (root && class_getInstanceMethod(root, @selector(wifiNetwork:))) {
            JBOWiFiGetterHooksInstalled = YES;
            MSHookMessageEx(root, @selector(wifiNetwork:), (IMP)JBOHookedWiFiNetworkGetter, (IMP *)&JBOOrigWiFiNetworkGetter);
            os_log(JBOLog(), "LurosWiFiGetterHook installed");
        }
    }
}

static void JBOImageAdded(const struct mach_header *mh, intptr_t slide) {
    if (JBOGeneralHooksInstalled && JBOWiFiHooksInstalled && JBOWiFiGetterHooksInstalled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        JBOEnsureGeneralHooks();
        JBOEnsureWiFiHooks();
    });
}

__attribute__((constructor)) static void JBOInitialize(void) {
    @autoreleasepool {
        os_log(JBOLog(), "LurosLoaded %{public}s in %{public}s", LUROS_BUILD_ID, getprogname());
        // 预先载入 WiFiSettings / WiFiKit，保证设置根页与无线局域网页的类都能立即挂钩。
        dlopen("/System/Library/PreferenceBundles/WiFiSettings.bundle/WiFiSettings", RTLD_LAZY);
        dlopen("/System/Library/PrivateFrameworks/WiFiKit.framework/WiFiKit", RTLD_LAZY);
        dlopen("/System/Library/PrivateFrameworks/WiFiKitUI.framework/WiFiKitUI", RTLD_LAZY);
        JBOEnsureGeneralHooks();
        JBOEnsureWiFiHooks();
        _dyld_register_func_for_add_image(JBOImageAdded);
        // 设置启动后在后台提前读取当前网络并生成二维码底图，进入无线局域网页时直接命中缓存。
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            @try {
                if (!JBOControls.sharedControls.wifiInfoEnabled) return;
                id net = nil;
                Class clientClass = NSClassFromString(@"WFClient");
                if (clientClass && [clientClass respondsToSelector:@selector(sharedInstance)]) {
                    id client = [clientClass performSelector:@selector(sharedInstance)];
                    id iface = [client valueForKey:@"interface"];
                    if ([iface respondsToSelector:@selector(currentNetwork)]) net = [iface currentNetwork];
                }
                if (net) JBOUpdateWiFiFromNetwork(net);
            } @catch (NSException *e) {}
        });

        NSOperatingSystemVersion v=NSProcessInfo.processInfo.operatingSystemVersion;
        BOOL supported=(v.majorVersion==15 || v.majorVersion==16 || (v.majorVersion==17 && (v.minorVersion<3 || (v.minorVersion==3 && v.patchVersion<=1))));
        Class root=NSClassFromString(@"PSUIPrefsListController");
        if (supported && root && [root isSubclassOfClass:PSListController.class]) {
            SEL factory=NSSelectorFromString(@"specifiersFromEntry:sourcePreferenceLoaderBundlePath:title:");
            if (class_getInstanceMethod(PSListController.class, factory)) {
                MSHookMessageEx(PSListController.class, factory, (IMP)JBOHookedSpecifiersFromEntry, (IMP *)&JBOOrigSpecifiersFromEntry);
            }
            MSHookMessageEx(root, @selector(specifierAtIndexPath:), (IMP)JBOHookedSpecifierAtIndexPath, (IMP *)&JBOOrigSpecifierAtIndexPath);
            MSHookMessageEx(root, @selector(specifiers), (IMP)JBOHookedRootSpecifiers, (IMP *)&JBOOrigRootSpecifiers);
            MSHookMessageEx(root, @selector(tableView:heightForRowAtIndexPath:), (IMP)JBOHookedHeightForRow, (IMP *)&JBOOrigHeightForRow);
            MSHookMessageEx(root, @selector(tableView:estimatedHeightForRowAtIndexPath:), (IMP)JBOHookedEstimatedHeightForRow, (IMP *)&JBOOrigEstimatedHeightForRow);
            MSHookMessageEx(root, @selector(tableView:cellForRowAtIndexPath:), (IMP)JBOHookedCellForRow, (IMP *)&JBOOrigCellForRow);
            MSHookMessageEx(root, @selector(tableView:heightForHeaderInSection:), (IMP)JBOHookedHeightForHeader, (IMP *)&JBOOrigHeightForHeader);
            MSHookMessageEx(root, @selector(tableView:viewForHeaderInSection:), (IMP)JBOHookedViewForHeader, (IMP *)&JBOOrigViewForHeader);
            MSHookMessageEx(root, @selector(tableView:heightForFooterInSection:), (IMP)JBOHookedHeightForFooter, (IMP *)&JBOOrigHeightForFooter);
            MSHookMessageEx(root, @selector(tableView:viewForFooterInSection:), (IMP)JBOHookedViewForFooter, (IMP *)&JBOOrigViewForFooter);
            MSHookMessageEx(root, @selector(viewWillAppear:), (IMP)JBOHookedViewWillAppear, (IMP *)&JBOOrigViewWillAppear);
            MSHookMessageEx(root, @selector(viewDidAppear:), (IMP)JBOHookedViewDidAppear, (IMP *)&JBOOrigViewDidAppear);
            MSHookMessageEx(root, @selector(viewWillDisappear:), (IMP)JBOHookedViewWillDisappear, (IMP *)&JBOOrigViewWillDisappear);
            MSHookMessageEx(root, @selector(viewDidLayoutSubviews), (IMP)JBOHookedViewDidLayoutSubviews, (IMP *)&JBOOrigViewDidLayoutSubviews);
            MSHookMessageEx(root, @selector(tableView:didSelectRowAtIndexPath:), (IMP)JBOHookedDidSelectRow, (IMP *)&JBOOrigDidSelectRow);
            SEL willSel = @selector(tableView:willDisplayCell:forRowAtIndexPath:);
            if (class_getInstanceMethod(root, willSel)) {
                MSHookMessageEx(root, willSel, (IMP)JBORootWillDisplayHook, (IMP *)&JBOOrigRootWillDisplay);
            } else {
                class_addMethod(root, willSel, (IMP)JBORootWillDisplayHook, "v@:@@@");
            }
            class_addMethod(root, NSSelectorFromString(@"jboOpenOrganizer"), (IMP)JBONewOpenOrganizer, "v@:");
            class_addMethod(root, NSSelectorFromString(@"jboOpenApplications"), (IMP)JBONewOpenApplications, "v@:");
        }
    }
}
