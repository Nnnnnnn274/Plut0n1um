//  AppsUI.m - the "Apps" tab: choose an app, choose its tweaks, inject. (The work: AppInject.m.)
#import "AppInject.h"
#import "Bridge.h"
#import "Prefs.h"
#import "Sources.h"
#import "AppAppearance.h"

// The icons come from SpringBoard once per app and are kept as files; a row shows a gradient
// placeholder until its icon is there.
static UIImage *app_icon(NSString *bundle, void (^later)(UIImage *)) {
    static NSCache *cache; static dispatch_queue_t q; static NSString *dir; static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; q = dispatch_queue_create("jinsb.icons", DISPATCH_QUEUE_SERIAL);
        dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES)[0] stringByAppendingPathComponent:@"icons"]; [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]; });
    UIImage *known = [cache objectForKey:bundle]; if (known) { if (later) later(known); return known; }
    dispatch_async(q, ^{ @autoreleasepool {
        UIImage *i = [cache objectForKey:bundle]; NSString *p = [dir stringByAppendingPathComponent:[bundle stringByAppendingString:@".png"]];
        if (!i) { i = [UIImage imageWithContentsOfFile:p]; if (!i && !rl_app_icon(bundle, p)) i = [UIImage imageWithContentsOfFile:p]; if (i) { i = plut_rounded_image(i, 48); [cache setObject:i forKey:bundle]; } }
        if (i) dispatch_async(dispatch_get_main_queue(), ^{ if (later) later(i); }); } });
    static UIImage *blank; if (!blank) blank = plut_tile_image(@"app.fill", 48, 4);
    return blank;
}

// A row for an app: a 48 pt icon, the name, and a quiet line about its tweaks.
@interface AppCell : UITableViewCell
@property (nonatomic, strong, readonly) UIImageView *iconView;
@property (nonatomic, strong, readonly) UILabel *nameLabel, *detailLabel;
@end
@implementation AppCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if (!(self = [super initWithStyle:style reuseIdentifier:reuse])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleDefault;
    _iconView = [UIImageView new];
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.isAccessibilityElement = NO;
    _nameLabel = [UILabel new];
    _nameLabel.font = plut_font(16, UIFontWeightSemibold, YES);
    _nameLabel.textColor = UIColor.labelColor;
    _nameLabel.numberOfLines = 2;
    _detailLabel = [UILabel new];
    _detailLabel.font = plut_font(13, UIFontWeightMedium, YES);
    _detailLabel.textColor = [UIColor plut_textSecondary];
    _detailLabel.numberOfLines = 2;
    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _detailLabel]];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.spacing = 2;
    texts.alignment = UIStackViewAlignmentLeading;
    texts.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_iconView];
    [self.contentView addSubview:texts];
    UILayoutGuide *g = self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_iconView.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:g.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:48],
        [_iconView.heightAnchor constraintEqualToConstant:48],
        [_iconView.topAnchor constraintGreaterThanOrEqualToAnchor:g.topAnchor constant:12],
        [_iconView.bottomAnchor constraintLessThanOrEqualToAnchor:g.bottomAnchor constant:-12],
        [texts.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:13],
        [texts.trailingAnchor constraintLessThanOrEqualToAnchor:g.trailingAnchor],
        [texts.centerYAnchor constraintEqualToAnchor:g.centerYAnchor],
        [texts.topAnchor constraintGreaterThanOrEqualToAnchor:g.topAnchor constant:10],
        [texts.bottomAnchor constraintLessThanOrEqualToAnchor:g.bottomAnchor constant:-10],
        [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:72],
    ]];
    return self;
}
@end

// ---------------- one app ----------------
@interface AppPageController : UITableViewController
- (instancetype)initWithBundle:(NSString *)bundle name:(NSString *)name;
@end
@implementation AppPageController {
    NSString *_bundle, *_name;
    NSArray<NSDictionary *> *_tweaks;
    BOOL _busy;
    UIImageView *_heroIcon;
    UILabel *_heroSummary;
    UIButton *_injectButton;
}

- (instancetype)initWithBundle:(NSString *)bundle name:(NSString *)name {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { _bundle = [bundle copy]; _name = [name copy]; self.title = name; } return self;
}

