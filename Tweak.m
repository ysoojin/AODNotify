#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <substrate.h>
static NSMutableDictionary *pending;
// Suppress only requests already present for the app whose icon was used.
// Keep the actual system notifications intact and allow future requests.
static NSMutableDictionary<NSString *, NSString *> *openedRequests;
static NSDictionary<NSString *, NSString *> *openingRequests;
static void ConfirmOpened(void){
 // Only commit the visual exclusion when the cover sheet has departed.
 for(NSString *key in openingRequests){
   if([pending[key][@"bundle"] isEqualToString:openingRequests[key]])openedRequests[key]=openingRequests[key];
 }
 openingRequests=nil;
}
static __weak UIViewController *cover, *list;
static UIStackView *strip;
static NSMapTable<UIView *, NSNumber *> *hiddenCells;
// SBBacklightController's inactive-on (Always-On Display) state.
static const NSInteger ANAlwaysOnBacklightState=3;
static BOOL backlightKnown;
static NSInteger backlightState;
static NSUInteger visibilityToken;
static NSMapTable<NSString *, UIView *> *matchedViews;
static void Schedule(void);
static NSUInteger generation;
static BOOL ready;
static CGFloat Pref(NSString *key, CGFloat fallback, CGFloat lo, CGFloat hi) { CFPropertyListRef v=CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.aodnotify.preferences")); if(!v)return fallback; id obj=CFBridgingRelease(v); return [obj respondsToSelector:@selector(doubleValue)] ? MIN(hi,MAX(lo,[obj doubleValue])) : fallback; }
static NSLayoutConstraint *horizontal, *vertical;
static id Get(id obj, NSString *name) {
 SEL s=NSSelectorFromString(name);
 if (![obj respondsToSelector:s]) return nil;
 NSMethodSignature *sig=[obj methodSignatureForSelector:s];
 if (!sig || sig.numberOfArguments!=2 || sig.methodReturnType[0]!='@') return nil;
 return ((id(*)(id,SEL))objc_msgSend)(obj,s);
}
static BOOL AODActive(void){
 if(!backlightKnown){
   Class c=NSClassFromString(@"SBBacklightController");
   id controller=Get(c,@"sharedInstanceIfExists")?:Get(c,@"sharedInstance");
   SEL sel=NSSelectorFromString(@"backlightState");
   NSMethodSignature *sig=[controller methodSignatureForSelector:sel];
   if(sig && sig.numberOfArguments==2 && (sig.methodReturnType[0]=='q'||sig.methodReturnType[0]=='Q')){
     backlightState=((NSInteger(*)(id,SEL))objc_msgSend)(controller,sel);
     backlightKnown=YES;
   }
 }
 return backlightKnown && backlightState==ANAlwaysOnBacklightState;
}
static NSString *Str(id obj,NSString *name) { id v=Get(obj,name); return [v isKindOfClass:NSString.class]?v:nil; }
static void Restore(void) {
 for(UIView *v in hiddenCells.keyEnumerator.allObjects){NSNumber *alpha=[hiddenCells objectForKey:v];if(alpha)v.alpha=alpha.doubleValue;}
 [hiddenCells removeAllObjects];
}
static BOOL VisibleStrip(void){
 if(!strip || strip.hidden || !strip.window || !strip.arrangedSubviews.count || CGRectIsEmpty(strip.bounds))return NO;
 CGRect r=[strip convertRect:strip.bounds toView:strip.window];
 if(!CGRectContainsRect(strip.window.bounds,r))return NO;
 for(UIView *v=strip;v;v=v.superview){if(v.hidden||v.alpha<0.05)return NO; if(v.clipsToBounds && !CGRectContainsRect([v convertRect:v.bounds toView:strip.window],r))return NO;}
 for(UIButton *b in strip.arrangedSubviews){if(b.hidden||b.alpha<0.05||!b.currentImage||CGRectIsEmpty(b.bounds))return NO;}
 return YES;
}
static void HideCells(UIView *v, NSSet *apps, BOOL openedOnly){
 if(!v || v==strip)return;
 // Match only actual notification collection cells, and only if their request is identifiable.
 if(([v isKindOfClass:UICollectionViewCell.class] && [NSStringFromClass(v.class) hasPrefix:@"NC"]) || [NSStringFromClass(v.class) isEqualToString:@"NCNotificationShortLookView"]){
   id request=Get(v,@"notificationRequest");
   if(!request)request=Get(Get(v,@"contentViewController"),@"notificationRequest");
   if(!request){ UIResponder *responder=v.nextResponder; for(NSUInteger i=0;responder && i<8;i++,responder=responder.nextResponder){if([responder isKindOfClass:UIViewController.class]){request=Get(responder,@"notificationRequest");if(request)break;}} }
   NSString *bundle=Str(request,@"sectionIdentifier")?:Str(request,@"sectionID");
   NSString *key=Str(request,@"notificationIdentifier")?:Str(request,@"identifier")?:Str(request,@"notificationID");
   BOOL opened=bundle && key && [openedRequests[key] isEqualToString:bundle];
   if(bundle && key && pending[key] && (openedOnly?opened:(!opened && [apps containsObject:bundle]))){
     if(![hiddenCells objectForKey:v])[hiddenCells setObject:@(v.alpha) forKey:v];
     if(!openedOnly)[matchedViews setObject:v forKey:key];
     v.alpha=0;return;
   }
 }
 for(UIView *child in v.subviews)HideCells(child,apps,openedOnly);
}
static UIImage *Icon(NSString *bundle) {
 SEL s=NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
 if ([UIImage respondsToSelector:s]) {
 UIImage *i=((id(*)(id,SEL,id,int,CGFloat))objc_msgSend)(UIImage.class,s,bundle,2,UIScreen.mainScreen.scale);
 if ([i isKindOfClass:UIImage.class]) return i;
 }
 return [UIImage systemImageNamed:@"app.fill"];
}
static id RequestForController(id controller){
 return Get(controller,@"notificationRequest");
}
static BOOL SameRequestApp(id request,NSString *bundle,NSString *key){
 NSString *b=Str(request,@"sectionIdentifier")?:Str(request,@"sectionID");
 NSString *k=Str(request,@"notificationIdentifier")?:Str(request,@"identifier")?:Str(request,@"notificationID");
 return b && k && [b isEqualToString:bundle] && [k isEqualToString:key];
}
static UIView *FindShortLook(UIView *v){
 if([NSStringFromClass(v.class) isEqualToString:@"NCNotificationShortLookView"])return v;
 for(UIView *child in v.subviews){UIView *found=FindShortLook(child);if(found)return found;}
 return nil;
}
static UIViewController *StockOwner(UIView *view,NSString *bundle,NSString *key){
 if(!view.window)return nil;
 Class cls=NSClassFromString(@"CSNotificationViewController");
 for(UIResponder *o=view.nextResponder;o;o=o.nextResponder){
   if(![o isKindOfClass:cls])continue;
   id request=RequestForController(o)?:Get(view,@"notificationRequest");
   return SameRequestApp(request,bundle,key)?(UIViewController *)o:nil;
 }
 return nil;
}
static BOOL InvokeStockTap(UIView *view,UIViewController *owner){
 if(!owner||!view||!view.window)return NO;
 // Invoke the stock notification action observed in v0.2.13.
 // Leave authentication and app routing to SpringBoard.
 SEL sel=NSSelectorFromString(@"_executeDefaultAction:");
 NSMethodSignature *sig=[owner methodSignatureForSelector:sel];
 if(!sig||sig.numberOfArguments!=3||sig.methodReturnType[0]!='v'||[sig getArgumentTypeAtIndex:2][0]!='B')return NO;
 @try { ((void(*)(id,SEL,BOOL))objc_msgSend)(owner,sel,YES); return YES; }
 @catch(NSException *e){ (void)e; return NO; }
}
@interface ANTarget:NSObject
-(void)tap:(UIButton *)sender;
@end
static ANTarget *target;
@implementation ANTarget
-(void)tap:(UIButton *)sender {
 if(!sender || !VisibleStrip() || !cover.view.window)return;
 NSString *bundle=sender.accessibilityLabel;
 NSString *latest=nil; double newest=-1;
 for(NSString *key in pending){
   NSDictionary *entry=pending[key];
   if(!openedRequests[key] && [entry[@"bundle"] isEqualToString:bundle] && [entry[@"time"] doubleValue]>newest){
      latest=key;newest=[entry[@"time"] doubleValue];
   }
 }
 if(!Pref(@"OpenApp",1,0,1) || !latest)return;
 // Let the original notification controller handle device authentication.
 UIView *matched=[matchedViews objectForKey:latest];
 UIView *shortLook=FindShortLook(matched);
 UIViewController *owner=StockOwner(shortLook,bundle,latest);
 // Snapshot the tapped app's existing requests, not notifications that
 // might arrive while iOS is authenticating or launching the app.
 NSMutableDictionary *snapshot=[NSMutableDictionary new];
 for(NSString *key in pending){
   if([pending[key][@"bundle"] isEqualToString:bundle])snapshot[key]=bundle;
 }
 UIViewController *originalCover=cover;
 if(InvokeStockTap(shortLook,owner)){
   NSDictionary *candidate=[snapshot copy];
   openingRequests=candidate;
   if(cover!=originalCover)ConfirmOpened(); // The action may dismiss synchronously.
   else dispatch_after(dispatch_time(DISPATCH_TIME_NOW,15*NSEC_PER_SEC),dispatch_get_main_queue(),^{
     if(openingRequests==candidate)openingRequests=nil;
   });
   if(!AODActive())Schedule();
 }
}
@end
static void Render(void) {
 NSUInteger token=++visibilityToken;
 Restore(); [matchedViews removeAllObjects];
 if (!ready || !Pref(@"Enabled",1,0,1) || !cover.isViewLoaded || !cover.view.window || !list.isViewLoaded || ![list.view isDescendantOfView:cover.view] || !pending.count) {strip.hidden=YES;return;}
 // Restore all native cells first, then suppress only the opened app's old
 // requests. All other stock banners remain interactive on the awake screen.
 if(openedRequests.count){
   HideCells(list.view,nil,YES);
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,250*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
     if(token==visibilityToken && cover.view.window && list.isViewLoaded && [list.view isDescendantOfView:cover.view])HideCells(list.view,nil,YES);
   });
 }
 if(!AODActive()){strip.hidden=YES;return;}
 NSMutableOrderedSet *apps=[NSMutableOrderedSet orderedSet];
 for (NSString *key in pending) {
 if(openedRequests[key])continue;
 NSDictionary *entry=pending[key];
 if ([NSDate.date timeIntervalSince1970]-[entry[@"time"] doubleValue]<Pref(@"Delay",10,1,60)){strip.hidden=YES;return;}
 [apps addObject:entry[@"bundle"]];
 }
 if(!apps.count){strip.hidden=YES;return;}
 if (!strip || strip.superview!=cover.view) {
 [strip removeFromSuperview];strip=[[UIStackView alloc]init];strip.axis=UILayoutConstraintAxisHorizontal;strip.spacing=8;strip.alignment=UIStackViewAlignmentCenter;
 strip.translatesAutoresizingMaskIntoConstraints=NO;[cover.view addSubview:strip];
 horizontal=[strip.centerXAnchor constraintEqualToAnchor:cover.view.centerXAnchor]; vertical=[strip.bottomAnchor constraintEqualToAnchor:cover.view.safeAreaLayoutGuide.bottomAnchor]; [NSLayoutConstraint activateConstraints:@[horizontal,vertical]];
 }
 horizontal.constant=Pref(@"X",0,-150,150); vertical.constant=-Pref(@"Y",105,20,650); CGFloat iconSize=Pref(@"Size",32,16,48); strip.spacing=Pref(@"Spacing",8,2,20);
 for(UIView *v in [strip.arrangedSubviews copy]){[strip removeArrangedSubview:v];[v removeFromSuperview];}
 for(NSString *bundle in apps){
 if(strip.arrangedSubviews.count>=7)break;
 UIImage *image=Icon(bundle); if(!image)continue;
 UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.accessibilityLabel=bundle;
 [b setImage:image forState:UIControlStateNormal];b.imageView.contentMode=UIViewContentModeScaleAspectFit;b.layer.cornerRadius=8;b.clipsToBounds=YES;
 [NSLayoutConstraint activateConstraints:@[[b.widthAnchor constraintEqualToConstant:iconSize],[b.heightAnchor constraintEqualToConstant:iconSize]]];
 [b addTarget:target action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];[strip addArrangedSubview:b];
 }
 strip.userInteractionEnabled=YES;strip.alpha=1;strip.hidden=NO;[cover.view bringSubviewToFront:strip];
 // Never hide the list container. Only hide matched cells when the icon strip is actually laid out.
 [cover.view layoutIfNeeded];
 // Defer hiding until the overlay has completed a layout pass.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,250*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   if(token!=visibilityToken || !AODActive() || !cover.view.window || !VisibleStrip())return;
   [cover.view bringSubviewToFront:strip];
   if(!Pref(@"HideBanners",1,0,1))return;
   NSMutableSet *shown=[NSMutableSet set];
   for(UIView *b in strip.arrangedSubviews)if(b.accessibilityLabel)[shown addObject:b.accessibilityLabel];
   HideCells(list.view,shown,NO);
   // Fail open if the overlay is no longer visible after hiding the cells.
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,500*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
     if(token!=visibilityToken)return;
     if(!AODActive() || !VisibleStrip()){Restore();strip.hidden=YES;}
     else [cover.view bringSubviewToFront:strip];
   });
 });

}
static void Schedule(void){
 NSUInteger g=++generation;Render();
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)((Pref(@"Delay",10,1,60)+0.1)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{if(g==generation)Render();});
}
static void PreferencesChanged(CFNotificationCenterRef c,void *o,CFStringRef n,const void *obj,CFDictionaryRef u){ dispatch_async(dispatch_get_main_queue(),^{CFPreferencesAppSynchronize(CFSTR("com.aodnotify.preferences"));Schedule();}); }
static void Record(id r,BOOL remove){
 NSString *key=Str(r,@"notificationIdentifier")?:Str(r,@"identifier")?:Str(r,@"notificationID");
 NSString *bundle=Str(r,@"sectionIdentifier")?:Str(r,@"sectionID");
 if(!key.length||(!remove&&!bundle.length))return;
 dispatch_async(dispatch_get_main_queue(),^{if(remove){[pending removeObjectForKey:key];[openedRequests removeObjectForKey:key];}else {pending[key]=@{@"bundle":bundle,@"time":@([NSDate.date timeIntervalSince1970])};}Schedule();});
}
static void (*origInsert)(id,SEL,id),(*origRemove)(id,SEL,id),(*origAppear)(id,SEL,BOOL),(*origDisappear)(id,SEL,BOOL);
static void Insert(id self,SEL cmd,id r){origInsert(self,cmd,r);dispatch_async(dispatch_get_main_queue(),^{list=self;});Record(r,NO);}
static void Remove(id self,SEL cmd,id r){origRemove(self,cmd,r);Record(r,YES);}
static void Appear(id self,SEL cmd,BOOL a){origAppear(self,cmd,a);cover=self;Schedule();}
static void Disappear(id self,SEL cmd,BOOL a){if(cover==self){ConfirmOpened();visibilityToken++;Restore();strip.hidden=YES;cover=nil;generation++;}origDisappear(self,cmd,a);}
static void (*origBacklight)(id,SEL,NSInteger,NSInteger);
static void BacklightWillTransition(id self,SEL cmd,NSInteger state,NSInteger source){
 origBacklight(self,cmd,state,source);
 // AOD and the awake lock screen can share the same cover sheet controller.
 // An appearance callback alone therefore cannot detect a wake from AOD.
 void (^update)(void)=^{
   BOOL changed=!backlightKnown || backlightState!=state;
   backlightKnown=YES;backlightState=state;
   if(!changed)return;
   if(state==ANAlwaysOnBacklightState)openingRequests=nil; // A canceled authentication must not hide alerts.
   if(state!=ANAlwaysOnBacklightState && strip && !strip.hidden){
     // Cancel outstanding AOD hide jobs immediately, but allow the current
     // icon touch-up to reach the existing native action during wake.
     NSUInteger token=++visibilityToken;generation++;
     BOOL tracking=NO;
     for(UIButton *button in strip.arrangedSubviews)if(button.isTracking){tracking=YES;break;}
     dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(tracking?350:120)*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
       if(token==visibilityToken)Schedule();
     });
   }else Schedule();
 };
 if(NSThread.isMainThread)update();else dispatch_async(dispatch_get_main_queue(),update);
}
static BOOL HookBacklight(void){
 Class c=NSClassFromString(@"SBBacklightController");
 SEL sel=NSSelectorFromString(@"_notifyObserversWillTransitionToBacklightState:source:");
 Method m=c?class_getInstanceMethod(c,sel):NULL;
 if(!m||method_getNumberOfArguments(m)!=4)return NO;
 char ret[32]={0},state[32]={0},source[32]={0};
 method_getReturnType(m,ret,sizeof(ret));method_getArgumentType(m,2,state,sizeof(state));method_getArgumentType(m,3,source,sizeof(source));
 if(ret[0]!='v'||(state[0]!='q'&&state[0]!='Q')||(source[0]!='q'&&source[0]!='Q'))return NO;
 MSHookMessageEx(c,sel,(IMP)BacklightWillTransition,(IMP *)&origBacklight);
 return origBacklight!=NULL;
}
static BOOL Hook(Class c,SEL s,IMP replacement,IMP *original,char arg){
 if(!c)return NO;Method m=class_getInstanceMethod(c,s);if(!m||method_getNumberOfArguments(m)!=3)return NO;
 char ret[32]={0},a[32]={0};method_getReturnType(m,ret,sizeof(ret));method_getArgumentType(m,2,a,sizeof(a));
 if(ret[0]!='v'||(arg=='B'?(a[0]!='B'&&a[0]!='c'):a[0]!=arg))return NO;
 MSHookMessageEx(c,s,replacement,original);return *original!=NULL;
}
__attribute__((constructor)) static void Init(void){
 @autoreleasepool{
 if(![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"])return;
 pending=[NSMutableDictionary new];openedRequests=[NSMutableDictionary new];hiddenCells=[NSMapTable weakToStrongObjectsMapTable];matchedViews=[NSMapTable strongToWeakObjectsMapTable];target=[ANTarget new];
 Class l=NSClassFromString(@"NCNotificationStructuredListViewController"),c=NSClassFromString(@"CSCoverSheetViewController");
 BOOL a=Hook(l,NSSelectorFromString(@"insertNotificationRequest:"),(IMP)Insert,(IMP *)&origInsert,'@');
 BOOL b=Hook(l,NSSelectorFromString(@"removeNotificationRequest:"),(IMP)Remove,(IMP *)&origRemove,'@');
 BOOL d=Hook(c,@selector(viewDidAppear:),(IMP)Appear,(IMP *)&origAppear,'B');
 BOOL e=Hook(c,@selector(viewDidDisappear:),(IMP)Disappear,(IMP *)&origDisappear,'B');
 ready=a&&b&&d&&e&&HookBacklight(); CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,PreferencesChanged,CFSTR("com.aodnotify.preferences.changed"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
 }
}
