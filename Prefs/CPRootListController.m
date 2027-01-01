#import "CPRootListController.h"
#import <FrontBoardServices/FBSSystemService.h>
#import <Preferences/PSSpecifier.h>
#import <SpringBoardServices/SBSRelaunchAction.h>
#import <UIKit/UIKit.h>
#import <notify.h>
#import <spawn.h>
#import <roothide.h>

extern char **environ;

static CFStringRef const kDomain = CFSTR("com.law.controlpages");

@implementation CPRootListController {
	int _reportToken;
	BOOL _listening, _waitingForReport;
}

- (NSMutableArray *)specifiers {
	if (!_specifiers) {
		_specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
		// Dòng cảnh báo chỉ hiện khi tweak vừa tự tắt vì SpringBoard lỗi liên tiếp.
		CFPreferencesAppSynchronize(kDomain);
		id reason = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("disabledReason"), kDomain));
		if ([reason isKindOfClass:[NSString class]] && [reason length] > 0) {
			PSSpecifier *group = [_specifiers firstObject];
			[group setProperty:[NSString stringWithFormat:@"Control Pages đã tự tắt: %@. Bật lại công tắc ở trên rồi Respring để thử lại. Nếu vẫn bị, hãy bấm Gửi nhật ký.", reason] forKey:@"footerText"];
		}
	}
	return _specifiers;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
	[super setPreferenceValue:value specifier:specifier];
	if (![[specifier propertyForKey:@"key"] isEqual:@"enabled"]) return;
	// Người dùng tự bật lại thì xóa dấu lỗi cũ, tweak được thử lại từ đầu.
	for (NSString *key in @[@"disabledReason", @"crashCount", @"marker"]) CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, kDomain);
	CFPreferencesAppSynchronize(kDomain);
}

- (void)respring {
	// Người dùng chủ động respring thì không tính là SpringBoard lỗi.
	CFPreferencesSetAppValue(CFSTR("marker"), NULL, kDomain);
	CFPreferencesAppSynchronize(kDomain);
	SBSRelaunchAction *action = [SBSRelaunchAction actionWithReason:@"RestartRenderServer" options:SBSRelaunchActionOptionsFadeToBlackTransition targetURL:nil];
	if (action) [[FBSSystemService sharedService] sendActions:[NSSet setWithObject:action] withResult:nil];
	[self performSelector:@selector(respringWithCommand) withObject:nil afterDelay:2.0];
}

// Cách dự phòng, chỉ chạy tới nếu sau 2 giây máy chưa respring. jbroot() tự đổi sang đường dẫn
// ngẫu nhiên của RootHide.
- (void)respringWithCommand {
	const char *sbreload[] = { "sbreload", NULL };
	const char *killall[] = { "killall", "-9", "SpringBoard", NULL };
	pid_t pid = 0;
	if (posix_spawn(&pid, jbroot("/usr/bin/sbreload"), NULL, NULL, (char *const *)sbreload, environ) != 0) {
		posix_spawn(&pid, jbroot("/usr/bin/killall"), NULL, NULL, (char *const *)killall, environ);
	}
}

- (void)resetLayout {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Xếp lại từ đầu?" message:@"Trang Yêu thích trở về bố cục ban đầu. Các nút đã thêm trong Cài đặt của iOS vẫn còn." preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
	[alert addAction:[UIAlertAction actionWithTitle:@"Xếp lại" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
		notify_post("com.law.controlpages/reset");
	}]];
	[self presentViewController:alert animated:YES completion:nil];
}

// Nhật ký nằm trong RAM của SpringBoard: nhờ tweak gửi sang, ghi ra một file .txt tạm rồi mở bảng Chia sẻ.
- (void)exportLog {
	if (_waitingForReport) return;
	_waitingForReport = YES;
	if (!_listening) {
		_listening = YES;
		__weak CPRootListController *weakSelf = self;
		notify_register_dispatch("com.law.controlpages/reportready", &_reportToken, dispatch_get_main_queue(), ^(int token) {
			[weakSelf reportReady];
		});
	}
	notify_post("com.law.controlpages/report");
	[self performSelector:@selector(reportMissing) withObject:nil afterDelay:2.0];
}

- (void)reportReady {
	if (!_waitingForReport) return;
	CFPreferencesAppSynchronize(kDomain);
	id report = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("report"), kDomain));
	CFPreferencesSetAppValue(CFSTR("report"), NULL, kDomain);
	CFPreferencesAppSynchronize(kDomain);

	NSURL *file = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:@"Control-Pages-nhat-ky.txt"];
	if (![report isKindOfClass:[NSString class]] || ![report writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL]) return;

	_waitingForReport = NO;
	[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reportMissing) object:nil];
	UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
	share.popoverPresentationController.sourceView = self.view;
	share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
	[self presentViewController:share animated:YES completion:nil];
}

- (void)reportMissing {
	if (!_waitingForReport) return;
	_waitingForReport = NO;
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Chưa lấy được nhật ký"
		message:@"Tweak chưa được nạp vào SpringBoard. Hãy Respring rồi thử lại."
		preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
	[self presentViewController:alert animated:YES completion:nil];
}

- (void)dealloc {
	if (_listening) notify_cancel(_reportToken);
}

@end
