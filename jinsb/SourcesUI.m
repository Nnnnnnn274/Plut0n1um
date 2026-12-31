//  SourcesUI.m - the "Sources" tab: discover sources, a source's packages, one package.
#import "Sources.h"
#import "Prefs.h"
#import "Bridge.h"
#import "AppAppearance.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static UIImage *source_fallback(NSDictionary *item, NSString *symbol, CGFloat side) {
    NSString *key = [NSString stringWithFormat:@"%@|%@|%@", item[@"id"] ?: @"", item[@"name"] ?: @"", item[@"url"] ?: item[@"source"] ?: @""];
    return plut_tile_image(symbol, side, plut_palette_index(key));
}

// A row with an icon, a title, one or two grey lines and a button at the right.
@interface SourceCell : UITableViewCell
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *title, *line1, *line2;
@property (nonatomic, strong) UIButton *button;
@property (nonatomic, copy) NSString *token;            // what the row shows now (an icon that arrives late checks it)
@property (nonatomic, copy) void (^tapped)(void);
@end
@implementation SourceCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if (!(self = [super initWithStyle:style reuseIdentifier:reuse])) return nil;
    self.backgroundColor = [UIColor plut_card];
    self.contentView.backgroundColor = UIColor.clearColor;
    self.tintColor = [UIColor plut_accent];
    _icon = [UIImageView new]; _icon.contentMode = UIViewContentModeScaleAspectFit; _icon.translatesAutoresizingMaskIntoConstraints = NO; _icon.isAccessibilityElement = NO;
    _title = [UILabel new]; _title.font = plut_font(16.5, UIFontWeightSemibold, YES); _title.textColor = UIColor.labelColor; _title.numberOfLines = 2;
    _line1 = [UILabel new]; _line1.font = plut_font(13, UIFontWeightMedium, NO); _line1.textColor = [UIColor plut_textSecondary];
    _line1.numberOfLines = 2; _line1.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _line2 = [UILabel new]; _line2.font = plut_font(12.5, UIFontWeightMedium, NO); _line2.textColor = [UIColor plut_textSecondary]; _line2.numberOfLines = 2;
    UIButtonConfiguration *conf = [UIButtonConfiguration filledButtonConfiguration];
    conf.cornerStyle = UIButtonConfigurationCornerStyleCapsule; conf.buttonSize = UIButtonConfigurationSizeSmall;
    conf.baseBackgroundColor = [UIColor plut_accent]; conf.baseForegroundColor = UIColor.whiteColor;
    _button = [UIButton buttonWithConfiguration:conf primaryAction:nil]; __weak SourceCell *me = self;
    [_button addAction:[UIAction actionWithHandler:^(UIAction *a) { if (me.tapped) me.tapped(); }] forControlEvents:UIControlEventTouchUpInside];
    [_button setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_button setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _line1, _line2]]; texts.axis = UILayoutConstraintAxisVertical; texts.spacing = 3; texts.alignment = UIStackViewAlignmentLeading;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_icon, texts, _button]]; row.spacing = 12; row.alignment = UIStackViewAlignmentCenter; row.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:row]; UILayoutGuide *g = self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_icon.widthAnchor constraintEqualToConstant:56], [_icon.heightAnchor constraintEqualToConstant:56],
        [row.topAnchor constraintEqualToAnchor:g.topAnchor constant:8], [row.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
        [row.leadingAnchor constraintEqualToAnchor:g.leadingAnchor], [row.trailingAnchor constraintEqualToAnchor:g.trailingAnchor]]];
    return self;
}
- (void)show:(NSDictionary *)item symbol:(NSString *)symbol {
    NSString *token = [NSString stringWithFormat:@"%@|%@|%@", item[@"url"] ?: item[@"source"], item[@"id"], item[@"version"] ?: item[@"name"]]; self.token = token;
    self.icon.image = source_fallback(item, symbol, 56); __weak SourceCell *me = self;
    sources_icon(item, ^(UIImage *image) { SourceCell *c = me; if (!c || !image || ![c.token isEqualToString:token]) return; c.icon.image = plut_rounded_image(image, 56); });
}
@end

