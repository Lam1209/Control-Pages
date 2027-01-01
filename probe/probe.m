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

static void Tree(UIView *v,int d,NSMutableString *s){ if(d>30)return; CGAffineTransform t=v.transform; [s appendFormat:@"%*s%s %p f=%@ b=%@ a=%.2f h=%d r=%.1f clip=%d t=[%.2f %.2f %.1f %.1f]%@\n",d*2,"",object_getClassName(v),v,NSStringFromCGRect(v.frame),NSStringFromCGRect(v.bounds),v.alpha,v.hidden,v.layer.cornerRadius,v.clipsToBounds,t.a,t.d,t.tx,t.ty,[v isKindOfClass:UILabel.class]?[@" " stringByAppendingString:((UILabel*)v).text?:@""]:@""];
	if([v isKindOfClass:UIScrollView.class]){UIScrollView*c=(id)v;[s appendFormat:@"%*s  ~ inset=%@ adj=%@ off=%@ size=%@\n",d*2,"",NSStringFromUIEdgeInsets(c.contentInset),NSStringFromUIEdgeInsets(c.adjustedContentInset),NSStringFromCGPoint(c.contentOffset),NSStringFromCGSize(c.contentSize)];}
	for(UIGestureRecognizer*g in v.gestureRecognizers)[s appendFormat:@"%*s  * %s en=%d del=%s\n",d*2,"",object_getClassName(g),g.enabled,g.delegate?object_getClassName(g.delegate):"-"];
	for(UIView *c in v.subviews)Tree(c,d+1,s); }
@interface UIWindow (P) + (NSArray*)allWindowsIncludingInternalWindows:(BOOL)a onlyVisibleWindows:(BOOL)b; @end
static void Trees(NSString *name){ NSMutableString *s=[NSMutableString new]; for(UIWindow *w in [UIWindow allWindowsIncludingInternalWindows:YES onlyVisibleWindows:NO]) if([NSStringFromClass(w.class) containsString:@"ControlCenter"]) { [s appendFormat:@"WINDOW %@\n",w]; Tree(w,0,s);} [s writeToFile:[NSString stringWithFormat:@"%@/%@.txt",Out(),name] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
static void After(double t, void(^b)(void)){ dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(t*NSEC_PER_SEC)),dispatch_get_main_queue(),^{ @try{b();}@catch(NSException *e){L(@"EXC %@",e);} }); }
static void Shot(NSString *n, void(^then)(void)){ NSString *r=[NSString stringWithFormat:@"%@/%@.req",Out(),n]; [@"" writeToFile:r atomically:YES encoding:NSUTF8StringEncoding error:nil]; __block int k=0; __block void(^w)(void); w=^{ if(![NSFileManager.defaultManager fileExistsAtPath:r]||k++>60){ then(); w=nil; } else After(0.25,w); }; After(0.25,w); }
static id G(id o,NSString *s){ SEL q=NSSelectorFromString(s); return [o respondsToSelector:q]?((id(*)(id,SEL))objc_msgSend)(o,q):[NSString stringWithFormat:@"(khong co %@)",s]; }
static id IV(id o,NSString*n){ Ivar v=class_getInstanceVariable([o class],n.UTF8String); return v?object_getIvar(o,v):nil; }
static id Same(id s,SEL c,id a){ return a; }
static void HookSame(Class c,NSString *n){ Method m=class_getInstanceMethod(c,NSSelectorFromString(n)); if(m) method_setImplementation(m,(IMP)Same); L(@"hook %@ %@",n,m?@"ok":@"KHONG CO"); }
static id (*oLoad)(id,SEL);
static id LoadAll(id self,SEL c){ id old=oLoad(self,c); NSMutableArray *all=[NSMutableArray new]; Class M=NSClassFromString(@"CCSModuleMetadata");
	for(NSURL *d in IV(self,@"_directoryURLs")){ NSError *e; NSArray *u=[NSFileManager.defaultManager contentsOfDirectoryAtURL:d includingPropertiesForKeys:nil options:0 error:&e]; L(@"thu muc %@: %lu %@",d.lastPathComponent,(unsigned long)u.count,e?:@"");
		for(NSURL *b in u) if([b.pathExtension isEqualToString:@"bundle"]){ id m=((id(*)(id,SEL,id))objc_msgSend)(M,NSSelectorFromString(@"metadataForBundleAtURL:"),b); if(m)[all addObject:m]; else L(@"khong doc duoc %@",b.lastPathComponent);} }
	L(@"loadAll cu=%@ (%lu) moi=%lu",[old class],(unsigned long)[old count],(unsigned long)all.count);
	return [old isKindOfClass:NSSet.class]?(id)[NSSet setWithArray:all]:all; }
