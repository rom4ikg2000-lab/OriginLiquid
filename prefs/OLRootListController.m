// OLRootListController.m

#import "OLRootListController.h"
#import "OLConfiguration.h"
#import "OLCompatibility.h"
#import "OLConstants.h"
#import "OLNotifications.h"
#import "OLLogger.h"
#import <notify.h>

@implementation OLRootListController

#pragma mark - Helpers

- (void)ol_alertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:title
                                            message:message
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Actions

// Opens the companion editor through its registered URL scheme. Settings
// cannot host a mask-painting canvas, so the editor stays an app; everything
// configurable lives here.
- (void)openEditor:(id)specifier {
    NSURL *url = [NSURL URLWithString:@"originliquid://editor"];
    UIApplication *app = [UIApplication sharedApplication];
    // Do NOT use canOpenURL: here. The caller is Settings.app, and iOS requires
    // LSApplicationQueriesSchemes in the CALLER's Info.plist for that check —
    // which we cannot add to a system app. canOpenURL therefore always returns
    // NO and the button would claim the editor is missing even when installed.
    // openURL: has no such restriction; trust its completion handler instead.
    [app openURL:url options:@{} completionHandler:^(BOOL success) {
        if (success) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self ol_alertWithTitle:@"OriginLiquid"
                            message:@"Не удалось открыть редактор. Он ставится вместе с твиком; "
                                    @"если его нет — переустановите пакет."];
        });
    }];
}

- (void)reloadConfiguration:(id)specifier {
    OLConfiguration *config = [OLConfiguration sharedConfiguration];
    [config reload];
    [config postChangeNotification];
    [self reloadSpecifiers];
    [self ol_alertWithTitle:@"Конфигурация перечитана"
                    message:[NSString stringWithFormat:@"Движок: %@\nЭкран блокировки: %@",
                             config.enabled ? @"включён" : @"выключен",
                             config.experimentalLockScreenIntegration ? @"разрешён" : @"выключен"]];
}

- (void)showCompatibility:(id)specifier {
    NSString *summary = [OLCompatibility summary];
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Совместимость"
                                            message:summary
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Скопировать"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string = summary;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Закрыть"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)exportDiagnostics:(id)specifier {
    NSString *report = OLLogExportText();
    report = [report stringByAppendingFormat:@"\n\n== compatibility ==\n%@",
              [OLCompatibility summary]];
    [UIPasteboard generalPasteboard].string = report;
    [self ol_alertWithTitle:@"Диагностика скопирована"
                    message:@"Отчёт в буфере обмена: версия, устройство, iOS, состояние "
                            @"safe mode, последние строки лога и список классов."];
}

- (void)resetSettings:(id)specifier {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Сбросить настройки?"
                                            message:@"Все параметры вернутся к значениям по умолчанию. "
                                                    @"Темы и обои не удаляются."
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:@"Сбросить"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *a) {
        OLConfiguration *config = [OLConfiguration sharedConfiguration];
        [config resetToDefaults];
        [config save];
        [config postChangeNotification];
        [self reloadSpecifiers];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Отмена"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    alert.popoverPresentationController.sourceView = self.view;
    alert.popoverPresentationController.sourceRect =
        CGRectMake(self.view.bounds.size.width * 0.5, self.view.bounds.size.height * 0.5, 1, 1);
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)restoreStock:(id)specifier {
    OLConfiguration *config = [OLConfiguration sharedConfiguration];
    config.enabled = NO;
    config.experimentalLockScreenIntegration = NO;
    [config save];
    [config postChangeNotification];
    notify_post(OLThemeAppliedDarwinNotification.UTF8String);
    [self reloadSpecifiers];
    [self ol_alertWithTitle:@"Стандартные обои"
                    message:@"Движок отключён, слой снят. Системные обои не изменялись — "
                            @"они и не затрагивались."];
}

@end
