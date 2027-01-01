#import "CPEditor.h"
#import "CPLayout.h"
#import "CPLibrary.h"
#import "CPNative.h"
#import "CPStage.h"
#import "CPTile.h"

// MARK: - Khung của một ô khi đang sắp xếp

@interface CPChrome : UIView
@property (nonatomic, readonly) UIView *handle;
@end

@implementation CPChrome

- (instancetype)initWithName:(NSString *)name {
	CGFloat u = CPUnit(), r = CP_CELL / 2 * u;
	if (!(self = [super initWithFrame:CGRectMake(0, 0, CP_CELL * u, CP_CELL * u)])) return nil;
	self.userInteractionEnabled = NO;
	self.isAccessibilityElement = YES;
	self.accessibilityLabel = name;
	CGFloat inset = r * (1 - M_SQRT1_2), side = 24 * u;
	UIView *minus = [[UIView alloc] initWithFrame:CGRectMake(inset - side / 2, inset - side / 2, side, side)];
	minus.backgroundColor = [UIColor colorWithWhite:0.93 alpha:1];
	minus.layer.cornerRadius = side / 2;
	minus.layer.shadowOpacity = 0.25;
	minus.layer.shadowRadius = 3;
	minus.layer.shadowOffset = CGSizeMake(0, 1);
	UIImageView *sign = [[UIImageView alloc] initWithImage:CPSymbol(@"minus", 12, UIImageSymbolWeightBold)];
	sign.tintColor = UIColor.blackColor;
	sign.center = CGPointMake(side / 2, side / 2);
	[minus addSubview:sign];
	[self addSubview:minus];

	// Khung góc dưới phải, ôm theo góc bo của ô
	_handle = [[UIView alloc] initWithFrame:CGRectMake(self.bounds.size.width - r, self.bounds.size.height - r, r, r)];
	_handle.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
	CAShapeLayer *arc = [CAShapeLayer layer];
	arc.path = [UIBezierPath bezierPathWithArcCenter:CGPointZero radius:r + 1 startAngle:M_PI * 0.09 endAngle:M_PI * 0.41 clockwise:YES].CGPath;
	arc.fillColor = nil;
	arc.strokeColor = UIColor.whiteColor.CGColor;
	arc.lineWidth = 6 * u;
	arc.lineCap = kCALineCapRound;
	arc.shadowOpacity = 0.25;
	arc.shadowRadius = 3;
	arc.shadowOffset = CGSizeMake(0, 1);
	[_handle.layer addSublayer:arc];
	[self addSubview:_handle];
	return self;
}

@end

// MARK: - Bộ sắp xếp

@implementation CPEditor {
	__weak CPStage *_stage;
	NSMutableDictionary<NSString *, CPChrome *> *_chromes;
	CAShapeLayer *_slots;
	UIButton *_addPill;
	CPLibrary *_library;
	NSString *_dragged;
	BOOL _resizing, _done;
	CPItem *_frozen;
	CPCell _startCell;
	NSArray<NSValue *> *_snapshot, *_sizes;
	CGPoint _grab, _down;
	CPCell _target;
}

- (instancetype)initWithStage:(CPStage *)stage {
	if (!(self = [super initWithFrame:stage.bounds])) return nil;
	_stage = stage;
	self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_chromes = [NSMutableDictionary new];
	_slots = [CAShapeLayer layer];
	_slots.fillColor = [UIColor colorWithWhite:1 alpha:0.05].CGColor;
	_slots.strokeColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
	_slots.lineWidth = 1;
	[self.layer addSublayer:_slots];

	CGFloat u = CPUnit();
	_addPill = [UIButton buttonWithType:UIButtonTypeSystem];
	_addPill.tintColor = UIColor.whiteColor;
	_addPill.titleLabel.font = [UIFont systemFontOfSize:16 * u weight:UIFontWeightSemibold];
	[_addPill setImage:CPSymbol(@"plus.circle.fill", 16, UIImageSymbolWeightSemibold) forState:UIControlStateNormal];
	[_addPill setTitle:@"  Thêm nút" forState:UIControlStateNormal];
	CPGlassView *glass = [[CPGlassView alloc] initWithFrame:CGRectMake(0, 0, 150 * u, 44 * u)];
	glass.radius = 22 * u;
	glass.userInteractionEnabled = NO;
	_addPill.bounds = glass.bounds;
	[_addPill insertSubview:glass atIndex:0];
	[_addPill addTarget:self action:@selector(openLibrary) forControlEvents:UIControlEventTouchUpInside];
	[self addSubview:_addPill];

	UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
	pan.maximumNumberOfTouches = 1;
	pan.delegate = (id)self;
	[self addGestureRecognizer:pan];
	UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
	tap.delegate = (id)self;
	[self addGestureRecognizer:tap];
	return self;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
	if (_library || [touch.view isDescendantOfView:_addPill]) return NO;
	// Chỗ chạm xuống thật: lúc cử chỉ kéo bắt đầu thì ngón tay đã trượt đi một đoạn, có khi lọt vào khung góc
	if ([gesture isKindOfClass:UIPanGestureRecognizer.class]) _down = [touch locationInView:self];
	return YES;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat u = CPUnit();
	_addPill.center = CGPointMake(CGRectGetMidX(self.bounds), self.bounds.size.height - 34 * u);
	_slots.frame = self.bounds;
}

