//  SceneDelegate.m

#import "SceneDelegate.h"
#import "ViewController.h"
#import "Prefs.h"
#import "Sources.h"
#import "AppInject.h"
#import "AppAppearance.h"

@interface SceneDelegate ()

@end

@implementation SceneDelegate


- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    // Use this method to optionally configure and attach the UIWindow `window` to the provided UIWindowScene `scene`.
    // If using a storyboard, the `window` property will automatically be initialized and attached to the scene.
    // This delegate does not imply the connecting scene or session are new (see `application:configurationForConnectingSceneSession` instead).
    static dispatch_once_t once; dispatch_once(&once, ^{ prefs_keep_copy(); });
    UINavigationController *log = [[UINavigationController alloc] initWithRootViewController:[MainViewController new]];
    log.tabBarItem = [[UITabBarItem alloc] initWithTitle:T(@"Log") image:[UIImage systemImageNamed:@"terminal"] selectedImage:[UIImage systemImageNamed:@"terminal.fill"]];
    UINavigationController *tweaks = [[UINavigationController alloc] initWithRootViewController:[TweaksViewController new]];
    tweaks.tabBarItem = [[UITabBarItem alloc] initWithTitle:T(@"Tweaks") image:[UIImage systemImageNamed:@"slider.horizontal.3"] selectedImage:[UIImage systemImageNamed:@"slider.horizontal.3"]];
    UINavigationController *sources = [[UINavigationController alloc] initWithRootViewController:[SourcesViewController new]];
    sources.tabBarItem = [[UITabBarItem alloc] initWithTitle:T(@"Sources") image:[UIImage systemImageNamed:@"square.stack.3d.up"] selectedImage:[UIImage systemImageNamed:@"square.stack.3d.up.fill"]];
    UINavigationController *apps = [[UINavigationController alloc] initWithRootViewController:[AppsViewController new]];
    apps.tabBarItem = [[UITabBarItem alloc] initWithTitle:T(@"Apps") image:[UIImage systemImageNamed:@"square.grid.2x2"] selectedImage:[UIImage systemImageNamed:@"square.grid.2x2.fill"]];
    UITabBarController *tabs = [UITabBarController new]; tabs.viewControllers = @[log, tweaks, apps, sources];
    tabs.view.backgroundColor = [UIColor plut_background];
    UIColor *accent = [UIColor colorNamed:@"AccentColor"];
    self.window.tintColor = accent;
    tabs.tabBar.tintColor = accent;
    tabs.tabBar.unselectedItemTintColor = [UIColor plut_textTertiary];

    NSDictionary *titleAttributes = @{ NSForegroundColorAttributeName: UIColor.labelColor,
                                       NSFontAttributeName: plut_font(17, UIFontWeightBold, YES) };
    NSDictionary *largeTitleAttributes = @{ NSForegroundColorAttributeName: UIColor.labelColor,
                                            NSFontAttributeName: plut_font(34, UIFontWeightHeavy, YES) };
    UINavigationBarAppearance *standard = [UINavigationBarAppearance new];
    [standard configureWithDefaultBackground];
    standard.titleTextAttributes = titleAttributes;
    standard.largeTitleTextAttributes = largeTitleAttributes;
    standard.shadowColor = UIColor.clearColor;
    UINavigationBarAppearance *scrollEdge = [UINavigationBarAppearance new];
    [scrollEdge configureWithTransparentBackground];
    scrollEdge.titleTextAttributes = titleAttributes;
    scrollEdge.largeTitleTextAttributes = largeTitleAttributes;
    for (UINavigationController *nav in @[log, tweaks, apps, sources]) {
        nav.navigationBar.prefersLargeTitles = YES;
        nav.navigationBar.tintColor = accent;
        nav.navigationBar.standardAppearance = standard;
        nav.navigationBar.compactAppearance = standard;
        nav.navigationBar.scrollEdgeAppearance = scrollEdge;
        nav.topViewController.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    }
    if ([NSProcessInfo.processInfo.arguments containsObject:@"tab=apps"]) tabs.selectedIndex = 2;
    if ([NSProcessInfo.processInfo.arguments containsObject:@"tab=tweaks"]) tabs.selectedIndex = 1;
    if ([NSProcessInfo.processInfo.arguments containsObject:@"tab=sources"]) tabs.selectedIndex = 3;
    self.window.rootViewController = tabs;
    [log.viewControllers.firstObject loadViewIfNeeded];      // the log's controller reads the launch arguments, whichever tab is in front
}


- (void)sceneDidDisconnect:(UIScene *)scene {
    // Called as the scene is being released by the system.
    // This occurs shortly after the scene enters the background, or when its session is discarded.
    // Release any resources associated with this scene that can be re-created the next time the scene connects.
    // The scene may re-connect later, as its session was not necessarily discarded (see `application:didDiscardSceneSessions` instead).
}


- (void)sceneDidBecomeActive:(UIScene *)scene {
    // Called when the scene has moved from an inactive state to an active state.
    // Use this method to restart any tasks that were paused (or not yet started) when the scene was inactive.
}


- (void)sceneWillResignActive:(UIScene *)scene {
    // Called when the scene will move from an active state to an inactive state.
    // This may occur due to temporary interruptions (ex. an incoming phone call).
}


- (void)sceneWillEnterForeground:(UIScene *)scene {
    // Called as the scene transitions from the background to the foreground.
    // Use this method to undo the changes made on entering the background.
}


- (void)sceneDidEnterBackground:(UIScene *)scene {
    // Called as the scene transitions from the foreground to the background.
    // Use this method to save data, release shared resources, and store enough scene-specific state information
    // to restore the scene back to its current state.
}


@end
