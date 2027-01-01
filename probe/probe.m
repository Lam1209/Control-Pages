// Khảo sát: in cấu trúc các lớp Trung tâm điều khiển trong SpringBoard của simulator.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
static NSString *Out(void){ NSString *p = NSProcessInfo.processInfo.environment[@"PROBE_OUT"]; return p ?: @"/tmp/cpprobe"; }
static void DumpClass(Class c, NSMutableString *s){
	[s appendFormat:@"\n@interface %s : %s", class_getName(c), class_getSuperclass(c)?class_getName(class_getSuperclass(c)):"-"];
	unsigned n=0; Protocol *__unsafe_unretained *pr=class_copyProtocolList(c,&n); for(unsigned i=0;i<n;i++)[s appendFormat:@" <%s>",protocol_getName(pr[i])]; free(pr);
	[s appendString:@"\n"];
	Ivar *iv=class_copyIvarList(c,&n); for(unsigned i=0;i<n;i++)[s appendFormat:@"  ivar %s %s\n",ivar_getName(iv[i]),ivar_getTypeEncoding(iv[i])?:"?"]; free(iv);
	Method *m=class_copyMethodList(object_getClass(c),&n); for(unsigned i=0;i<n;i++)[s appendFormat:@"  + %s  %s\n",sel_getName(method_getName(m[i])),method_getTypeEncoding(m[i])]; free(m);
	m=class_copyMethodList(c,&n); for(unsigned i=0;i<n;i++)[s appendFormat:@"  - %s  %s\n",sel_getName(method_getName(m[i])),method_getTypeEncoding(m[i])]; free(m);
}
static void DumpAll(NSString *name){
	unsigned n=0; Class *cl=objc_copyClassList(&n); NSMutableDictionary *by=[NSMutableDictionary new];
	for(unsigned i=0;i<n;i++){ const char *im=class_getImageName(cl[i]); if(!im) continue; NSString *p=@(im);
		if([p containsString:@"ControlCenter"]||[p containsString:@"MediaControls.framework"]||[p containsString:@"WiFiKit"]||[@(class_getName(cl[i])) hasPrefix:@"SBControlCenter"]){
			NSString *k=p.lastPathComponent; NSMutableString *s=by[k]; if(!s) by[k]=s=[NSMutableString stringWithFormat:@"// %@\n",p]; DumpClass(cl[i],s);} }
	free(cl);
	for(NSString *k in by) [by[k] writeToFile:[NSString stringWithFormat:@"%@/%@_%@.txt",Out(),name,k] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static NSMutableString *gLog;
static void L(NSString *f,...){ va_list a; va_start(a,f); NSString *s=[[NSString alloc]initWithFormat:f arguments:a]; va_end(a); if(!gLog)gLog=[NSMutableString new]; [gLog appendFormat:@"%@\n",s]; [gLog writeToFile:[Out() stringByAppendingString:@"/log.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
static void Tree(UIView *v,int d,NSMutableString *s){ if(d>26)return; [s appendFormat:@"%*s%s %p f=%@ a=%.2f h=%d r=%.1f\n",d*2,"",object_getClassName(v),v,NSStringFromCGRect(v.frame),v.alpha,v.hidden,v.layer.cornerRadius]; for(UIView *c in v.subviews)Tree(c,d+1,s); }
@interface UIWindow (P) + (NSArray*)allWindowsIncludingInternalWindows:(BOOL)a onlyVisibleWindows:(BOOL)b; @end
static void Trees(NSString *name){ NSMutableString *s=[NSMutableString new]; for(UIWindow *w in [UIWindow allWindowsIncludingInternalWindows:YES onlyVisibleWindows:NO]) if([NSStringFromClass(w.class) containsString:@"ControlCenter"]) { [s appendFormat:@"WINDOW %@\n",w]; Tree(w,0,s);} [s writeToFile:[NSString stringWithFormat:@"%@/%@.txt",Out(),name] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
static void After(double t, void(^b)(void)){ dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(t*NSEC_PER_SEC)),dispatch_get_main_queue(),^{ @try{b();}@catch(NSException *e){L(@"EXC %@",e);} }); }
__attribute__((constructor)) static void init(void){
	if(![NSProcessInfo.processInfo.processName isEqualToString:@"SpringBoard"]) return;
	[NSFileManager.defaultManager createDirectoryAtPath:Out() withIntermediateDirectories:YES attributes:nil error:nil];
	L(@"nap vao SpringBoard");
	After(12,^{
		Class c=NSClassFromString(@"SBControlCenterController"); L(@"SBControlCenterController=%@ iOS %@",c,UIDevice.currentDevice.systemVersion);
		L(@"bundles: %@",[NSFileManager.defaultManager contentsOfDirectoryAtPath:[NSProcessInfo.processInfo.environment[@"SIMULATOR_ROOT"]?:@"" stringByAppendingString:@"/System/Library/ControlCenter/Bundles"] error:nil]);
		id i=[c respondsToSelector:@selector(sharedInstance)]?((id(*)(id,SEL))objc_msgSend)(c,@selector(sharedInstance)):nil; L(@"sharedInstance=%@",i);
		for(NSString *s in @[@"_sharedInstanceIfExists",@"sharedInstanceIfExists",@"_sharedInstanceCreatingIfNeeded"]) if([c respondsToSelector:NSSelectorFromString(s)]) L(@"%@=%@",s,((id(*)(id,SEL))objc_msgSend)(c,NSSelectorFromString(s)));
		DumpAll(@"before");
		if([i respondsToSelector:@selector(presentAnimated:)]) { ((void(*)(id,SEL,BOOL))objc_msgSend)(i,@selector(presentAnimated:),YES); L(@"presentAnimated"); }
		After(4,^{ L(@"isVisible=%d",[i respondsToSelector:@selector(isVisible)]?((BOOL(*)(id,SEL))objc_msgSend)(i,@selector(isVisible)):-1); Trees(@"tree"); DumpAll(@"after"); L(@"xong"); });
	});
}
