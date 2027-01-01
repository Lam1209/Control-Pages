// Nối các trang vào Trung tâm điều khiển của iOS 16. Mọi móc nối đều kiểm tra lớp và hàm có thật rồi mới gắn.
#import "CPConnect.h"
#import "CPEditor.h"
#import "CPLayout.h"
#import "CPNative.h"
#import "CPSafety.h"
#import "CPStage.h"
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <notify.h>

typedef struct { struct { NSUInteger x, y; } origin; struct { NSUInteger width, height; } size; } CPModuleRect;

static BOOL gHooked;

static CPStage *StageOf(id overlay) {
	return [CPStage stageForController:overlay create:NO];
}

// Bộ điều khiển lớp nút gốc -> sân khấu đang dùng nó
static __weak CPStage *gStage;

static NSString *IdentifierOf(id object) {
	NSString *identifier = CPGet(object, @"moduleIdentifier");
	return [identifier isKindOfClass:NSString.class] ? identifier : nil;
}

static BOOL OwnsCollection(CPStage *stage, UIView *collection) {
	return stage.active && collection && [collection isDescendantOfView:stage.controller.view];
}

// MARK: - Lớp nút gốc: vị trí từng ô

static void (*o_collectionLayout)(UIView *, SEL);
static void h_collectionLayout(UIView *self, SEL _cmd) {
	o_collectionLayout(self, _cmd);
	CPStage *stage = gStage;
	if (!stage || ![self isDescendantOfView:stage.controller.view]) return;
	if (stage.active) for (UIView *view in self.subviews) {
		NSString *identifier = IdentifierOf(view);
		CGRect frame;
		if (!identifier || ![stage frame:&frame forModule:identifier inCollection:self]) continue;
		view.bounds = (CGRect){view.bounds.origin, frame.size};
		view.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
	}
	[stage modulesDidLayout];
}

static CGRect (*o_frameForSubview)(UIView *, SEL, UIView *);
static CGRect h_frameForSubview(UIView *self, SEL _cmd, UIView *subview) {
	CGRect frame;
	CPStage *stage = gStage;
	if (OwnsCollection(stage, self) && [stage frame:&frame forModule:IdentifierOf(subview) inCollection:self]) return frame;
	return o_frameForSubview(self, _cmd, subview);
}

// Hàng đầu (y=125) cao hơn mép trên vùng cuộn của iOS (y=136): phần nhô ra vẫn phải nhận chạm
static UIView *(*o_scrollHit)(UIView *, SEL, CGPoint, UIEvent *);
static UIView *h_scrollHit(UIView *self, SEL _cmd, CGPoint point, UIEvent *event) {
	UIView *hit = o_scrollHit(self, _cmd, point, event);
	CPStage *stage = gStage;
	if ((hit && hit != self) || !stage.active || stage.page != 0 || ![self isDescendantOfView:stage.controller.view]) return hit;
	for (NSString *identifier in stage.moduleIdentifiers) {
		UIView *module = [stage moduleView:identifier];
		if (module.hidden || ![module isDescendantOfView:self]) continue;
		UIView *inside = [module hitTest:[self convertPoint:point toView:module] withEvent:event];
		if (inside) return inside;
	}
	return hit;
}

// Thanh trạng thái của iOS nằm trên vùng cuộn và đè lên mép trên của hàng đầu (y=125 tới 132):
// chỗ nào có nút gốc thì nhường cho nút. Nút báo micro, camera trong phần đầu vẫn nhận chạm.
static UIView *(*o_headerHit)(UIView *, SEL, CGPoint, UIEvent *);
static UIView *h_headerHit(UIView *self, SEL _cmd, CGPoint point, UIEvent *event) {
	UIView *hit = o_headerHit(self, _cmd, point, event);
	CPStage *stage = gStage;
	if (!hit || !stage.active || stage.page != 0 || ![self isDescendantOfView:stage.controller.view]) return hit;
	UIView *bar = CPGet(self, @"statusBar");
	if (hit != self && !([bar isKindOfClass:UIView.class] && [hit isDescendantOfView:bar])) return hit;
	for (NSString *identifier in stage.moduleIdentifiers) {
		UIView *module = [stage moduleView:identifier];
		if (!module.hidden && [module pointInside:[self convertPoint:point toView:module] withEvent:event]) return nil;
	}
	return hit;
}

// Khung lúc nghỉ của một ô, iOS hỏi khi mở rộng và thu nhỏ mô-đun
static CGRect (*o_compactFrame)(id, SEL, UIViewController *);
static CGRect h_compactFrame(id self, SEL _cmd, UIViewController *container) {
	CGRect frame;
	CPStage *stage = gStage;
	UIView *collection = CPGet(self, @"moduleCollectionView");
	if (OwnsCollection(stage, collection) && [stage frame:&frame forModule:IdentifierOf(container) inCollection:collection]) return frame;
	return o_compactFrame(self, _cmd, container);
}

