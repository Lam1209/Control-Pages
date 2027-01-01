// Chạy thử tweak trong SpringBoard của iOS Simulator 16.4: nạp các nút gốc, chạm và vuốt thật qua sự kiện HID,
// đo vị trí từng ô, chụp ảnh từng bước. Chỉ dùng trên GitHub Actions, không có trong gói cài.
#import "CPConnect.h"
#import "CPEditor.h"
#import "CPLayout.h"
#import "CPMenu.h"
#import "CPNative.h"
#import "CPSafety.h"
#import "CPStage.h"
#import <dlfcn.h>
#import <mach/mach_time.h>

static NSString *Out(void) { return NSProcessInfo.processInfo.environment[@"CP_OUT"] ?: @"/tmp/cp"; }
static NSString *File(NSString *name) { return [Out() stringByAppendingPathComponent:name]; }
static BOOL Exists(NSString *name) { return [NSFileManager.defaultManager fileExistsAtPath:File(name)]; }

static NSMutableString *gLog;
static int gFailed, gPassed;
static void Say(NSString *format, ...) {
	va_list args;
	va_start(args, format);
	NSString *line = [[NSString alloc] initWithFormat:format arguments:args];
	va_end(args);
	if (!gLog) gLog = [NSMutableString new];
	[gLog appendFormat:@"%@\n", line];
	[gLog writeToFile:File(@"ket-qua.txt") atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static void Check(BOOL ok, NSString *what) {
	ok ? gPassed++ : gFailed++;
	Say(@"%@ %@", ok ? @"ĐẠT " : @"HỎNG", what);
}

// MARK: Các bước chạy lần lượt

typedef void (^Work)(void);
static NSMutableArray *gSteps;
static void Next(void);
static void After(double delay, Work work) {
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		@try { work(); } @catch (NSException *e) { Check(NO, [NSString stringWithFormat:@"ngoại lệ %@ %@", e, [e.callStackSymbols componentsJoinedByString:@"\n"]]); Next(); }
	});
}
static void Next(void) {
	if (gSteps.count == 0) return;
	NSArray *step = gSteps.firstObject;
	[gSteps removeObjectAtIndex:0];
	After([step[0] doubleValue], ^{ void (^work)(void) = step[1]; work(); });
}
// Làm một việc rồi chờ
static void Do(double wait, Work work) {
	[gSteps addObject:@[@0, ^{ work(); After(wait, ^{ Next(); }); }]];
}
// Chờ tới khi đúng, tối đa bấy nhiêu giây: máy ảo lúc nhanh lúc chậm
static void Until(double limit, BOOL (^ready)(void), NSString *what) {
	[gSteps addObject:@[@0, ^{
		CFTimeInterval end = CACurrentMediaTime() + limit;
		__block Work look = nil;
		look = ^{
			BOOL ok = ready();
			if (!ok && CACurrentMediaTime() < end) { After(0.2, look); return; }
			Check(ok, what);
			Next();
		};
		look();
	}]];
}
static void Shot(NSString *name) {
	[gSteps addObject:@[@0, ^{
		NSString *request = [name stringByAppendingString:@".req"];
		[@"" writeToFile:File(request) atomically:YES encoding:NSUTF8StringEncoding error:nil];
		__block int tries = 0;
		__block Work wait = nil;
		wait = ^{ if (Exists(request) && tries++ < 80) After(0.2, wait); else Next(); };
		After(0.2, wait);
	}]];
}

// MARK: Ngón tay

typedef struct __IOHIDEvent *HIDEvent;
static HIDEvent (*HandEvent)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, double, double, double, double, double, Boolean, Boolean, uint32_t);
static HIDEvent (*FingerEvent)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, double, double, double, double, double, double, double, double, double, double, Boolean, Boolean, uint32_t);
static void (*SetInteger)(HIDEvent, uint32_t, CFIndex);
static void (*AppendEvent)(HIDEvent, HIDEvent, uint32_t);
static void (*SetDigitizerInfo)(HIDEvent, uint32_t, BOOL, BOOL, CFStringRef, CFTimeInterval, float);
@interface UIApplication (CPTest) - (void)_enqueueHIDEvent:(HIDEvent)event; @end
@interface UIWindow (CPTest) - (unsigned int)_contextId; @end

