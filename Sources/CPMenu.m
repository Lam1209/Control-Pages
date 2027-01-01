#import "CPMenu.h"

static const CGFloat kMenuRadius = 30.0;
static const CGFloat kMenuPadding = 4.5;
static const NSInteger kMenuMaxRows = 7;

@implementation CPMenuEntry
+ (instancetype)title:(NSString *)title action:(void (^)(void))action {
	CPMenuEntry *entry = [self new];
	entry.title = title;
	entry.action = action;
	return entry;
}
@end

// MARK: - Một dòng

@interface CPMenuRow : UIControl
@property (nonatomic, strong) CPMenuEntry *entry;
@end

@implementation CPMenuRow {
	UIImageView *_check, *_icon;
	UILabel *_title, *_subtitle;
	UIActivityIndicatorView *_spinner;
	UIView *_highlight;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	_highlight = [UIView new];
	_highlight.backgroundColor = UIColor.whiteColor;
	_highlight.alpha = 0;
	_highlight.userInteractionEnabled = NO;
	[self addSubview:_highlight];
	_check = [[UIImageView alloc] initWithImage:CPSymbol(@"checkmark", 14, UIImageSymbolWeightSemibold)];
	_icon = [UIImageView new];
	_icon.contentMode = UIViewContentModeRight;
	for (UIImageView *view in @[_check, _icon]) {
		view.tintColor = UIColor.whiteColor;
		[self addSubview:view];
	}
	_title = [UILabel new];
	_title.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightMedium];
	_title.textColor = UIColor.whiteColor;
	_title.adjustsFontSizeToFitWidth = YES;
	_title.minimumScaleFactor = 0.85;
	_subtitle = [UILabel new];
	_subtitle.font = [UIFont systemFontOfSize:12.0];
	_subtitle.textColor = [UIColor colorWithWhite:1 alpha:0.6];
	[self addSubview:_title];
	[self addSubview:_subtitle];
	_spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
	_spinner.color = UIColor.whiteColor;
	[self addSubview:_spinner];
	self.isAccessibilityElement = YES;
	self.accessibilityTraits = UIAccessibilityTraitButton;
	return self;
}