- (CGRect)frameOf:(CPCell)cell {
	CGPoint origin = _stage.gridOrigin;
	return CGRectOffset(CPCellFrame(cell.x, cell.y, cell.w, cell.h), origin.x, origin.y);
}

- (UIViewController *)controllerOf:(NSString *)identifier {
	id map = CPIvar(CPGet(_stage.controller, @"moduleCollectionViewController"), "_moduleViewControllerByIdentifier");
	return [map isKindOfClass:NSDictionary.class] ? map[identifier] : nil;
}

- (NSArray<NSValue *> *)sizesOf:(CPItem *)item {
	return [CPNative sizesFor:item.identifier controller:[self controllerOf:item.identifier] current:CGSizeMake(item.cell.w, item.cell.h)];
}

- (UIView *)bodyOf:(NSString *)identifier {
	return _stage.tiles[identifier] ?: [_stage moduleView:identifier];
}

// MARK: Khung và ô trống

- (void)syncChromes {
	CPLayout *layout = CPLayout.shared;
	for (NSString *identifier in _chromes.allKeys) {
		if ([layout isVisible:identifier]) continue;
		UIView *chrome = _chromes[identifier];
		[_chromes removeObjectForKey:identifier];
		[UIView animateWithDuration:0.18 animations:^{ chrome.alpha = 0; } completion:^(BOOL done) { [chrome removeFromSuperview]; }];
	}
	for (CPItem *item in layout.items) {
		if (![layout isVisible:item.identifier] || ![self bodyOf:item.identifier]) continue;
		CPChrome *chrome = _chromes[item.identifier];
		if (!chrome) {
			chrome = [[CPChrome alloc] initWithName:[CPNative nameOf:item.identifier]];
			chrome.handle.hidden = [self sizesOf:item].count < 2;
			_chromes[item.identifier] = chrome;
			[self insertSubview:chrome belowSubview:_addPill];
			[UIView performWithoutAnimation:^{ chrome.frame = [self frameOf:item.cell]; chrome.alpha = 0; }];
			[UIView animateWithDuration:0.2 animations:^{ chrome.alpha = 1; }];
		}
		if (![_dragged isEqualToString:item.identifier] || _resizing) chrome.frame = [self frameOf:item.cell];
	}
	UIBezierPath *path = [UIBezierPath new];
	for (int y = 0; y < CP_ROWS; y++) {
		for (int x = 0; x < CP_COLS; x++) {
			CPCell cell = {x, y, 1, 1};
			BOOL taken = NO;
			for (CPItem *item in layout.items) taken |= [layout isVisible:item.identifier] && cp_cell_overlap(item.cell, cell);
			if (!taken) [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectInset([self frameOf:cell], 2, 2)]];
		}
	}
	_slots.path = path.CGPath;
}

- (void)relayout {
	[_stage layoutChanged:YES];
	[UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self syncChromes]; } completion:nil];
}

- (void)begin {
	self.alpha = 0;
	[self layoutIfNeeded];
	[self syncChromes];
	[UIView animateWithDuration:0.22 animations:^{ self.alpha = 1; }];
}

- (void)modulesChanged {
	if (_done) return;
	[self relayout];
	[_library reload];
}