static CPModuleRect (*o_layoutRect)(id, SEL, UIView *, UIView *);
static CPModuleRect h_layoutRect(id self, SEL _cmd, UIView *layoutView, UIView *subview) {
	CPModuleRect rect = o_layoutRect(self, _cmd, layoutView, subview);
	CPStage *stage = gStage;
	if (!OwnsCollection(stage, layoutView)) return rect;
	CPItem *item = [CPLayout.shared itemFor:IdentifierOf(subview)];
	if (item) rect = (CPModuleRect){{(NSUInteger)item.cell.x, (NSUInteger)item.cell.y}, {(NSUInteger)item.cell.w, (NSUInteger)item.cell.h}};
	return rect;
}

// Bo góc theo cỡ ô: 1x1 tròn, 2x1 và 1x2 dạng viên thuốc, 2x2 bo 36 pt
static double (*o_radius)(id, SEL);
static double h_radius(id self, SEL _cmd) {
	CPStage *stage = gStage;
	CPItem *item = stage.active ? [CPLayout.shared itemFor:IdentifierOf(self)] : nil;
	if (!item) return o_radius(self, _cmd);
	return CPTileRadius(CPCellFrame(0, 0, item.cell.w, item.cell.h).size);
}

// Thanh trượt, Tập trung, Im lặng... tự bo góc theo hàm C này của iOS (19 pt trên iPhone X). Đổi thành nửa ô để ra viên thuốc.
static double (*o_compactRadius)(void);
double CPCompactRadius(void) {
	CPStage *stage = gStage;
	if (CPPrefs.enabled && gHooked && (!stage || stage.active)) return CPTileRadius(CPCellFrame(0, 0, 1, 1).size);
	return o_compactRadius ? o_compactRadius() : 19.0;
}
#ifndef CP_TEST  // trong máy ảo không có ElleKit: Tests/thu.m thay hàm này bằng cách của dyld
extern void MSHookFunction(void *symbol, void *replacement, void **original);
static void HookCompactRadius(void) {
	dlopen("/System/Library/PrivateFrameworks/ControlCenterUIKit.framework/ControlCenterUIKit", RTLD_LAZY);
	void *target = dlsym(RTLD_DEFAULT, "CCUICompactModuleContinuousCornerRadius");
	if (target) MSHookFunction(target, (void *)CPCompactRadius, (void **)&o_compactRadius);
	CPLog(@"Bo góc nút gốc: hàm=%d móc=%d", target != NULL, o_compactRadius != NULL);
}
#else
static void HookCompactRadius(void) {}
#endif

// MARK: - Trung tâm điều khiển mở, đóng

static id (*o_begin)(UIViewController *, SEL, BOOL, BOOL);
static id h_begin(UIViewController *self, SEL _cmd, BOOL animated, BOOL interactive) {
	[CPSafety controlCenterWillOpen];
	id result = o_begin(self, _cmd, animated, interactive);
	CPStage *stage = [CPStage stageForController:self create:YES];
	gStage = stage;
	[stage opened];
	return result;
}

static void (*o_didDisappear)(UIViewController *, SEL, BOOL);
static void h_didDisappear(UIViewController *self, SEL _cmd, BOOL animated) {
	o_didDisappear(self, _cmd, animated);
	[StageOf(self) closed];
	[CPSafety controlCenterDidClose];
}

static void (*o_update)(UIViewController *, SEL, id, id);
static void h_update(UIViewController *self, SEL _cmd, id state, id completion) {
	o_update(self, _cmd, state, completion);
	SEL sel = @selector(clampedPresentationProgress);
	if (![state respondsToSelector:sel]) return;
	CGFloat progress = ((double (*)(id, SEL))objc_msgSend)(state, sel);
	[StageOf(self) setProgress:progress animated:YES];
}

static BOOL (*o_shouldBegin)(UIViewController *, SEL, UIGestureRecognizer *);
static BOOL h_shouldBegin(UIViewController *self, SEL _cmd, UIGestureRecognizer *gesture) {
	if ([StageOf(self) blocksNativeGesture:gesture]) return NO;
	return o_shouldBegin(self, _cmd, gesture);
}

static BOOL (*o_scrollShouldBegin)(UIViewController *, SEL, id, UIGestureRecognizer *);
static BOOL h_scrollShouldBegin(UIViewController *self, SEL _cmd, id scroll, UIGestureRecognizer *gesture) {
	if ([StageOf(self) blocksNativeGesture:gesture]) return NO;
	return o_scrollShouldBegin(self, _cmd, scroll, gesture);
}

static void (*o_didUpdateModules)(UIViewController *, SEL, id);
static void h_didUpdateModules(UIViewController *self, SEL _cmd, id controller) {
	o_didUpdateModules(self, _cmd, controller);
	[StageOf(self) modulesChanged];
}

