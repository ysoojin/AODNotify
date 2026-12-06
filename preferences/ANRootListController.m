#import <Preferences/PSListController.h>
#import <UIKit/UIKit.h>
@interface ANRootListController : PSListController
-(void)copyDiagnostic;
@end
@implementation ANRootListController
- (NSArray *)specifiers { if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self]; return _specifiers; }
- (void)copyDiagnostic {
 CFPreferencesAppSynchronize(CFSTR("com.aodnotify.preferences"));
 CFPropertyListRef value=CFPreferencesCopyAppValue(CFSTR("LastDiagnostic"),CFSTR("com.aodnotify.preferences"));
 NSString *message=value?CFBridgingRelease(value):@"No diagnostic available. Respring and test an icon.";
 if(![message isKindOfClass:NSString.class])message=@"Invalid diagnostic";
 UIPasteboard.generalPasteboard.string=message;
 UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"AODNotify 진단 정보" message:message preferredStyle:UIAlertControllerStyleAlert];
 [alert addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:nil]];
 [self presentViewController:alert animated:YES completion:nil];
}
@end
