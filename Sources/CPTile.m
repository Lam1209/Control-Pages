#import "CPTile.h"

// Một số biểu tượng (AirDrop, Bluetooth) chỉ có trong bộ biểu tượng riêng của iOS.
static UIImage *BadgeImage(NSString *name, CGFloat size) {
	UIImage *image = CPSymbol(name, size, UIImageSymbolWeightSemibold);
	if (image) return image;
	image = CPGet1((id)UIImage.class, @"_systemImageNamed:", name);
	if (!image) return CPSymbol(@"questionmark", size, UIImageSymbolWeightSemibold);
	image = [image imageByApplyingSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold]];
	return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@implementation CPBadge {
	UIView *_circle;
	UIImageView *_image;
	CGFloat _drawnSize;
	NSString *_drawnSymbol;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	self.userInteractionEnabled = NO;
	_symbolSize = 0.5;
	_onColor = UIColor.systemBlueColor;
	_circle = [UIView new];
	[self addSubview:_circle];
	_image = [UIImageView new];
	_image.contentMode = UIViewContentModeCenter;
	_image.tintColor = UIColor.whiteColor;
	[self addSubview:_image];
	[self refresh];
	return self;
}

- (void)refresh {
	_circle.hidden = _plain;
	_circle.backgroundColor = _on ? _onColor : [UIColor colorWithWhite:1 alpha:0.16];
	_image.tintColor = _plain && _on ? _onColor : UIColor.whiteColor;
}

- (void)setOn:(BOOL)on { _on = on; [self refresh]; }
- (void)setPlain:(BOOL)plain { _plain = plain; [self refresh]; }
- (void)setOnColor:(UIColor *)color { _onColor = color; [self refresh]; }
- (void)setSymbol:(NSString *)symbol { _symbol = [symbol copy]; [self setNeedsLayout]; }
- (void)setSymbolSize:(CGFloat)size { _symbolSize = size; [self setNeedsLayout]; }

- (void)layoutSubviews {
	[super layoutSubviews];
	_circle.frame = _image.frame = self.bounds;
	_circle.layer.cornerRadius = self.bounds.size.width / 2.0;
	CGFloat size = round(self.bounds.size.width * _symbolSize);
	if (_symbol && size > 0 && (size != _drawnSize || ![_symbol isEqualToString:_drawnSymbol])) {
		_drawnSize = size;
		_drawnSymbol = _symbol;
		_image.image = BadgeImage(_symbol, size);
	}
}

@end

@implementation CPTileView {
	UILabel *_titleLabel, *_subtitleLabel;
	UIImageView *_chevron;
	BOOL _touching, _fired;
	NSTimer *_holdTimer;
	CGPoint _touchStart;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	_available = YES;
	_onColor = UIColor.systemBlueColor;
	_glass = [CPGlassView new];
	[self addSubview:_glass];
	_content = [UIView new];
	_content.userInteractionEnabled = NO;
	[self addSubview:_content];
	_badge = [CPBadge new];
	[_content addSubview:_badge];
	_titleLabel = [self labelWithWeight:UIFontWeightSemibold alpha:1];
	_subtitleLabel = [self labelWithWeight:UIFontWeightRegular alpha:0.6];
	_chevron = [[UIImageView alloc] initWithImage:CPSymbol(@"chevron.up.chevron.down", 9, UIImageSymbolWeightSemibold)];
	_chevron.tintColor = [UIColor colorWithWhite:1 alpha:0.6];
	_chevron.hidden = YES;
	[_content addSubview:_chevron];
	self.isAccessibilityElement = YES;
	self.accessibilityTraits = UIAccessibilityTraitButton;
	return self;
}

- (UILabel *)labelWithWeight:(UIFontWeight)weight alpha:(CGFloat)alpha {
	UILabel *label = [UILabel new];
	label.font = [UIFont systemFontOfSize:14.0 * CPUnit() weight:weight];
	label.textColor = [UIColor colorWithWhite:1 alpha:alpha];
	[_content addSubview:label];
	return label;
}

- (void)setSymbol:(NSString *)symbol { _badge.symbol = symbol; }
- (NSString *)symbol { return _badge.symbol; }

- (void)setTitle:(NSString *)title {
	_title = [title copy];
	_titleLabel.text = title;
	self.accessibilityLabel = title;
	[self setNeedsLayout];
}

- (void)setSubtitle:(NSString *)subtitle {
	_subtitle = [subtitle copy];
	_subtitleLabel.text = subtitle;
	self.accessibilityValue = subtitle;
	[self setNeedsLayout];
}