// "GET", "UPDATE" or "INSTALLED" for a package, by what is installed; "OTHER DEVICE" for one this device is not meant for.
static NSString *package_action(NSDictionary *package) {
    if (!rl_device_fits([package[@"only"] isKindOfClass:NSString.class] ? package[@"only"] : nil)) return @"OTHER DEVICE";
    NSDictionary *have = sources_installed_package(package[@"id"]); if (!have) return @"GET";
    return sources_compare_versions(package[@"version"], have[@"version"]) == NSOrderedDescending ? @"UPDATE" : @"INSTALLED";
}
static NSString *package_install_title(NSDictionary *package, NSString *action) {
    if ([action isEqualToString:@"GET"] && [package[@"source"] isEqualToString:kImportedPackageSource]) return T(@"Install");
    return T(action);
}
// The small GET / UPDATE / ✓ button of a package list row.
static void configure_package_button(UIButton *button, NSDictionary *package, NSString *action) {
    BOOL installed = [action isEqualToString:@"INSTALLED"], other = [action isEqualToString:@"OTHER DEVICE"]; BOOL available = !installed && !other;
    UIButtonConfiguration *conf;
    if (installed) {
        conf = [UIButtonConfiguration filledButtonConfiguration];
        conf.image = [UIImage systemImageNamed:@"checkmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]];
        conf.baseForegroundColor = [UIColor plut_success];
        conf.baseBackgroundColor = [[UIColor plut_success] colorWithAlphaComponent:0.15];
        conf.contentInsets = NSDirectionalEdgeInsetsMake(7, 9, 7, 9);
    } else if (other) {
        conf = [UIButtonConfiguration grayButtonConfiguration];
        conf.title = [package[@"only"] isEqualToString:@"duo"] ? T(@"Duo only") : T(@"Not for Duo");
    } else {
        conf = [UIButtonConfiguration filledButtonConfiguration];
        conf.title = T(action);
        conf.baseForegroundColor = UIColor.whiteColor;
        conf.baseBackgroundColor = [UIColor plut_accent];
        conf.contentInsets = NSDirectionalEdgeInsetsMake(7, 13, 7, 13);
    }
    conf.cornerStyle = UIButtonConfigurationCornerStyleCapsule; conf.buttonSize = UIButtonConfigurationSizeSmall;
    button.configuration = conf;
    button.userInteractionEnabled = available;
    if (available) button.accessibilityTraits &= ~UIAccessibilityTraitNotEnabled;
    else button.accessibilityTraits |= UIAccessibilityTraitNotEnabled;
    button.accessibilityLabel = installed ? T(@"Installed") : conf.title;
}
static void show_error(UIViewController *from, NSString *title, NSString *message) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:T(@"OK") style:UIAlertActionStyleCancel handler:nil]]; [from presentViewController:a animated:YES completion:nil];
}

