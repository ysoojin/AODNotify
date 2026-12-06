#import <Preferences/PSListController.h>
@interface ANRootListController : PSListController
@end
@implementation ANRootListController
- (NSArray *)specifiers {
 if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
 return _specifiers;
}
@end