- (void)setOn:(BOOL)on { _on = on; [self setNeedsLayout]; }
- (void)setOnColor:(UIColor *)color { _onColor = color; [self setNeedsLayout]; }
- (void)setShowsChevron:(BOOL)shows { _showsChevron = shows; [self setNeedsLayout]; }

- (void)setAvailable:(BOOL)available {
	_available = available;
	_content.alpha = available ? 1.0 : 0.35;
}

- (BOOL)compact {
	return self.bounds.size.width < CP_PITCH * CPUnit() && self.bounds.size.height < CP_PITCH * CPUnit();
}

- (void)layoutSubviews {
	[super layoutSubviews];
	// Đặt bằng bounds và center: ô có thể đang phồng lên nhờ transform.
	_glass.frame = _content.frame = self.bounds;
	_glass.radius = CPTileRadius(self.bounds.size);
	[self layoutContent];
}

- (void)layoutContent {
	CGSize size = self.bounds.size;
	CGFloat unit = CPUnit();
	BOOL compact = self.compact;
	_titleLabel.hidden = compact;
	_subtitleLabel.hidden = compact || _subtitle.length == 0;
	_badge.plain = compact;
	_badge.on = _on;
	_badge.onColor = _onColor;
	_glass.fill = compact && _on ? 1.0 : 0.0;
	if (compact) {
		_badge.symbolSize = 0.42;
		_badge.frame = self.bounds;
		_chevron.hidden = YES;
		return;
	}
	CGFloat badge = CP_BADGE * unit, center = CP_BADGE_CENTER * unit;
	_badge.symbolSize = 0.48;
	_badge.frame = CGRectMake(center - badge / 2, center - badge / 2, badge, badge);
	CGFloat line = ceil(_titleLabel.font.lineHeight);
	BOOL tall = size.height > CP_PITCH * unit;
	CGFloat x = tall ? 15.0 * unit : center + badge / 2 + 7.0 * unit, width = size.width - x - 12.0 * unit;
	CGFloat lines = _subtitleLabel.hidden ? line : line * 2;
	CGFloat y = tall ? size.height - lines - 14.0 * unit : (size.height - lines) / 2;
	_titleLabel.frame = CGRectMake(x, y, width, line);
	CGSize wanted = [_subtitleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, line)];
	CGSize chevron = _chevron.image.size;
	_chevron.hidden = !_showsChevron || _subtitleLabel.hidden;
	CGFloat room = _chevron.hidden ? width : width - chevron.width - 3;
	CGFloat used = MIN(ceil(wanted.width), room);
	_subtitleLabel.frame = CGRectMake(x, y + line, used, line);
	_chevron.frame = CGRectMake(x + used + 3, y + line + (line - chevron.height) / 2, chevron.width, chevron.height);
}

// MARK: Chạm

- (void)press:(BOOL)down {
	[UIView animateWithDuration:down ? 0.16 : 0.45 delay:0 usingSpringWithDamping:down ? 1.0 : 0.55 initialSpringVelocity:0
		options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
		CGFloat side = MAX(self.bounds.size.width, 1);
		CGFloat grow = 1.0 + 5.0 / side;  // phồng ra chừng 2,5 pt mỗi bên, ô to hay nhỏ đều như nhau
		self.transform = down ? CGAffineTransformMakeScale(grow, grow) : CGAffineTransformIdentity;
		self->_glass.glow = down ? 1.0 : 0.0;
	} completion:nil];
}

- (BOOL)touchIsOnBadge {
	return self.compact || !_bodyTapped || CGRectContainsPoint(CGRectInset(_badge.frame, -10, -10), _touchStart);
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	_touchStart = [touches.anyObject locationInView:self];
	_touching = YES;
	_fired = NO;
	[self press:YES];
	if (_held) _holdTimer = [NSTimer scheduledTimerWithTimeInterval:0.35 target:self selector:@selector(holdFired) userInfo:nil repeats:NO];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (_touching && !CGRectContainsPoint(CGRectInset(self.bounds, -20, -20), [touches.anyObject locationInView:self])) [self endTouch];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	BOOL act = _touching && !_fired;
	[self endTouch];
	if (!act || !_available) return;
	if ([self touchIsOnBadge]) {
		if (_iconTapped) _iconTapped(self);
	} else {
		_bodyTapped(self);
	}
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	[self endTouch];
}

- (void)endTouch {
	if (!_touching) return;
	_touching = NO;
	[_holdTimer invalidate];
	_holdTimer = nil;
	[self press:NO];
}

- (void)holdFired {
	_holdTimer = nil;
	if (!_touching || !_held || !_available) return;
	_fired = YES;
	[self endTouch];
	_held(self);
}

- (BOOL)accessibilityActivate {
	if (_iconTapped) _iconTapped(self);
	return YES;
}

@end
