#import "CPSafety.h"

static const NSInteger kCrashLimit = 2;
static const NSTimeInterval kStableAfter = 12.0;
static NSInteger gCrashes;
static CFTimeInterval gOpenedAt;
static BOOL gStarting;

@implementation CPSafety

+ (NSString *)lastMarker {
	id marker = CPReadPreference(@"marker");
	return [marker isKindOfClass:NSString.class] && [marker length] > 0 ? marker : nil;
}

+ (BOOL)allowsLaunch {
	NSString *marker = [self lastMarker];
	id count = CPReadPreference(@"crashCount");
	gCrashes = [count isKindOfClass:NSNumber.class] ? [count integerValue] : 0;
	if (marker) {
		gCrashes++;
		CPLog(@"Lần trước SpringBoard dừng lúc %@ (lỗi liên tiếp: %ld)", marker, (long)gCrashes);
	}
	if (gCrashes >= kCrashLimit) {
		CPWritePreference(@"enabled", @NO);
		CPWritePreference(@"disabledReason", [NSString stringWithFormat:@"SpringBoard lỗi %ld lần liên tiếp, lần cuối lúc %@", (long)gCrashes, marker ?: @"khởi động"]);
		CPWritePreference(@"crashCount", nil);
		CPWritePreference(@"marker", nil);
		CPPrefs.enabled = NO;
		CPLog(@"Tự tắt vì SpringBoard lỗi liên tiếp");
		return NO;
	}
	CPWritePreference(@"crashCount", gCrashes > 0 ? @(gCrashes) : nil);
	CPWritePreference(@"marker", @"khởi động");
	gStarting = YES;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kStableAfter * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		gStarting = NO;
		if (gOpenedAt == 0) CPWritePreference(@"marker", nil);
	});
	return YES;
}

+ (void)controlCenterWillOpen {
	if (gOpenedAt > 0) return;
	gOpenedAt = CACurrentMediaTime();
	CPWritePreference(@"marker", @"đang mở Trung tâm điều khiển");
}

+ (void)controlCenterDidClose {
	if (gOpenedAt == 0) return;
	BOOL survived = CACurrentMediaTime() - gOpenedAt > 1.0;
	gOpenedAt = 0;
	CPWritePreference(@"marker", gStarting ? @"khởi động" : nil);
	if (survived && gCrashes > 0) {
		gCrashes = 0;
		CPWritePreference(@"crashCount", nil);
	}
}

+ (NSString *)status {
	return [NSString stringWithFormat:@"lỗi liên tiếp %ld/%ld", (long)gCrashes, (long)kCrashLimit];
}

@end