// ---------------- one package ----------------
@interface PackageViewController : UITableViewController
@property (nonatomic, copy) NSDictionary *package;
@end
@implementation PackageViewController { BOOL _busy; UIImageView *_heroIcon; UIButton *_heroButton; }
- (instancetype)initWithPackage:(NSDictionary *)package {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { _package = [package copy]; self.title = package[@"name"]; }
    return self;
}
- (UIView *)buildHeader {
    UIView *header = [UIView new];
    PlutBannerView *card = [[PlutBannerView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:card];

    _heroIcon = [[UIImageView alloc] initWithImage:plut_glass_tile_image(@"puzzlepiece.extension.fill", 76)];
    _heroIcon.contentMode = UIViewContentModeScaleAspectFit;
    _heroIcon.translatesAutoresizingMaskIntoConstraints = NO;
    _heroIcon.isAccessibilityElement = NO;
    UIView *iconWrap = [UIView new];
    iconWrap.translatesAutoresizingMaskIntoConstraints = NO;
    [iconWrap addSubview:_heroIcon];
    [NSLayoutConstraint activateConstraints:@[
        [_heroIcon.centerXAnchor constraintEqualToAnchor:iconWrap.centerXAnchor],
        [_heroIcon.centerYAnchor constraintEqualToAnchor:iconWrap.centerYAnchor],
        [_heroIcon.topAnchor constraintEqualToAnchor:iconWrap.topAnchor],
        [_heroIcon.bottomAnchor constraintEqualToAnchor:iconWrap.bottomAnchor],
        [_heroIcon.widthAnchor constraintEqualToConstant:76],
        [_heroIcon.heightAnchor constraintEqualToConstant:76],
    ]];

    UILabel *name = [UILabel new];
    name.text = _package[@"name"] ?: _package[@"id"];
    name.font = plut_font(24, UIFontWeightBold, YES);
    name.textColor = UIColor.whiteColor;
    name.textAlignment = NSTextAlignmentCenter;
    name.numberOfLines = 2;
    name.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *author = [UILabel new];
    author.text = [_package[@"author"] isKindOfClass:NSString.class] && [_package[@"author"] length] ? _package[@"author"] : _package[@"id"];
    author.font = plut_font(13.5, UIFontWeightMedium, NO);
    author.textColor = [UIColor colorWithWhite:1 alpha:0.84];
    author.textAlignment = NSTextAlignmentCenter;
    author.numberOfLines = 2;

    _heroButton = [UIButton buttonWithConfiguration:[UIButtonConfiguration filledButtonConfiguration] primaryAction:nil];
    _heroButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_heroButton addTarget:self action:@selector(install) forControlEvents:UIControlEventTouchUpInside];
    [_heroButton.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;

    UIStackView *panel = [[UIStackView alloc] initWithArrangedSubviews:@[iconWrap, name, author, _heroButton]];
    panel.axis = UILayoutConstraintAxisVertical;
    panel.spacing = 4;
    [panel setCustomSpacing:10 afterView:iconWrap];
    [panel setCustomSpacing:16 afterView:author];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:panel];

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:header.topAnchor constant:8],
        [card.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16],
        [card.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-8],
        [panel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [panel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [panel.topAnchor constraintEqualToAnchor:card.topAnchor constant:20],
        [panel.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
    ]];

    __weak typeof(self) me = self;
    sources_icon(_package, ^(UIImage *image) { typeof(self) s = me; if (s && image) s->_heroIcon.image = plut_rounded_image(image, 76); });
    return header;
}
- (void)refreshHero {
    if (!_heroButton) return;
    NSString *action = package_action(_package);
    BOOL available = [action isEqualToString:@"GET"] || [action isEqualToString:@"UPDATE"];
    NSString *title = _busy ? T(@"Installing…") : package_install_title(_package, action);
    UIColor *foreground = available ? [UIColor plut_deepAccent] : [UIColor colorWithWhite:1 alpha:0.82];
    UIButtonConfiguration *conf = [UIButtonConfiguration filledButtonConfiguration];
    conf.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    conf.imagePadding = 8;
    conf.contentInsets = NSDirectionalEdgeInsetsMake(13, 18, 13, 18);
    conf.baseBackgroundColor = available ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.20];
    conf.baseForegroundColor = foreground;
    if (_busy) conf.showsActivityIndicator = YES;
    else if (available) conf.image = [UIImage systemImageNamed:@"arrow.down.circle.fill"];
    else if ([action isEqualToString:@"INSTALLED"]) conf.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
    else conf.image = [UIImage systemImageNamed:@"exclamationmark.triangle.fill"];
    conf.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: plut_font(16.5, UIFontWeightBold, YES),
        NSForegroundColorAttributeName: foreground,
    }];
    _heroButton.configuration = conf;
    _heroButton.enabled = YES;
    _heroButton.userInteractionEnabled = !_busy && available;
    if (_heroButton.userInteractionEnabled) _heroButton.accessibilityTraits &= ~UIAccessibilityTraitNotEnabled;
    else _heroButton.accessibilityTraits |= UIAccessibilityTraitNotEnabled;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    plut_style_table(self.tableView);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.tableHeaderView = [self buildHeader];
    [self refreshHero];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadPackage:) name:SourcesChanged object:nil];
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; plut_size_table_header(self.tableView); }
- (void)reloadPackage:(NSNotification *)notification { [self refreshHero]; [self.tableView reloadData]; }
- (NSArray<NSArray<NSString *> *> *)facts {
    NSMutableArray *a = [NSMutableArray array]; NSDictionary *p = _package, *have = sources_installed_package(p[@"id"]);
    [a addObject:@[T(@"Version"), p[@"version"] ?: @""]];
    if (have && ![have[@"version"] isEqual:p[@"version"]]) [a addObject:@[T(@"Installed"), have[@"version"] ?: @""]];
    if ([p[@"author"] isKindOfClass:NSString.class]) [a addObject:@[T(@"Author"), p[@"author"]]];
    if ([p[@"section"] isKindOfClass:NSString.class]) [a addObject:@[T(@"Section"), p[@"section"]]];
    if ([p[@"only"] isEqual:@"duo"]) [a addObject:@[T(@"Made for"), @"iPhone Duo"]]; else if ([p[@"only"] isEqual:@"bar"]) [a addObject:@[T(@"Made for"), T(@"every device except iPhone Duo")]];
    [a addObject:@[T(@"Identifier"), p[@"id"] ?: @""]];
    if ([p[@"app"] isKindOfClass:NSString.class]) [a addObject:@[T(@"App"), p[@"app"]]];
    if ([p[@"source"] isEqualToString:kImportedPackageSource]) [a addObject:@[T(@"Source"), T(@"Imported from Files")]];
    else for (NSDictionary *s in sources_all()) if ([s[@"url"] isEqualToString:p[@"source"]]) [a addObject:@[T(@"Source"), s[@"name"] ?: @""]];
    return a;
}
- (BOOL)installed { return sources_installed_package(_package[@"id"]) != nil; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? 1 : s == 1 ? (NSInteger)[self facts].count : ([self installed] ? (prefs_schema(_package[@"id"]).count ? 2 : 1) : 0);
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (s == 1) return T(@"Details");
    if (s == 2 && [self installed]) return T(@"Manage");
    return nil;
}
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)view forSection:(NSInteger)s { plut_style_table_header(view); }
- (void)tableView:(UITableView *)tv willDisplayFooterView:(UIView *)view forSection:(NSInteger)s { plut_style_table_footer(view); }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *p = _package;
    if (ip.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; plut_style_cell(cell);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.font = plut_font(15.5, UIFontWeightMedium, NO);
        cell.textLabel.textColor = UIColor.labelColor;
        cell.textLabel.text = [p[@"description"] isKindOfClass:NSString.class] && [p[@"description"] length] ? p[@"description"] : T(@"No description.");
        return cell;
    }
    if (ip.section == 1) {
        NSArray *f = [self facts][ip.row];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil]; plut_style_cell(cell);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = f[0]; cell.textLabel.font = plut_font(15.5, UIFontWeightMedium, NO);
        cell.detailTextLabel.text = f[1]; cell.detailTextLabel.font = plut_font(14, UIFontWeightSemibold, YES); cell.detailTextLabel.textColor = [UIColor plut_textSecondary];
        cell.detailTextLabel.adjustsFontSizeToFitWidth = YES; cell.detailTextLabel.minimumScaleFactor = 0.6;
        return cell;
    }
    BOOL settings = prefs_schema(p[@"id"]).count && ip.row == 0;
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; plut_style_cell(cell);
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.textLabel.font = plut_font(16, UIFontWeightSemibold, YES);
    cell.textLabel.text = settings ? T(@"Settings") : T(@"Remove");
    cell.textLabel.textColor = settings ? [UIColor plut_accent] : [UIColor plut_danger];
    cell.imageView.image = [UIImage systemImageNamed:settings ? @"gearshape.fill" : @"trash.fill"];
    cell.imageView.tintColor = settings ? [UIColor plut_accent] : [UIColor plut_danger];
    cell.accessoryType = settings ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    return cell;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s != 2 || ![self installed]) return nil;
    if (sources_installed_package(_package[@"id"])[@"app"]) return T(@"Manage this tweak in the Apps tab.");
    return g_rl_ready ? T(@"Its switch is in the Tweaks tab.") : T(@"The tweak starts with the next Inject. Its switch is in the Tweaks tab.");
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES]; if (ip.section != 2) return; NSString *identifier = _package[@"id"];
    if (prefs_schema(identifier).count && ip.row == 0) { TweakPrefsViewController *page = [[TweakPrefsViewController alloc] initWithTweak:identifier]; page.title = _package[@"name"]; [self.navigationController pushViewController:page animated:YES]; }
    else sources_uninstall(identifier);
}
- (void)install {
    if (_busy) return; _busy = YES; [self refreshHero]; __weak typeof(self) me = self;
    sources_install(_package, ^(NSString *error) { typeof(self) s = me; if (!s) return; s->_busy = NO; [s refreshHero]; [s.tableView reloadData]; if (error) show_error(s, T(@"Not installed"), error); });
}
@end

