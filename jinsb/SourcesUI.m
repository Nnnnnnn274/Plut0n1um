//  SourcesUI.m - the "Sources" tab: the list of sources, a source's packages, one package.
#import "Sources.h"
#import "Prefs.h"
#import "Bridge.h"
#import "AppAppearance.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static UIImage *rounded(UIImage *image, CGFloat side) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *x) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, side, side) cornerRadius:side * 0.225] addClip]; [image drawInRect:CGRectMake(0, 0, side, side)]; }];
}
static UIImage *placeholder(NSString *symbol, CGFloat side) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *x) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, side, side) cornerRadius:side * 0.225] addClip];
        UIColor *accent = [UIColor colorNamed:@"AccentColor"];
        [[accent colorWithAlphaComponent:0.13] setFill]; UIRectFill(CGRectMake(0, 0, side, side));
        UIImage *s = [[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:side * 0.45 weight:UIImageSymbolWeightSemibold]] imageWithTintColor:accent];
        [s drawAtPoint:CGPointMake((side - s.size.width) / 2, (side - s.size.height) / 2)]; }];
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
    _icon = [UIImageView new]; _icon.contentMode = UIViewContentModeScaleAspectFit;
    _title = [UILabel new]; _title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline]; _title.numberOfLines = 2;
    _line1 = [UILabel new]; _line1.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; _line1.textColor = UIColor.secondaryLabelColor;
    _line1.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _line2 = [UILabel new]; _line2.font = _line1.font; _line2.textColor = UIColor.secondaryLabelColor; _line2.numberOfLines = 2;
    for (UILabel *label in @[_title, _line1, _line2]) label.adjustsFontForContentSizeCategory = YES;
    UIButtonConfiguration *conf = [UIButtonConfiguration grayButtonConfiguration]; conf.cornerStyle = UIButtonConfigurationCornerStyleCapsule; conf.buttonSize = UIButtonConfigurationSizeSmall;
    _button = [UIButton buttonWithConfiguration:conf primaryAction:nil]; __weak SourceCell *me = self;
    [_button addAction:[UIAction actionWithHandler:^(UIAction *a) { if (me.tapped) me.tapped(); }] forControlEvents:UIControlEventTouchUpInside];
    [_button setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_button setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _line1, _line2]]; texts.axis = UILayoutConstraintAxisVertical; texts.spacing = 2;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_icon, texts, _button]]; row.spacing = 12; row.alignment = UIStackViewAlignmentCenter; row.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:row]; UILayoutGuide *g = self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[[_icon.widthAnchor constraintEqualToConstant:52], [_icon.heightAnchor constraintEqualToConstant:52],
        [row.topAnchor constraintEqualToAnchor:g.topAnchor constant:2], [row.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-2],
        [row.leadingAnchor constraintEqualToAnchor:g.leadingAnchor], [row.trailingAnchor constraintEqualToAnchor:g.trailingAnchor]]];
    return self;
}
- (void)show:(NSDictionary *)item symbol:(NSString *)symbol {
    NSString *token = [NSString stringWithFormat:@"%@|%@|%@", item[@"url"] ?: item[@"source"], item[@"id"], item[@"version"]]; self.token = token;
    self.icon.image = placeholder(symbol, 52); __weak SourceCell *me = self;
    sources_icon(item, ^(UIImage *image) { if (image && [me.token isEqualToString:token]) me.icon.image = rounded(image, 52); });
}
@end

// "GET", "UPDATE" or "INSTALLED" for a package, by what is installed; "OTHER DEVICE" for one this device is not meant for.
static NSString *package_action(NSDictionary *package) {
    if (!rl_device_fits([package[@"only"] isKindOfClass:NSString.class] ? package[@"only"] : nil)) return @"OTHER DEVICE";
    NSDictionary *have = sources_installed_package(package[@"id"]); if (!have) return @"GET";
    return sources_compare_versions(package[@"version"], have[@"version"]) == NSOrderedDescending ? @"UPDATE" : @"INSTALLED";
}
static void show_error(UIViewController *from, NSString *title, NSString *message) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:T(@"OK") style:UIAlertActionStyleCancel handler:nil]]; [from presentViewController:a animated:YES completion:nil];
}

