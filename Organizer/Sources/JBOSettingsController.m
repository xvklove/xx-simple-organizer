#import "JBOSettingsController.h"
#import "JBOControls.h"
#import "JBOCore.h"

// Corner radii are clamped to half of the short edge before reaching CoreGraphics;
// an oversized or negative radius asserts inside _CGHandleAssert on device.
static CGFloat JBOClampedRadius(CGFloat radius, CGSize size) {
    if (!isfinite(radius) || !isfinite(size.width) || !isfinite(size.height)) return 0;
    if (size.width <= 0 || size.height <= 0) return 0;
    CGFloat limit=MIN(size.width, size.height)/2.0;
    return MAX(0, MIN(radius, limit));
}

static UIColor *JBONeonCyan(void) {
    return [UIColor colorWithRed:0.0 green:0.88 blue:1.0 alpha:1.0];
}
static UIColor *JBONeonPurple(void) {
    return [UIColor colorWithRed:0.58 green:0.35 blue:1.0 alpha:1.0];
}
static UIColor *JBONeonGreen(void) {
    return [UIColor colorWithRed:0.25 green:1.0 blue:0.55 alpha:1.0];
}
static UIColor *JBOTextPrimary(void) {
    return [UIColor colorWithRed:0.94 green:0.97 blue:1.0 alpha:1.0];
}
static UIColor *JBOTextSecondary(void) {
    return [UIColor colorWithRed:0.62 green:0.72 blue:0.86 alpha:1.0];
}

#pragma mark - backdrop

@interface JBOGlassBackdropView : UIView
@end

@implementation JBOGlassBackdropView {
    CAGradientLayer *_base;
    CAGradientLayer *_glow;
    CAGradientLayer *_glow2;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.userInteractionEnabled=NO;
        self.clipsToBounds=YES;
        _base=[CAGradientLayer layer];
        _base.startPoint=CGPointMake(0,0);
        _base.endPoint=CGPointMake(1,1);
        [self.layer addSublayer:_base];
        _glow=[CAGradientLayer layer];
        _glow.type=kCAGradientLayerRadial;
        _glow.startPoint=CGPointMake(0.5,0.5);
        _glow.endPoint=CGPointMake(1,1);
        [self.layer addSublayer:_glow];
        _glow2=[CAGradientLayer layer];
        _glow2.type=kCAGradientLayerRadial;
        _glow2.startPoint=CGPointMake(0.5,0.5);
        _glow2.endPoint=CGPointMake(1,1);
        [self.layer addSublayer:_glow2];
        [self jboApplyColors];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _base.frame=self.bounds;
    CGFloat w=self.bounds.size.width, h=self.bounds.size.height;
    _glow.frame=CGRectMake(w*0.30, -h*0.22, w*1.05, h*0.80);
    _glow2.frame=CGRectMake(-w*0.45, h*0.42, w*1.10, h*0.85);
}
- (void)jboApplyColors {
    _base.colors=@[(id)[UIColor colorWithRed:0.015 green:0.025 blue:0.055 alpha:1].CGColor,
        (id)[UIColor colorWithRed:0.035 green:0.055 blue:0.13 alpha:1].CGColor,
        (id)[UIColor colorWithRed:0.025 green:0.02 blue:0.075 alpha:1].CGColor];
    _base.locations=@[@0,@0.55,@1];
    _glow.colors=@[(id)[UIColor colorWithRed:0.0 green:0.82 blue:1.0 alpha:0.30].CGColor,
        (id)[UIColor clearColor].CGColor];
    _glow.locations=@[@0,@1];
    _glow2.colors=@[(id)[UIColor colorWithRed:0.50 green:0.28 blue:1.0 alpha:0.26].CGColor,
        (id)[UIColor clearColor].CGColor];
    _glow2.locations=@[@0,@1];
}
@end

#pragma mark - glass card

typedef NS_ENUM(NSInteger, JBOGlassEdge) {
    JBOGlassEdgeSingle=0,
    JBOGlassEdgeTop,
    JBOGlassEdgeMiddle,
    JBOGlassEdgeBottom
};

@interface JBOGlassCardView : UIView
@property(nonatomic) JBOGlassEdge edge;
@end