// ---------------- a source's packages ----------------
@interface PackagesViewController : UITableViewController
@property (nonatomic, copy) NSString *url;
@end
@implementation PackagesViewController { NSDictionary *_source; NSArray<NSString *> *_sections; NSDictionary<NSString *, NSArray *> *_bySection; UIImageView *_heroIcon; UILabel *_heroName, *_heroDetail; }
- (instancetype)initWithURL:(NSString *)url { if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) _url = [url copy]; return self; }
- (UIView *)buildHeader {
    UIView *header = [UIView new];
    PlutBannerView *card = [[PlutBannerView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:card];

    _heroIcon = [[UIImageView alloc] initWithImage:plut_glass_tile_image(@"shippingbox.fill", 54)];
    _heroIcon.contentMode = UIViewContentModeScaleAspectFit;
    _heroIcon.translatesAutoresizingMaskIntoConstraints = NO;
    [_heroIcon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_heroIcon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _heroName = [UILabel new];
    _heroName.font = plut_font(22, UIFontWeightBold, YES);
    _heroName.textColor = UIColor.whiteColor;
    _heroName.numberOfLines = 2;
    _heroName.accessibilityTraits |= UIAccessibilityTraitHeader;
    _heroDetail = [UILabel new];
    _heroDetail.font = plut_font(13, UIFontWeightMedium, NO);
    _heroDetail.textColor = [UIColor colorWithWhite:1 alpha:0.84];
    _heroDetail.numberOfLines = 2;
    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[_heroName, _heroDetail]];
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
        [_heroIcon.widthAnchor constraintEqualToConstant:54],
        [_heroIcon.heightAnchor constraintEqualToConstant:54],
        [row.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [row.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [row.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [row.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
    ]];
    return header;
}
- (void)viewDidLoad {
    [super viewDidLoad]; [self.tableView registerClass:SourceCell.class forCellReuseIdentifier:@"p"]; self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 88;
    plut_style_table(self.tableView);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.tableHeaderView = [self buildHeader];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:SourcesChanged object:nil]; [self reload];
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; plut_size_table_header(self.tableView); }
- (void)reload {
    _source = nil; for (NSDictionary *s in sources_all()) if ([s[@"url"] isEqualToString:_url]) _source = s;
    self.title = _source[@"name"]; NSMutableDictionary *by = [NSMutableDictionary dictionary];
    for (NSDictionary *p in _source[@"packages"]) { NSString *section = [p[@"section"] isKindOfClass:NSString.class] && [p[@"section"] length] ? p[@"section"] : @"Tweaks";
        if (!by[section]) by[section] = [NSMutableArray array]; [by[section] addObject:p]; }
    for (NSString *k in by) [by[k] sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [a[@"name"] caseInsensitiveCompare:b[@"name"]]; }];
    _bySection = by; _sections = [by.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];

    _heroName.text = _source[@"name"] ?: T(@"Source");
    _heroIcon.image = plut_glass_tile_image(@"shippingbox.fill", 54);
    if (!_source) _heroDetail.text = T(@"Loading packages…");
    else if (_source[@"loading"]) _heroDetail.text = T(@"Loading packages…");
    else if (_source[@"error"] && ![_source[@"packages"] count]) _heroDetail.text = [NSString stringWithFormat:T(@"Not usable: %@"), _source[@"error"]];
    else { NSUInteger n = [_source[@"packages"] count]; _heroDetail.text = [NSString stringWithFormat:n == 1 ? T(@"%lu package") : T(@"%lu packages"), (unsigned long)n]; }
    __weak typeof(self) me = self;
    if (_source) sources_icon(_source, ^(UIImage *image) { typeof(self) s = me; if (s && image) s->_heroIcon.image = plut_rounded_image(image, 54); });
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return MAX(1, (NSInteger)_sections.count); }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _sections.count ? (NSInteger)_bySection[_sections[s]].count : 0; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return _sections.count ? _sections[s] : nil; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (_sections.count) return s == (NSInteger)_sections.count - 1 && [_source[@"description"] length] ? _source[@"description"] : nil;
    if (_source[@"loading"]) return T(@"Loading packages…");
    return _source[@"error"] ? [NSString stringWithFormat:T(@"This source could not be read: %@."), _source[@"error"]] : T(@"This source has no tweaks.");
}
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)view forSection:(NSInteger)s { plut_style_table_header(view); }
- (void)tableView:(UITableView *)tv willDisplayFooterView:(UIView *)view forSection:(NSInteger)s { plut_style_table_footer(view); }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *p = _bySection[_sections[ip.section]][ip.row]; SourceCell *cell = [tv dequeueReusableCellWithIdentifier:@"p" forIndexPath:ip];
    cell.title.text = p[@"name"]; cell.line1.text = [NSString stringWithFormat:@"%@ · %@", [p[@"author"] isKindOfClass:NSString.class] ? p[@"author"] : p[@"id"], p[@"version"]];
    cell.line2.text = [p[@"description"] isKindOfClass:NSString.class] ? p[@"description"] : nil;
    cell.line2.hidden = !cell.line2.text.length;
    NSString *action = package_action(p);
    configure_package_button(cell.button, p, action);
    cell.button.hidden = NO;
    __weak typeof(self) me = self; __weak SourceCell *wc = cell;
    cell.tapped = ^{
        wc.button.userInteractionEnabled = NO;
        sources_install(p, ^(NSString *error) {
            if (!error) return;
            SourceCell *c = wc; if (c) { c.button.userInteractionEnabled = YES; configure_package_button(c.button, p, package_action(p)); }
            show_error(me, T(@"Not installed"), error);
        });
    };
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator; [cell show:p symbol:@"puzzlepiece.extension.fill"]; return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    [self.navigationController pushViewController:[[PackageViewController alloc] initWithPackage:_bySection[_sections[ip.section]][ip.row]] animated:YES];
}
@end