- (UIView *)buildHeader {
    UIView *header = [UIView new];
    PlutBannerView *card = [[PlutBannerView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:card];

    _heroIcon = [[UIImageView alloc] initWithImage:plut_glass_tile_image(@"app.fill", 64)];
    _heroIcon.contentMode = UIViewContentModeScaleAspectFit;
    _heroIcon.translatesAutoresizingMaskIntoConstraints = NO;
    [_heroIcon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_heroIcon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *title = [UILabel new];
    title.text = _name;
    title.font = plut_font(24, UIFontWeightBold, YES);
    title.textColor = UIColor.whiteColor;
    title.numberOfLines = 2;
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    _heroSummary = [UILabel new];
    _heroSummary.font = plut_font(13, UIFontWeightMedium, NO);
    _heroSummary.textColor = [UIColor colorWithWhite:1 alpha:0.84];
    _heroSummary.numberOfLines = 2;
    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[title, _heroSummary]];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.spacing = 3;
    texts.alignment = UIStackViewAlignmentLeading;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_heroIcon, texts]];
    row.spacing = 14;
    row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:row];

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:header.topAnchor constant:8],
        [card.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16],
        [card.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-8],
        [_heroIcon.widthAnchor constraintEqualToConstant:64],
        [_heroIcon.heightAnchor constraintEqualToConstant:64],
        [row.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [row.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [row.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [row.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
    ]];

    __weak typeof(self) me = self;
    app_icon(_bundle, ^(UIImage *image) { typeof(self) s = me; if (s && image) s->_heroIcon.image = plut_rounded_image(image, 64); });
    return header;
}

- (void)reload {
    _tweaks = app_tweaks(_bundle);
    [self updateHeroSummary];
    _injectButton = nil;
    [self.tableView reloadData];
}

- (void)updateHeroSummary {
    NSUInteger n = _tweaks.count;
    if (!n) { _heroSummary.text = T(@"No tweak for this app is installed"); return; }
    NSString *count = [NSString stringWithFormat:n == 1 ? T(@"%lu tweak") : T(@"%lu tweaks"), (unsigned long)n];
    _heroSummary.text = app_is_running_tweaks(_bundle) ? [NSString stringWithFormat:@"%@ · %@", count, T(@"running")] : count;
}

- (void)updateInjectButton {
    if (!_injectButton) return;
    BOOL on = app_is_running_tweaks(_bundle);
    UIButtonConfiguration *conf = [UIButtonConfiguration filledButtonConfiguration];
    conf.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    conf.baseBackgroundColor = [UIColor plut_accent];
    conf.baseForegroundColor = UIColor.whiteColor;
    conf.imagePadding = 8;
    conf.contentInsets = NSDirectionalEdgeInsetsMake(14, 18, 14, 18);
    NSString *title = _busy ? T(@"Injecting…") : on ? T(@"Open") : T(@"Inject");
    if (_busy) {
        conf.showsActivityIndicator = YES;
    } else {
        conf.image = [UIImage systemImageNamed:on ? @"arrow.up.forward.app.fill" : @"bolt.fill"];
    }
    conf.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: plut_font(17, UIFontWeightBold, YES),
        NSForegroundColorAttributeName: UIColor.whiteColor,
    }];
    _injectButton.configuration = conf;
    _injectButton.enabled = !_busy;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    plut_style_table(self.tableView);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.tableHeaderView = [self buildHeader];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:SourcesChanged object:nil];
    [self reload];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self reload]; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; plut_size_table_header(self.tableView); }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s ? 1 : MAX(_tweaks.count, 1); }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return s ? nil : T(@"Tweaks"); }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s { return s ? T(@"The tweaks stay until the app is closed. Keep Plut0n1um open in the background.") : nil; }
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)view forSection:(NSInteger)s { plut_style_table_header(view); }
- (void)tableView:(UITableView *)tv willDisplayFooterView:(UIView *)view forSection:(NSInteger)s { plut_style_table_footer(view); }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.backgroundColor = UIColor.clearColor;
        cell.contentView.backgroundColor = UIColor.clearColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UIButton *button = [UIButton buttonWithConfiguration:[UIButtonConfiguration filledButtonConfiguration] primaryAction:nil];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [button addTarget:self action:@selector(injectTapped) forControlEvents:UIControlEventTouchUpInside];
        [cell.contentView addSubview:button];
        UILayoutGuide *g = cell.contentView.layoutMarginsGuide;
        [NSLayoutConstraint activateConstraints:@[
            [button.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
            [button.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
            [button.topAnchor constraintEqualToAnchor:g.topAnchor constant:4],
            [button.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-4],
            [button.heightAnchor constraintGreaterThanOrEqualToConstant:54],
        ]];
        _injectButton = button;
        [self updateInjectButton];
        return cell;
    }
    if (!_tweaks.count) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        plut_style_cell(cell);
        cell.textLabel.text = T(@"No tweak for this app is installed");
        cell.textLabel.font = plut_font(15, UIFontWeightMedium, NO);
        cell.textLabel.textColor = [UIColor plut_textSecondary];
        cell.textLabel.numberOfLines = 0;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    NSDictionary *p = _tweaks[ip.row]; NSString *identifier = p[@"id"]; BOOL settings = prefs_schema(identifier).count > 0;
    PlutPackageCell *cell = [[PlutPackageCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    plut_style_cell(cell);
    cell.selectionStyle = settings ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    cell.nameLabel.text = p[@"name"] ?: identifier;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if ([p[@"version"] isKindOfClass:NSString.class] && [p[@"version"] length]) [parts addObject:p[@"version"]];
    if (settings) [parts addObject:T(@"Settings")];
    cell.subLabel.text = [parts componentsJoinedByString:@" · "];
    cell.subLabel.hidden = cell.subLabel.text.length == 0;
    cell.iconView.image = plut_tile_image(@"puzzlepiece.extension.fill", 46, plut_palette_index(identifier));
    __weak PlutPackageCell *weak = cell; NSString *shown = cell.nameLabel.text;
    sources_icon(p, ^(UIImage *image) { PlutPackageCell *c = weak; if (!image || !c || ![c.nameLabel.text isEqualToString:shown]) return;
        c.iconView.image = plut_rounded_image(image, 46); });

    UISwitch *sw = [UISwitch new]; sw.on = rl_tweak_on(identifier); sw.onTintColor = [UIColor plut_accent];
    [sw addAction:[UIAction actionWithHandler:^(UIAction *a) { BOOL on = ((UISwitch *)a.sender).on; rl_tweak_set(identifier, on);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ tweak_script_set_active(identifier, on); }); }] forControlEvents:UIControlEventValueChanged];
    if (settings) {
        UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
        chevron.tintColor = [UIColor plut_textTertiary];
        [cell setAccessoryItems:@[sw, chevron]];
    } else [cell setAccessoryItems:@[sw]];
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (!ip.section) { if (!_tweaks.count) return; NSDictionary *p = _tweaks[ip.row]; if (!prefs_schema(p[@"id"]).count) return;
        TweakPrefsViewController *page = [[TweakPrefsViewController alloc] initWithTweak:p[@"id"]]; page.title = p[@"name"] ?: p[@"id"]; [self.navigationController pushViewController:page animated:YES]; return; }
}
- (void)injectTapped {
    if (_busy) return; _busy = YES; [self reload];
    __weak typeof(self) me = self;
    app_inject(_bundle, ^(NSString *error) { typeof(self) s = me; if (!s) return; s->_busy = NO; [s reload]; if (!error) return;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:s->_name message:error preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:T(@"OK") style:UIAlertActionStyleCancel handler:nil]]; [s presentViewController:a animated:YES completion:nil]; });
}
- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip { return !ip.section && _tweaks.count; }
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section || !_tweaks.count) return nil; NSString *identifier = _tweaks[ip.row][@"id"];
    return [UISwipeActionsConfiguration configurationWithActions:@[[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:T(@"Remove") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { sources_uninstall(identifier); done(YES); }]]];
}
@end

