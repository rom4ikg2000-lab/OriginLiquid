// OLAppDelegate.m

#import "OLAppDelegate.h"
#import "OLUI.h"
#import "OLL10n.h"
#import "OLConstants.h"
#import "OLConfiguration.h"
#import "OLCompatibility.h"
#import "OLHomeViewController.h"
#import "OLThemesViewController.h"
#import "OLEffectsViewController.h"
#import "OLSettingsViewController.h"

@implementation OLAppDelegate

- (BOOL)application:(UIApplication *)application
didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    OLEnsureDataDirectories();
    [[OLConfiguration sharedConfiguration] reload];
    [OLCompatibility logGPUProbeOnce:@"app-launch"];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [OLUI background];
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    UITabBarController *tabs = [UITabBarController new];
    tabs.view.backgroundColor = [OLUI background];
    [OLUI styleTabBar:tabs.tabBar];

    NSArray *controllers = @[
        [self wrap:[[OLHomeViewController alloc] init]
             title:OLL(@"tab.home") symbol:@"house"],
        [self wrap:[[OLThemesViewController alloc] init]
             title:OLL(@"tab.themes") symbol:@"square.stack.3d.up"],
        [self wrap:[[OLEffectsViewController alloc] init]
             title:OLL(@"tab.effects") symbol:@"drop"],
        [self wrap:[[OLSettingsViewController alloc] init]
             title:OLL(@"tab.settings") symbol:@"slider.horizontal.3"],
    ];
    tabs.viewControllers = controllers;
    tabs.selectedIndex = 0;

    self.window.rootViewController = tabs;
    [self.window makeKeyAndVisible];
    return YES;
}

- (UINavigationController *)wrap:(UIViewController *)root title:(NSString *)title symbol:(NSString *)symbol {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    nav.navigationBar.prefersLargeTitles = YES;
    [OLUI styleNavigationBar:nav.navigationBar];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
                                                   image:[UIImage systemImageNamed:symbol]
                                                     tag:0];
    return nav;
}

@end