static UIWindow *ControlWindow(void) {
	return CPGet(CPGet(CPClass(@"SBControlCenterController"), @"sharedInstance"), @"viewController") ? [CPGet(CPGet(CPClass(@"SBControlCenterController"), @"sharedInstance"), @"viewController") view].window : nil;
}

static void Finger(CGPoint point, int phase) {  // 0 chạm, 1 dời, 2 nhấc
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		void *kit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW), *board = dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices", RTLD_NOW);
		HandEvent = dlsym(kit, "IOHIDEventCreateDigitizerEvent");
		FingerEvent = dlsym(kit, "IOHIDEventCreateDigitizerFingerEventWithQuality");
		SetInteger = dlsym(kit, "IOHIDEventSetIntegerValue");
		AppendEvent = dlsym(kit, "IOHIDEventAppendEvent");
		SetDigitizerInfo = dlsym(board, "BKSHIDEventSetDigitizerInfo");
		Say(@"HID %d %d %d %d %d", HandEvent != NULL, FingerEvent != NULL, SetInteger != NULL, AppendEvent != NULL, SetDigitizerInfo != NULL);
	});
	uint64_t now = mach_absolute_time();
	BOOL touching = phase != 2;
	HIDEvent hand = HandEvent(NULL, now, 3, 0, 0, 2, 0, 0, 0, 0, 0, 0, false, touching, 0);
	SetInteger(hand, 0xb0019, 1);
	HIDEvent finger = FingerEvent(NULL, now, 1, 2, phase == 1 ? 4 : 3, point.x, point.y, 0, 0, 0, 5, 5, 1, 1, 1, touching, touching, 0);
	SetInteger(finger, 0xb0019, 1);
	AppendEvent(hand, finger, 0);
	CFRelease(finger);
	SetDigitizerInfo(hand, ControlWindow()._contextId, NO, NO, NULL, 0, 0);
	[UIApplication.sharedApplication _enqueueHIDEvent:hand];
	CFRelease(hand);
}

// Vuốt từ a tới b trong `time` giây, giữ `hold` giây trước khi dời
static void Swipe(CGPoint a, CGPoint b, double hold, double time, BOOL lift) {
	[gSteps addObject:@[@0, ^{
		Finger(a, 0);
		int count = MAX(2, (int)(time * 60));
		__block int i = 0;
		[NSTimer scheduledTimerWithTimeInterval:MAX(hold, 0.02) repeats:NO block:^(NSTimer *t) {
			[NSTimer scheduledTimerWithTimeInterval:time / count repeats:YES block:^(NSTimer *timer) {
				i++;
				CGFloat k = (CGFloat)i / count;
				Finger(CGPointMake(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k), 1);
				if (i < count) return;
				[timer invalidate];
				if (lift) Finger(b, 2);
				Next();
			}];
		}];
	}]];
}
static void Tap(CGPoint p, double wait) {
	[gSteps addObject:@[@0, ^{
		Finger(p, 0);
		After(0.08, ^{ Finger(p, 2); After(wait, ^{ Next(); }); });
	}]];
}
static void Hold(CGPoint p, double time, double wait) {
	[gSteps addObject:@[@0, ^{
		Finger(p, 0);
		After(time, ^{ Finger(p, 2); After(wait, ^{ Next(); }); });
	}]];
}

// MARK: Đo

static id gController;
static UIViewController *Overlay(void) { return CPGet(gController, @"viewController"); }
static CPStage *Stage(void) { return [CPStage stageForController:Overlay() create:NO]; }
static CPSpring Spring(NSString *name) {
	CPSpring spring = {0};
	Ivar ivar = class_getInstanceVariable(CPStage.class, name.UTF8String);
	if (ivar && Stage()) spring = *(CPSpring *)((uint8_t *)(__bridge void *)Stage() + ivar_getOffset(ivar));
	return spring;
}

// Ô không nhận chạm thì ghi lại lớp nào đang chặn
static void Blocked(UIView *view, int depth) {
	if (depth > 12) return;
	if (!view.userInteractionEnabled || view.hidden || view.alpha < 0.01) Say(@"       %*s%s chạm=%d ẩn=%d a=%.2f", depth, "", object_getClassName(view), view.userInteractionEnabled, view.hidden, view.alpha);
	for (UIView *child in view.subviews) Blocked(child, depth + 1);
}