// ---------------- the apps ----------------
@implementation AppsViewController { NSArray<TargetApp *> *_with, *_others; }
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (UIView *)buildHeader {
    UIView *header = [UIView new];
    PlutBannerView *card = [[PlutBannerView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:card];

    UIImageView *icon = [[UIImageView alloc] initWithImage:plut_glass_tile_image(@"square.grid.2x2.fill", 46)];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *eyebrow = [UILabel new];
    eyebrow.attributedText = [[NSAttributedString alloc] initWithString:@"PLUTONIUM APPS" attributes:@{
        NSFontAttributeName: plut_font(10.5, UIFontWeightBold, YES),
        NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.76],
        NSKernAttributeName: @1.4,
    }];
    UILabel *title = [UILabel new];
    title.text = T(@"App Tweaks");
    title.font = plut_font(24, UIFontWeightBold, YES);
    title.textColor = UIColor.whiteColor;
    title.numberOfLines = 2;
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *titles = [[UIStackView alloc] initWithArrangedSubviews:@[eyebrow, title]];
    titles.axis = UILayoutConstraintAxisVertical;
    titles.spacing = 1;
    titles.alignment = UIStackViewAlignmentLeading;
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[icon, titles]];
    top.spacing = 12;
    top.alignment = UIStackViewAlignmentCenter;

    UILabel *detail = [UILabel new];
    detail.text = T(@"Pick an app, choose its tweaks and inject. They stay until the app closes.");
    detail.font = plut_font(13, UIFontWeightMedium, NO);
    detail.textColor = [UIColor colorWithWhite:1 alpha:0.84];
    detail.numberOfLines = 0;

    UIStackView *panel = [[UIStackView alloc] initWithArrangedSubviews:@[top, detail]];
    panel.axis = UILayoutConstraintAxisVertical;
    panel.spacing = 12;
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:panel];
    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:header.topAnchor constant:8],
        [card.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16],
        [card.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-8],
        [icon.widthAnchor constraintEqualToConstant:46],
        [icon.heightAnchor constraintEqualToConstant:46],
        [panel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [panel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [panel.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [panel.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
    ]];
    return header;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = T(@"Apps");
    plut_style_table(self.tableView);
    self.tableView.tableHeaderView = [self buildHeader];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:SourcesChanged object:nil];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self reload]; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; plut_size_table_header(self.tableView); }
