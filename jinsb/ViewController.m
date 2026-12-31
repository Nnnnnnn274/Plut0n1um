//  ViewController.m - the "Log" tab: a log view and two actions. (The tweaks and their settings: PrefsUI.m.)
//  Launch arguments for unattended runs: "inject", "ktest" (kernel read/write self test), "respring".
#include <stdatomic.h>
#include <sys/mount.h>
#import "ViewController.h"
#import "Prefs.h"
#import "AppAppearance.h"

#import "Kernel.h"
extern int inject_bootstrap(void);  // Inject.m
#import "Bridge.h"
#include <fcntl.h>
#include <mach/mach.h>
#include <objc/message.h>
extern int g_inj_local; extern int inject_local(void); extern int g_inj_ready; extern void rl_selftest(void);
static void inject_hook(void) { int r = inject_bootstrap(); app_log(r == 2 ? "[INJ] RESULT: target threads armed" : r ? "[INJ] RESULT: bootstrap failed" : "[INJ] RESULT: SpringBoard call channel ready"); }

#include <pthread.h>
#include <sys/stat.h>
#define LOG_MAX 4000000
NSString *const AppLogDidChange = @"AppLogDidChange";
static NSMutableString *gLog; static FILE *gLogFile;
static NSString *Docs(void) { return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject; }
void app_log(const char *line) {
    static dispatch_once_t once; dispatch_once(&once, ^{ gLog = [NSMutableString string]; });
    static pthread_mutex_t fl = PTHREAD_MUTEX_INITIALIZER; pthread_mutex_lock(&fl);
    if (gLogFile && ftell(gLogFile) > LOG_MAX) { fclose(gLogFile); gLogFile = NULL; }
    if (!gLogFile) {        // a log that has grown too large becomes jinsb_log_old.txt, in place of the one before it
        NSString *f = [Docs() stringByAppendingPathComponent:@"jinsb_log.txt"]; struct stat st;
        if (!stat(f.fileSystemRepresentation, &st) && st.st_size > LOG_MAX) rename(f.fileSystemRepresentation, [Docs() stringByAppendingPathComponent:@"jinsb_log_old.txt"].fileSystemRepresentation);
        gLogFile = fopen(f.fileSystemRepresentation, "a"); if (gLogFile) fseek(gLogFile, 0, SEEK_END); }
    // lines of the injection are forced to disk: after a kernel panic they are the only record of how far it got
    if (gLogFile) {         // the time, once a minute, on a line of its own
        time_t now = time(NULL); static _Atomic long last; long m = now / 60;
        if (atomic_exchange(&last, m) != m) { struct tm tm; localtime_r(&now, &tm); char t[48]; strftime(t, sizeof t, "[TIME] %Y-%m-%d %H:%M", &tm); fprintf(gLogFile, "%s\n", t); } }
    if (gLogFile) { fprintf(gLogFile, "%s\n", line); fflush(gLogFile); if (!strncmp(line, "[INJ]", 5) || !strncmp(line, "[HOOK]", 6) || !strncmp(line, "[K]", 3) || !strncmp(line, "===", 3)) fcntl(fileno(gLogFile), F_FULLFSYNC); }
    pthread_mutex_unlock(&fl);
    NSLog(@"[jinsb] %s", line);
    NSString *s = [NSString stringWithUTF8String:line] ?: @"(non-utf8 line)";
    @synchronized (gLog) { [gLog appendFormat:@"%@\n", s]; if (gLog.length > 1500000) [gLog deleteCharactersInRange:NSMakeRange(0, 500000)]; }
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:AppLogDidChange object:nil]; });
}
NSString *app_log_text(void) { if (!gLog) return @""; @synchronized (gLog) { return [gLog copy]; } }

