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
 self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"진단" style:UIBarButtonItemStylePlain target:self action:@selector(showDiagnostic)];
}
- (void)showDiagnostic {
 UIViewController *vc=[UIViewController new];
 vc.title=@"AODNotify 진단 정보";
 UITextView *tv=[[UITextView alloc] initWithFrame:CGRectZero];
 tv.editable=NO;tv.selectable=YES;tv.font=[UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];tv.text=[self diagnosticText];
 tv.backgroundColor=UIColor.systemBackgroundColor;vc.view=tv;
 [self.navigationController pushViewController:vc animated:YES];
}
- (void)copyDiagnostic:(PSSpecifier *)specifier {
 (void)specifier;[self showDiagnostic];
}
@end
