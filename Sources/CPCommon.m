#import "CPCommon.h"

// MARK: - Nhật ký

static NSMutableArray<NSString *> *gLog;

void CPLog(NSString *format, ...) {
	va_list arguments;
	va_start(arguments, format);
	NSString *message = [[NSString alloc] initWithFormat:format arguments:arguments];
	va_end(arguments);
	static NSDateFormatter *formatter;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		gLog = [NSMutableArray new];
		formatter = [NSDateFormatter new];
		formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
		formatter.dateFormat = @"HH:mm:ss.SSS";
	});
	@synchronized (gLog) {
		[gLog addObject:[NSString stringWithFormat:@"%@ %@", [formatter stringFromDate:[NSDate date]], message]];
		if (gLog.count > 200) [gLog removeObjectAtIndex:0];
	}
#ifdef CP_TEST
	NSLog(@"[ControlPages] %@", message);
#endif
}

NSString *CPLogText(void) {
	@synchronized (gLog) {
		return [gLog componentsJoinedByString:@"\n"] ?: @"";
	}
}

// MARK: - Gọi API riêng

id CPGet(id object, NSString *selector) {
	SEL sel = NSSelectorFromString(selector);
	return [object respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(object, sel) : nil;
}

id CPGet1(id object, NSString *selector, id argument) {
	SEL sel = NSSelectorFromString(selector);
	return [object respondsToSelector:sel] ? ((id (*)(id, SEL, id))objc_msgSend)(object, sel, argument) : nil;
}

BOOL CPBool(id object, NSString *selector) {
	SEL sel = NSSelectorFromString(selector);
	return [object respondsToSelector:sel] ? ((BOOL (*)(id, SEL))objc_msgSend)(object, sel) : NO;
}

void CPCall(id object, NSString *selector) {
	SEL sel = NSSelectorFromString(selector);
	if ([object respondsToSelector:sel]) ((void (*)(id, SEL))objc_msgSend)(object, sel);
}

void CPCallBool(id object, NSString *selector, BOOL value) {
	SEL sel = NSSelectorFromString(selector);
	if ([object respondsToSelector:sel]) ((void (*)(id, SEL, BOOL))objc_msgSend)(object, sel, value);
}

void CPCallObject(id object, NSString *selector, id value) {
	SEL sel = NSSelectorFromString(selector);
	if ([object respondsToSelector:sel]) ((void (*)(id, SEL, id))objc_msgSend)(object, sel, value);
}

id CPIvar(id object, const char *name) {
	if (!object) return nil;
	Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
	return ivar && ivar_getTypeEncoding(ivar)[0] == '@' ? object_getIvar(object, ivar) : nil;
}

Class CPClass(NSString *name) {
	return NSClassFromString(name);
}

BOOL CPHook(Class cls, NSString *selector, IMP replacement, IMP *original) {
	SEL sel = NSSelectorFromString(selector);
	Method method = cls ? class_getInstanceMethod(cls, sel) : NULL;
	if (!method) {
		CPLog(@"Không móc được %@ %@", cls ? NSStringFromClass(cls) : @"(thiếu lớp)", selector);
		return NO;
	}
	if (original) *original = method_getImplementation(method);
	// Hàm thừa kế từ lớp cha thì thêm riêng vào lớp này, không động tới lớp cha.
	if (!class_addMethod(cls, sel, replacement, method_getTypeEncoding(method))) {
		method_setImplementation(class_getInstanceMethod(cls, sel), replacement);
	}
	return YES;
}

// MARK: - Cài đặt

CPPreferences CPPrefs;

id CPReadPreference(NSString *key) {
	return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CP_DOMAIN));
}

void CPWritePreference(NSString *key, id value) {
	CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, CP_DOMAIN);
	CFPreferencesAppSynchronize(CP_DOMAIN);
}

static BOOL ReadBool(NSString *key, BOOL fallback) {
	id value = CPReadPreference(key);
	return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : fallback;
}

void CPLoadPreferences(void) {
	CFPreferencesAppSynchronize(CP_DOMAIN);
	CPPrefs.enabled = ReadBool(@"enabled", YES);
	CPPrefs.glass = ReadBool(@"glass", YES);
	CPPrefs.nowPlaying = ReadBool(@"pageNowPlaying", YES);
	CPPrefs.connectivity = ReadBool(@"pageConnectivity", YES);
}

// MARK: - Số đo

CGFloat CPUnit(void) {
	CGSize screen = UIScreen.mainScreen.bounds.size;
	return MIN(screen.width, screen.height) / 375.0;
}

CGRect CPCellFrame(int x, int y, int w, int h) {
	CGFloat unit = CPUnit(), scale = UIScreen.mainScreen.scale;
	#define SNAP(v) (round((v) * unit * scale) / scale)
	CGFloat left = SNAP(x * CP_PITCH), top = SNAP(y * CP_PITCH);
	CGFloat right = SNAP(x * CP_PITCH + w * CP_PITCH - CP_GAP), bottom = SNAP(y * CP_PITCH + h * CP_PITCH - CP_GAP);
	return CGRectMake(left, top, right - left, bottom - top);
}

CGFloat CPTileRadius(CGSize size) {
	return MIN(MIN(size.width, size.height) / 2.0, CP_RADIUS * CPUnit());
}

UIImage *CPSymbol(NSString *name, CGFloat size, UIImageSymbolWeight weight) {
	UIImageSymbolConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:size weight:weight];
	return [[UIImage systemImageNamed:name withConfiguration:configuration] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

void CPTap(UIImpactFeedbackStyle style) {
	[[[UIImpactFeedbackGenerator alloc] initWithStyle:style] impactOccurred];
}

// MARK: - Chuyển động

@implementation CPTicker {
	CADisplayLink *_link;
	CFTimeInterval _last;
	BOOL (^_block)(CFTimeInterval);
}

+ (instancetype)run:(BOOL (^)(CFTimeInterval))block {
	CPTicker *ticker = [self new];
	ticker->_block = [block copy];
	ticker->_link = [CADisplayLink displayLinkWithTarget:ticker selector:@selector(tick:)];
	[ticker->_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
	return ticker;
}

- (void)tick:(CADisplayLink *)link {
	CFTimeInterval dt = _last > 0 ? MIN(link.timestamp - _last, 1.0 / 20.0) : link.duration;
	_last = link.timestamp;
	BOOL (^block)(CFTimeInterval) = _block;
	if (block && !block(dt)) [self stop];
}

- (void)stop {
	[_link invalidate];
	_link = nil;
	_block = nil;
}

- (BOOL)running {
	return _link != nil;
}

@end

void CPSpringStep(CPSpring *s, CGFloat w, CGFloat z, CFTimeInterval dt) {
	int steps = MAX(1, (int)ceil(dt * 240.0));
	CGFloat h = dt / steps;
	for (int i = 0; i < steps; i++) {
		s->velocity += (w * w * (s->target - s->value) - 2.0 * z * w * s->velocity) * h;
		s->value += s->velocity * h;
	}
}

BOOL CPSpringSettled(const CPSpring *s, CGFloat epsilon) {
	return fabs(s->value - s->target) < epsilon && fabs(s->velocity) < epsilon * 10.0;
}
