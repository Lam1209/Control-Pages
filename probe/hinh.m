// Khảo sát: Trung tâm điều khiển gốc trong máy ảo, KHÔNG có tweak. Xem hình của nút nào nạp được.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
static NSString *Out(void) { return NSProcessInfo.processInfo.environment[@"PROBE_OUT"] ?: @"/tmp/cpprobe"; }
static void L(NSString *format, ...) {
	static NSMutableString *text; if (!text) text = [NSMutableString new];
	va_list list; va_start(list, format); [text appendFormat:@"%@\n", [[NSString alloc] initWithFormat:format arguments:list]]; va_end(list);
	[text writeToFile:[Out() stringByAppendingString:@"/log.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static id G(id o, NSString *name) { SEL s = NSSelectorFromString(name); return [o respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(o, s) : nil; }
static id IV(id o, const char *name) { Ivar v = o ? class_getInstanceVariable([o class], name) : NULL; return v ? object_getIvar(o, v) : nil; }
static id Same(id self, SEL cmd, id value) { return value; }
static id None(id self, SEL cmd) { return nil; }
static void Swap(Class c, NSString *name, IMP imp) { Method m = class_getInstanceMethod(c, NSSelectorFromString(name)); if (m) method_setImplementation(m, imp); else L(@"thieu %@", name); }
static id (*oLoad)(id, SEL);
static id LoadAll(id self, SEL cmd) {
	id old = oLoad(self, cmd); NSMutableArray *all = [NSMutableArray new]; Class M = NSClassFromString(@"CCSModuleMetadata");
	for (NSURL *folder in IV(self, "_directoryURLs"))
		for (NSURL *bundle in [NSFileManager.defaultManager contentsOfDirectoryAtURL:folder includingPropertiesForKeys:nil options:0 error:nil])
			if ([bundle.pathExtension isEqualToString:@"bundle"]) { id m = ((id (*)(id, SEL, id))objc_msgSend)(M, NSSelectorFromString(@"metadataForBundleAtURL:"), bundle); if (m) [all addObject:m]; }
	return [old isKindOfClass:NSSet.class] ? (id)[NSSet setWithArray:all] : all;
}
static void After(double t, void (^b)(void)) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t * NSEC_PER_SEC)), dispatch_get_main_queue(), b); }
@interface UIWindow (P) + (NSArray *)allWindowsIncludingInternalWindows:(BOOL)a onlyVisibleWindows:(BOOL)b; @end

static void Direct(NSURL *url) {  // tự nạp gói hình, xem hệ thống báo gì
	NSError *error = nil; SEL s = NSSelectorFromString(@"packageWithContentsOfURL:type:options:error:");
	id package = ((id (*)(id, SEL, id, id, id, NSError **))objc_msgSend)(NSClassFromString(@"CAPackage"), s, url, @"com.apple.coreanimation-bundle", nil, &error);
	CALayer *root = G(package, @"rootLayer");
	L(@"  nap thang %@: %@ goc=%@ con=%lu loi=%@", url.lastPathComponent, package ? @"duoc" : @"KHONG", root ? NSStringFromCGRect(root.bounds) : @"-", (unsigned long)root.sublayers.count, error ?: @"-");
}
static void Look(UIView *view, NSString *module) {
	if ([view respondsToSelector:NSSelectorFromString(@"moduleIdentifier")]) module = G(view, @"moduleIdentifier") ?: module;
	if ([NSStringFromClass(view.class) isEqualToString:@"CCUICAPackageView"]) {
		UIView *content = IV(view, "_packageContentView");
		id description = G(view, @"packageDescription");
		L(@"HINH %@ khung=%@ noi dung=%@ goi=%@ mo ta=%@", module, NSStringFromCGRect(view.frame), NSStringFromCGRect(content.frame), G(view, @"package") ? @"co" : @"KHONG", [G(description, @"packageURL") lastPathComponent]);
	}
	for (UIView *child in view.subviews) Look(child, module);
}
static void Report(NSString *when) {
	L(@"== %@", when);
	for (UIWindow *w in [UIWindow allWindowsIncludingInternalWindows:YES onlyVisibleWindows:NO]) if ([NSStringFromClass(w.class) containsString:@"ControlCenter"]) Look(w, nil);
}
static void Shot(NSString *name, void (^then)(void)) {
	NSString *request = [NSString stringWithFormat:@"%@/%@.req", Out(), name]; [@"" writeToFile:request atomically:YES encoding:NSUTF8StringEncoding error:nil];
	After(3, then);
}
__attribute__((constructor)) static void init(void) {
	if (![NSProcessInfo.processInfo.processName isEqualToString:@"SpringBoard"]) return;
	L(@"khong co tweak");
	Swap(object_getClass(NSClassFromString(@"SBUIFlashlightController")), @"sharedInstance", (IMP)None);
	Class R = NSClassFromString(@"CCSModuleRepository");
	for (NSString *name in @[@"_queue_filterModuleMetadataByGestalt:", @"_queue_filterModuleMetadataByAssociatedBundleAvailability:", @"_queue_filterModuleMetadataByVisibilityPreference:"]) Swap(R, name, (IMP)Same);
	Method m = class_getInstanceMethod(R, NSSelectorFromString(@"_queue_loadAllModuleMetadata")); oLoad = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)LoadAll);
	After(12, ^{
		id controller = G((id)NSClassFromString(@"SBControlCenterController"), @"sharedInstance");
		id repository = IV(IV(G(controller, @"viewController"), "_moduleManager"), "_repository");
		SEL update = NSSelectorFromString(@"_updateAvailableModuleMetadata"); if ([repository respondsToSelector:update]) ((void (*)(id, SEL))objc_msgSend)(repository, update);
		After(4, ^{
			((void (*)(id, SEL, BOOL))objc_msgSend)(controller, @selector(presentAnimated:), YES);
			After(5, ^{
				Report(@"mo lan dau");
				NSURL *media = [NSBundle bundleForClass:NSClassFromString(@"MRUMirroringViewController") ?: NSClassFromString(@"MRUVolumeViewController")].bundleURL;
				L(@"MediaControls o %@", media.path.lastPathComponent);
				for (NSString *name in @[@"Mirroring.ca", @"MirroringNonAnimated.ca", @"MirroringLeading.ca", @"Volume.ca", @"PlayPauseStop.ca", @"ForwardBackward.ca"]) Direct([media URLByAppendingPathComponent:name]);
				NSString *root = NSProcessInfo.processInfo.environment[@"SIMULATOR_ROOT"] ?: @"";
				for (NSString *name in @[@"DisplayModule.bundle/Brightness.ca", @"MuteModule.bundle/Mute.ca", @"TimerModule.bundle/timer.ca"]) Direct([NSURL fileURLWithPath:[NSString stringWithFormat:@"%@/System/Library/ControlCenter/Bundles/%@", root, name]]);
				Shot(@"goc-1", ^{
					((void (*)(id, SEL, BOOL))objc_msgSend)(controller, @selector(dismissAnimated:), YES);
					After(2, ^{ ((void (*)(id, SEL, BOOL))objc_msgSend)(controller, @selector(presentAnimated:), YES); After(4, ^{ Report(@"mo lan hai"); Shot(@"goc-2", ^{ L(@"xong"); [@"" writeToFile:[Out() stringByAppendingString:@"/xong"] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }); }); });
				});
			});
		});
	});
}