static void Symbols(void){ for(NSString *n in @[@"airdrop",@"bluetooth",@"airplane",@"wifi",@"wifi.slash",@"antenna.radiowaves.left.and.right",@"personalhotspot",@"cellularbars",@"network.badge.shield.half.filled",@"wifi.exclamationmark",@"airplayaudio",@"airplayvideo",@"shazam.logo.fill",@"heart.fill",@"music.note",@"power",@"plus"]){ UIImage *a=[UIImage systemImageNamed:n]; SEL q=NSSelectorFromString(@"_systemImageNamed:"); UIImage *b=[(id)UIImage.class respondsToSelector:q]?((id(*)(id,SEL,id))objc_msgSend)(UIImage.class,q,n):nil; L(@"symbol %@ cong khai=%d rieng=%d",n,a!=nil,b!=nil);} }
static void DumpBundle(NSString *b){ NSString *p=[NSString stringWithFormat:@"%@/System/Library/ControlCenter/Bundles/%@.bundle",NSProcessInfo.processInfo.environment[@"SIMULATOR_ROOT"]?:@"",b]; NSBundle *x=[NSBundle bundleWithPath:p]; NSError *e; BOOL ok=[x loadAndReturnError:&e]; L(@"bundle %@ load=%d principal=%@ info=%@ %@",b,ok,x.principalClass,x.infoDictionary[@"CFBundleIdentifier"],e?:@"");
	unsigned n=0; Class *cl=objc_copyClassList(&n); NSMutableString *s=[NSMutableString new]; for(unsigned i=0;i<n;i++){ const char *im=class_getImageName(cl[i]); if(im&&strstr(im,[b stringByAppendingString:@".bundle"].UTF8String)) DumpClass(cl[i],s);} free(cl); [s writeToFile:[NSString stringWithFormat:@"%@/mod_%@.txt",Out(),b] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
__attribute__((constructor)) static void init(void){
	if(![NSProcessInfo.processInfo.processName isEqualToString:@"SpringBoard"]) return;
	[NSFileManager.defaultManager createDirectoryAtPath:Out() withIntermediateDirectories:YES attributes:nil error:nil];
	L(@"nap vao SpringBoard");
	Class R=NSClassFromString(@"CCSModuleRepository"); L(@"repo=%@ family=%@",R,G((id)R,@"_deviceFamily"));
	if(!R){ dlopen("/System/Library/PrivateFrameworks/ControlCenterServices.framework/ControlCenterServices",RTLD_NOW); R=NSClassFromString(@"CCSModuleRepository"); L(@"repo2=%@",R);}
	HookSame(R,@"_queue_filterModuleMetadataByGestalt:"); HookSame(R,@"_queue_filterModuleMetadataByAssociatedBundleAvailability:"); HookSame(R,@"_queue_filterModuleMetadataByVisibilityPreference:");
	{ Method m=class_getInstanceMethod(R,NSSelectorFromString(@"_queue_loadAllModuleMetadata")); if(m){ oLoad=(void*)method_getImplementation(m); method_setImplementation(m,(IMP)LoadAll);} L(@"hook loadAll %d",m!=NULL); }
	After(12,^{
		Symbols();
		Class c=NSClassFromString(@"SBControlCenterController");
		id i=G((id)c,@"sharedInstance"); id vc=G(i,@"viewController"); id mm=IV(vc,@"_moduleManager"); id repo=IV(mm,@"_repository");
		L(@"vc=%@ mm=%@ repo=%@",vc,mm,repo);
		L(@"dirs=%@ family=%@",IV(repo,@"_directoryURLs"),G((id)R,@"_deviceFamily"));
		L(@"allowed=%@",IV(repo,@"_allowedModuleIdentifiers"));
		L(@"all=%@",[IV(repo,@"_allModuleMetadataByIdentifier") allKeys]);
		L(@"available=%@",IV(repo,@"_availableModuleIdentifiers"));
		L(@"loadable=%@",G(repo,@"loadableModuleIdentifiers"));
		L(@"enabled=%@ instances=%@",G(mm,@"enabledModuleIdentifiers"),G(mm,@"moduleInstances"));
		id sp=G((id)NSClassFromString(@"CCSModuleSettingsProvider"),@"sharedProvider");
		L(@"fixed=%@ user=%@ ufixed=%@ dis=%@",G(sp,@"orderedFixedModuleIdentifiers"),G(sp,@"orderedUserEnabledModuleIdentifiers"),G(sp,@"orderedUserEnabledFixedModuleIdentifiers"),G(sp,@"userDisabledModuleIdentifiers"));
		if([repo respondsToSelector:NSSelectorFromString(@"_updateAvailableModuleMetadata")]) ((void(*)(id,SEL))objc_msgSend)(repo,NSSelectorFromString(@"_updateAvailableModuleMetadata"));
		for(NSString *b in @[@"ConnectivityModule",@"FocusUIModule",@"MediaControlsModule",@"MediaControlsAudioModule",@"DisplayModule",@"OrientationLockModule",@"MuteModule",@"LowPowerModule",@"FlashlightModule",@"AppearanceModule",@"ShazamModule",@"CalculatorModule",@"CameraModule",@"AirPlayMirroringModule",@"ReplayKitModule",@"TimerModule"]) DumpBundle(b);
		After(3,^{
		L(@"sau: available=%@ instances=%@",IV(repo,@"_availableModuleIdentifiers"),G(mm,@"moduleInstances"));
		((void(*)(id,SEL,BOOL))objc_msgSend)(i,@selector(presentAnimated:),YES);
		After(3,^{ L(@"isVisible=%d",((BOOL(*)(id,SEL))objc_msgSend)(i,@selector(isVisible))); Trees(@"tree_rest"); Shot(@"rest",^{
			id cv=G(vc,@"moduleCollectionViewController"); L(@"vcs=%@",IV(cv,@"_moduleViewControllerByIdentifier")); id lo=G(cv,@"_currentLayoutOptions"); L(@"layoutOptions=%@",lo);
			((void(*)(id,SEL,id))objc_msgSend)(cv,NSSelectorFromString(@"expandModuleWithIdentifier:"),@"com.apple.control-center.ConnectivityModule");
			After(2,^{ Trees(@"tree_conn"); Shot(@"conn",^{
				((void(*)(id,SEL,BOOL,id))objc_msgSend)(cv,NSSelectorFromString(@"dismissExpandedModuleAnimated:completion:"),YES,nil);
				After(2,^{ ((void(*)(id,SEL,id))objc_msgSend)(cv,NSSelectorFromString(@"expandModuleWithIdentifier:"),@"com.apple.mediaremote.controlcenter.nowplaying");
				After(2,^{ Trees(@"tree_media"); Shot(@"media",^{ ((void(*)(id,SEL,BOOL,id))objc_msgSend)(cv,NSSelectorFromString(@"dismissExpandedModuleAnimated:completion:"),YES,nil); After(1,^{ L(@"xong"); [@"" writeToFile:[Out() stringByAppendingString:@"/xong"] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }); }); }); });
			}); });
		}); });
		});
	});
}
