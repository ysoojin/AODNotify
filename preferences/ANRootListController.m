#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>
@interface ANRootListController : PSListController
@end
@implementation ANRootListController
- (NSString *)diagnosticText {
 CFPreferencesAppSynchronize(CFSTR("com.aodnotify.preferences"));
 NSString *file=[NSString stringWithContentsOfFile:@"/var/mobile/Library/Preferences/com.aodnotify.diagnostic.txt" encoding:NSUTF8StringEncoding error:NULL];
 if(file.length)return file;
 CFPropertyListRef value=CFPreferencesCopyAppValue(CFSTR("LastDiagnostic"),CFSTR("com.aodnotify.preferences"));
 id message=value?CFBridgingRelease(value):nil;
 return [message isKindOfClass:NSString.class]?message:@"No diagnostic available. Respring and test an icon.";
}
- (NSArray *)specifiers {
 if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
 return _specifiers;
}
- (void)viewDidAppear:(BOOL)animated {
 [super viewDidAppear:animated];
 self.navigationItem.rightBarButtonItems=@[[[UIBarButtonItem alloc] initWithTitle:@"진단" style:UIBarButtonItemStylePlain target:self action:@selector(showDiagnostic)],[[UIBarButtonItem alloc] initWithTitle:@"순정 테스트" style:UIBarButtonItemStylePlain target:self action:@selector(toggleNativeTest)]];
}
- (BOOL)nativeTestActive {
 return [[NSFileManager defaultManager] fileExistsAtPath:@"/var/mobile/Library/Preferences/com.aodnotify.native-test"];
}
- (void)toggleNativeTest {
 NSString *path=@"/var/mobile/Library/Preferences/com.aodnotify.native-test";
 NSError *error=nil;
 BOOL ok=[self nativeTestActive]?[[NSFileManager defaultManager] removeItemAtPath:path error:&error]:[@"1" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&error];
 if(ok)CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),CFSTR("com.aodnotify.preferences.changed"),NULL,NULL,true);
 NSString *msg=ok?([self nativeTestActive]?@"순정 테스트 켜짐. 잠금화면에서 새 알림 배너를 직접 누르세요.":@"순정 테스트 꺼짐. 아이콘 표시가 다시 활성화됩니다."):([error localizedDescription]?:@"파일 저장 실패");
 UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"순정 테스트" message:msg preferredStyle:UIAlertControllerStyleAlert];
 [alert addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:nil]];
 [self presentViewController:alert animated:YES completion:nil];
}
- (void)showDiagnostic {
 UIViewController *vc=[UIViewController new];
 vc.title=@"AODNotify 진단 정보";
 UITextView *tv=[[UITextView alloc] initWithFrame:CGRectZero];
 tv.editable=NO;tv.selectable=YES;tv.font=[UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];tv.text=[NSString stringWithFormat:@"순정 테스트: %@\n\n%@",[self nativeTestActive]?@"ON":@"OFF",[self diagnosticText]];
 tv.backgroundColor=UIColor.systemBackgroundColor;vc.view=tv;
 [self.navigationController pushViewController:vc animated:YES];
}
- (void)copyDiagnostic:(PSSpecifier *)specifier {
 (void)specifier;[self showDiagnostic];
}
@end