// The copies of models that sessions of earlier versions left in the ANE service's storage (#68): no app may open that
// folder, but iOS has a daily job that deletes every copy whose original is gone, and SpringBoard may start it at any
// time. The job looks at everything first and deletes after that: minutes, when there is a lot.
NSString *clean_old_models(void) {        // nil: started
    if (!g_rl_ready) return T(@"Tap Inject first: SpringBoard starts the cleanup.");
    @try { id cls = (id)rl_getClass("_DASScheduler"); SEL shared = NSSelectorFromString(@"sharedScheduler"), run = NSSelectorFromString(@"forceRunActivities:");
        id das = [cls respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(cls, shared) : nil;
        if (![das respondsToSelector:run]) return T(@"This iOS version has no such cleanup.");
        ((void (*)(id, SEL, id))objc_msgSend)(das, run, @[@"com.apple.aned.danglingModelsGC"]);
    } @catch (id e) { return [e description]; }
    app_log("[CLEAN] iOS was asked to delete the old model copies. It does that by itself in the background and says nothing; copies younger than a day are kept.");
    // what can be seen from here: the free space
    struct statfs f; statfs(NSHomeDirectory().fileSystemRepresentation, &f); int64_t before = (int64_t)f.f_bavail * f.f_bsize;
    for (NSNumber *m in @[@1, @3, @5, @10]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, m.intValue * 60 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        struct statfs n; statfs(NSHomeDirectory().fileSystemRepresentation, &n); int64_t now = (int64_t)n.f_bavail * n.f_bsize;
        rl_log(@"[CLEAN] after %d min: %.2f GB free, %+.2f GB since the start", m.intValue, now / 1e9, (now - before) / 1e9); });
    return nil;
}

@implementation ViewController
@end