- (void)finish {
	if (_done) return;
	_done = YES;
	if (_dragged) [self drop];
	[_library close];
	[CPLayout.shared save];
	self.userInteractionEnabled = NO;
	[UIView animateWithDuration:0.2 animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
	if (_finished) _finished();
}

// MARK: Chạm

- (NSString *)identifierAt:(CGPoint)point margin:(CGFloat)margin {
	for (NSString *identifier in _chromes) if (CGRectContainsPoint(CGRectInset(_chromes[identifier].frame, -margin, -margin), point)) return identifier;
	return nil;
}

- (void)tapped:(UITapGestureRecognizer *)tap {
	CGPoint point = [tap locationInView:self];
	for (NSString *identifier in _chromes.allKeys) {
		CGRect frame = _chromes[identifier].frame;
		CGPoint minus = CGPointMake(frame.origin.x + 9, frame.origin.y + 9);
		if (hypot(point.x - minus.x, point.y - minus.y) > 22) continue;
		CPTap(UIImpactFeedbackStyleLight);
		UIView *body = [self bodyOf:identifier];
		[UIView animateWithDuration:0.16 animations:^{ body.transform = CGAffineTransformMakeScale(0.6, 0.6); } completion:^(BOOL done) {
			body.transform = CGAffineTransformIdentity;
			[CPLayout.shared remove:identifier];
			[CPLayout.shared save];
			[self relayout];
		}];
		return;
	}
	if (![self identifierAt:point margin:4]) [self finish];
}

// MARK: Kéo và đổi cỡ

- (BOOL)owns:(NSString *)identifier { return _dragged && !_resizing && [_dragged isEqualToString:identifier]; }
- (CPItem *)frozenCellFor:(NSString *)identifier { return [self owns:identifier] ? _frozen : nil; }

- (void)panned:(UIPanGestureRecognizer *)pan {
	CGPoint point = [pan locationInView:self];
	switch (pan.state) {
		case UIGestureRecognizerStateBegan: {
			[self grab:_down];
			if (_dragged) [self dragTo:point];
			break;
		}
		case UIGestureRecognizerStateChanged: if (_dragged) [self dragTo:point]; break;
		case UIGestureRecognizerStateEnded:
		case UIGestureRecognizerStateCancelled:
		case UIGestureRecognizerStateFailed: if (_dragged) [self drop]; break;
		default: break;
	}
}

- (void)grab:(CGPoint)start {
	_resizing = NO;
	for (NSString *identifier in _chromes) {
		CPChrome *chrome = _chromes[identifier];
		CGPoint corner = CGPointMake(CGRectGetMaxX(chrome.frame) - 9, CGRectGetMaxY(chrome.frame) - 9);
		if (!chrome.handle.hidden && hypot(start.x - corner.x, start.y - corner.y) < 26) { _resizing = YES; _dragged = identifier; }
	}
	if (!_dragged) _dragged = [self identifierAt:start margin:2];
	CPItem *item = [CPLayout.shared itemFor:_dragged];
	if (!item) { _dragged = nil; return; }
	CPTap(UIImpactFeedbackStyleLight);
	_startCell = _target = item.cell;
	_snapshot = CPLayout.shared.snapshot;
	_sizes = [self sizesOf:item];
	_frozen = [CPItem new];
	_frozen.identifier = _dragged;
	_frozen.cell = item.cell;
	CGRect frame = [self frameOf:item.cell];
	_grab = CGPointMake(start.x - CGRectGetMidX(frame), start.y - CGRectGetMidY(frame));
	if (_resizing) return;
	UIView *body = [self bodyOf:_dragged];
	body.layer.zPosition = 100;
	_chromes[_dragged].layer.zPosition = 100;
}

- (void)dragTo:(CGPoint)point {
	CGFloat pitch = CP_PITCH * CPUnit();
	CGPoint origin = _stage.gridOrigin;
	CPCell wanted = _target;
	if (_resizing) {
		// Cỡ gần nhất với chỗ ngón tay đang đứng
		CGRect frame = [self frameOf:_startCell];
		CGFloat w = (point.x - frame.origin.x) / pitch, h = (point.y - frame.origin.y) / pitch, best = CGFLOAT_MAX;
		for (NSValue *value in _sizes) {
			CGSize size = value.CGSizeValue;
			CGFloat distance = hypot(size.width - 0.1 - w, size.height - 0.1 - h);
			if (distance >= best) continue;
			best = distance;
			wanted = (CPCell){MIN(_startCell.x, CP_COLS - (int)size.width), MIN(_startCell.y, CP_ROWS - (int)size.height), (int)size.width, (int)size.height};
		}
	} else {
		CGPoint center = CGPointMake(point.x - _grab.x, point.y - _grab.y);
		CGRect rest = [self frameOf:_startCell];
		UIView *body = [self bodyOf:_dragged];
		CGAffineTransform lift = CGAffineTransformMakeScale(1.05, 1.05);
		if (_stage.tiles[_dragged]) {
			body.center = center;
			body.transform = lift;
		} else {
			body.transform = CGAffineTransformConcat(lift, CGAffineTransformMakeTranslation(center.x - CGRectGetMidX(rest), center.y - CGRectGetMidY(rest)));
		}
		_chromes[_dragged].center = center;
		wanted.x = (int)CPClamp(lround((center.x - rest.size.width / 2 - origin.x) / pitch), 0, CP_COLS - _startCell.w);
		wanted.y = (int)CPClamp(lround((center.y - rest.size.height / 2 - origin.y) / pitch), 0, CP_ROWS - _startCell.h);
	}
	if (memcmp(&wanted, &_target, sizeof wanted) == 0) return;
	// Luôn tính lại từ bố cục lúc bắt đầu kéo, để các ô bị dời trở về chỗ cũ khi ngón tay đi qua
	NSArray *before = CPLayout.shared.snapshot;
	[CPLayout.shared restore:_snapshot];
	if (![CPLayout.shared place:_dragged at:wanted]) { [CPLayout.shared restore:before]; return; }
	_target = wanted;
	UISelectionFeedbackGenerator *feedback = [UISelectionFeedbackGenerator new];
	[feedback selectionChanged];
	[self relayout];
}

- (void)drop {
	NSString *identifier = _dragged;
	UIView *body = [self bodyOf:identifier];
	if (!_resizing && !_stage.tiles[identifier]) {
		// Đổi phép dời thành vị trí thật trước, để lúc iOS đặt khung mới thì ô trượt từ chỗ ngón tay
		CGPoint offset = CGPointMake(body.transform.tx, body.transform.ty);
		[UIView performWithoutAnimation:^{
			body.transform = CGAffineTransformMakeScale(1.05, 1.05);
			body.center = CGPointMake(body.center.x + offset.x, body.center.y + offset.y);
		}];
	}
	_dragged = nil;
	_frozen = nil;
	_resizing = NO;
	[UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
		body.transform = CGAffineTransformIdentity;
		[self syncChromes];
	} completion:^(BOOL done) {
		body.layer.zPosition = 0;
		self->_chromes[identifier].layer.zPosition = 0;
	}];
	[_stage layoutChanged:YES];
	[CPLayout.shared save];
}