// MARK: - Mô-đun mở rộng

static void (*o_willOpen)(UIViewController *, SEL, id, id);
static void h_willOpen(UIViewController *self, SEL _cmd, id controller, id module) {
	[StageOf(self) willExpand:[StageOf(self) identifierOfModule:module]];
	o_willOpen(self, _cmd, controller, module);
}

static void (*o_willClose)(UIViewController *, SEL, id, id);
static void h_willClose(UIViewController *self, SEL _cmd, id controller, id module) {
	o_willClose(self, _cmd, controller, module);
	[StageOf(self) willCollapse:[StageOf(self) identifierOfModule:module]];
}

static void (*o_didClose)(UIViewController *, SEL, id, id);
static void h_didClose(UIViewController *self, SEL _cmd, id controller, id module) {
	o_didClose(self, _cmd, controller, module);
	[StageOf(self) didCollapse:[StageOf(self) identifierOfModule:module]];
}

// Bảng "ứng dụng vừa dùng camera, micrô, vị trí" của iOS: nhường chỗ cho nó
static void (*o_sensorOpen)(UIViewController *, SEL);
static void h_sensorOpen(UIViewController *self, SEL _cmd) {
	[StageOf(self) willExpand:@"sensor"];
	o_sensorOpen(self, _cmd);
}

static void (*o_sensorClosed)(UIViewController *, SEL);
static void h_sensorClosed(UIViewController *self, SEL _cmd) {
	o_sensorClosed(self, _cmd);
	[StageOf(self) didCollapse:@"sensor"];
}

static void (*o_setSelected)(UIView *, SEL, BOOL);
static void h_setSelected(UIView *self, SEL _cmd, BOOL selected) {
	o_setSelected(self, _cmd, selected);
	[CPNative buttonStateChanged:self];
}

// Nền trắng của nút gốc khi đang bật (Im lặng, Khóa xoay...): tròn theo ô
static void (*o_buttonLayout)(UIView *, SEL);
static void h_buttonLayout(UIView *self, SEL _cmd) {
	o_buttonLayout(self, _cmd);
	CGSize size = self.bounds.size;
	if (!gStage.active || size.width > CPCellFrame(0, 0, 2, 2).size.width + 1) return;
	UIView *back = CPIvar(self, "_highlightedBackgroundView");
	if ([back isKindOfClass:UIView.class]) back.layer.cornerRadius = CPTileRadius(size);
}

static BOOL InstallHooks(void) {
	Class overlay = CPClass(@"CCUIModularControlCenterOverlayViewController");
	if (!overlay) {
		dlopen("/System/Library/PrivateFrameworks/ControlCenterUI.framework/ControlCenterUI", RTLD_NOW);
		overlay = CPClass(@"CCUIModularControlCenterOverlayViewController");
	}
	Class controller = CPClass(@"CCUIModuleCollectionViewController"), collection = CPClass(@"CCUIModuleCollectionView");
	// Thiếu một trong các lớp chính thì đừng móc gì: giữ nguyên Trung tâm điều khiển của iOS.
	for (NSString *name in @[@"_scrollView", @"_containerView", @"_headerPocketView"]) {
		if (!overlay || !class_getInstanceVariable(overlay, name.UTF8String)) { CPLog(@"iOS này không có %@, bỏ qua", name); return NO; }
	}
	if (!controller || !collection || !class_getInstanceVariable(controller, "_moduleContainerViewByIdentifier")) { CPLog(@"iOS này không có lớp nút quen thuộc, bỏ qua"); return NO; }
	BOOL ok = CPHook(overlay, @"_beginPresentationAnimated:interactive:", (IMP)h_begin, (IMP *)&o_begin)
		&& CPHook(overlay, @"viewDidDisappear:", (IMP)h_didDisappear, (IMP *)&o_didDisappear)
		&& CPHook(overlay, @"_updatePresentationForTransitionState:withCompletionHander:", (IMP)h_update, (IMP *)&o_update);
	if (!ok) return NO;
	CPHook(overlay, @"gestureRecognizerShouldBegin:", (IMP)h_shouldBegin, (IMP *)&o_shouldBegin);
	CPHook(overlay, @"scrollView:gestureRecognizerShouldBegin:", (IMP)h_scrollShouldBegin, (IMP *)&o_scrollShouldBegin);
	CPHook(overlay, @"moduleCollectionViewControllerDidUpdateModules:", (IMP)h_didUpdateModules, (IMP *)&o_didUpdateModules);
	CPHook(overlay, @"moduleCollectionViewController:willOpenExpandedModule:", (IMP)h_willOpen, (IMP *)&o_willOpen);
	CPHook(overlay, @"moduleCollectionViewController:willCloseExpandedModule:", (IMP)h_willClose, (IMP *)&o_willClose);
	CPHook(overlay, @"moduleCollectionViewController:didCloseExpandedModule:", (IMP)h_didClose, (IMP *)&o_didClose);
	CPHook(overlay, @"willOpenExpandedSensorAttributionViewController", (IMP)h_sensorOpen, (IMP *)&o_sensorOpen);
	CPHook(overlay, @"didCloseExpandedSensorAttributionViewController", (IMP)h_sensorClosed, (IMP *)&o_sensorClosed);
	CPHook(controller, @"layoutView:layoutRectForSubview:", (IMP)h_layoutRect, (IMP *)&o_layoutRect);
	CPHook(controller, @"compactModeFrameForContentModuleContainerViewController:", (IMP)h_compactFrame, (IMP *)&o_compactFrame);
	CPHook(CPClass(@"CCUIContentModuleContainerViewController"), @"_continuousCornerRadiusForCompactState", (IMP)h_radius, (IMP *)&o_radius);
	CPHook(CPClass(@"CCUIScrollView"), @"hitTest:withEvent:", (IMP)h_scrollHit, (IMP *)&o_scrollHit);
	CPHook(CPClass(@"CCUIHeaderPocketView"), @"hitTest:withEvent:", (IMP)h_headerHit, (IMP *)&o_headerHit);
	CPHook(collection, @"frameForSubview:", (IMP)h_frameForSubview, (IMP *)&o_frameForSubview);
	CPHook(collection, @"layoutSubviews", (IMP)h_collectionLayout, (IMP *)&o_collectionLayout);
	CPHook(CPClass(@"CCUIButtonModuleView"), @"layoutSubviews", (IMP)h_buttonLayout, (IMP *)&o_buttonLayout);
	CPHook(CPClass(@"CCUIButtonModuleView"), @"setSelected:", (IMP)h_setSelected, (IMP *)&o_setSelected);
	return YES;
}