- (void)reload {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<TargetApp *> *all = app_list(); NSMutableArray *with = [NSMutableArray array], *others = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set];
        for (TargetApp *a in all) { [seen addObject:a.bundle]; [app_tweaks(a.bundle).count ? with : others addObject:a]; }
        for (NSDictionary *p in sources_installed()) { NSString *b = p[@"app"]; if (![b isKindOfClass:NSString.class] || [seen containsObject:b]) continue; [seen addObject:b];       // before Inject the list of apps is empty
            TargetApp *a = [TargetApp new]; a.bundle = b; a.name = b; [with addObject:a]; }
        dispatch_async(dispatch_get_main_queue(), ^{ self->_with = with; self->_others = others; [self.tableView reloadData]; }); });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s ? _others.count : _with.count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return s ? (_others.count ? T(@"Other apps") : nil) : T(@"With tweaks"); }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s { return s ? nil : !g_rl_ready ? T(@"Tap Inject on the Log tab first.") : _with.count ? nil : T(@"Get app tweaks in Sources or import a package from Files."); }
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)view forSection:(NSInteger)s { plut_style_table_header(view); }
- (void)tableView:(UITableView *)tv willDisplayFooterView:(UIView *)view forSection:(NSInteger)s { plut_style_table_footer(view); }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    TargetApp *a = (ip.section ? _others : _with)[ip.row];
    AppCell *cell = [[AppCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    plut_style_cell(cell);
    cell.nameLabel.text = a.name;
    cell.iconView.image = plut_tile_image(@"app.fill", 48, plut_palette_index(a.bundle));
    __weak AppCell *shown = cell;
    UIImage *icon = app_icon(a.bundle, ^(UIImage *image) { if (image) shown.iconView.image = image; });
    cell.iconView.image = icon;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (!ip.section) {
        NSMutableArray *names = [NSMutableArray array]; for (NSDictionary *p in app_tweaks(a.bundle)) [names addObject:p[@"name"] ?: p[@"id"]];
        BOOL running = app_is_running_tweaks(a.bundle);
        cell.detailLabel.text = [NSString stringWithFormat:@"%@%@", [names componentsJoinedByString:@", "], running ? [@" · " stringByAppendingString:T(@"running")] : @""];
        cell.detailLabel.textColor = running ? [UIColor plut_accent] : [UIColor plut_textSecondary];
        cell.detailLabel.hidden = cell.detailLabel.text.length == 0;
    } else {
        cell.detailLabel.text = nil;
        cell.detailLabel.hidden = YES;
    }
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    TargetApp *a = (ip.section ? _others : _with)[ip.row]; [tv deselectRowAtIndexPath:ip animated:YES];
    [self.navigationController pushViewController:[[AppPageController alloc] initWithBundle:a.bundle name:a.name] animated:YES];
}
@end