// ---------------- one package ----------------
@interface PackageViewController : UITableViewController
@property (nonatomic, copy) NSDictionary *package;
@end
@implementation PackageViewController { BOOL _busy; }
- (instancetype)initWithPackage:(NSDictionary *)package {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { _package = [package copy]; self.title = package[@"name"]; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    plut_style_table(self.tableView);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadPackage:) name:SourcesChanged object:nil];
}
- (void)reloadPackage:(NSNotification *)notification { [self.tableView reloadData]; }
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
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 4; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return s == 0 ? 1 : s == 1 ? 1 : s == 2 ? (NSInteger)[self facts].count : ([self installed] ? (prefs_schema(_package[@"id"]).count ? 2 : 1) : 0);
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *p = _package; __weak typeof(self) me = self;
    if (ip.section == 0) {
        SourceCell *cell = [[SourceCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.title.text = p[@"name"]; cell.title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3]; cell.line1.text = [p[@"author"] isKindOfClass:NSString.class] ? p[@"author"] : p[@"id"]; cell.line2.hidden = YES;
        NSString *action = _busy ? @"…" : package_action(p); UIButtonConfiguration *conf = [action isEqualToString:@"INSTALLED"] || [action isEqualToString:@"OTHER DEVICE"] ? [UIButtonConfiguration grayButtonConfiguration] : [UIButtonConfiguration filledButtonConfiguration];
        BOOL local = [p[@"source"] isEqualToString:kImportedPackageSource];
        conf.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        conf.title = local && [action isEqualToString:@"GET"] ? T(@"Install") : T(action);
        if ([action isEqualToString:@"GET"] || [action isEqualToString:@"UPDATE"]) {
            conf.baseBackgroundColor = [UIColor colorWithRed:0.698 green:0.153 blue:0.102 alpha:1];
            conf.baseForegroundColor = UIColor.whiteColor;
        }
        cell.button.configuration = conf; cell.button.enabled = !_busy && ![action isEqualToString:@"INSTALLED"] && ![action isEqualToString:@"OTHER DEVICE"];
        cell.tapped = ^{ [me install]; };
        [cell show:p symbol:@"puzzlepiece.extension"]; return cell;
    }
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:ip.section == 2 ? UITableViewCellStyleValue1 : UITableViewCellStyleDefault reuseIdentifier:nil]; cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (ip.section == 1) { cell.textLabel.numberOfLines = 0; cell.textLabel.text = [p[@"description"] isKindOfClass:NSString.class] && [p[@"description"] length] ? p[@"description"] : T(@"No description."); }
    else if (ip.section == 2) { NSArray *f = [self facts][ip.row]; cell.textLabel.text = f[0]; cell.detailTextLabel.text = f[1]; cell.detailTextLabel.adjustsFontSizeToFitWidth = YES; cell.detailTextLabel.minimumScaleFactor = 0.6; }
    else { BOOL settings = prefs_schema(p[@"id"]).count && ip.row == 0; cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.textLabel.text = settings ? T(@"Settings") : T(@"Remove"); cell.textLabel.textColor = settings ? UIColor.labelColor : UIColor.systemRedColor;
        cell.accessoryType = settings ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone; }
    return cell;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s != 3 || ![self installed]) return nil;
    if (sources_installed_package(_package[@"id"])[@"app"]) return T(@"Manage this tweak in the Apps tab.");
    return g_rl_ready ? T(@"Its switch is in the Tweaks tab.") : T(@"The tweak starts with the next Inject. Its switch is in the Tweaks tab.");
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES]; if (ip.section != 3) return; NSString *identifier = _package[@"id"];
    if (prefs_schema(identifier).count && ip.row == 0) { TweakPrefsViewController *page = [[TweakPrefsViewController alloc] initWithTweak:identifier]; page.title = _package[@"name"]; [self.navigationController pushViewController:page animated:YES]; }
    else sources_uninstall(identifier);
}
- (void)install {
    if (_busy) return; _busy = YES; [self.tableView reloadData]; __weak typeof(self) me = self;
    sources_install(_package, ^(NSString *error) { typeof(self) s = me; if (!s) return; s->_busy = NO; [s.tableView reloadData]; if (error) show_error(s, T(@"Not installed"), error); });
}
@end