// MARK: - Nhật ký gửi sang Cài đặt

static NSString *Report(void) {
	NSMutableString *text = [NSMutableString new];
	NSOperatingSystemVersion os = NSProcessInfo.processInfo.operatingSystemVersion;
	CGSize screen = UIScreen.mainScreen.bounds.size;
	[text appendFormat:@"Control Pages %s\niOS %ld.%ld.%ld, màn hình %.0fx%.0f @%.0fx\n", CP_VERSION, (long)os.majorVersion, (long)os.minorVersion, (long)os.patchVersion, screen.width, screen.height, UIScreen.mainScreen.scale];
	[text appendFormat:@"Bật: %d, móc nối: %d, %@, nền: %@\n", CPPrefs.enabled, gHooked, [CPSafety status], [CPGlassView kind]];
	NSMutableArray *tweaks = [NSMutableArray new];
	for (uint32_t i = 0; i < _dyld_image_count(); i++) {
		const char *name = _dyld_get_image_name(i);
		NSString *path = name ? @(name) : @"";
		if ([path containsString:@"/TweakInject/"] || [path containsString:@"/DynamicLibraries/"]) [tweaks addObject:path.lastPathComponent];
	}
	[text appendFormat:@"Tweak trong SpringBoard: %@\n", [tweaks componentsJoinedByString:@", "]];
	CPStage *stage = gStage;
	[text appendFormat:@"Mô-đun gốc: %@\n", [[stage moduleIdentifiers] componentsJoinedByString:@", "]];
	for (CPItem *item in CPLayout.shared.items) {
		[text appendFormat:@"  %@ (%d,%d) %dx%d%@\n", item.identifier, item.cell.x, item.cell.y, item.cell.w, item.cell.h, [CPLayout.shared isVisible:item.identifier] ? @"" : @" chưa hiện"];
	}
	[text appendFormat:@"\n%@", CPLogText()];
	return text;
}

__attribute__((constructor)) static void Start(void) {
	@autoreleasepool {
		if (![NSProcessInfo.processInfo.processName isEqualToString:@"SpringBoard"]) return;
		CPLoadPreferences();
		int token;
		notify_register_dispatch("com.law.controlpages/report", &token, dispatch_get_main_queue(), ^(int t) {
			CPWritePreference(@"report", Report());
			notify_post("com.law.controlpages/reportready");
		});
		if (!CPPrefs.enabled) { CPLog(@"Đang tắt trong Cài đặt"); return; }
		if (!CPSafety.allowsLaunch) return;
		gHooked = InstallHooks();
		if (gHooked) HookCompactRadius();
		CPLog(@"Móc nối %@", gHooked ? @"xong" : @"không thành công");
		notify_register_dispatch("com.law.controlpages/reset", &token, dispatch_get_main_queue(), ^(int t) { [CPLayout.shared reset]; });
	}
}
