#import "CPGlass.h"
#import <dlfcn.h>

typedef UIView *(*CPGlassCreate)(CGRect, NSString *, NSDictionary *, NSError **);

@implementation CPGlassView {
	UIView *_backdrop, *_fillView, *_glowView;
	BOOL _liquid;
}

// Loại kính riêng cho Trung tâm điều khiển, nên mọi chỉnh sửa trong Cài đặt của Liquid (Gl)ass vẫn áp dụng.
+ (UIView *)liquidBackdrop {
	if (!CPPrefs.glass) return nil;
	Class cls = CPClass(@"LGLiveBackdropView");
	SEL init = @selector(initWithFrame:groupName:filterType:);
	if ([cls instancesRespondToSelector:init]) {
		return ((id (*)(id, SEL, CGRect, id, id))objc_msgSend)([cls alloc], init, CGRectMake(0, 0, 64, 64), nil, @"dylv.liquidglass.cc");
	}
	CPGlassCreate create = (CPGlassCreate)dlsym(RTLD_DEFAULT, "LGLiquidGlassViewCreate");
	return create ? create(CGRectMake(0, 0, 64, 64), @"com.law.controlpages.tile", @{}, NULL) : nil;
}

+ (UIView *)systemBackdrop {
	UIView *material = CPGet(CPClass(@"CCUIControlCenterMaterialView"), @"controlCenterModuleBackgroundMaterial");
	if ([material isKindOfClass:UIView.class]) return material;
	return [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
}

+ (NSString *)kind {
	if (CPPrefs.glass && CPClass(@"LGLiveBackdropView")) return @"kính Liquid (Gl)ass";
	if (CPPrefs.glass && dlsym(RTLD_DEFAULT, "LGLiquidGlassViewCreate")) return @"kính Liquid (Gl)ass (API)";
	return @"nền mờ của iOS";
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	UIView *liquid = [CPGlassView liquidBackdrop];
	_liquid = liquid != nil;
	[self build:liquid ?: [CPGlassView systemBackdrop]];
	return self;
}

// Nền mờ của các ô chỉ làm mờ hình nền phía sau, không làm mờ ô khác. Menu và thư viện nằm đè lên ô nên cần loại mờ thật.
- (instancetype)initOverTiles:(BOOL)solid {
	if (!(self = [super initWithFrame:CGRectZero])) return nil;
	UIView *liquid = solid ? nil : [CPGlassView liquidBackdrop];
	_liquid = liquid != nil;
	[self build:liquid ?: [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:solid ? UIBlurEffectStyleSystemMaterialDark : UIBlurEffectStyleSystemThinMaterialDark]]];
	return self;
}

- (void)build:(UIView *)backdrop {
	self.userInteractionEnabled = NO;
	_backdrop = backdrop;
	_backdrop.userInteractionEnabled = NO;
	_backdrop.autoresizingMask = UIViewAutoresizingNone;
	_backdrop.layer.masksToBounds = YES;
	[self addSubview:_backdrop];
	_fillView = [UIView new];
	_fillView.backgroundColor = UIColor.whiteColor;
	_fillView.alpha = 0;
	[self addSubview:_fillView];
	_glowView = [UIView new];
	_glowView.backgroundColor = UIColor.whiteColor;
	_glowView.alpha = 0;
	[self addSubview:_glowView];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGRect bounds = self.bounds;
	CGFloat radius = MIN(_radius, MIN(bounds.size.width, bounds.size.height) / 2.0);
	CALayerCornerCurve curve = _morphing ? kCACornerCurveCircular : kCACornerCurveContinuous;
	for (UIView *view in @[_backdrop, _fillView, _glowView]) {
		// Bo góc trước rồi mới đổi cỡ: kính tính lại bộ lọc theo cỡ mới và đọc luôn góc bo lúc đó.
		view.layer.cornerRadius = radius;
		view.layer.cornerCurve = curve;
		view.frame = bounds;
	}
}

- (void)setRadius:(CGFloat)radius {
	if (_radius == radius) return;
	_radius = radius;
	[self setNeedsLayout];
}

- (void)setMorphing:(BOOL)morphing {
	if (_morphing == morphing) return;
	_morphing = morphing;
	[self setNeedsLayout];
	if (!morphing && _liquid) CPCall(_backdrop, [_backdrop respondsToSelector:@selector(applyFilters)] ? @"applyFilters" : @"lgRefresh");
}

- (void)setGlow:(CGFloat)glow {
	_glow = glow;
	_glowView.alpha = 0.22 * CPClamp(glow, 0, 1);
}

- (void)setFill:(CGFloat)fill {
	_fill = fill;
	_fillView.alpha = CPClamp(fill, 0, 1);
}

@end
