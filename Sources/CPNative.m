#import "CPNative.h"
#import "CPConnect.h"
#import "CPLayout.h"

static const void *kLabelKey = &kLabelKey;

@implementation CPNative

+ (id)repository {
	static id repository;
	if (!repository) repository = CPGet(CPClass(@"CCSModuleRepository"), @"repositoryWithDefaults");
	return repository;
}

+ (NSBundle *)bundleOf:(NSString *)identifier {
	NSURL *url = CPGet(CPGet1([self repository], @"moduleMetadataForModuleIdentifier:", identifier), @"moduleBundleURL");
	return [url isKindOfClass:NSURL.class] ? [NSBundle bundleWithURL:url] : nil;
}

+ (NSString *)nameOf:(NSString *)identifier {
	if ([identifier isEqualToString:CPItemConnect]) return @"Kết nối";
	if ([identifier isEqualToString:CPItemMedia]) return @"Đang phát";
	NSInteger radio = [CPLayout radioFor:identifier];
	if (radio >= 0) return [CPConnect.shared titleFor:radio];
	// Các nút cố định của iOS không có tên trong gói
	static NSDictionary<NSString *, NSString *> *fixed;
	if (!fixed) fixed = @{@"com.apple.control-center.DisplayModule": @"Độ sáng", @"com.apple.mediaremote.controlcenter.audio": @"Âm lượng", @"com.apple.FocusUIModule": @"Tập trung",
		@"com.apple.control-center.OrientationLockModule": @"Khóa xoay", @"com.apple.control-center.MuteModule": @"Im lặng", @"com.apple.mediaremote.controlcenter.airplaymirroring": @"Phản chiếu màn hình"};
	if (fixed[identifier]) return fixed[identifier];
	NSBundle *bundle = [self bundleOf:identifier];
	for (NSString *key in @[@"CFBundleDisplayName", @"CFBundleName"]) {
		NSString *name = [bundle objectForInfoDictionaryKey:key];
		if ([name isKindOfClass:NSString.class] && name.length > 0) return name;
	}
	return identifier.pathExtension.length > 0 ? identifier.pathExtension : identifier;
}

+ (UIImage *)iconOf:(NSString *)identifier {
	NSBundle *bundle = [self bundleOf:identifier];
	return bundle ? [UIImage imageNamed:@"SettingsIcon" inBundle:bundle compatibleWithTraitCollection:nil] : nil;
}

+ (NSArray<NSString *> *)availableIdentifiers {
	id set = CPGet([self repository], @"loadableModuleIdentifiers");
	return [set isKindOfClass:NSSet.class] ? [[set allObjects] sortedArrayUsingSelector:@selector(compare:)] : @[];
}

+ (void)enable:(NSString *)identifier {
	id provider = CPGet(CPClass(@"CCSModuleSettingsProvider"), @"sharedProvider");
	NSArray *user = CPGet(provider, @"orderedUserEnabledModuleIdentifiers");
	if (![user isKindOfClass:NSArray.class] || [user containsObject:identifier]) return;
	CPCallObject(provider, @"setAndSaveOrderedUserEnabledModuleIdentifiers:", [user arrayByAddingObject:identifier]);
	CPLog(@"Bật thêm mô-đun %@", identifier);
}

static NSArray<NSValue *> *Sizes(const int (*list)[2], int count) {
	NSMutableArray *sizes = [NSMutableArray new];
	for (int i = 0; i < count; i++) [sizes addObject:[NSValue valueWithCGSize:CGSizeMake(list[i][0], list[i][1])]];
	return sizes;
}

+ (NSArray<NSValue *> *)sizesFor:(NSString *)identifier controller:(UIViewController *)container current:(CGSize)current {
	static const int media[][2] = {{4, 1}, {2, 2}, {4, 2}}, radio[][2] = {{1, 1}, {2, 1}, {2, 2}, {4, 1}}, focus[][2] = {{1, 1}, {2, 1}};
	static const int slider[][2] = {{1, 2}, {1, 3}}, button[][2] = {{1, 1}, {2, 1}, {2, 2}};
	if ([identifier isEqualToString:CPItemMedia]) return Sizes(media, 3);
	if ([CPLayout radioFor:identifier] >= 0) return Sizes(radio, 4);
	if ([identifier isEqualToString:@"com.apple.FocusUIModule"]) return Sizes(focus, 2);
	if ([identifier isEqualToString:@"com.apple.control-center.DisplayModule"] || [identifier isEqualToString:@"com.apple.mediaremote.controlcenter.audio"]) return Sizes(slider, 2);
	if ([self buttonIn:container]) return Sizes(button, 3);
	return @[[NSValue valueWithCGSize:current]];
}

// MARK: Ô nút rộng

+ (UIView *)buttonIn:(UIViewController *)container {
	UIViewController *content = CPGet(container, @"contentViewController");
	if (![content isKindOfClass:CPClass(@"CCUIButtonModuleViewController")]) return nil;
	UIView *button = CPGet(content, @"buttonView");
	return [button isKindOfClass:CPClass(@"CCUIButtonModuleView")] ? button : nil;
}

+ (void)decorate:(UIView *)moduleView controller:(UIViewController *)container identifier:(NSString *)identifier width:(int)w height:(int)h {
	UIView *button = [self buttonIn:container];
	if (!button || ![button respondsToSelector:@selector(setContentEdgeInsets:)]) return;
	UILabel *label = objc_getAssociatedObject(button, kLabelKey);
	BOOL wide = w > 1;
	if (!wide && !label) return;
	CGFloat extra = wide ? CPCellFrame(0, 0, w, h).size.width - CP_BADGE_CENTER * 2 * CPUnit() : 0;
	CGFloat below = wide && h > 1 ? CPCellFrame(0, 0, w, h).size.height - CP_BADGE_CENTER * 2 * CPUnit() : 0;
	((void (*)(id, SEL, NSDirectionalEdgeInsets))objc_msgSend)(button, @selector(setContentEdgeInsets:), NSDirectionalEdgeInsetsMake(0, 0, below, extra));
	if (!wide) {
		[label removeFromSuperview];
		objc_setAssociatedObject(button, kLabelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
		return;
	}
	if (!label) {
		label = [UILabel new];
		label.font = [UIFont systemFontOfSize:14 * CPUnit() weight:UIFontWeightSemibold];
		label.numberOfLines = 2;
		label.adjustsFontSizeToFitWidth = YES;
		label.minimumScaleFactor = 0.8;
		label.text = [self nameOf:identifier];
		label.userInteractionEnabled = NO;
		objc_setAssociatedObject(button, kLabelKey, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
		[button addSubview:label];
	}
	CGRect frame = CPCellFrame(0, 0, w, h);
	CGFloat u = CPUnit();
	label.frame = h > 1 ? CGRectMake(16 * u, frame.size.height - 54 * u, frame.size.width - 32 * u, 40 * u)
		: CGRectMake(59 * u, 0, frame.size.width - 69 * u, frame.size.height);
	[self buttonStateChanged:button];
}

+ (void)buttonStateChanged:(UIView *)button {
	UILabel *label = objc_getAssociatedObject(button, kLabelKey);
	if (!label) return;
	label.textColor = [(UIControl *)button isSelected] ? UIColor.blackColor : UIColor.whiteColor;
	[button bringSubviewToFront:label];
}

@end