// ---------------- a source's packages ----------------
@interface PackagesViewController : UITableViewController
@property (nonatomic, copy) NSString *url;
@end
@implementation PackagesViewController { NSDictionary *_source; NSArray<NSString *> *_sections; NSDictionary<NSString *, NSArray *> *_bySection; }
- (instancetype)initWithURL:(NSString *)url { if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) _url = [url copy]; return self; }
- (void)viewDidLoad {
    [super viewDidLoad]; [self.tableView registerClass:SourceCell.class forCellReuseIdentifier:@"p"]; self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 76;
    plut_style_table(self.tableView);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:SourcesChanged object:nil]; [self reload];
}
- (void)reload {
    _source = nil; for (NSDictionary *s in sources_all()) if ([s[@"url"] isEqualToString:_url]) _source = s;
    self.title = _source[@"name"]; NSMutableDictionary *by = [NSMutableDictionary dictionary];
    for (NSDictionary *p in _source[@"packages"]) { NSString *section = [p[@"section"] isKindOfClass:NSString.class] && [p[@"section"] length] ? p[@"section"] : @"Tweaks";
        if (!by[section]) by[section] = [NSMutableArray array]; [by[section] addObject:p]; }
    for (NSString *k in by) [by[k] sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [a[@"name"] caseInsensitiveCompare:b[@"name"]]; }];
    _bySection = by; _sections = [by.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]; [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return MAX(1, (NSInteger)_sections.count); }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _sections.count ? (NSInteger)_bySection[_sections[s]].count : 0; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return _sections.count ? _sections[s] : nil; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (_sections.count) return s == (NSInteger)_sections.count - 1 && [_source[@"description"] length] ? _source[@"description"] : nil;
    if (_source[@"loading"]) return T(@"Loading packages…");
    return _source[@"error"] ? [NSString stringWithFormat:T(@"This source could not be read: %@."), _source[@"error"]] : T(@"This source has no tweaks.");
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *p = _bySection[_sections[ip.section]][ip.row]; SourceCell *cell = [tv dequeueReusableCellWithIdentifier:@"p" forIndexPath:ip];
    cell.title.text = p[@"name"]; cell.line1.text = [NSString stringWithFormat:@"%@ · %@", [p[@"author"] isKindOfClass:NSString.class] ? p[@"author"] : p[@"id"], p[@"version"]];
    cell.line2.text = [p[@"description"] isKindOfClass:NSString.class] ? p[@"description"] : nil;
    cell.line2.hidden = !cell.line2.text.length;
    NSString *action = package_action(p);
    BOOL installed = [action isEqualToString:@"INSTALLED"], other = [action isEqualToString:@"OTHER DEVICE"];
    UIButtonConfiguration *conf = installed || other ? [UIButtonConfiguration grayButtonConfiguration] : [UIButtonConfiguration tintedButtonConfiguration];
    conf.cornerStyle = UIButtonConfigurationCornerStyleCapsule; conf.buttonSize = UIButtonConfigurationSizeSmall;
    conf.title = installed ? @"✓" : other ? ([p[@"only"] isEqualToString:@"duo"] ? T(@"Duo only") : T(@"Not for Duo")) : T(action);
    cell.button.configuration = conf; cell.button.enabled = !installed && !other;
    cell.button.accessibilityLabel = installed ? T(@"Installed") : conf.title;
    __weak typeof(self) me = self; __weak SourceCell *wc = cell;
    cell.tapped = ^{ wc.button.enabled = NO; sources_install(p, ^(NSString *error) { if (error) show_error(me, T(@"Not installed"), error); }); };
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator; [cell show:p symbol:@"puzzlepiece.extension"]; return cell;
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

@implementation SourcesViewController { NSArray<NSDictionary *> *_builtInSources, *_addedSources; }
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = T(@"Sources"); [self.tableView registerClass:SourceCell.class forCellReuseIdentifier:@"s"]; self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 76;
    plut_style_table(self.tableView);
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
- (void)reload {
    NSMutableArray *builtIn = [NSMutableArray array], *added = [NSMutableArray array];
    for (NSDictionary *source in sources_all()) {
        NSMutableArray *section = sources_is_builtin(source[@"url"]) ? builtIn : added;
        [section addObject:source];
    }
    _builtInSources = builtIn;
    _addedSources = added;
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
- (NSDictionary *)sourceAtIndexPath:(NSIndexPath *)ip {
    return (ip.section == SourceBuiltIn ? _builtInSources : _addedSources)[ip.row];
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == SourceImport) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
        content.text = T(@"Import Package");
        content.secondaryText = T(@"Choose a package JSON from Files");
        content.image = [UIImage systemImageNamed:@"square.and.arrow.down"];
        content.imageProperties.tintColor = UIColor.whiteColor;
        content.textProperties.color = UIColor.whiteColor;
        content.secondaryTextProperties.color = UIColor.whiteColor;
        content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(16, 16, 16, 16);
        cell.contentConfiguration = content;
        PlutGradientView *card = [[PlutGradientView alloc] initWithFrame:CGRectZero];
        card.layer.cornerRadius = 20;
        card.clipsToBounds = YES;
        cell.backgroundView = card;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessibilityTraits |= UIAccessibilityTraitButton;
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
    [cell show:s symbol:@"shippingbox"];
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