// ---------------- the list of sources ----------------
typedef NS_ENUM(NSInteger, SourceSection) { SourceImport, SourceBuiltIn, SourceAdded };

@interface SourcesViewController () <UIDocumentPickerDelegate>
@end

static UIView *stat_pill(NSString *symbol, UILabel **outLabel) {
    UIView *pill = [UIView new];
    pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
    pill.layer.cornerRadius = 15;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    pill.clipsToBounds = YES;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
    icon.tintColor = UIColor.whiteColor;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *label = [UILabel new];
    label.font = plut_font(12, UIFontWeightBold, YES);
    label.textColor = UIColor.whiteColor;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [pill addSubview:icon]; [pill addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [pill.heightAnchor constraintEqualToConstant:32],
        [icon.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:11],
        [icon.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
        [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:5],
        [label.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-11],
        [label.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
    ]];
    if (outLabel) *outLabel = label;
    return pill;
}

@implementation SourcesViewController { NSArray<NSDictionary *> *_builtInSources, *_addedSources; UILabel *_heroSourcesLabel, *_heroPackagesLabel; }
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (UIView *)buildHeader {
    UIView *header = [UIView new];
    PlutBannerView *card = [[PlutBannerView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:card];

    UIImageView *icon = [[UIImageView alloc] initWithImage:plut_glass_tile_image(@"shippingbox.fill", 46)];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *eyebrow = [UILabel new];
    eyebrow.attributedText = [[NSAttributedString alloc] initWithString:@"PLUTONIUM SOURCES" attributes:@{
        NSFontAttributeName: plut_font(10.5, UIFontWeightBold, YES),
        NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.76],
        NSKernAttributeName: @1.4,
    }];
    UILabel *title = [UILabel new];
    title.text = T(@"Discover & install");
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
    detail.text = T(@"Browse sources, grab packages and import from Files.");
    detail.font = plut_font(13, UIFontWeightMedium, NO);
    detail.textColor = [UIColor colorWithWhite:1 alpha:0.84];
    detail.numberOfLines = 0;

    UILabel *sourcesLabel = nil, *packagesLabel = nil;
    UIView *sourcesPill = stat_pill(@"square.stack.3d.up.fill", &sourcesLabel);
    UIView *packagesPill = stat_pill(@"shippingbox.fill", &packagesLabel);
    _heroSourcesLabel = sourcesLabel; _heroPackagesLabel = packagesLabel;
    sourcesPill.translatesAutoresizingMaskIntoConstraints = NO;
    packagesPill.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *pills = [[UIStackView alloc] initWithArrangedSubviews:@[sourcesPill, packagesPill]];
    pills.spacing = 8;
    pills.distribution = UIStackViewDistributionFillEqually;

    UIStackView *panel = [[UIStackView alloc] initWithArrangedSubviews:@[top, detail, pills]];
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
- (void)updateHeroStats {
    NSArray<NSDictionary *> *all = sources_all();
    NSUInteger packageCount = 0; for (NSDictionary *source in all) packageCount += [source[@"packages"] count];
    _heroSourcesLabel.text = [NSString stringWithFormat:all.count == 1 ? T(@"%lu source") : T(@"%lu sources"), (unsigned long)all.count];
    _heroPackagesLabel.text = [NSString stringWithFormat:packageCount == 1 ? T(@"%lu package") : T(@"%lu packages"), (unsigned long)packageCount];
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = T(@"Sources"); [self.tableView registerClass:SourceCell.class forCellReuseIdentifier:@"s"]; self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 88;
    plut_style_table(self.tableView);
    self.tableView.tableHeaderView = [self buildHeader];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(add)];
    self.navigationItem.rightBarButtonItem.accessibilityLabel = T(@"Add a source");
    self.refreshControl = [UIRefreshControl new]; [self.refreshControl addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:SourcesChanged object:nil]; [self reload];
    sources_refresh(nil);
    // unattended runs: "source=<url>" adds a source, "install=<id>" installs that package from whichever source has it,
    // "show=packages" opens the built-in source, "show=package:<id>" one package
    for (NSString *arg in NSProcessInfo.processInfo.arguments) {
        if ([arg hasPrefix:@"source="]) rl_log(@"[SOURCES] add %@: %@", [arg substringFromIndex:7], sources_add([arg substringFromIndex:7]) ?: @"added");
        if ([arg hasPrefix:@"install="]) { NSString *identifier = [arg substringFromIndex:8];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ NSDictionary *p = sources_available_package(identifier);
                if (!p) { rl_log(@"[SOURCES] install %@: no source has it", identifier); return; }
                sources_install(p, ^(NSString *error) { rl_log(@"[SOURCES] install %@: %@", identifier, error ?: @"done"); }); }); }
        if ([arg hasPrefix:@"uninstall="]) sources_uninstall([arg substringFromIndex:10]);
        if ([arg isEqualToString:@"show=packages"]) [self.navigationController pushViewController:[[PackagesViewController alloc] initWithURL:kDefaultSourceURL] animated:NO];
        if ([arg hasPrefix:@"show=package:"]) { NSDictionary *p = sources_available_package([arg substringFromIndex:13]); if (p) [self.navigationController pushViewController:[[PackageViewController alloc] initWithPackage:p] animated:NO]; }
    }
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; plut_size_table_header(self.tableView); }
- (void)reload {
    NSMutableArray *builtIn = [NSMutableArray array], *added = [NSMutableArray array];
    for (NSDictionary *source in sources_all()) {
        NSMutableArray *section = sources_is_builtin(source[@"url"]) ? builtIn : added;
        [section addObject:source];
    }
    _builtInSources = builtIn;
    _addedSources = added;
    [self updateHeroStats];
    [self.tableView reloadData];
}
- (void)refresh { __weak typeof(self) me = self; sources_refresh(^{ [me.refreshControl endRefreshing]; }); }
- (void)add {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:T(@"Add a source") message:T(@"The address of a source. Tweaks from a source work on SpringBoard like the built-in ones: add only sources you trust. Cydia and Sileo repos do not work.") preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"https://example.com/repo"; f.keyboardType = UIKeyboardTypeURL; f.autocapitalizationType = UITextAutocapitalizationTypeNone; f.autocorrectionType = UITextAutocorrectionTypeNo; }];
    __weak typeof(self) me = self; __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:T(@"Add") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { NSString *error = sources_add(wa.textFields.firstObject.text ?: @""); if (error) show_error(me, T(@"Not added"), error); }]];
    [a addAction:[UIAlertAction actionWithTitle:T(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)importPackage {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *error = nil;
        NSDictionary *package = sources_read_package(url, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            void (^show)(void) = ^{
                if (!package) show_error(self, T(@"Could Not Import Package"), error);
                else [self.navigationController pushViewController:[[PackageViewController alloc] initWithPackage:package] animated:YES];
            };
            id<UIViewControllerTransitionCoordinator> transition = controller.transitionCoordinator;
            if (![transition animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) { show(); }]) show();
        });
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _addedSources.count ? 3 : 2; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == SourceImport) return 1;
    return s == SourceBuiltIn ? _builtInSources.count : _addedSources.count;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (s == SourceBuiltIn) return T(@"Built-in Sources");
    if (s == SourceAdded) return T(@"Added Sources");
    return nil;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == SourceAdded) return T(@"Pull down to check the sources again. Swipe a source to remove it; its installed tweaks stay.");
    if (s == SourceBuiltIn && !_addedSources.count) return T(@"Pull down to check the sources again.");
    return nil;
}
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)view forSection:(NSInteger)s { plut_style_table_header(view); }
- (void)tableView:(UITableView *)tv willDisplayFooterView:(UIView *)view forSection:(NSInteger)s { plut_style_table_footer(view); }
- (NSDictionary *)sourceAtIndexPath:(NSIndexPath *)ip {
    return (ip.section == SourceBuiltIn ? _builtInSources : _addedSources)[ip.row];
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == SourceImport) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.backgroundColor = UIColor.clearColor;
        cell.contentView.backgroundColor = UIColor.clearColor;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessibilityTraits |= UIAccessibilityTraitButton;
        PlutBannerView *card = [[PlutBannerView alloc] initWithFrame:CGRectZero];
        card.translatesAutoresizingMaskIntoConstraints = NO;
        [cell.contentView addSubview:card];
        UIImageView *icon = [[UIImageView alloc] initWithImage:plut_glass_tile_image(@"square.and.arrow.down", 44)];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UILabel *title = [UILabel new];
        title.text = T(@"Import Package"); title.font = plut_font(16.5, UIFontWeightBold, YES); title.textColor = UIColor.whiteColor; title.numberOfLines = 2;
        UILabel *subtitle = [UILabel new];
        subtitle.text = T(@"Choose a package JSON from Files"); subtitle.font = plut_font(13, UIFontWeightMedium, NO); subtitle.textColor = [UIColor colorWithWhite:1 alpha:0.84]; subtitle.numberOfLines = 2;
        UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[title, subtitle]];
        texts.axis = UILayoutConstraintAxisVertical; texts.spacing = 2; texts.alignment = UIStackViewAlignmentLeading;
        UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
        chevron.tintColor = [UIColor colorWithWhite:1 alpha:0.82];
        chevron.translatesAutoresizingMaskIntoConstraints = NO;
        [chevron setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, texts, chevron]];
        row.spacing = 12; row.alignment = UIStackViewAlignmentCenter; row.translatesAutoresizingMaskIntoConstraints = NO;
        [card addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [card.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
            [card.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
            [card.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
            [card.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
            [icon.widthAnchor constraintEqualToConstant:44], [icon.heightAnchor constraintEqualToConstant:44],
            [row.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
            [row.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
            [row.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
            [row.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
        ]];
        return cell;
    }
    NSDictionary *s = [self sourceAtIndexPath:ip];
    SourceCell *cell = [tv dequeueReusableCellWithIdentifier:@"s" forIndexPath:ip];
    cell.title.text = s[@"name"];
    cell.line1.text = [s[@"url"] isEqualToString:kDefaultSourceURL] ? s[@"description"] : s[@"url"];
    NSUInteger n = [s[@"packages"] count];
    if (s[@"loading"]) cell.line2.text = T(@"Loading packages…");
    else if (s[@"error"] && !n) cell.line2.text = [NSString stringWithFormat:T(@"Not usable: %@"), s[@"error"]];
    else cell.line2.text = [NSString stringWithFormat:n == 1 ? T(@"%lu tweak") : T(@"%lu tweaks"), (unsigned long)n];
    cell.button.hidden = YES;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    [cell show:s symbol:@"shippingbox.fill"];
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == SourceImport) { [self importPackage]; return; }
    [self.navigationController pushViewController:[[PackagesViewController alloc] initWithURL:[self sourceAtIndexPath:ip][@"url"]] animated:YES];
}
- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip { return ip.section == SourceAdded; }
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section != SourceAdded) return nil;
    NSString *url = [self sourceAtIndexPath:ip][@"url"];
    return [UISwipeActionsConfiguration configurationWithActions:@[[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:T(@"Remove") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { sources_remove(url); done(YES); }]]];
}
@end