// MARK: Thư viện

- (void)openLibrary {
	if (_library || _dragged) return;
	CPTap(UIImpactFeedbackStyleLight);
	_library = [[CPLibrary alloc] initWithFrame:self.bounds];
	__weak CPEditor *weakSelf = self;
	_library.picked = ^BOOL(NSString *identifier) { return [weakSelf add:identifier]; };
	_library.closed = ^{
		CPEditor *self = weakSelf;
		if (!self) return;
		self->_library = nil;
		[UIView animateWithDuration:0.2 animations:^{ self->_addPill.alpha = 1; }];
	};
	[UIView animateWithDuration:0.2 animations:^{ self->_addPill.alpha = 0; }];
	[self addSubview:_library];
	[_library open];
}

- (BOOL)add:(NSString *)identifier {
	static NSDictionary<NSString *, NSValue *> *usual;  // cỡ lúc mới thêm
	if (!usual) usual = @{CPItemMedia: [NSValue valueWithCGSize:CGSizeMake(4, 1)], CPItemConnect: [NSValue valueWithCGSize:CGSizeMake(2, 2)],
		@"com.apple.FocusUIModule": [NSValue valueWithCGSize:CGSizeMake(2, 1)], @"com.apple.control-center.DisplayModule": [NSValue valueWithCGSize:CGSizeMake(1, 2)],
		@"com.apple.mediaremote.controlcenter.audio": [NSValue valueWithCGSize:CGSizeMake(1, 2)]};
	CGSize size = usual[identifier] ? usual[identifier].CGSizeValue : CGSizeMake(1, 1);
	if (![CPLayout isCustom:identifier] && !usual[identifier]) {
		UIViewController *controller = CPGet(_stage.controller, @"moduleCollectionViewController");
		typedef struct { NSUInteger w, h; } LayoutSize;
		SEL sel = @selector(layoutSizeForModuleIdentifier:forOrientation:);
		if ([_stage moduleView:identifier] && [controller respondsToSelector:sel]) {
			LayoutSize native = ((LayoutSize (*)(id, SEL, id, long long))objc_msgSend)(controller, sel, identifier, UIInterfaceOrientationPortrait);
			if (native.w > 0 && native.w <= CP_COLS && native.h > 0 && native.h <= 4) size = CGSizeMake(native.w, native.h);
		}
	}
	if (![CPLayout.shared add:identifier width:(int)size.width height:(int)size.height]) {
		[[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
		return NO;
	}
	CPTap(UIImpactFeedbackStyleMedium);
	if (![CPLayout isCustom:identifier]) [CPNative enable:identifier];
	[CPLayout.shared save];
	[self relayout];
	return YES;
}

@end
