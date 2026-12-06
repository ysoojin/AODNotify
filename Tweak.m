#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <substrate.h>
static NSMutableDictionary *pending;
static __weak UIViewController *cover, *list;
static UIStackView *strip;
static NSMapTable<UIView *, NSNumber *> *hiddenCells;
static BOOL revealed;
static NSUInteger visibilityToken;
static NSMapTable<NSString *, UIView *> *matchedViews;
static void Schedule(void);
static NSUInteger generation;
static BOOL ready;
static BOOL replayingStockTap;
static BOOL tapProbe, defaultProbe;
static BOOL NativeTestMode(void){
 return [[NSFileManager defaultManager] fileExistsAtPath:@"/var/mobile/Library/Preferences/com.aodnotify.native-test"];
}
static NSInteger stockTapArgumentKind;
static void Diag(NSString *message){
 CFPreferencesSetAppValue(CFSTR("LastDiagnostic"),(__bridge CFStringRef)message,CFSTR("com.aodnotify.preferences"));
 CFPreferencesAppSynchronize(CFSTR("com.aodnotify.preferences"));
 [message writeToFile:@"/var/mobile/Library/Preferences/com.aodnotify.diagnostic.txt" atomically:YES encoding:NSUTF8StringEncoding error:NULL];
 NSLog(@"[AODNotify] %@",message);
}
static CGFloat Pref(NSString *key, CGFloat fallback, CGFloat lo, CGFloat hi) { CFPropertyListRef v=CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.aodnotify.preferences")); if(!v)return fallback; id obj=CFBridgingRelease(v); return [obj respondsToSelector:@selector(doubleValue)] ? MIN(hi,MAX(lo,[obj doubleValue])) : fallback; }
static NSLayoutConstraint *horizontal, *vertical;
static id Get(id obj, NSString *name) {
 SEL s=NSSelectorFromString(name);
 if (![obj respondsToSelector:s]) return nil;
 NSMethodSignature *sig=[obj methodSignatureForSelector:s];
 if (!sig || sig.numberOfArguments!=2 || sig.methodReturnType[0]!='@') return nil;
 return ((id(*)(id,SEL))objc_msgSend)(obj,s);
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
static void HideCells(UIView *v, NSSet *apps){
 if(!v || v==strip)return;
 // Match only actual notification collection cells, and only if their request is identifiable.
 if(([v isKindOfClass:UICollectionViewCell.class] && [NSStringFromClass(v.class) hasPrefix:@"NC"]) || [NSStringFromClass(v.class) isEqualToString:@"NCNotificationShortLookView"]){
   id request=Get(v,@"notificationRequest");
   if(!request)request=Get(Get(v,@"contentViewController"),@"notificationRequest");
   if(!request){ UIResponder *responder=v.nextResponder; for(NSUInteger i=0;responder && i<8;i++,responder=responder.nextResponder){if([responder isKindOfClass:UIViewController.class]){request=Get(responder,@"notificationRequest");if(request)break;}} }
   NSString *bundle=Str(request,@"sectionIdentifier")?:Str(request,@"sectionID");
   NSString *key=Str(request,@"notificationIdentifier")?:Str(request,@"identifier")?:Str(request,@"notificationID");
   if(bundle && key && [apps containsObject:bundle] && pending[key]){
     if(![hiddenCells objectForKey:v])[hiddenCells setObject:@(v.alpha) forKey:v];
     [matchedViews setObject:v forKey:key]; v.alpha=0;return;
   }
 }
 for(UIView *child in v.subviews)HideCells(child,apps);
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
static NSMutableArray<NSString *> *nativeTrace;
static void NativeTrace(NSString *line){
 if(!nativeTrace)nativeTrace=[NSMutableArray array];
 if(nativeTrace.count>=12)[nativeTrace removeObjectAtIndex:0];
 [nativeTrace addObject:line];
 Diag([NSString stringWithFormat:@"v0.2.12 native test; tap hook=%d; default action hook=%d\n%@",tapProbe,defaultProbe,[nativeTrace componentsJoinedByString:@"\n"]]);
}
static void (*origDefaultAction)(id,SEL,BOOL);
static void ObserveDefaultAction(id self,SEL cmd,BOOL arg){
 if(!replayingStockTap && NativeTestMode())NativeTrace([NSString stringWithFormat:@"Native _executeDefaultAction: BOOL=%d; owner=%@",arg,NSStringFromClass([self class])]);
 origDefaultAction(self,cmd,arg);
}
static void (*origStockTap)(id,SEL,id);
static void ObserveStockTap(id self,SEL cmd,id arg){
 if(!replayingStockTap){
   stockTapArgumentKind=[arg isKindOfClass:UIView.class]?1:([arg isKindOfClass:UITapGestureRecognizer.class]?2:-1);
   CFPreferencesSetAppValue(CFSTR("StockTapArgumentKind"),(__bridge CFNumberRef)@(stockTapArgumentKind),CFSTR("com.aodnotify.preferences"));
   CFPreferencesAppSynchronize(CFSTR("com.aodnotify.preferences"));
   NativeTrace([NSString stringWithFormat:@"Native _handleTapOnView: argument=%@; kind=%ld",arg?NSStringFromClass([arg class]):@"nil",(long)stockTapArgumentKind]);
 }
 origStockTap(self,cmd,arg);
}
static UITapGestureRecognizer *StockGesture(UIView *view,UIViewController *owner){
 for(UIView *v=view;v;v=v.superview){
   UITapGestureRecognizer *found=nil;
   for(UIGestureRecognizer *g in v.gestureRecognizers){
     if([g isKindOfClass:UITapGestureRecognizer.class] && g.enabled && ((UITapGestureRecognizer *)g).numberOfTapsRequired==1){if(found)return nil;found=(UITapGestureRecognizer *)g;}
   }
   if(found)return found;
   if(v==owner.view)break;
 }
 return nil;
}
static NSString *InvokeStockTap(UIView *view,UIViewController *owner){
 if(!owner||!view)return @"no matching CSNotificationViewController";
 SEL sel=NSSelectorFromString(@"_handleTapOnView:");
 NSMethodSignature *sig=[owner methodSignatureForSelector:sel];
 if(!sig||sig.numberOfArguments!=3||sig.methodReturnType[0]!='v'||[sig getArgumentTypeAtIndex:2][0]!='@')return @"native tap signature unavailable";
 id arg=nil;
 if(stockTapArgumentKind==1)arg=view;
 else if(stockTapArgumentKind==2)arg=StockGesture(view,owner);
 replayingStockTap=YES;
 @try {
   if(!arg)return [view accessibilityActivate]?@"accessibility activation accepted":@"stock tap argument unavailable; native banner tap calibration needed";
   ((void(*)(id,SEL,id))objc_msgSend)(owner,sel,arg);
   return [NSString stringWithFormat:@"native _handleTapOnView: called; argument=%@",NSStringFromClass([arg class])];
 } @catch(NSException *e){return [NSString stringWithFormat:@"native tap exception: %@",e.name];}
 @finally {replayingStockTap=NO;}
}
@interface ANTarget:NSObject
-(void)touchDown:(UIButton *)sender;
-(void)tap:(UIButton *)sender;
@end
static ANTarget *target;
@implementation ANTarget
-(void)touchDown:(UIButton *)sender { (void)sender; Diag(@"Touch down received; waiting for touch up"); }
-(void)tap:(UIButton *)sender {
 if(!sender || !VisibleStrip() || !cover.view.window){Diag(@"Touch up received; overlay visibility guard failed");return;}
 NSString *bundle=sender.accessibilityLabel;
 NSString *latest=nil; double newest=-1;
 for(NSString *key in pending){
   NSDictionary *entry=pending[key];
   if([entry[@"bundle"] isEqualToString:bundle] && [entry[@"time"] doubleValue]>newest){
      latest=key;newest=[entry[@"time"] doubleValue];
   }
 }
 if(!Pref(@"OpenApp",1,0,1) || !latest){Diag(@"Touch up received; app opening disabled or no matching request");return;}
 // Let the original notification controller handle device authentication.
 UIView *matched=[matchedViews objectForKey:latest];
 UIView *shortLook=FindShortLook(matched);
 UIViewController *owner=StockOwner(shortLook,bundle,latest);
 NSString *result=InvokeStockTap(shortLook,owner);
 Diag([NSString stringWithFormat:@"Touch up received; %@; matched=%@; owner=%@; observed argument kind=%ld",result,matched?NSStringFromClass(matched.class):@"none",owner?NSStringFromClass(owner.class):@"none",(long)stockTapArgumentKind]);
}
@end
static void Render(void) {
 NSUInteger token=++visibilityToken;
 Restore(); [matchedViews removeAllObjects];
 if (NativeTestMode() || revealed || !Pref(@"Enabled",1,0,1) || !ready || !cover.isViewLoaded || !cover.view.window || !list.isViewLoaded || ![list.view isDescendantOfView:cover.view] || !pending.count) {Restore();strip.hidden=YES;return;}
 NSMutableOrderedSet *apps=[NSMutableOrderedSet orderedSet];
 for (NSDictionary *entry in pending.allValues) {
 if ([NSDate.date timeIntervalSince1970]-[entry[@"time"] doubleValue]<Pref(@"Delay",10,1,60)){Restore();strip.hidden=YES;return;}
 [apps addObject:entry[@"bundle"]];
 }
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
 [b addTarget:target action:@selector(touchDown:) forControlEvents:UIControlEventTouchDown];[b addTarget:target action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];[strip addArrangedSubview:b];
 }
 strip.userInteractionEnabled=YES;strip.alpha=1;strip.hidden=NO;[cover.view bringSubviewToFront:strip];
 // Never hide the list container. Only hide matched cells when the icon strip is actually laid out.
 [cover.view layoutIfNeeded];
 // Defer hiding until the overlay has completed a layout pass.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,250*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   if(token!=visibilityToken || !cover.view.window || !VisibleStrip())return;
   if(NativeTestMode()){Restore();strip.hidden=YES;return;}
   [cover.view bringSubviewToFront:strip];
   if(!Pref(@"HideBanners",1,0,1))return;
   NSMutableSet *shown=[NSMutableSet set];
   for(UIView *b in strip.arrangedSubviews)if(b.accessibilityLabel)[shown addObject:b.accessibilityLabel];
   HideCells(list.view,shown);
   // Fail open if the overlay is no longer visible after hiding the cells.
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,500*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
     if(token!=visibilityToken)return;
     if(!VisibleStrip()){Restore();strip.hidden=YES;}
     else [cover.view bringSubviewToFront:strip];
   });
 });
 NSLog(@"[AODNotify] rendered %lu apps",(unsigned long)apps.count);
}
static void Schedule(void){
 NSUInteger g=++generation;Render();
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)((Pref(@"Delay",10,1,60)+0.1)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{if(g==generation)Render();});
}
static void PreferencesChanged(CFNotificationCenterRef c,void *o,CFStringRef n,const void *obj,CFDictionaryRef u){ dispatch_async(dispatch_get_main_queue(),^{CFPreferencesAppSynchronize(CFSTR("com.aodnotify.preferences"));if(NativeTestMode()){nativeTrace=[NSMutableArray array];NativeTrace(@"Native test active; waiting for ordinary banner tap");}Schedule();}); }
static void Record(id r,BOOL remove){
 NSString *key=Str(r,@"notificationIdentifier")?:Str(r,@"identifier")?:Str(r,@"notificationID");
 NSString *bundle=Str(r,@"sectionIdentifier")?:Str(r,@"sectionID");
 if(!key.length||(!remove&&!bundle.length))return;
 dispatch_async(dispatch_get_main_queue(),^{if(remove)[pending removeObjectForKey:key];else {revealed=NO;pending[key]=@{@"bundle":bundle,@"time":@([NSDate.date timeIntervalSince1970])};}Schedule();});
}
static void (*origInsert)(id,SEL,id),(*origRemove)(id,SEL,id),(*origAppear)(id,SEL,BOOL),(*origDisappear)(id,SEL,BOOL);
static void Insert(id self,SEL cmd,id r){origInsert(self,cmd,r);dispatch_async(dispatch_get_main_queue(),^{list=self;});Record(r,NO);}
static void Remove(id self,SEL cmd,id r){origRemove(self,cmd,r);Record(r,YES);}
static void Appear(id self,SEL cmd,BOOL a){origAppear(self,cmd,a);cover=self;revealed=NO;Schedule();}
static void Disappear(id self,SEL cmd,BOOL a){if(cover==self){visibilityToken++;Restore();strip.hidden=YES;cover=nil;generation++;}origDisappear(self,cmd,a);}
static BOOL Hook(Class c,SEL s,IMP replacement,IMP *original,char arg){
 if(!c)return NO;Method m=class_getInstanceMethod(c,s);if(!m||method_getNumberOfArguments(m)!=3)return NO;
 char ret[32]={0},a[32]={0};method_getReturnType(m,ret,sizeof(ret));method_getArgumentType(m,2,a,sizeof(a));
 if(ret[0]!='v'||(arg=='B'?(a[0]!='B'&&a[0]!='c'):a[0]!=arg))return NO;
 MSHookMessageEx(c,s,replacement,original);return *original!=NULL;
}
static BOOL ObserveMethod(Class cls,SEL sel,IMP replacement,IMP *original,char arg){
 if(!cls)return NO;
 Method m=class_getInstanceMethod(cls,sel);
 if(!m||method_getNumberOfArguments(m)!=3)return NO;
 char ret[16]={0},a[16]={0};method_getReturnType(m,ret,sizeof(ret));method_getArgumentType(m,2,a,sizeof(a));
 if(ret[0]!='v'||(arg=='B'?(a[0]!='B'&&a[0]!='c'):a[0]!=arg))return NO;
 Method inherited=class_getInstanceMethod(class_getSuperclass(cls),sel);
 if(m==inherited){
   *original=method_getImplementation(m);
   return class_addMethod(cls,sel,replacement,method_getTypeEncoding(m));
 }
 return Hook(cls,sel,replacement,original,arg);
}
__attribute__((constructor)) static void Init(void){
 @autoreleasepool{
 if(![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"])return;
 Diag(@"SpringBoard loaded v0.2.12; no icon tap recorded");pending=[NSMutableDictionary new];hiddenCells=[NSMapTable weakToStrongObjectsMapTable];matchedViews=[NSMapTable strongToWeakObjectsMapTable];target=[ANTarget new];
 Class l=NSClassFromString(@"NCNotificationStructuredListViewController"),c=NSClassFromString(@"CSCoverSheetViewController");
 BOOL a=Hook(l,NSSelectorFromString(@"insertNotificationRequest:"),(IMP)Insert,(IMP *)&origInsert,'@');
 BOOL b=Hook(l,NSSelectorFromString(@"removeNotificationRequest:"),(IMP)Remove,(IMP *)&origRemove,'@');
 BOOL d=Hook(c,@selector(viewDidAppear:),(IMP)Appear,(IMP *)&origAppear,'B');
 BOOL e=Hook(c,@selector(viewDidDisappear:),(IMP)Disappear,(IMP *)&origDisappear,'B');
 stockTapArgumentKind=(NSInteger)Pref(@"StockTapArgumentKind",0,-1,2);
 Class stock=NSClassFromString(@"CSNotificationViewController");
 SEL stockSel=NSSelectorFromString(@"_handleTapOnView:");
 tapProbe=ObserveMethod(stock,stockSel,(IMP)ObserveStockTap,(IMP *)&origStockTap,'@');
 defaultProbe=ObserveMethod(stock,NSSelectorFromString(@"_executeDefaultAction:"),(IMP)ObserveDefaultAction,(IMP *)&origDefaultAction,'B');
 if(NativeTestMode())NativeTrace(@"Native test active after respring; waiting for ordinary banner tap");
 else Diag([NSString stringWithFormat:@"SpringBoard loaded v0.2.12; tap hook=%d; default action hook=%d",tapProbe,defaultProbe]);
 ready=a&&b&&d&&e; CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,PreferencesChanged,CFSTR("com.aodnotify.preferences.changed"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);NSLog(@"[AODNotify] hooks %d %d %d %d",a,b,d,e);
 }
}