static void Tree(UIView *view, int depth, NSMutableString *text) {
	if (depth > 24) return;
	[text appendFormat:@"%*s%s %@ win=%@ a=%.2f h=%d r=%.0f%@%@\n", depth * 2, "", object_getClassName(view), NSStringFromCGRect(view.frame), NSStringFromCGRect([view convertRect:view.bounds toView:nil]), view.alpha, view.hidden, view.layer.cornerRadius,
		[view isKindOfClass:UILabel.class] ? [@" " stringByAppendingString:((UILabel *)view).text ?: @""] : @"", [view respondsToSelector:@selector(moduleIdentifier)] ? [@" " stringByAppendingFormat:@"%@", CPGet(view, @"moduleIdentifier")] : @""];
	for (UIView *child in view.subviews) Tree(child, depth + 1, text);
}
static void Dump(NSString *name) {
	Do(0, ^{
		NSMutableString *text = [NSMutableString new];
		Tree(ControlWindow(), 0, text);
		[text writeToFile:File([name stringByAppendingString:@".txt"]) atomically:YES encoding:NSUTF8StringEncoding error:nil];
	});
}

static BOOL Near(CGRect a, CGRect b) {
	return fabs(a.origin.x - b.origin.x) < 0.6 && fabs(a.origin.y - b.origin.y) < 0.6 && fabs(a.size.width - b.size.width) < 0.6 && fabs(a.size.height - b.size.height) < 0.6;
}

// Mọi ô đang hiện phải nằm đúng khung trong lưới, và chạm vào giữa ô phải trúng chính ô đó
static void CheckGrid(NSString *when) {
	Do(0, ^{
		CPStage *stage = Stage();
		int count = 0, wrong = 0, missed = 0;
		for (CPItem *item in CPLayout.shared.items) {
			if (![CPLayout.shared isVisible:item.identifier]) continue;
			UIView *view = stage.tiles[item.identifier] ?: [stage moduleView:item.identifier];
			CGRect want = CGRectOffset(CPCellFrame(item.cell.x, item.cell.y, item.cell.w, item.cell.h), stage.gridOrigin.x, stage.gridOrigin.y);
			CGRect have = [view convertRect:view.bounds toView:nil];
			count++;
			if (!view || view.hidden || !Near(want, have)) { wrong++; Say(@"     lệch %@: cần %@, có %@ ẩn=%d", item.identifier, NSStringFromCGRect(want), NSStringFromCGRect(have), view.hidden); }
			if (stage.editing) continue;
			// Giữa ô, rồi sát mép trên ở giữa và hai đầu: hàng đầu cao hơn vùng cuộn và nằm dưới thanh trạng thái của iOS
			CGFloat top = CGRectGetMinY(want) + 5;
			for (NSValue *spot in @[@(CGPointMake(CGRectGetMidX(want), CGRectGetMidY(want))), @(CGPointMake(CGRectGetMidX(want), top)), @(CGPointMake(CGRectGetMinX(want) + 32, top)), @(CGPointMake(CGRectGetMaxX(want) - 32, top))]) {
				CGPoint point = spot.CGPointValue;
				UIView *hit = [ControlWindow() hitTest:point withEvent:nil];
				if (![hit isDescendantOfView:view]) { missed++; Say(@"     chạm %@ ở (%.0f,%.0f) lại trúng %@", item.identifier, point.x, point.y, hit.class); if (![CPLayout isCustom:item.identifier]) Blocked(view, 0); }
			}
		}
		Check(count > 0 && wrong == 0, [NSString stringWithFormat:@"%@: %d ô nằm đúng lưới, %d lệch", when, count, wrong]);
		Check(missed == 0, [NSString stringWithFormat:@"%@: chạm giữa và mép trên trúng đúng ô (%d trượt)", when, missed]);
	});
}