- (void)setEntry:(CPMenuEntry *)entry {
	_entry = entry;
	_title.text = entry.title;
	_subtitle.text = entry.subtitle;
	_icon.image = entry.icon;
	_check.hidden = !entry.selected || entry.busy;
	entry.busy ? [_spinner startAnimating] : [_spinner stopAnimating];
	self.accessibilityLabel = entry.title;
	self.accessibilityTraits = UIAccessibilityTraitButton | (entry.selected ? UIAccessibilityTraitSelected : 0);
	[self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted {
	[super setHighlighted:highlighted];
	[UIView animateWithDuration:highlighted ? 0.08 : 0.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
		self->_highlight.alpha = highlighted ? 0.16 : 0;
	} completion:nil];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGSize size = self.bounds.size;
	_highlight.frame = CGRectInset(self.bounds, 5, 1);
	_highlight.layer.cornerRadius = MIN(22, _highlight.bounds.size.height / 2);
	_highlight.layer.cornerCurve = kCACornerCurveContinuous;
	_check.center = CGPointMake(23, size.height / 2);
	_spinner.center = CGPointMake(23, size.height / 2);
	CGFloat left = 40, right = 16;
	if (_icon.image) {
		CGFloat width = _icon.image.size.width;
		_icon.frame = CGRectMake(size.width - right - width, 0, width, size.height);
		right += width + 6;
	}
	CGFloat width = size.width - left - right;
	if (_subtitle.text.length > 0) {
		_title.frame = CGRectMake(left, size.height / 2 - 19, width, 21);
		_subtitle.frame = CGRectMake(left, size.height / 2 + 2, width, 15);
	} else {
		_title.frame = CGRectMake(left, 0, width, size.height);
		_subtitle.frame = CGRectZero;
	}
}

@end

// MARK: - Menu

@implementation CPMenu {
	__weak CPTileView *_tile;
	CGRect _tileFrame, _menuFrame;
	CGFloat _tileRadius;
	CPGlassView *_glass;
	UIScrollView *_list;
	UIView *_listHolder;
	NSMutableArray<CPMenuRow *> *_rows;
	BOOL _growsUp;
	CPTicker *_ticker;
	CPSpring _x, _y, _w, _h, _r;
	CFTimeInterval _time;
	BOOL _closing, _settled;
	id _blur;
	CGFloat _blurRadius;
}

+ (instancetype)openFromTile:(CPTileView *)tile inView:(UIView *)host entries:(NSArray<CPMenuEntry *> *)entries {
	CPMenu *menu = [[self alloc] initWithFrame:host.bounds];
	menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	menu->_tile = tile;
	[host addSubview:menu];
	[menu setEntries:entries];
	[menu open];
	return menu;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	_rows = [NSMutableArray new];
	_glass = [[CPGlassView alloc] initOverTiles:NO];
	_glass.morphing = YES;
	[self addSubview:_glass];
	_listHolder = [UIView new];
	_listHolder.alpha = 0;
	[self addSubview:_listHolder];
	_list = [UIScrollView new];
	_list.showsVerticalScrollIndicator = NO;
	_list.delaysContentTouches = NO;
	_list.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
	[_listHolder addSubview:_list];
	// Làm mờ chữ bằng bộ lọc riêng của Core Animation. Không có thì chữ chỉ hiện dần, không mờ.
	_blur = CPGet1(CPClass(@"CAFilter"), @"filterWithType:", @"gaussianBlur");
	if (_blur) {
		[_blur setValue:@0 forKey:@"inputRadius"];
		[_blur setValue:@"blur" forKey:@"name"];
		_listHolder.layer.filters = @[_blur];
	}
	self.accessibilityViewIsModal = YES;
	return self;
}

- (CGFloat)menuWidth { return CP_MENU_WIDTH * CPUnit(); }
- (CGFloat)rowHeight { return CP_MENU_ROW * CPUnit(); }

- (void)setEntries:(NSArray<CPMenuEntry *> *)entries {
	_entries = [entries copy];
	while (_rows.count > entries.count) {
		[_rows.lastObject removeFromSuperview];
		[_rows removeLastObject];
	}
	while (_rows.count < entries.count) {
		CPMenuRow *row = [CPMenuRow new];
		[row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
		[_list addSubview:row];
		[_rows addObject:row];
	}
	CGFloat width = self.menuWidth, rowHeight = self.rowHeight;
	[_rows enumerateObjectsUsingBlock:^(CPMenuRow *row, NSUInteger i, BOOL *stop) {
		row.entry = entries[i];
		row.frame = CGRectMake(0, kMenuPadding + i * rowHeight, width, rowHeight);
	}];
	_list.contentSize = CGSizeMake(width, entries.count * rowHeight + kMenuPadding * 2);
	[self computeMenuFrame];
	if (_ticker || _settled) [self retarget];
}

- (void)computeMenuFrame {
	CPTileView *tile = _tile;
	if (!tile || !self.superview) return;
	CGPoint center = [tile.superview convertPoint:tile.center toView:self];
	CGSize size = tile.bounds.size;
	_tileFrame = CGRectMake(center.x - size.width / 2, center.y - size.height / 2, size.width, size.height);
	_tileRadius = CPTileRadius(size);
	CGFloat unit = CPUnit(), edge = 12.0 * unit;
	CGFloat rows = MIN((CGFloat)MAX(_entries.count, 1), kMenuMaxRows + 0.5);
	CGFloat width = self.menuWidth, height = rows * self.rowHeight + kMenuPadding * 2;
	CGRect bounds = self.bounds;
	// Canh theo cạnh gần mép màn hình; ô ở nửa dưới thì menu mọc ngược lên.
	CGFloat x = center.x < CGRectGetMidX(bounds) ? CGRectGetMinX(_tileFrame) : CGRectGetMaxX(_tileFrame) - width;
	_growsUp = center.y > CGRectGetMidY(bounds);
	CGFloat y = _growsUp ? CGRectGetMaxY(_tileFrame) - height : CGRectGetMinY(_tileFrame);
	x = CPClamp(x, edge, bounds.size.width - width - edge);
	y = CPClamp(y, 50.0 * unit, bounds.size.height - height - 40.0 * unit);
	_menuFrame = CGRectMake(x, y, width, height);
	_list.scrollEnabled = _entries.count > kMenuMaxRows;
}

// MARK: Chuyển động

- (CGRect)dropletFrame {
	// Giọt nước: nhỏ hơn ô một chút, nhích về phía tâm menu
	CGFloat side = MIN(_tileFrame.size.width, _tileFrame.size.height);
	CGFloat diameter = MIN(side * 0.78, 110.0 * CPUnit());
	CGFloat x = CPMix(CGRectGetMidX(_tileFrame), CGRectGetMidX(_menuFrame), 0.3);
	CGFloat y = CPMix(CGRectGetMidY(_tileFrame), CGRectGetMidY(_menuFrame), 0.3);
	return CGRectMake(x - diameter / 2, y - diameter / 2, diameter, diameter);
}

- (void)aim:(CGRect)frame radius:(CGFloat)radius {
	_x.target = CGRectGetMidX(frame);
	_y.target = CGRectGetMidY(frame);
	_w.target = frame.size.width;
	_h.target = frame.size.height;
	_r.target = radius;
}

- (void)retarget {
	if (_closing) return;
	_settled = NO;
	if (!_ticker) {
		_time = 1;  // đang mở sẵn: bỏ qua đoạn giọt nước
		[self startTicker];
	}
}

- (void)open {
	CPTileView *tile = _tile;
	_x = (CPSpring){CGRectGetMidX(_tileFrame), 0, 0};
	_y = (CPSpring){CGRectGetMidY(_tileFrame), 0, 0};
	_w = (CPSpring){_tileFrame.size.width, 0, 0};
	_h = (CPSpring){_tileFrame.size.height, 0, 0};
	_r = (CPSpring){_tileRadius, 0, 0};
	tile.glass.alpha = 0;
	_glass.fill = tile.glass.fill;
	_time = 0;
	[self apply];
	if (UIAccessibilityIsReduceMotionEnabled()) {
		[self aim:_menuFrame radius:kMenuRadius];
		_x.value = _x.target; _y.value = _y.target; _w.value = _w.target; _h.value = _h.target; _r.value = _r.target;
		_time = 1;
	}
	[self startTicker];
	CPTap(UIImpactFeedbackStyleLight);
}

- (void)startTicker {
	__weak CPMenu *weakSelf = self;
	_glass.morphing = YES;
	_ticker = [CPTicker run:^BOOL(CFTimeInterval dt) {
		return [weakSelf step:dt];
	}];
}

- (BOOL)step:(CFTimeInterval)dt {
	_time += dt;
	CPTileView *tile = _tile;
	CGFloat blur;
	if (!_closing) {
		if (_time < 0.07) {
			CGRect droplet = self.dropletFrame;
			[self aim:droplet radius:droplet.size.width / 2];
			[self stepSprings:dt w:34 z:0.9 size:38 z:0.95];
		} else {
			[self aim:_menuFrame radius:kMenuRadius * CPUnit()];
			[self stepSprings:dt w:19 z:0.66 size:17.5 z:0.72];
		}
		tile.content.alpha = tile.available ? 1.0 - CPRamp(_time, 0.0, 0.08) : 0;
		_glass.fill = tile.glass.fill * (1.0 - CPRamp(_time, 0.0, 0.10));
		_listHolder.alpha = CPRamp(_time, 0.07, 0.26);
		blur = 9.0 * (1.0 - CPRamp(_time, 0.08, 0.30));
	} else {
		if (_time < 0.13) {
			CGRect droplet = self.dropletFrame;
			[self aim:droplet radius:droplet.size.width / 2];
			[self stepSprings:dt w:30 z:0.95 size:30 z:0.95];
		} else {
			[self aim:_tileFrame radius:_tileRadius];
			[self stepSprings:dt w:26 z:0.7 size:25 z:0.66];
		}
		_listHolder.alpha = MIN(_listHolder.alpha, 1.0 - CPRamp(_time, 0.0, 0.10));
		blur = MAX(_blurRadius, 9.0 * CPRamp(_time, 0.0, 0.07));
		tile.content.alpha = CPRamp(_time, 0.13, 0.28) * (tile.available ? 1.0 : 0.35);
		_glass.fill = tile.glass.fill * CPRamp(_time, 0.12, 0.26);
	}
	[self setBlurRadius:blur];
	[self apply];

	BOOL still = CPSpringSettled(&_x, 0.15) && CPSpringSettled(&_y, 0.15) && CPSpringSettled(&_w, 0.3) && CPSpringSettled(&_h, 0.3);
	if (_closing && _time > 0.30 && (still || _time > 0.60)) {
		[self finishClosing];
		return NO;
	}
	if (!_closing && _time > 0.32 && (still || _time > 2.0)) {
		_ticker = nil;
		_settled = YES;
		_x.value = _x.target; _y.value = _y.target; _w.value = _w.target; _h.value = _h.target; _r.value = _r.target;
		[self apply];
		_glass.morphing = NO;
		return NO;
	}
	return YES;
}

- (void)stepSprings:(CFTimeInterval)dt w:(CGFloat)w z:(CGFloat)z size:(CGFloat)sw z:(CGFloat)sz {
	CPSpringStep(&_x, w, z, dt);
	CPSpringStep(&_y, w, z, dt);
	CPSpringStep(&_w, sw, sz, dt);
	CPSpringStep(&_h, sw, sz, dt);
	CPSpringStep(&_r, sw * 0.8, 1.0, dt);
}

- (void)apply {
	// Giọt nước kéo dài theo hướng đang trôi, thể tích gần như giữ nguyên
	CGFloat stretchX = CPClamp(fabs(_x.velocity) / 5000.0, 0, 0.16), stretchY = CPClamp(fabs(_y.velocity) / 5000.0, 0, 0.16);
	CGFloat w = MAX(_w.value * (1 + stretchX - stretchY * 0.6), 8), h = MAX(_h.value * (1 + stretchY - stretchX * 0.6), 8);
	CGFloat radius = MIN(_r.value, MIN(w, h) / 2);
	// Lúc còn là giọt nước thì bo tròn hẳn, gần tới hình cuối mới vuông dần
	CGFloat blend = CPRamp(_time, _closing ? 0.14 : 0.16, _closing ? 0.28 : 0.30);
	if (_closing || _time < 0.5) radius = CPMix(MIN(w, h) / 2, radius, _closing ? MAX(blend, 1 - CPRamp(_time, 0.0, 0.08)) : MAX(blend, 1 - CPRamp(_time, 0.0, 0.05)));
	_glass.frame = CGRectMake(_x.value - w / 2, _y.value - h / 2, w, h);
	_glass.radius = radius;
	[_glass layoutIfNeeded];

	CGFloat scale = CPClamp(MIN(w / _menuFrame.size.width, h / _menuFrame.size.height), 0.4, 1.12);
	_listHolder.transform = CGAffineTransformIdentity;
	_listHolder.bounds = (CGRect){CGPointZero, _menuFrame.size};
	_listHolder.center = CGPointMake(_x.value, _y.value);
	_list.frame = _listHolder.bounds;
	_list.layer.cornerRadius = kMenuRadius * CPUnit();
	_list.layer.cornerCurve = kCACornerCurveContinuous;
	_listHolder.transform = CGAffineTransformMakeScale(scale, scale);
}

- (void)setBlurRadius:(CGFloat)radius {
	_blurRadius = radius;
	if (!_blur) return;
	if (radius < 0.1) {
		if (_listHolder.layer.filters) _listHolder.layer.filters = nil;
		return;
	}
	if (!_listHolder.layer.filters) _listHolder.layer.filters = @[_blur];
	[_listHolder.layer setValue:@(radius) forKeyPath:@"filters.blur.inputRadius"];
}

// MARK: Đóng

- (BOOL)closing {
	return _closing;
}

- (void)close {
	if (_closing) return;
	_closing = YES;
	_settled = NO;
	self.userInteractionEnabled = NO;  // chạm tiếp được xuống dưới ngay, không phải chờ hết chuyển động
	[self computeMenuFrame];
	_time = 0;
	if (UIAccessibilityIsReduceMotionEnabled()) {
		[self finishClosing];
		return;
	}
	if (!_ticker) [self startTicker];
	else _glass.morphing = YES;
}

- (void)closeImmediately {
	if (!self.superview) return;
	_closing = YES;
	[self finishClosing];
}

- (void)finishClosing {
	[_ticker stop];
	_ticker = nil;
	CPTileView *tile = _tile;
	tile.glass.alpha = 1;
	tile.content.alpha = tile.available ? 1.0 : 0.35;
	[self removeFromSuperview];
	void (^closed)(void) = _closed;
	_closed = nil;
	if (closed) closed();
}

- (void)rowTapped:(CPMenuRow *)row {
	if (_closing) return;
	CPTap(UIImpactFeedbackStyleLight);
	CPMenuEntry *entry = row.entry;
	if (entry.action) entry.action();
	if (!entry.keepsOpen) [self close];
}

// Chạm ra ngoài menu thì đóng. Vuốt ra ngoài cũng vậy, và không làm trang bên dưới chuyển đi.
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (!CGRectContainsPoint(_glass.frame, [touches.anyObject locationInView:self])) [self close];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	[self close];
}

- (BOOL)accessibilityPerformEscape {
	[self close];
	return YES;
}

@end