@implementation JBOGlassCardView {
    CAGradientLayer *_sheen;
    CAShapeLayer *_stroke;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.layer.cornerCurve=kCACornerCurveContinuous;
        self.layer.masksToBounds=YES;
        _sheen=[CAGradientLayer layer];
        _sheen.startPoint=CGPointMake(0,0);
        _sheen.endPoint=CGPointMake(0.25,1);
        [self.layer addSublayer:_sheen];
        _stroke=[CAShapeLayer layer];
        _stroke.fillColor=UIColor.clearColor.CGColor;
        _stroke.lineWidth=1;
        [self.layer addSublayer:_stroke];
        [self jboApplyColors];
    }
    return self;
}
- (void)setEdge:(JBOGlassEdge)edge {
    _edge=edge;
    [self setNeedsLayout];
}
- (UIRectCorner)jboCorners {
    switch (self.edge) {
        case JBOGlassEdgeTop: return UIRectCornerTopLeft|UIRectCornerTopRight;
        case JBOGlassEdgeBottom: return UIRectCornerBottomLeft|UIRectCornerBottomRight;
        case JBOGlassEdgeMiddle: return 0;
        case JBOGlassEdgeSingle:
        default: return UIRectCornerAllCorners;
    }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat radius=JBOClampedRadius(24, self.bounds.size);
    self.layer.cornerRadius=radius;
    switch (self.edge) {
        case JBOGlassEdgeTop: self.layer.maskedCorners=kCALayerMinXMinYCorner|kCALayerMaxXMinYCorner; break;
        case JBOGlassEdgeBottom: self.layer.maskedCorners=kCALayerMinXMaxYCorner|kCALayerMaxXMaxYCorner; break;
        case JBOGlassEdgeMiddle: self.layer.maskedCorners=0; break;
        case JBOGlassEdgeSingle:
        default: self.layer.maskedCorners=kCALayerMinXMinYCorner|kCALayerMaxXMinYCorner|kCALayerMinXMaxYCorner|kCALayerMaxXMaxYCorner; break;
    }
    _sheen.frame=CGRectMake(0,0,self.bounds.size.width, MAX(0, self.bounds.size.height*0.6));
    CGRect strokeRect=CGRectInset(self.bounds, 0.5, 0.5);
    UIRectCorner corners=[self jboCorners];
    if (corners==0) {
        _stroke.path=[UIBezierPath bezierPathWithRect:strokeRect].CGPath;
    } else {
        _stroke.path=[UIBezierPath bezierPathWithRoundedRect:strokeRect byRoundingCorners:corners cornerRadii:CGSizeMake(radius, radius)].CGPath;
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (previous.userInterfaceStyle!=self.traitCollection.userInterfaceStyle) [self jboApplyColors];
}
- (void)jboApplyColors {
    self.backgroundColor=[UIColor colorWithRed:0.045 green:0.075 blue:0.145 alpha:0.94];
    _sheen.colors=@[(id)[UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.17].CGColor,
        (id)[UIColor clearColor].CGColor];
    _sheen.locations=@[@0,@1];
    _stroke.strokeColor=[UIColor colorWithRed:0.0 green:0.88 blue:1.0 alpha:0.42].CGColor;
    _stroke.lineWidth=1.0;
}
@end

#pragma mark - cells

@interface JBOGlassCell : UITableViewCell
@property(nonatomic,strong) JBOGlassCardView *card;
@property(nonatomic,strong) UIImageView *iconView;
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UILabel *subtitleLabel;
@property(nonatomic,strong) UILabel *pillLabel;
@property(nonatomic,strong) UIImageView *chevronView;
@property(nonatomic,strong) UIView *divider;
@property(nonatomic) CGFloat iconMaxSide;
@end

@implementation JBOGlassCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self=[super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])) {
        self.backgroundColor=UIColor.clearColor;
        self.contentView.backgroundColor=UIColor.clearColor;
        self.selectionStyle=UITableViewCellSelectionStyleNone;
        self.clipsToBounds=NO;
        _card=[[JBOGlassCardView alloc] initWithFrame:CGRectZero];
        [self.contentView addSubview:_card];
        _iconView=[[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.contentMode=UIViewContentModeScaleAspectFit;
        _iconView.layer.cornerCurve=kCACornerCurveContinuous;
        _iconView.clipsToBounds=YES;
        [_card addSubview:_iconView];
        _titleLabel=[[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        _titleLabel.adjustsFontForContentSizeCategory=YES;
        _titleLabel.textColor=JBOTextPrimary();
        _titleLabel.numberOfLines=0;
        _titleLabel.lineBreakMode=NSLineBreakByWordWrapping;
        [_card addSubview:_titleLabel];
        _subtitleLabel=[[UILabel alloc] initWithFrame:CGRectZero];
        _subtitleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        _subtitleLabel.adjustsFontForContentSizeCategory=YES;
        _subtitleLabel.textColor=JBOTextSecondary();
        _subtitleLabel.numberOfLines=0;
        _subtitleLabel.lineBreakMode=NSLineBreakByWordWrapping;
        [_card addSubview:_subtitleLabel];
        _pillLabel=[[UILabel alloc] initWithFrame:CGRectZero];
        _pillLabel.font=[UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        _pillLabel.textColor=JBONeonCyan();
        _pillLabel.textAlignment=NSTextAlignmentCenter;
        _pillLabel.clipsToBounds=YES;
        _pillLabel.layer.cornerCurve=kCACornerCurveContinuous;
        _pillLabel.layer.borderWidth=1;
        [_card addSubview:_pillLabel];
        _chevronView=[[UIImageView alloc] initWithImage:nil];
        _chevronView.tintColor=UIColor.tertiaryLabelColor;
        _chevronView.contentMode=UIViewContentModeCenter;
        [_card addSubview:_chevronView];
        _divider=[[UIView alloc] initWithFrame:CGRectZero];
        _divider.backgroundColor=[JBONeonCyan() colorWithAlphaComponent:0.16];
        [_card addSubview:_divider];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=self.contentView.bounds.size.width;
    CGFloat h=self.contentView.bounds.size.height;
    _card.frame=CGRectMake(16, 0, MAX(0, w-32), h);
    CGFloat pad=16;
    CGFloat cardW=CGRectGetMaxX(_card.bounds);
    CGFloat iconSide=MIN(self.iconMaxSide>0 ? self.iconMaxSide : 38, MAX(0, h-26));
    _iconView.frame=CGRectMake(pad, (h-iconSide)/2.0, iconSide, iconSide);
    _iconView.layer.cornerRadius=JBOClampedRadius(iconSide*0.28, _iconView.bounds.size);
    CGFloat textX=pad;
    if (_iconView.image) {
        textX=CGRectGetMaxX(_iconView.frame)+12;
    } else {
        _iconView.frame=CGRectZero;
    }
    CGFloat right=pad;
    if (_chevronView.image) {
        _chevronView.frame=CGRectMake(cardW-pad-8, (h-16)/2.0, 8, 16);
        right=40;
    } else {
        _chevronView.frame=CGRectZero;
    }
    if (_pillLabel.text.length) {
        CGSize pill=[_pillLabel sizeThatFits:CGSizeMake(180, h)];
        CGFloat pillH=MIN(26, MAX(0, h-20));
        CGFloat pillW=ceil(pill.width)+18;
        _pillLabel.frame=CGRectMake(cardW-pad-pillW, (h-pillH)/2.0, pillW, pillH);
        _pillLabel.layer.cornerRadius=JBOClampedRadius(pillH/2.0, _pillLabel.bounds.size);
        right=MAX(right, pillW+26);
    } else {
        _pillLabel.frame=CGRectZero;
    }
    CGFloat textW=MAX(0, cardW-textX-pad-right);
    CGSize titleSize=[_titleLabel sizeThatFits:CGSizeMake(textW, 1000)];
    CGFloat titleH=ceil(titleSize.height);
    CGSize subSize=CGSizeZero;
    if (_subtitleLabel.text.length) subSize=[_subtitleLabel sizeThatFits:CGSizeMake(textW, 1000)];
    CGFloat subH=ceil(subSize.height);
    CGFloat gap=(titleH>0 && subH>0) ? 3.0 : 0.0;
    CGFloat total=titleH+gap+subH;
    CGFloat y=MAX(6.0, (h-total)/2.0);
    _titleLabel.frame=CGRectMake(textX, y, textW, titleH);
    _subtitleLabel.frame=subH>0 ? CGRectMake(textX, y+titleH+gap, textW, subH) : CGRectZero;
    _divider.frame=_divider.hidden ? CGRectZero : CGRectMake(textX, h-0.5, MAX(0, cardW-textX-pad), 0.5);
}
@end

#pragma mark - controller

static UIColor *JBOSettingsAccent(void) {
    return JBONeonCyan();
}

@interface JBOSettingsController () <UITableViewDataSource,UITableViewDelegate>
@property(nonatomic,strong) UITableView *jboTable;
@property(nonatomic) BOOL jboReloadScheduled;
@end

@implementation JBOSettingsController
- (void)loadView {
    self.jboTable=[[UITableView alloc] initWithFrame:UIScreen.mainScreen.bounds style:UITableViewStyleGrouped];
    self.jboTable.dataSource=self; self.jboTable.delegate=self;
    self.jboTable.rowHeight=UITableViewAutomaticDimension;
    self.jboTable.estimatedRowHeight=64;
    self.jboTable.backgroundColor=UIColor.clearColor;
    self.jboTable.separatorStyle=UITableViewCellSeparatorStyleNone;
    self.jboTable.tintColor=JBOSettingsAccent();
    self.jboTable.showsVerticalScrollIndicator=NO;
    self.jboTable.indicatorStyle=UIScrollViewIndicatorStyleWhite;
    self.jboTable.contentInset=UIEdgeInsetsMake(4, 0, 24, 0);
    self.jboTable.backgroundView=[[JBOGlassBackdropView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.view=self.jboTable;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=@"xx简化归类";
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(jboControlsChanged:)
        name:JBOControlsDidChangeNotification object:JBOControls.sharedControls];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self jboRequestReload]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)jboControlsChanged:(NSNotification *)note { [self jboRequestReload]; }
- (void)jboRequestReload {
    if (self.jboReloadScheduled) return;
    self.jboReloadScheduled=YES; __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_main_queue(),^{
        JBOSettingsController *host=weakSelf;
        if (!host) return;
        host.jboReloadScheduled=NO;
        [host.jboTable reloadData];
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return 4; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (section==1) return 3;
    if (section==2) return 2;
    return 1;
}
- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section==0) return 144;
    if (path.section==1) return 76;
    if (path.section==2) return 98;
    return 92;
}
- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section { return section==0 ? 8 : 24; }
- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    if (section==1) return @"归类";
    if (section==2) return @"增强功能";
    return nil;
}
- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    if (section==1 || section==2) return nil;
    return [[UIView alloc] initWithFrame:CGRectZero];
}
- (void)tableView:(UITableView *)table willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    if (![view isKindOfClass:UITableViewHeaderFooterView.class]) return;
    UITableViewHeaderFooterView *header=(UITableViewHeaderFooterView *)view;
    header.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    header.textLabel.textColor=JBONeonCyan();
}
- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    if (section==3) return @"iOS 15.0–17.3.1 · xx";
    return nil;
}
- (void)tableView:(UITableView *)table willDisplayFooterView:(UIView *)view forSection:(NSInteger)section {
    if (![view isKindOfClass:UITableViewHeaderFooterView.class]) return;
    UITableViewHeaderFooterView *footer=(UITableViewHeaderFooterView *)view;
    footer.textLabel.textColor=JBOTextSecondary();
    footer.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
}
- (JBOGlassCell *)jboCellForTable:(UITableView *)table edge:(JBOGlassEdge)edge {
    NSString *identifier=[NSString stringWithFormat:@"JBOGlass%ld",(long)edge];
    JBOGlassCell *cell=[table dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell=[[JBOGlassCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    cell.card.edge=edge;
    cell.iconMaxSide=0;
    cell.iconView.image=nil; cell.iconView.hidden=NO;
    cell.iconView.tintColor=nil; cell.iconView.backgroundColor=UIColor.clearColor;
    cell.iconView.contentMode=UIViewContentModeScaleAspectFit;
    cell.titleLabel.text=nil; cell.subtitleLabel.text=nil; cell.pillLabel.text=nil;
    cell.titleLabel.font=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:[UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]
        compatibleWithTraitCollection:table.traitCollection];
    cell.titleLabel.textColor=JBOTextPrimary();
    cell.subtitleLabel.font=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote]
        scaledFontForFont:[UIFont systemFontOfSize:13 weight:UIFontWeightRegular]
        compatibleWithTraitCollection:table.traitCollection];
    cell.subtitleLabel.textColor=JBOTextSecondary();
    cell.pillLabel.backgroundColor=UIColor.clearColor;
    cell.pillLabel.layer.borderColor=[JBONeonCyan() colorWithAlphaComponent:0.35].CGColor;
    cell.chevronView.image=nil; cell.chevronView.tintColor=JBOTextSecondary(); cell.accessoryView=nil;
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    cell.divider.hidden=YES;
    return cell;
}
- (UIImage *)jboAsset:(NSString *)name side:(CGFloat)side {
    NSString *file=[NSString stringWithFormat:@"/Library/Application Support/JBOOrganizer/%@",name];
    UIImage *image=[UIImage imageWithContentsOfFile:JBOJBPath(file)];
    if (!image) return nil;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side,side)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0,0,side,side)];
    }];
}
- (UIImage *)jboSymbol:(NSString *)name pointSize:(CGFloat)size {
    UIImageSymbolConfiguration *config=[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold];
    return [UIImage systemImageNamed:name withConfiguration:config];
}
- (BOOL)jboMasterOn { return [JBOControls.sharedControls enabledForControl:JBOControlMaster]; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    JBOControls *controls=JBOControls.sharedControls;
    if (path.section==0) {
        JBOGlassCell *cell=[self jboCellForTable:table edge:JBOGlassEdgeSingle];
        cell.iconMaxSide=60;
        cell.titleLabel.text=@"xx简化归类";
        cell.titleLabel.font=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle1]
            scaledFontForFont:[UIFont systemFontOfSize:28 weight:UIFontWeightBold]
            compatibleWithTraitCollection:table.traitCollection];
        cell.subtitleLabel.text=@"让设置井然有序 · 2.1.2";
        cell.subtitleLabel.font=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
            scaledFontForFont:[UIFont systemFontOfSize:15 weight:UIFontWeightRegular]
            compatibleWithTraitCollection:table.traitCollection];
        cell.iconView.image=[self jboAsset:@"PackageIcon@3x.png" side:60];
        cell.iconView.layer.cornerRadius=JBOClampedRadius(16, CGSizeMake(60,60));
        BOOL masterOn=[self jboMasterOn];
        cell.pillLabel.text=masterOn ? @"运行中" : @"已关闭";
        cell.pillLabel.textColor=masterOn ? JBONeonGreen() : JBOTextSecondary();
        cell.pillLabel.backgroundColor=masterOn
            ? [JBONeonGreen() colorWithAlphaComponent:0.15]
            : [JBOTextSecondary() colorWithAlphaComponent:0.12];
        cell.pillLabel.layer.borderColor=(masterOn
            ? [JBONeonGreen() colorWithAlphaComponent:0.5]
            : [JBOTextSecondary() colorWithAlphaComponent:0.35]).CGColor;
        return cell;
    }
    if (path.section==3) {
        JBOGlassCell *cell=[self jboCellForTable:table edge:JBOGlassEdgeSingle];
        cell.titleLabel.text=@"版本";
        cell.subtitleLabel.text=@"更新：github.com/xvklove/xx-simple-organizer\n源码基于 xiaohuoche1/JBPrefsOrganizer2";
        cell.pillLabel.text=@"2.1.2";
        cell.pillLabel.textColor=JBONeonCyan();
        cell.pillLabel.backgroundColor=[JBONeonCyan() colorWithAlphaComponent:0.10];
        cell.pillLabel.layer.borderColor=[JBONeonCyan() colorWithAlphaComponent:0.4].CGColor;
        cell.chevronView.image=[UIImage systemImageNamed:@"chevron.right"];
        cell.chevronView.tintColor=JBONeonCyan();
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
        return cell;
    }
    if (path.section==2) {
        JBOGlassEdge edge=path.row==0 ? JBOGlassEdgeTop : JBOGlassEdgeBottom;
        JBOGlassCell *cell=[self jboCellForTable:table edge:edge];
        JBOControlKind kind=path.row==0 ? JBOControlStorageUsage : JBOControlWiFiInfo;
        NSString *label=kind==JBOControlStorageUsage ? @"通用显示空间使用情况" : @"无线局域网显示 WiFi 与信道";
        cell.titleLabel.text=label;
        cell.divider.hidden=path.row==1;
        if (kind==JBOControlStorageUsage) {
            cell.iconView.image=[self jboSymbol:@"internaldrive" pointSize:19];
            cell.iconView.tintColor=JBOSettingsAccent();
            cell.iconView.backgroundColor=[JBOSettingsAccent() colorWithAlphaComponent:0.16];
            cell.iconView.contentMode=UIViewContentModeCenter;
            cell.subtitleLabel.text=@"在「设置 › 通用」显示储存空间已用 / 总计";
        } else {
            cell.iconView.image=[self jboSymbol:@"wifi" pointSize:19];
            cell.iconView.tintColor=JBONeonPurple();
            cell.iconView.backgroundColor=[JBONeonPurple() colorWithAlphaComponent:0.18];
            cell.iconView.contentMode=UIViewContentModeCenter;
            cell.subtitleLabel.text=@"在 WiFi 名称下方显示代际与信道";
        }
        UISwitch *toggle=[UISwitch new]; toggle.tag=kind; toggle.on=[controls enabledForControl:kind];
        toggle.onTintColor=JBOSettingsAccent();
        toggle.accessibilityLabel=label;
        toggle.accessibilityHint=kind==JBOControlStorageUsage
            ? @"在通用页面显示储存空间已用和总容量"
            : @"在无线局域网名称下方显示 WiFi 代际与信道";
        [toggle addTarget:self action:@selector(jboSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=toggle; return cell;
    }
    JBOGlassEdge edge=path.row==0 ? JBOGlassEdgeTop : (path.row==2 ? JBOGlassEdgeBottom : JBOGlassEdgeMiddle);
    JBOGlassCell *cell=[self jboCellForTable:table edge:edge];
    JBOControlKind kind=path.row==0 ? JBOControlMaster : (path.row==1 ? JBOControlPlugins : JBOControlApplications);
    NSString *label=kind==JBOControlMaster ? @"启用归类" : (kind==JBOControlPlugins ? @"插件归类" : @"应用归类");
    cell.titleLabel.text=label;
    cell.divider.hidden=path.row==2;
    if (kind==JBOControlMaster) {
        cell.iconView.image=[self jboAsset:@"PackageIcon@3x.png" side:36];
        cell.subtitleLabel.text=controls.masterEnabled ? @"关闭后恢复原生设置入口" : @"已关闭，分项状态保留";
    } else if (kind==JBOControlPlugins) {
        cell.iconView.image=[self jboAsset:@"Plugins@3x.png" side:36];
        cell.subtitleLabel.text=nil;
    } else {
        cell.iconView.image=[self jboAsset:@"Apps@3x.png" side:36];
        cell.subtitleLabel.text=nil;
    }
    if (kind!=JBOControlMaster && !controls.masterEnabled) cell.titleLabel.textColor=JBOTextSecondary();
    UISwitch *toggle=[UISwitch new]; toggle.tag=kind; toggle.on=[controls enabledForControl:kind];
    toggle.onTintColor=JBOSettingsAccent();
    toggle.enabled=kind==JBOControlMaster || controls.masterEnabled;
    toggle.accessibilityLabel=label;
    toggle.accessibilityHint=kind==JBOControlMaster ? @"控制所有归类，不删除已有数据" : @"关闭后恢复此类原生设置入口";
    [toggle addTarget:self action:@selector(jboSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView=toggle; return cell;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section!=3) return;
    NSURL *url=[NSURL URLWithString:@"https://github.com/xvklove/xx-simple-organizer/releases"];
    if (url) [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}
- (void)jboSwitchChanged:(UISwitch *)toggle {
    JBOControls *controls=JBOControls.sharedControls;
    if (![controls setEnabled:toggle.isOn forControl:(JBOControlKind)toggle.tag]) {
        [toggle setOn:[controls enabledForControl:(JBOControlKind)toggle.tag] animated:YES];
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"未能保存"
            message:@"开关未改变，请检查存储空间或目录权限后重试。" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }
    [self jboRequestReload];
}
@end