// Ghi lại chuyển động của trang để so với video mẫu
static void Trace(NSString *name, double time) {
	Do(0, ^{
		NSMutableString *text = [NSMutableString stringWithString:@"t\tvị trí\tđộ giãn\n"];
		CFTimeInterval start = CACurrentMediaTime();
		__block CGFloat top = 0;
		[CPTicker run:^BOOL(CFTimeInterval dt) {
			CFTimeInterval t = CACurrentMediaTime() - start;
			[text appendFormat:@"%.3f\t%.3f\t%.3f\n", t, Spring(@"_position").value, Spring(@"_stretch").value];
			top = MAX(top, Spring(@"_position").value);
			if (t < time) return YES;
			Say(@"     chuyển trang %@: cao nhất %.3f", name, top);
			[text writeToFile:File([name stringByAppendingString:@".tsv"]) atomically:YES encoding:NSUTF8StringEncoding error:nil];
			return NO;
		}];
	});
}

static CGPoint TileCenter(NSString *identifier) {
	CPItem *item = [CPLayout.shared itemFor:identifier];
	CGRect frame = CGRectOffset(CPCellFrame(item.cell.x, item.cell.y, item.cell.w, item.cell.h), Stage().gridOrigin.x, Stage().gridOrigin.y);
	return CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
}
static CGPoint CellCenter(int x, int y) {
	CGRect frame = CGRectOffset(CPCellFrame(x, y, 1, 1), 38, 125);
	return CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
}
static CPMenu *OpenMenu(void) { return CPIvar(CPConnect.shared, "_menu"); }
static BOOL Visible(void) { return CPBool(gController, @"isVisible"); }

// MARK: Kịch bản