@implementation MainViewController { UITextView *_tv; BOOL _busy; UIView *_statusPill, *_statusDot; UILabel *_statusLabel, *_statusDetail; }
- (void)buildInterface {
    self.title = @"Plut0n1um";
    self.view.backgroundColor = [UIColor plut_background];
    PlutAuroraView *aurora = [[PlutAuroraView alloc] initWithFrame:CGRectZero];
    aurora.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:aurora];
    [NSLayoutConstraint activateConstraints:@[
        [aurora.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [aurora.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [aurora.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [aurora.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];

    // The hero card: the app's plasma banner with the state of SpringBoard and the two actions.
    PlutBannerView *controls = [[PlutBannerView alloc] initWithFrame:CGRectZero];

    UIImageView *heroIcon = [[UIImageView alloc] initWithImage:plut_glass_tile_image(@"atom", 48)];
    [heroIcon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [heroIcon.widthAnchor constraintEqualToConstant:48].active = YES;
    [heroIcon.heightAnchor constraintEqualToConstant:48].active = YES;

    UILabel *eyebrow = [UILabel new];
    eyebrow.attributedText = [[NSAttributedString alloc] initWithString:@"PLUT0N1UM" attributes:@{
        NSFontAttributeName: plut_font(11, UIFontWeightBold, YES),
        NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.78],
        NSKernAttributeName: @1.6,
    }];
    UILabel *label = [UILabel new];
    label.text = @"SpringBoard";
    label.textColor = UIColor.whiteColor;
    label.font = plut_font(25, UIFontWeightBold, YES);
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    label.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *titles = [[UIStackView alloc] initWithArrangedSubviews:@[eyebrow, label]];
    titles.axis = UILayoutConstraintAxisVertical;
    titles.spacing = 1;
    titles.alignment = UIStackViewAlignmentLeading;
    [titles setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    _statusPill = [UIView new];
    _statusPill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
    _statusPill.layer.cornerRadius = 14;
    _statusPill.layer.cornerCurve = kCACornerCurveContinuous;
    _statusPill.clipsToBounds = YES;
    [_statusPill setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_statusPill setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    _statusDot = [UIView new];
    _statusDot.backgroundColor = UIColor.whiteColor;
    _statusDot.layer.cornerRadius = 3.5;
    [_statusDot.widthAnchor constraintEqualToConstant:7].active = YES;
    [_statusDot.heightAnchor constraintEqualToConstant:7].active = YES;
    _statusLabel = [UILabel new];
    _statusLabel.font = plut_font(12, UIFontWeightBold, YES);
    _statusLabel.textColor = UIColor.whiteColor;
    UIStackView *pillStack = [[UIStackView alloc] initWithArrangedSubviews:@[_statusDot, _statusLabel]];
    pillStack.spacing = 6;
    pillStack.alignment = UIStackViewAlignmentCenter;
    pillStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_statusPill addSubview:pillStack];
    [NSLayoutConstraint activateConstraints:@[
        [pillStack.leadingAnchor constraintEqualToAnchor:_statusPill.leadingAnchor constant:10],
        [pillStack.trailingAnchor constraintEqualToAnchor:_statusPill.trailingAnchor constant:-10],
        [pillStack.topAnchor constraintEqualToAnchor:_statusPill.topAnchor constant:5],
        [pillStack.bottomAnchor constraintEqualToAnchor:_statusPill.bottomAnchor constant:-5],
    ]];

    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [spacer setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [spacer.heightAnchor constraintEqualToConstant:1].active = YES;
    UIStackView *topRow = [[UIStackView alloc] initWithArrangedSubviews:@[heroIcon, titles, spacer, _statusPill]];
    topRow.spacing = 10;
    topRow.alignment = UIStackViewAlignmentCenter;

    _statusDetail = [UILabel new];
    _statusDetail.font = plut_font(13, UIFontWeightMedium, NO);
    _statusDetail.textColor = [UIColor colorWithWhite:1 alpha:0.84];
    _statusDetail.numberOfLines = 0;

    UIButtonConfiguration *injectStyle = [UIButtonConfiguration filledButtonConfiguration];
    injectStyle.baseBackgroundColor = UIColor.whiteColor;
    injectStyle.baseForegroundColor = [UIColor plut_deepAccent];
    injectStyle.image = [UIImage systemImageNamed:@"bolt.fill"];
    injectStyle.imagePadding = 8;
    injectStyle.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    injectStyle.contentInsets = NSDirectionalEdgeInsetsMake(13, 16, 13, 16);
    injectStyle.attributedTitle = [[NSAttributedString alloc] initWithString:T(@"Inject") attributes:@{
        NSFontAttributeName: plut_font(16, UIFontWeightBold, YES),
        NSForegroundColorAttributeName: [UIColor plut_deepAccent],
    }];
    UIButton *inject = [UIButton buttonWithConfiguration:injectStyle primaryAction:nil];
    [inject addTarget:self action:@selector(inject) forControlEvents:UIControlEventTouchUpInside];

    UIButtonConfiguration *respringStyle = [UIButtonConfiguration filledButtonConfiguration];
    respringStyle.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.20];
    respringStyle.baseForegroundColor = UIColor.whiteColor;
    respringStyle.image = [UIImage systemImageNamed:@"arrow.clockwise"];
    respringStyle.imagePadding = 8;
    respringStyle.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    respringStyle.contentInsets = NSDirectionalEdgeInsetsMake(13, 16, 13, 16);
    respringStyle.attributedTitle = [[NSAttributedString alloc] initWithString:T(@"Respring") attributes:@{
        NSFontAttributeName: plut_font(16, UIFontWeightBold, YES),
        NSForegroundColorAttributeName: UIColor.whiteColor,
    }];
    UIButton *respring = [UIButton buttonWithConfiguration:respringStyle primaryAction:nil];
    [respring addTarget:self action:@selector(respring) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[inject, respring]];
    buttons.spacing = 12;
    buttons.distribution = UIStackViewDistributionFillEqually;
    [buttons.heightAnchor constraintGreaterThanOrEqualToConstant:50].active = YES;

    UIStackView *panel = [[UIStackView alloc] initWithArrangedSubviews:@[topRow, _statusDetail, buttons]];
    panel.axis = UILayoutConstraintAxisVertical;
    panel.spacing = 12;
    [panel setCustomSpacing:16 afterView:_statusDetail];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [controls addSubview:panel];
    [NSLayoutConstraint activateConstraints:@[
        [panel.leadingAnchor constraintEqualToAnchor:controls.leadingAnchor constant:18],
        [panel.trailingAnchor constraintEqualToAnchor:controls.trailingAnchor constant:-18],
        [panel.topAnchor constraintEqualToAnchor:controls.topAnchor constant:18],
        [panel.bottomAnchor constraintEqualToAnchor:controls.bottomAnchor constant:-18],
    ]];

    // The activity log: a small gradient icon, a rounded title, and a card for the text.
    UIImageView *logIcon = [[UIImageView alloc] initWithImage:plut_tile_image(@"terminal.fill", 32, 1)];
    [logIcon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [logIcon.widthAnchor constraintEqualToConstant:32].active = YES;
    [logIcon.heightAnchor constraintEqualToConstant:32].active = YES;
    UILabel *logTitle = [UILabel new];
    logTitle.text = T(@"Activity Log");
    logTitle.font = plut_font(20, UIFontWeightBold, YES);
    logTitle.textColor = UIColor.labelColor;
    logTitle.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *logHeader = [[UIStackView alloc] initWithArrangedSubviews:@[logIcon, logTitle]];
    logHeader.spacing = 10;
    logHeader.alignment = UIStackViewAlignmentCenter;

    _tv = [UITextView new];
    _tv.editable = NO;
    _tv.textColor = UIColor.labelColor;
    _tv.backgroundColor = [UIColor plut_card];
    _tv.layer.cornerRadius = 22;
    _tv.layer.cornerCurve = kCACornerCurveContinuous;
    _tv.clipsToBounds = YES;
    _tv.layer.borderWidth = 0.8;
    _tv.layer.borderColor = [UIColor colorWithWhite:0.5 alpha:0.14].CGColor;
    _tv.textContainerInset = UIEdgeInsetsMake(14, 14, 14, 14);
    _tv.textContainer.lineFragmentPadding = 0;
    _tv.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1] scaledFontForFont:[UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular]];
    _tv.alwaysBounceVertical = YES;

    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[controls, logHeader, _tv]];
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 10;
    [content setCustomSpacing:22 afterView:controls];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:content];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide *margins = self.view.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [content.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [content.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-10],
    ]];

    UIBarButtonItem *share = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.up"] style:UIBarButtonItemStylePlain target:self action:@selector(shareLog:)];
    share.accessibilityLabel = T(@"Share Log");
    UIBarButtonItem *clean = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"trash"] style:UIBarButtonItemStylePlain target:self action:@selector(clean)];
    clean.accessibilityLabel = T(@"Clean up");
    self.navigationItem.rightBarButtonItems = @[ share, clean ];
    [self updateHero];
}
- (void)updateHero {
    UIColor *dot = UIColor.whiteColor;
    NSString *title, *detail;
    if (_busy) {
        title = T(@"Working…");
        detail = T(@"Hold tight — this only takes a moment.");
        dot = [UIColor colorWithRed:1.0 green:0.82 blue:0.40 alpha:1.0];
    } else if (g_rl_ready) {
        title = T(@"Live");
        detail = T(@"Keep this app open in the background: closing it or a respring removes the tweaks.");
        dot = [UIColor colorWithRed:0.45 green:1.0 blue:0.66 alpha:1.0];
    } else {
        title = T(@"Ready");
        detail = T(@"Tap Inject to bring your tweaks to life.");
    }
    _statusLabel.text = title;
    _statusDetail.text = detail;
    _statusDot.backgroundColor = dot;
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self updateHero]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    [self buildInterface];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:AppLogDidChange object:nil];
    // A suspended app cannot answer hooks and SpringBoard's main thread would hang in the next hooked call: without a
    // keep-alive assertion the hooks leave when the app goes to the background and come back with it.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        if (g_rl_ready && !g_rl_keepalive && !g_inj_local) { app_log("[HOOK] going to the background without keep-alive: hooks removed until the app is opened again"); rl_hooks_remove_all(); } }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        if (g_rl_ready && !g_rl_keepalive && !g_inj_local) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ rl_hooks_install_pending(); }); }];
    NSArray *args = NSProcessInfo.processInfo.arguments;
    { extern const void *_dyld_get_shared_cache_range(size_t *length); size_t len = 0; const void *b = _dyld_get_shared_cache_range(&len);
      rl_log(@"[INJ] jinsb %@, this app's shared cache: 0x%llx (slide 0x%llx, %zu MB)", [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"], (uint64_t)b, (uint64_t)b - 0x180000000ull, len >> 20); }
    { extern int g_local_handoff; g_local_handoff = [args containsObject:@"handoff"]; }
    { extern int g_pump_loop; g_pump_loop = [args containsObject:@"pumploop"]; }
    if ([args containsObject:@"local"]) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{      // loopback: everything inside this app
        if (!inject_local() && !rl_start()) { rl_selftest(); app_log("=== ready ===");
            if ([args containsObject:@"cmd"]) { extern void rl_cmd_loop(void); rl_cmd_loop(); }       // the command channel against this app itself: new helpers run here before they run inside SpringBoard
        } else app_log("=== done ==="); });
    if ([args containsObject:@"inject"]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self inject]; });
    if ([args containsObject:@"ktest"]) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ kernel_selftest(); app_log("=== done ==="); });
    if ([args containsObject:@"respring"]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self respring]; });
}
- (void)refresh { NSString *t = app_log_text(); if (t.length > 60000) t = [t substringFromIndex:t.length - 60000]; _tv.text = t; [_tv scrollRangeToVisible:NSMakeRange(_tv.text.length, 0)]; [self updateHero]; }
// (the respring can take the app down before the system has written a setting changed a moment ago)
- (void)respring { CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication); respring_present(self); }
- (void)alert:(NSString *)title text:(NSString *)text action:(UIAlertAction *)action {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:text preferredStyle:UIAlertControllerStyleAlert];
    if (action) [a addAction:action]; [a addAction:[UIAlertAction actionWithTitle:action ? T(@"Cancel") : T(@"OK") style:UIAlertActionStyleCancel handler:nil]]; [self presentViewController:a animated:YES completion:nil];
}
- (void)clean {
    if (!g_rl_ready) { [self alert:T(@"Clean up") text:T(@"Tap Inject first: SpringBoard starts the cleanup.") action:nil]; return; }
    [self alert:T(@"Clean up") text:T(@"iOS deletes the files that earlier injections left in System Data. This can take several minutes.") action:[UIAlertAction actionWithTitle:T(@"Clean up") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        dispatch_async(rl_tweak_queue(), ^{ NSString *why = clean_old_models(); if (why) dispatch_async(dispatch_get_main_queue(), ^{ [self alert:T(@"Clean up") text:why action:nil]; }); }); }]];
}
// The log file holds the earlier runs too: after a freeze or a restart it is the only record of the run that failed.
- (void)shareLog:(UIBarButtonItem *)item {
    NSURL *file = [NSURL fileURLWithPath:[Docs() stringByAppendingPathComponent:@"jinsb_log.txt"]];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
    share.popoverPresentationController.barButtonItem = item; [self presentViewController:share animated:YES completion:nil];
}
- (void)inject {
    // A second injection into a SpringBoard whose main thread already waits on this app's hooks borrows that very
    // thread again and stops it for good: the phone freezes. Once per run of the app is all it takes.
    if (g_rl_ready) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:T(@"Already injected") message:T(@"The tweaks are running. To start other tweaks, close this app, open it again and tap Inject.") preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:T(@"OK") style:UIAlertActionStyleCancel handler:nil]]; [self presentViewController:a animated:YES completion:nil]; return;
    }
    if (_busy) return; _busy = YES; UIApplication.sharedApplication.idleTimerDisabled = YES;      // (the display stays on while it injects)
    [self updateHero];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        kernel_run(inject_hook);
        { extern int g_inj_armed, inject_target_phase2(void); if (g_inj_armed) inject_target_phase2(); }       // target mode (an ordinary app), see Inject.m
        // hooks go in only after the kernel session has been closed
        NSArray *args = NSProcessInfo.processInfo.arguments;
        if (g_inj_ready && !rl_start()) {
            rl_keepalive(); if ([args containsObject:@"selftest"]) rl_selftest(); app_log("=== ready ===");
            rl_log(@"%@", T(@"Keep this app open in the background: closing it or a respring removes the tweaks."));
            if ([args containsObject:@"home"]) dispatch_async(dispatch_get_main_queue(), ^{ [UIApplication.sharedApplication performSelector:NSSelectorFromString(@"suspend")]; });
            if ([args containsObject:@"cmd"]) { extern void rl_cmd_loop(void); static dispatch_once_t once; dispatch_once(&once, ^{ dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ rl_cmd_loop(); }); }); }      // development: commands from the Mac (Cmd.m)
            if ([args containsObject:@"mwpress"]) @autoreleasepool { @try {        // test aid: the long-press action MilkyWay attaches to the app switcher's cards, sent to every card as the gesture would send it
                sleep(6);
                // the action only looks at [gesture state]: any object whose -state is 1 (UIGestureRecognizerStateBegan) will do - a paused property animator is "active" = 1
                id fake = [[(id)rl_getClass("UIViewPropertyAnimator") alloc] initWithDuration:600 curve:0 animations:nil]; [fake pauseAnimation];
                for (NSString *cn in @[@"SBAppSwitcherPageView", @"SBFluidSwitcherItemContainer"]) { NSArray *cards = rl_find_views(cn.UTF8String);
                    rl_log(@"[WATCH] %lu %@ in SpringBoard's windows; stand-in gesture state %ld", (unsigned long)cards.count, cn, (long)[(UIGestureRecognizer *)fake state]);
                    for (id card in cards) { if (rl_find_views("MWWindowView").count >= 2) break; ((void (*)(id, SEL, id))objc_msgSend)(card, NSSelectorFromString(@"mw_longPressAction:"), fake); sleep(1); }
                    if (cards.count) break; }
                sleep(6); rl_dump_views("MWWindowView"); rl_screenshot([Docs() stringByAppendingPathComponent:@"mwp.png"]);
            } @catch (id e) { rl_log(@"[WATCH] exception: %@", e); } }
            for (NSString *a in args) if ([a hasPrefix:@"mwtest="]) {       // test aid: MilkyWay's own window function for that app (which must be running), as the long-press in the app switcher would call it
                extern void mw_createWindowForApp(NSString *bundleID, NSString *sceneID) __attribute__((weak_import)); NSString *bid = [a substringFromIndex:7];
                sleep(25); rl_log(@"[WATCH] MilkyWay: window for %@", bid);
                if (&mw_createWindowForApp) dispatch_async(rl_tweak_queue(), ^{ @try { mw_createWindowForApp(bid, nil); } @catch (id e) { rl_log(@"[WATCH] exception: %@", e); } });
                sleep(10); rl_log(@"[WATCH] hook calls %@", rl_hook_stats()); rl_dump_views("MWWindowView"); rl_screenshot([Docs() stringByAppendingPathComponent:@"mw1.png"]);
                @try { id app = [(id)rl_getClass("UIApplication") sharedApplication]; SEL home = NSSelectorFromString(@"_simulateHomeButtonPress");          // to the home screen: the window must stay, with the app live in it
                    if ([app respondsToSelector:home]) { ((void (*)(id, SEL))objc_msgSend)(app, home); sleep(4); rl_screenshot([Docs() stringByAppendingPathComponent:@"mw2.png"]); } else rl_log(@"[WATCH] no _simulateHomeButtonPress here");
                } @catch (id e) { rl_log(@"[WATCH] exception: %@", e); }
            }
            if ([args containsObject:@"mwbuttons"] || [args containsObject:@"mwclose"]) @autoreleasepool { @try {      // test aid: the buttons of MilkyWay's window, pressed the way UIKit does it (SpringBoard sends the action)
                uint64_t v = rl_find_view("MWWindowView"); id wv = v ? rl_import(v, 1, 0) : nil; if (!wv) rl_log(@"[WATCH] no MWWindowView on screen");
                int k = 0; for (NSString *name in !wv ? @[] : [args containsObject:@"mwclose"] ? @[@"closeButton"] : @[@"maxButton", @"minButton", @"minButton", @"closeButton"]) {
                    UIControl *btn = ((id (*)(id, SEL))objc_msgSend)(wv, NSSelectorFromString(name)); [btn sendActionsForControlEvents:UIControlEventTouchUpInside]; sleep(2);
                    CGRect fr = [(UIView *)wv frame]; rl_log(@"[WATCH] %@ pressed: window frame {%.0f,%.0f,%.0f,%.0f} in a window: %d", name, fr.origin.x, fr.origin.y, fr.size.width, fr.size.height, [(UIView *)wv window] != nil);
                    rl_screenshot([Docs() stringByAppendingPathComponent:[NSString stringWithFormat:@"mwb%d.png", ++k]]); }
            } @catch (id e) { rl_log(@"[WATCH] exception: %@", e); } }
            if ([args containsObject:@"watch"]) for (int i = 1; i <= 9; i++) {         // test aid: progress while the app sits in the background
                sleep(10); rl_log(@"[WATCH] %d s after ready: hook calls %@", i * 10, rl_hook_stats());
                if (i == 1) rl_poke_views("STUIStatusBarStringView");
                if (i == 2 || i == 8) { rl_dump_views("STUIStatusBarStringView"); rl_screenshot([Docs() stringByAppendingPathComponent:[NSString stringWithFormat:@"shot%d.png", i]]); }
            }
        } else app_log("=== done ===");
        dispatch_async(dispatch_get_main_queue(), ^{ self->_busy = NO; UIApplication.sharedApplication.idleTimerDisabled = g_rl_ready && !g_rl_keepalive; [self updateHero]; });
    });
}
@end