// Kịch bản chia phần để chạy song song trên nhiều máy ảo; không ghi tên phần thì chạy hết
static BOOL Part(NSString *name) {
	NSString *only = [[NSString stringWithContentsOfFile:File(@"phan") encoding:NSUTF8StringEncoding error:nil] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
	return only.length == 0 || [only isEqualToString:name];
}
static void PagesAndMenus(void);
static void Editing(void);
static void Expanding(void);

static void Scenario(void) {
	gSteps = [NSMutableArray new];
	CPPrefs.enabled = YES;
	Do(3.0, ^{ [CPLayout.shared reset]; CPCallBool(gController, @"presentAnimated:", YES); });
	Do(0, ^{
		Check(Visible(), @"Trung tâm điều khiển mở được");
		Check(Stage() != nil && Stage().active, @"dựng được các trang");
		Say(@"     mô-đun: %@", [[Stage() moduleIdentifiers] componentsJoinedByString:@", "]);
		Say(@"     máy này dùng được: %@", [[CPNative availableIdentifiers] componentsJoinedByString:@", "]);
	});
	Do(0, ^{
		for (NSString *name in @[@"airdrop", @"bluetooth", @"airplane", @"wifi", @"cellularbars", @"personalhotspot", @"network", @"airplayaudio", @"heart.fill", @"antenna.radiowaves.left.and.right"]) {
			UIImage *hidden = CPGet1((id)UIImage.class, @"_systemImageNamed:", name);
			if (!CPSymbol(name, 15, UIImageSymbolWeightSemibold) && !hidden) Check(NO, [@"thiếu biểu tượng " stringByAppendingString:name]);
		}
	});
	Do(0, ^{
		// Góc bo: nền trắng của nút đang bật và thân thanh trượt phải bằng nửa ô
		id mute = CPGet(CPGet([(NSDictionary *)CPIvar(CPGet(Overlay(), @"moduleCollectionViewController"), "_moduleViewControllerByIdentifier") objectForKey:@"com.apple.control-center.MuteModule"], @"contentViewController"), @"buttonView");
		CGFloat radius = [(UIView *)CPIvar(mute, "_highlightedBackgroundView") layer].cornerRadius;
		Check(fabs(radius - 32) < 0.5, [NSString stringWithFormat:@"nền nút Im lặng tròn (bo %.1f)", radius]);
	});
	Dump(@"cay-1");
	CheckGrid(@"trang Yêu thích");
	Shot(@"1-yeu-thich");

	if (Part(@"trang")) PagesAndMenus();
	if (Part(@"sap-xep")) Editing();
	if (Part(@"mo-rong")) Expanding();

	// Chạm chỗ trống để đóng, như gốc
	Tap(CGPointMake(20, 700), 1.0);
	Until(5, ^BOOL { return !Visible(); }, @"chạm chỗ trống đóng Trung tâm điều khiển");
	Shot(@"12-da-dong");
	// Mở lại: về trang đầu, bố cục còn nguyên
	Do(1.6, ^{ CPCallBool(gController, @"presentAnimated:", YES); });
	CheckGrid(@"mở lại lần hai");
	Do(1.2, ^{ CPCallBool(gController, @"dismissAnimated:", YES); });
	Do(0.5, ^{
		// Tắt hết rồi thì lớp nút gốc phải sạch: không còn phép đổi nào sót lại
		UIScrollView *scroll = CPIvar(Overlay(), "_scrollView");
		Check(CATransform3DIsIdentity(scroll.layer.sublayerTransform), @"đóng xong thì lớp nút gốc trở về như cũ");
		[CPLogText() writeToFile:File(@"nhat-ky.txt") atomically:YES encoding:NSUTF8StringEncoding error:nil];
		Say(@"Tổng: %d đạt, %d hỏng", gPassed, gFailed);
		[gFailed ? @"hong" : @"dat" writeToFile:File(@"xong") atomically:YES encoding:NSUTF8StringEncoding error:nil];
	});
	Next();
}

static void PagesAndMenus(void) {
	// Vuốt lên sang trang Đang phát, rồi Kết nối. Bắt đầu ngay trên một nút gốc để chắc là vuốt không bị nút nuốt.
	Trace(@"vuot-1", 1.6);
	Swipe(CGPointMake(70, 560), CGPointMake(70, 330), 0, 0.18, YES);
	Do(1.6, ^{});
	Do(0, ^{ Check(Stage().page == 1, [NSString stringWithFormat:@"vuốt lên sang trang 2 (đang ở %ld)", (long)Stage().page + 1]); });
	Shot(@"2-dang-phat");
	Swipe(CGPointMake(185, 700), CGPointMake(185, 480), 0, 0.18, YES);
	Do(1.6, ^{});
	Do(0, ^{ Check(Stage().page == 2, [NSString stringWithFormat:@"vuốt lên sang trang 3 (đang ở %ld)", (long)Stage().page + 1]); });
	Shot(@"3-ket-noi");
	Dump(@"cay-3");

	// Kéo quá trang cuối thì nảy lại
	Swipe(CGPointMake(185, 700), CGPointMake(185, 500), 0, 0.2, YES);
	Do(1.4, ^{});
	Do(0, ^{ Check(Stage().page == 2 && fabs(Spring(@"_position").value - 2) < 0.01, @"kéo quá trang cuối thì trở về"); });

	// Menu giọt nước
	for (NSNumber *radio in @[@(CPRadioWiFi), @(CPRadioAirDrop), @(CPRadioBluetooth)]) {
		static const CGFloat y[] = {0, 290, 447, 290};
		CGPoint body = CGPointMake(radio.integerValue == CPRadioWiFi ? 110 : 265, y[radio.integerValue]);
		NSString *name = @[@"", @"Wi-Fi", @"Bluetooth", @"AirDrop"][radio.integerValue];
		Do(0, ^{ Say(@"     %@: có=%d bật=%d dùng được=%d trạng thái=%@", name, [CPConnect.shared supports:radio.integerValue], [CPConnect.shared isOn:radio.integerValue], [CPConnect.shared isAvailable:radio.integerValue], [CPConnect.shared statusFor:radio.integerValue]); });
		Tap(body, 1.2);
		Do(0, ^{
			Check(CPConnect.shared.menuOpen, [NSString stringWithFormat:@"chạm ô %@ mở menu", name]);
			for (CPMenuEntry *entry in OpenMenu().entries) Say(@"     - %@%@", entry.title, entry.selected ? @" ✓" : @"");
		});
		Shot([@"4-menu-" stringByAppendingString:name]);
		Tap(CGPointMake(185, 760), 1.0);
		Do(0, ^{ Check(!CPConnect.shared.menuOpen && !OpenMenu(), [NSString stringWithFormat:@"chạm ra ngoài đóng menu %@", name]); });
	}

	// Chạm biểu tượng trang để về trang đầu
	Tap(CGPointMake(356, 351), 1.6);
	Do(0, ^{ Check(Stage().page == 0, @"chạm biểu tượng trang về trang Yêu thích"); });
	CheckGrid(@"sau khi chuyển trang");

	// Bảng Kết nối
	Tap(CGPointMake(300, 312), 0.9);
	Shot(@"5-bang-ket-noi");
	Do(0, ^{
		CPConnectPage *page = CPIvar(Stage(), "_panelPage");
		CGRect frame = [page convertRect:page.bounds toView:nil];
		Check(page && fabs(frame.origin.y - 99) < 1, [NSString stringWithFormat:@"bảng Kết nối bắt đầu ở y=%.1f", frame.origin.y]);
	});
	Tap(CGPointMake(185, 770), 0.9);
	Do(0, ^{ Check(CPIvar(Stage(), "_panelPage") == nil, @"chạm ra ngoài đóng bảng Kết nối"); });

}

// Sắp xếp: nhấn giữ chỗ trống, kéo, đổi cỡ, xóa, thêm
static void Editing(void) {
	Hold(CGPointMake(300, 700), 0.8, 0.5);
	Do(0, ^{ Check(Stage().editing, @"nhấn giữ chỗ trống vào chế độ sắp xếp"); });
	Shot(@"6-sap-xep");
	Do(0.1, ^{
		CGPoint from = TileCenter(@"cp.wifi"), to = CellCenter(3, 7);
		[gSteps insertObject:@[@0, ^{
			NSMutableArray *rest = gSteps;
			gSteps = [NSMutableArray new];
			Swipe(from, to, 0.05, 0.5, NO);
			Do(0.5, ^{});
			Shot(@"7-dang-keo");
			Do(0.9, ^{ Finger(to, 2); });
			[gSteps addObjectsFromArray:rest];
			Next();
		}] atIndex:0];
	});
	Do(0, ^{ CPCell cell = [CPLayout.shared itemFor:@"cp.wifi"].cell; Check(cell.x == 3 && cell.y == 7, [NSString stringWithFormat:@"kéo ô Wi-Fi tới (3,7), đang ở (%d,%d)", cell.x, cell.y]); });
	Do(0.1, ^{
		// Kéo một nút gốc đè lên nút khác: nút kia phải nhường chỗ
		NSString *native = [Stage() moduleView:@"com.apple.control-center.MuteModule"] ? @"com.apple.control-center.MuteModule" : @"com.apple.control-center.CalculatorModule";
		CGPoint from = TileCenter(native);
		[gSteps insertObject:@[@0, ^{
			NSMutableArray *rest = gSteps;
			gSteps = [NSMutableArray new];
			Swipe(from, CellCenter(0, 2), 0.05, 0.5, NO);
			Do(0.5, ^{});
			Do(0.9, ^{ Finger(CellCenter(0, 2), 2); });
			Do(0, ^{ CPCell cell = [CPLayout.shared itemFor:native].cell; Check(cell.x == 0 && cell.y == 2, [NSString stringWithFormat:@"kéo nút gốc %@ tới (0,2), đang ở (%d,%d)", native, cell.x, cell.y]); });
			[gSteps addObjectsFromArray:rest];
			Next();
		}] atIndex:0];
	});
	CheckGrid(@"sau khi kéo");
	Do(0.1, ^{
		// Đổi cỡ ô Wi-Fi bằng khung góc: 1x1 -> 2x2 (ô tự dịch vào cho vừa mép)
		CPItem *item = [CPLayout.shared itemFor:@"cp.wifi"];
		CGPoint center = TileCenter(@"cp.wifi"), corner = CGPointMake(center.x + 24, center.y + 24);
		(void)item;
		[gSteps insertObject:@[@0, ^{
			NSMutableArray *rest = gSteps;
			gSteps = [NSMutableArray new];
			Swipe(corner, CGPointMake(corner.x + 70, corner.y + 4), 0.05, 0.4, YES);
			Do(0.9, ^{});
			Do(0, ^{ CPCell cell = [CPLayout.shared itemFor:@"cp.wifi"].cell; Check(cell.w == 2 && cell.h == 1, [NSString stringWithFormat:@"đổi cỡ ô Wi-Fi thành 2x1, đang là %dx%d", cell.w, cell.h]); });
			[gSteps addObjectsFromArray:rest];
			Next();
		}] atIndex:0];
	});
	CheckGrid(@"sau khi đổi cỡ");
	Shot(@"8-doi-co");
	Do(0.1, ^{
		CGPoint center = TileCenter(@"com.apple.control-center.CameraModule");
		[gSteps insertObject:@[@0, ^{
			NSMutableArray *rest = gSteps;
			gSteps = [NSMutableArray new];
			Tap(CGPointMake(center.x - 23, center.y - 23), 0.9);
			Do(0, ^{ Check(![CPLayout.shared itemFor:@"com.apple.control-center.CameraModule"], @"bấm nút trừ để xóa nút Camera"); });
			[gSteps addObjectsFromArray:rest];
			Next();
		}] atIndex:0];
	});
	Tap(CGPointMake(187, 778), 1.0);
	Shot(@"9-thu-vien");
	Do(0, ^{ Check(CPIvar(CPIvar(Stage(), "_editor"), "_library") != nil, @"mở được thư viện Thêm nút"); });
	Do(1.5, ^{
		BOOL (^picked)(NSString *) = CPGet(CPIvar(CPIvar(Stage(), "_editor"), "_library"), @"picked");
		Check(picked && picked(@"com.apple.control-center.CameraModule"), @"thêm lại nút Camera từ thư viện");
		Check([CPLayout.shared itemFor:@"com.apple.control-center.CameraModule"] != nil, @"nút Camera có lại trên trang");
		// Nút chưa bật trong iOS: phải được bật thêm rồi hiện ra
		Check(picked && picked(@"com.apple.control-center.AppearanceModule"), @"thêm nút Chế độ tối chưa có trong iOS");
		CPCall(CPIvar(CPIvar(Stage(), "_editor"), "_library"), @"close");
	});
	Until(8, ^BOOL { return [Stage() moduleView:@"com.apple.control-center.AppearanceModule"] != nil; }, @"iOS đã nạp nút Chế độ tối");
	Do(0.8, ^{});
	CheckGrid(@"sau khi thêm");
	// Một nút gốc ở hàng đầu để thử chạm vào phần nhô khỏi vùng cuộn
	Do(0.8, ^{
		[CPLayout.shared remove:@"com.apple.control-center.CalculatorModule"];  // chừa trọn một hàng cho ô Đang phát dời xuống
		Check([CPLayout.shared place:@"com.apple.control-center.CameraModule" at:(CPCell){0, 0, 1, 1}], @"đưa nút Camera lên hàng đầu");
		[Stage() layoutChanged:YES];
	});
	Do(0.6, ^{ CPCall(CPIvar(Stage(), "_editor"), @"finish"); });
	Do(0, ^{ Check(!Stage().editing, @"thoát chế độ sắp xếp"); });
	Shot(@"10-sau-sap-xep");
	CheckGrid(@"sau khi sắp xếp xong");

}

// Mở rộng một mô-đun gốc rồi thu lại
static void Expanding(void) {
	for (NSString *native in @[@"com.apple.FocusUIModule", @"com.apple.control-center.DisplayModule", CPNativeMedia]) {
		Do(1.5, ^{ CPCallObject(CPGet(Overlay(), @"moduleCollectionViewController"), @"expandModuleWithIdentifier:", native); });
		Shot([@"11-mo-" stringByAppendingString:native.pathExtension]);
		Do(1.5, ^{
			Say(@"     %@ mở rộng: khung %@", native, NSStringFromCGRect([[Stage() moduleView:native] convertRect:[Stage() moduleView:native].bounds toView:nil]));
			((void (*)(id, SEL, BOOL, id))objc_msgSend)(CPGet(Overlay(), @"moduleCollectionViewController"), @selector(dismissExpandedModuleAnimated:completion:), YES, nil);
		});
		CheckGrid([@"sau khi thu lại " stringByAppendingString:native.pathExtension]);
	}

}

// Thay hàm bo góc C của iOS bằng cơ chế interpose của dyld (trên máy thật dùng MSHookFunction)
extern double CPCompactRadius(void);
extern double CCUICompactModuleContinuousCornerRadius(void) __attribute__((weak_import));
__attribute__((used)) static const struct { const void *replacement, *original; } kInterpose[] __attribute__((section("__DATA,__interpose"))) = {
	{(const void *)CPCompactRadius, (const void *)CCUICompactModuleContinuousCornerRadius},
};

// MARK: Nạp các nút gốc trong máy ảo

// Simulator cố ý trả về danh sách rỗng, nên tự đọc các gói nút có sẵn trong runtime.
static id (*o_load)(id, SEL);
static id h_load(id self, SEL _cmd) {
	id old = o_load(self, _cmd);
	NSMutableArray *all = [NSMutableArray new];
	for (NSURL *directory in CPIvar(self, "_directoryURLs")) {
		for (NSURL *bundle in [NSFileManager.defaultManager contentsOfDirectoryAtURL:directory includingPropertiesForKeys:nil options:0 error:nil]) {
			id metadata = [bundle.pathExtension isEqualToString:@"bundle"] ? CPGet1(CPClass(@"CCSModuleMetadata"), @"metadataForBundleAtURL:", bundle) : nil;
			if (metadata) [all addObject:metadata];
		}
	}
	return [old isKindOfClass:NSSet.class] ? (id)[NSSet setWithArray:all] : all;
}
static id h_same(id self, SEL _cmd, id argument) { return argument; }
static id h_nil(id self, SEL _cmd) { return nil; }

// Máy ảo không có sóng: coi như nút nào cũng dùng được, và điền danh sách mẫu khi menu gốc trống.
static BOOL h_available(id self, SEL _cmd, CPRadio radio) { return YES; }
static NSArray *(*o_entries)(id, SEL, CPRadio);
static NSArray *h_entries(id self, SEL _cmd, CPRadio radio) {
	NSArray *entries = o_entries(self, _cmd, radio);
	if (entries.count > 1) return entries;
	NSMutableArray *sample = [NSMutableArray new];
	for (NSString *title in radio == CPRadioAirDrop ? @[@"Không nhận", @"Chỉ danh bạ", @"Mọi người trong 10 phút"] : @[@"Mạng thử 1", @"Mạng thử 2", @"Mạng thử 3", @"Cài đặt…"]) {
		CPMenuEntry *entry = [CPMenuEntry title:title action:^{}];
		entry.selected = sample.count == 1;
		[sample addObject:entry];
	}
	return sample;
}

__attribute__((constructor)) static void StartTest(void) {
	if (![NSProcessInfo.processInfo.processName isEqualToString:@"SpringBoard"]) return;
	Class repository = CPClass(@"CCSModuleRepository");
	CPHook(repository, @"_queue_loadAllModuleMetadata", (IMP)h_load, (IMP *)&o_load);
	for (NSString *name in @[@"_queue_filterModuleMetadataByGestalt:", @"_queue_filterModuleMetadataByAssociatedBundleAvailability:", @"_queue_filterModuleMetadataByVisibilityPreference:"]) CPHook(repository, name, (IMP)h_same, NULL);
	// Máy ảo không có đèn pin: bộ điều khiển đèn của iOS ném ngoại lệ ngay khi tạo
	CPHook(object_getClass(CPClass(@"SBUIFlashlightController")), @"sharedInstance", (IMP)h_nil, NULL);
	CPHook(CPConnect.class, @"isAvailable:", (IMP)h_available, NULL);
	CPHook(CPConnect.class, @"supports:", (IMP)h_available, NULL);
	CPHook(CPConnect.class, @"entriesFromSource:", (IMP)h_entries, (IMP *)&o_entries);
	After(10, ^{
		gController = CPGet(CPClass(@"SBControlCenterController"), @"sharedInstance");
		if (Exists(@"sap")) {
			// Thử phần tự tắt: cố ý làm sập SpringBoard lúc đang mở Trung tâm điều khiển
			NSString *line = [NSString stringWithFormat:@"bật=%d %@\n", CPPrefs.enabled, [CPSafety status]];
			NSString *old = [NSString stringWithContentsOfFile:File(@"an-toan.txt") encoding:NSUTF8StringEncoding error:nil] ?: @"";
			[[old stringByAppendingString:line] writeToFile:File(@"an-toan.txt") atomically:YES encoding:NSUTF8StringEncoding error:nil];
			if (!CPPrefs.enabled) { [@"" writeToFile:File(@"xong-sap") atomically:YES encoding:NSUTF8StringEncoding error:nil]; return; }
			CPCallBool(gController, @"presentAnimated:", YES);
			After(0.6, ^{ abort(); });
			return;
		}
		if (!Exists(@"xong")) Scenario();
	});
}
