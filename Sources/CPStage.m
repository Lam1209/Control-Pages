#import "CPStage.h"
#import "CPConnect.h"
#import "CPEditor.h"
#import "CPLayout.h"
#import "CPMedia.h"
#import "CPNative.h"
#import "CPNowPlaying.h"

// Số đo chuyển trang, lấy từ video iPhone X
static const CGFloat kPageTravel = 374;     // trang mới trượt từ dưới lên
static const CGFloat kPageLeave = 230;      // trang cũ trôi lên
static const CGFloat kSquashX = 0.09, kSquashY = 0.086;
static const CGFloat kPageFrequency = 10.7, kPageDamping = 0.68;

typedef NS_ENUM(NSInteger, CPPageKind) { CPPageFavorites, CPPageNowPlaying, CPPageConnectivity };

static const void *kStageKey = &kStageKey;

@interface CPPassView : UIView
@end
@implementation CPPassView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
	UIView *view = [super hitTest:point withEvent:event];
	return view == self ? nil : view;
}
@end

@interface CPStage () <UIGestureRecognizerDelegate>
@end

@implementation CPStage {
	NSArray<NSNumber *> *_kinds;
	NSArray<UIView *> *_pages;
	CPNowPlayingCard *_card;
	CPConnectPage *_connectPage;
	UIView *_header, *_index, *_menuLayer, *_panel;
	CPConnectPage *_panelPage;
	NSArray<UIImageView *> *_marks;
	UIButton *_addButton, *_powerButton;
	UIPanGestureRecognizer *_pan;
	UILongPressGestureRecognizer *_hold;
	NSMutableDictionary<NSString *, CPTileView *> *_tiles;
	CPTicker *_ticker;
	CPSpring _position, _stretch, _shown, _panelSpring;
	CGFloat _dragStart;
	BOOL _dragging, _open, _panelOpen;
	NSString *_expanded, *_solo;
	NSSet<NSString *> *_synced;  // các mô-đun đã xếp vào bố cục
	CPEditor *_editor;
}

+ (instancetype)stageForController:(UIViewController *)overlay create:(BOOL)create {
	CPStage *stage = objc_getAssociatedObject(overlay, kStageKey);
	if (!stage && create && overlay.isViewLoaded) {
		stage = [[CPStage alloc] initWithController:overlay];
		objc_setAssociatedObject(overlay, kStageKey, stage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	}
	return stage;
}

- (instancetype)initWithController:(UIViewController *)overlay {
	if (!(self = [super initWithFrame:overlay.view.bounds])) return nil;
	_controller = overlay;
	self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	self.layer.allowsGroupOpacity = NO;
	self.alpha = 0;
	_tiles = [NSMutableDictionary new];
	_shown = (CPSpring){0, 0, 0};
	_position = (CPSpring){0, 0, 0};

	NSMutableArray *kinds = [NSMutableArray arrayWithObject:@(CPPageFavorites)];
	if (CPPrefs.nowPlaying) [kinds addObject:@(CPPageNowPlaying)];
	if (CPPrefs.connectivity) [kinds addObject:@(CPPageConnectivity)];
	_kinds = kinds;
	_menuLayer = [self layer:CPPassView.class];

	NSMutableArray *pages = [NSMutableArray new];
	for (NSNumber *kind in kinds) {
		UIView *page = [self layer:CPPassView.class];
		[self insertSubview:page belowSubview:_menuLayer];
		[pages addObject:page];
		switch ((CPPageKind)kind.integerValue) {
			case CPPageFavorites: _favorites = page; break;
			case CPPageNowPlaying: [self buildNowPlaying:page]; break;
			case CPPageConnectivity:
				_connectPage = [CPConnectPage new];
				_connectPage.menuHost = _menuLayer;
				[page addSubview:_connectPage];
				break;
		}
	}
	_pages = pages;
	[self buildHeader];

	// Đặt trên cả đầu trang của iOS để nút + và nút nguồn nhận được chạm; chỗ khác vẫn cho chạm xuyên xuống
	UIView *top = CPIvar(overlay, "_headerPocketView");
	if (top.superview == overlay.view) [overlay.view insertSubview:self aboveSubview:top];
	else [overlay.view addSubview:self];

	_pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
	_pan.maximumNumberOfTouches = 1;
	_pan.delegate = self;
	[overlay.view addGestureRecognizer:_pan];
	_hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(heldEmpty:)];
	_hold.minimumPressDuration = 0.45;
	_hold.delegate = self;
	[overlay.view addGestureRecognizer:_hold];
	CPLog(@"Dựng xong %lu trang, màn hình %.0fx%.0f, nền %@", (unsigned long)_pages.count, self.bounds.size.width, self.bounds.size.height, [CPGlassView kind]);
	return self;
}

- (UIView *)layer:(Class)cls {
	UIView *view = [[cls alloc] initWithFrame:self.bounds];
	view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	view.layer.allowsGroupOpacity = NO;
	[self addSubview:view];
	return view;
}

- (void)buildNowPlaying:(UIView *)page {
	_card = [CPNowPlayingCard new];
	__weak CPStage *weakSelf = self;
	_card.routeTapped = ^{ [weakSelf openRoutes]; };
	[page addSubview:_card];
}

- (UIButton *)headerButton:(NSString *)symbol size:(CGFloat)size label:(NSString *)label action:(SEL)action {
	UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
	button.tintColor = UIColor.whiteColor;
	button.bounds = CGRectMake(0, 0, 48, 44);
	button.accessibilityLabel = label;
	[button setImage:CPSymbol(symbol, size, UIImageSymbolWeightSemibold) forState:UIControlStateNormal];
	[button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
	[_header addSubview:button];
	return button;
}

- (void)buildHeader {
	_header = [self layer:CPPassView.class];
	_addButton = [self headerButton:@"plus" size:15 label:@"Sắp xếp nút" action:@selector(addTapped)];
	_powerButton = [self headerButton:@"power" size:17 label:@"Tắt nguồn" action:@selector(powerTapped)];

	_index = [self layer:CPPassView.class];
	_index.hidden = _kinds.count < 2;
	NSMutableArray *marks = [NSMutableArray new];
	NSArray *symbols = @[@"heart.fill", @"music.note", @"antenna.radiowaves.left.and.right"];
	NSArray *labels = @[@"Yêu thích", @"Đang phát", @"Kết nối"];
	for (NSNumber *kind in _kinds) {
		UIImageView *mark = [[UIImageView alloc] initWithImage:CPSymbol(symbols[kind.integerValue], 15, UIImageSymbolWeightSemibold)];
		mark.contentMode = UIViewContentModeCenter;
		mark.bounds = CGRectMake(0, 0, 36, 52);
		mark.userInteractionEnabled = YES;
		mark.isAccessibilityElement = YES;
		mark.accessibilityTraits = UIAccessibilityTraitButton;
		mark.accessibilityLabel = labels[kind.integerValue];
		[mark addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(markTapped:)]];
		[_index addSubview:mark];
		[marks addObject:mark];
	}
	_marks = marks;
}

// MARK: Bố trí

- (BOOL)active {
	return CPPrefs.enabled && self.bounds.size.height > self.bounds.size.width && !self.hidden;
}

- (NSInteger)page { return lround(_position.target); }
- (BOOL)editing { return _editor != nil; }
- (NSDictionary *)tiles { return _tiles; }

- (CGPoint)gridOrigin {
	CGFloat u = CPUnit();
	return CGPointMake((self.bounds.size.width - CPCellFrame(0, 0, CP_COLS, 1).size.width) / 2, CP_TOP * u);
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat u = CPUnit();
	CGRect bounds = self.bounds;
	for (UIView *page in _pages) {
		page.bounds = bounds;
		page.center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
	}
	_addButton.center = CGPointMake(53 * u, 38 * u);
	_powerButton.center = CGPointMake(322 * u, 38 * u);
	[_marks enumerateObjectsUsingBlock:^(UIImageView *mark, NSUInteger i, BOOL *stop) {
		mark.center = CGPointMake(bounds.size.width - 19 * u, (351 + 55 * (CGFloat)i) * u);
	}];
	CGPoint origin = self.gridOrigin;
	if (_card) {
		CGSize size = CPNowPlayingCard.preferredSize;
		_card.bounds = (CGRect){CGPointZero, size};
		_card.center = CGPointMake(CGRectGetMidX(bounds), origin.y + size.height / 2);
	}
	_connectPage.frame = CGRectMake(origin.x, origin.y, bounds.size.width - 2 * origin.x, CPConnectPage.preferredHeight);
	[self layoutTiles];
	[self apply];
}

- (void)layoutTiles {
	CGPoint origin = self.gridOrigin;
	CPLayout *layout = CPLayout.shared;
	for (NSString *identifier in _tiles) {
		CPItem *item = [layout itemFor:identifier];
		if (!item || [_editor owns:identifier]) continue;
		CGRect frame = CGRectOffset(CPCellFrame(item.cell.x, item.cell.y, item.cell.w, item.cell.h), origin.x, origin.y);
		CPTileView *tile = _tiles[identifier];
		tile.bounds = (CGRect){CGPointZero, frame.size};
		tile.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
	}
}

- (CPTileView *)makeTile:(NSString *)identifier {
	__weak CPStage *weakSelf = self;
	if ([identifier isEqualToString:CPItemConnect]) {
		CPConnectTile *tile = [CPConnectTile new];
		tile.menuHost = _menuLayer;
		tile.bodyTapped = ^(CPTileView *view) { [weakSelf openPanel]; };
		tile.held = tile.bodyTapped;
		return tile;
	}
	if ([identifier isEqualToString:CPItemMedia]) {
		CPNowPlayingTile *tile = [CPNowPlayingTile new];
		tile.routeTapped = ^{ [weakSelf expandModule:CPNativeMedia]; };
		tile.bodyTapped = ^(CPTileView *view) { [weakSelf expandModule:CPNativeMedia]; };
		tile.held = tile.bodyTapped;
		return tile;
	}
	NSInteger radio = [CPLayout radioFor:identifier];
	if (radio < 0) return nil;
	CPRadioTile *tile = [[CPRadioTile alloc] initWithRadio:radio];
	tile.menuHost = _menuLayer;
	return tile;
}

// Dựng đủ ô tự vẽ theo bố cục hiện tại, bỏ ô thừa
- (void)syncTiles {
	CPLayout *layout = CPLayout.shared;
	for (NSString *identifier in _tiles.allKeys) {
		if ([layout itemFor:identifier]) continue;
		[_tiles[identifier] removeFromSuperview];
		[_tiles removeObjectForKey:identifier];
	}
	for (CPItem *item in layout.items) {
		if (![CPLayout isCustom:item.identifier] || _tiles[item.identifier]) continue;
		CPTileView *tile = [self makeTile:item.identifier];
		if (!tile) continue;
		_tiles[item.identifier] = tile;
		[_favorites addSubview:tile];
	}
}

- (void)layoutChanged:(BOOL)animated {
	[self syncTiles];
	UIView *collection = self.collection;
	void (^changes)(void) = ^{
		[self layoutTiles];
		[collection setNeedsLayout];
		[collection layoutIfNeeded];
		[self modulesDidLayout];
	};
	if (!animated) { [UIView performWithoutAnimation:changes]; return; }
	[UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:changes completion:nil];
}

// MARK: Ô gốc của iOS

- (UIViewController *)collectionController { return CPGet(_controller, @"moduleCollectionViewController"); }
- (UIView *)collection { return CPGet(self.collectionController, @"moduleCollectionView"); }

- (NSDictionary *)containers {
	id map = CPIvar(self.collectionController, "_moduleContainerViewByIdentifier");
	return [map isKindOfClass:NSDictionary.class] ? map : nil;
}

- (UIView *)moduleView:(NSString *)identifier {
	UIView *view = self.containers[identifier];
	return [view isKindOfClass:UIView.class] ? view : nil;
}

- (NSArray<NSString *> *)moduleIdentifiers {
	return [self.containers.allKeys sortedArrayUsingSelector:@selector(compare:)] ?: @[];
}

- (NSString *)nativeFor:(NSString *)identifier {
	return [identifier isEqualToString:CPItemConnect] ? CPNativeConnect : [identifier isEqualToString:CPItemMedia] ? CPNativeMedia : identifier;
}

- (BOOL)frame:(CGRect *)frame forModule:(NSString *)identifier inCollection:(UIView *)collection {
	if (!self.active || !identifier) return NO;
	CPLayout *layout = CPLayout.shared;
	CPItem *item = [layout itemFor:identifier];
	if ([identifier isEqualToString:CPNativeMedia]) item = [layout itemFor:CPItemMedia];
	if ([identifier isEqualToString:CPNativeConnect]) item = [layout itemFor:CPItemConnect];
	if ([_editor frozenCellFor:identifier]) item = [_editor frozenCellFor:identifier];
	CPCell cell = item ? item.cell : (CPCell){0, 0, 4, 1};  // ô đã gỡ: ẩn, nhưng vẫn cần khung hợp lệ
	CGPoint origin = [self collectionOriginFor:collection];
	*frame = CGRectOffset(CPCellFrame(cell.x, cell.y, cell.w, cell.h), origin.x, origin.y);
	return YES;
}

// Góc lưới đổi sang toạ độ của lớp chứa nút gốc, tính bằng khung chứ không qua phép đổi của UIKit,
// vì lúc chuyển trang lớp này đang bị kéo giãn.
- (CGPoint)collectionOriginFor:(UIView *)collection {
	CGPoint origin = self.gridOrigin;
	for (UIView *view = collection; view && view != _controller.view; view = view.superview) {
		origin.x -= view.center.x - view.bounds.size.width * view.layer.anchorPoint.x;
		origin.y -= view.center.y - view.bounds.size.height * view.layer.anchorPoint.y;
		if (view.superview && view.superview != _controller.view) {
			origin.x += view.superview.bounds.origin.x;
			origin.y += view.superview.bounds.origin.y;
		}
	}
	return CGPointMake(origin.x + collection.bounds.origin.x, origin.y + collection.bounds.origin.y);
}

// Ẩn ô gốc đã có bản thay thế hoặc đã bị gỡ khỏi trang. Chỉ ẩn, không tắt: mô-đun vẫn chạy.
- (void)modulesDidLayout {
	NSDictionary<NSString *, UIView *> *containers = self.containers;
	CPLayout *layout = CPLayout.shared;
	// iOS nạp mô-đun sau khi đã mở, hoặc thêm bớt giữa chừng: xếp lại ở lượt sau
	if (_open && containers.count > 0 && ![[NSSet setWithArray:containers.allKeys] isEqualToSet:_synced]) {
		__weak CPStage *weakSelf = self;
		dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf modulesChanged]; });
	}
	for (NSString *identifier in containers) {
		UIView *view = containers[identifier];
		if (![view isKindOfClass:UIView.class]) continue;
		BOOL replaced = [identifier isEqualToString:CPNativeMedia] || [identifier isEqualToString:CPNativeConnect];
		BOOL hidden = self.active && (replaced || ![layout itemFor:identifier]);
		if ([identifier isEqualToString:_expanded]) hidden = NO;
		else if (_solo) hidden = YES;
		if (view.hidden != hidden) view.hidden = hidden;
		CPItem *item = self.active && !hidden && ![identifier isEqualToString:_expanded] ? [layout itemFor:identifier] : nil;
		[CPNative decorate:view controller:[self moduleController:identifier] identifier:identifier width:item ? item.cell.w : 1 height:item ? item.cell.h : 1];
	}
}

- (void)modulesChanged {
	if (!_open) return;
	[self syncModules];
	[self layoutChanged:NO];
	[_editor modulesChanged];
}

- (void)syncModules {
	NSArray *loaded = self.containers.allKeys;
	_synced = loaded ? [NSSet setWithArray:loaded] : nil;
	if (loaded.count == 0) return;
	UIViewController *controller = self.collectionController;
	NSMutableDictionary *sizes = [NSMutableDictionary new];
	typedef struct { NSUInteger w, h; } LayoutSize;
	SEL sel = @selector(layoutSizeForModuleIdentifier:forOrientation:);
	for (NSString *identifier in self.containers) {
		LayoutSize size = {1, 1};
		if ([controller respondsToSelector:sel]) size = ((LayoutSize (*)(id, SEL, id, long long))objc_msgSend)(controller, sel, identifier, UIInterfaceOrientationPortrait);
		sizes[identifier] = [NSValue valueWithCGSize:CGSizeMake(size.w, size.h)];
	}
	id provider = CPGet(CPClass(@"CCSModuleSettingsProvider"), @"sharedProvider");
	NSMutableOrderedSet *order = [NSMutableOrderedSet new];
	for (NSString *key in @[@"orderedFixedModuleIdentifiers", @"orderedUserEnabledFixedModuleIdentifiers", @"orderedUserEnabledModuleIdentifiers"]) {
		NSArray *list = CPGet(provider, key);
		if ([list isKindOfClass:NSArray.class]) [order addObjectsFromArray:list];
	}
	[order addObjectsFromArray:self.moduleIdentifiers];
	[CPLayout.shared syncModules:sizes order:order.array];
}

- (void)expandModule:(NSString *)identifier {
	UIViewController *controller = self.collectionController;
	if (![self moduleView:identifier]) { CPLog(@"Không có mô-đun %@ để mở", identifier); return; }
	CPCallObject(controller, @"expandModuleWithIdentifier:", identifier);
}

// Chọn loa từ trang Đang phát: mượn mô-đun Đang phát gốc, tạm đưa nó lên trước
- (void)openRoutes {
	if (![self moduleView:CPNativeMedia]) return;
	_solo = CPNativeMedia;
	[self modulesDidLayout];
	[self apply];
	[self expandModule:CPNativeMedia];
}

- (NSString *)identifierOfModule:(id)module {
	NSString *identifier = CPGet(module, @"moduleIdentifier");
	if ([identifier isKindOfClass:NSString.class]) return identifier;
	NSDictionary *map = CPIvar(self.collectionController, "_moduleViewControllerByIdentifier");
	if ([map isKindOfClass:NSDictionary.class]) for (NSString *key in map) {
		if (map[key] == module || CPGet(map[key], @"contentModule") == module || CPGet(map[key], @"contentViewController") == module) return key;
	}
	return nil;
}

- (void)willExpand:(NSString *)identifier {
	if (!self.active) return;
	_expanded = identifier ?: _solo ?: @"?";
	identifier = _expanded;
	[self modulesDidLayout];
	[self moduleView:identifier].hidden = NO;
	self.userInteractionEnabled = NO;
	[UIView animateWithDuration:0.25 animations:^{ [self setStageAlpha:0]; }];
}

- (void)willCollapse:(NSString *)identifier {
	if (!_expanded) return;
	[UIView animateWithDuration:0.3 delay:0.05 options:0 animations:^{ [self setStageAlpha:1]; } completion:nil];
	// Phòng khi iOS không báo lúc thu xong: kiểm tra lại để các trang không bị khóa chạm
	NSString *name = _expanded;
	__weak CPStage *weakSelf = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		CPStage *self = weakSelf;
		if (!self || ![self->_expanded isEqualToString:name]) return;
		SEL sel = @selector(isModuleExpandedForIdentifier:);
		UIViewController *controller = self.collectionController;
		if ([controller respondsToSelector:sel] && ((BOOL (*)(id, SEL, id))objc_msgSend)(controller, sel, name)) return;
		CPLog(@"iOS không báo đã thu %@, tự mở khóa các trang", name);
		[self didCollapse:name];
	});
}

- (void)didCollapse:(NSString *)identifier {
	if (!_expanded) return;
	_expanded = _solo = nil;
	self.userInteractionEnabled = YES;
	[self setStageAlpha:1];
	[self modulesDidLayout];
	[self apply];
}

- (void)setStageAlpha:(CGFloat)alpha {
	for (UIView *view in @[_header, _index]) view.alpha = alpha;
	for (UIView *view in _favorites.subviews) view.alpha = alpha;
	if (_solo) _pages[self.page].alpha = alpha;
}

// MARK: Mở và đóng

- (void)opened {
	if (_open) return;
	_open = YES;
	_expanded = _solo = nil;
	_dragging = NO;
	self.userInteractionEnabled = YES;
	[self syncModules];
	UIViewController *connect = CPGet([self moduleController:CPNativeConnect], @"contentViewController");
	[CPConnect.shared startWithModule:connect host:_controller];
	[CPMedia.shared start];
	[self setPanelValue:0];
	_panelOpen = NO;
	_position = (CPSpring){0, 0, 0};
	_stretch = (CPSpring){0, 0, 0};
	[self setStageAlpha:1];
	[self layoutChanged:NO];
	[self setNeedsLayout];
	[self layoutIfNeeded];
	[self apply];
	CPLog(@"Mở: %lu mô-đun gốc, %lu ô trên trang", (unsigned long)self.containers.count, (unsigned long)CPLayout.shared.items.count);
}

- (UIViewController *)moduleController:(NSString *)identifier {
	id map = CPIvar(self.collectionController, "_moduleViewControllerByIdentifier");
	return [map isKindOfClass:NSDictionary.class] ? map[identifier] : nil;
}

- (void)closed {
	if (!_open) return;
	_open = NO;
	[_editor finish];
	_editor = nil;
	[CPConnect.shared stop];
	[CPMedia.shared stop];
	_card.active = NO;
	[_ticker stop];
	_ticker = nil;
	_expanded = _solo = nil;
	_shown = (CPSpring){0, 0, 0};
	_position = (CPSpring){0, 0, 0};
	_stretch = (CPSpring){0, 0, 0};
	[self setPanelValue:0];
	_panelOpen = NO;
	[self apply];
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
	_shown.target = CPClamp(progress, 0, 1);
	if (!animated) { _shown.value = _shown.target; _shown.velocity = 0; }
	if (progress <= 0 && _open) [CPConnect.shared closeMenu];
	[self wake];
}

// MARK: Chuyển động

- (void)wake {
	if (_ticker.running) return;
	__weak CPStage *weakSelf = self;
	_ticker = [CPTicker run:^BOOL(CFTimeInterval dt) { return [weakSelf step:dt]; }];
}

- (BOOL)step:(CFTimeInterval)dt {
	CPSpringStep(&_shown, 20, 1, dt);
	if (!_dragging) CPSpringStep(&_position, kPageFrequency, kPageDamping, dt);
	_stretch.target = _dragging ? MIN(1, fabs(_position.value - _dragStart)) : MIN(1, fabs(_position.value - _position.target));
	CPSpringStep(&_stretch, 12, 1, dt);
	CPSpringStep(&_panelSpring, 16, 0.86, dt);
	[self apply];
	BOOL settled = !_dragging && CPSpringSettled(&_position, 0.0005) && CPSpringSettled(&_stretch, 0.001) && CPSpringSettled(&_shown, 0.002) && CPSpringSettled(&_panelSpring, 0.001);
	if (!settled) return YES;
	_position.value = _position.target;
	_stretch.value = 0;
	_shown.value = _shown.target;
	_panelSpring.value = _panelSpring.target;
	if (_panelSpring.target == 0) [self dropPanel];
	[self apply];
	return NO;
}

// Một trang cách vị trí giữa r trang: r > 0 là còn ở dưới, r < 0 là đã trôi lên trên
- (void)pose:(CGFloat)r transform:(CGAffineTransform *)transform alpha:(CGFloat *)alpha {
	CGFloat q = _stretch.value, u = CPUnit();
	CGFloat y = (r > 0 ? kPageTravel : kPageLeave) * r * u;
	*transform = CGAffineTransformMake(1 - kSquashX * q, 0, 0, 1 + kSquashY * q, 0, y);
	*alpha = r > 0 ? 1 - CPRamp(r, 0.35, 0.95) : 1 - CPRamp(-r, 0.08, 0.45);
}

- (void)apply {
	UIScrollView *scroll = CPIvar(_controller, "_scrollView");
	UIView *container = CPIvar(_controller, "_containerView"), *native = CPIvar(_controller, "_headerPocketView");
	if (!self.active) {
		self.alpha = 0;
		scroll.layer.sublayerTransform = CATransform3DIdentity;
		container.alpha = 1;
		container.userInteractionEnabled = YES;
		native.alpha = 1;
		native.layer.sublayerTransform = CATransform3DIdentity;
		return;
	}
	CGFloat shown = CPClamp(_shown.value, 0, 1), panel = CPClamp(_panelSpring.value, 0, 1);
	CGFloat grow = CPMix(0.9, 1, _shown.value);
	self.alpha = shown;
	self.hidden = NO;

	[CATransaction begin];
	[CATransaction setDisableActions:YES];
	for (NSUInteger i = 0; i < _pages.count; i++) {
		CGAffineTransform transform;
		CGFloat alpha;
		[self pose:i - _position.value transform:&transform alpha:&alpha];
		alpha *= 1 - CPRamp(panel, 0, 0.6);
		CGFloat back = 1 - 0.06 * panel;  // trang lùi nhẹ ra sau khi bảng Kết nối mở ra
		transform = CGAffineTransformConcat(transform, CGAffineTransformMakeScale(back, back));
		if (i == 0) {
			// Ô gốc và ô tự vẽ đi cùng nhau. Dùng sublayerTransform của lớp cuộn để không đụng tới khung mà iOS đang quản lý.
			BOOL visible = alpha > 0.005 || _solo;
			CATransform3D moved = _solo ? CATransform3DIdentity : CATransform3DMakeAffineTransform(transform);
			if (!CATransform3DEqualToTransform(scroll.layer.sublayerTransform, moved)) scroll.layer.sublayerTransform = moved;
			container.layer.allowsGroupOpacity = NO;
			container.alpha = _solo ? 1 : alpha;
			container.userInteractionEnabled = visible && self.page == 0 && !_dragging && !_panelOpen && !_editor ? YES : (_solo != nil);
		}
		UIView *page = _pages[i];
		page.hidden = alpha <= 0.005;
		if (!_expanded || !_solo) page.alpha = alpha;
		page.transform = CGAffineTransformScale(transform, grow, grow);
		page.userInteractionEnabled = (NSInteger)i == self.page && !_dragging && !_panelOpen && !_editor;
	}
	[_marks enumerateObjectsUsingBlock:^(UIImageView *mark, NSUInteger i, BOOL *stop) {
		CGFloat near = CPClamp(1 - fabs((CGFloat)i - self->_position.value), 0, 1);
		mark.tintColor = [UIColor colorWithWhite:near alpha:CPMix(0.55, 1, near)];
	}];
	// iOS đặt dòng trạng thái ở y=91,7; video mẫu ở y=89
	native.layer.sublayerTransform = CATransform3DMakeTranslation(0, -2.7 * CPUnit(), 0);
	if (!_expanded) {
		_header.alpha = _index.alpha = (1 - panel) * (_editor ? 0 : 1);
		native.alpha = 1 - panel;
	}
	_header.userInteractionEnabled = _index.userInteractionEnabled = !_panelOpen && !_editor;
	[self posePanel:panel];
	_card.active = _open && _card && _kinds[self.page].integerValue == CPPageNowPlaying && !_solo;
	[CATransaction commit];
}

- (void)goToPage:(NSInteger)page animated:(BOOL)animated {
	_position.target = CPClamp(page, 0, _pages.count - 1);
	if (!animated) { _position.value = _position.target; _position.velocity = 0; }
	[CPConnect.shared closeMenu];
	[self wake];
}

// MARK: Cử chỉ

- (BOOL)view:(UIView *)view isInside:(NSArray<NSString *> *)names {
	for (UIView *v = view; v && v != _controller.view; v = v.superview) {
		for (NSString *name in names) if ([v isKindOfClass:CPClass(name)]) return YES;
	}
	return NO;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
	if (gesture.view == _panel) return _panelOpen && !CPConnect.shared.menuOpen && ![self view:touch.view isInside:@[@"CPTileView"]];
	if (!self.active || !_open || _expanded || _editor || _panelOpen || CPConnect.shared.menuOpen || _shown.value < 0.5) return NO;
	if (gesture == _pan) return _pages.count > 1 && ![self view:touch.view isInside:@[@"CPBarSlider", @"CCUIBaseSliderView", @"UISlider"]];
	if (gesture == _hold) {
		CGFloat y = [touch locationInView:self].y;
		return self.page == 0 && y > 100 * CPUnit() && ![self view:touch.view isInside:@[@"CPTileView", @"CCUIContentModuleContainerView", @"UIControl", @"UIImageView"]];
	}
	return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
	if (gesture != _pan) return YES;
	CGPoint v = [_pan velocityInView:self];
	return fabs(v.y) > fabs(v.x) * 1.2;
}

// Khi các trang đang chạy thì vuốt dọc là để chuyển trang, nên tắt các cử chỉ vuốt để đóng của iOS.
// Vẫn đóng được như thường: chạm chỗ trống hoặc vuốt từ mép dưới.
- (BOOL)blocksNativeGesture:(UIGestureRecognizer *)gesture {
	if (!self.active || _expanded) return NO;
	if ([gesture isKindOfClass:UITapGestureRecognizer.class]) return _editor || _panelOpen || CPConnect.shared.menuOpen;
	for (NSString *name in @[@"_collectionViewDismissalFlickGesture", @"_collectionViewDismissalPanGesture", @"_collectionViewScrollPanGesture", @"_headerPocketViewDismissalPanGesture"]) {
		if (gesture == CPIvar(_controller, name.UTF8String)) return _pages.count > 1 || _editor;
	}
	return NO;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
	CGFloat travel = kPageTravel * CPUnit(), last = _pages.count - 1;
	switch (pan.state) {
		case UIGestureRecognizerStateBegan:
			_dragging = YES;
			_dragStart = _position.value;
			[pan setTranslation:CGPointZero inView:self];
			[self wake];
			break;
		case UIGestureRecognizerStateChanged: {
			CGFloat value = _dragStart - [pan translationInView:self].y / travel;
			// Kéo quá trang đầu hoặc trang cuối thì nặng dần
			if (value < 0) value = -0.35 * (1 - 1 / (1 - value * 1.1));
			if (value > last) value = last + 0.35 * (1 - 1 / (1 + (value - last) * 1.1));
			_position.value = value;
			_position.velocity = 0;
			[self wake];
			break;
		}
		case UIGestureRecognizerStateEnded:
		case UIGestureRecognizerStateCancelled:
		case UIGestureRecognizerStateFailed: {
			if (!_dragging) break;
			_dragging = NO;
			CGFloat velocity = pan.state == UIGestureRecognizerStateEnded ? -[pan velocityInView:self].y / travel : 0;
			CGFloat start = lround(_dragStart), goal = round(_position.value + velocity * 0.22);
			goal = CPClamp(CPClamp(goal, start - 1, start + 1), 0, last);
			_position.target = goal;
			_position.velocity = CPClamp(velocity, -9, 9);
			if (goal != start) CPTap(UIImpactFeedbackStyleSoft);
			[self wake];
			break;
		}
		default: break;
	}
}

- (void)markTapped:(UITapGestureRecognizer *)tap {
	NSUInteger i = [_marks indexOfObject:(UIImageView *)tap.view];
	if (i != NSNotFound) [self goToPage:i animated:YES];
}

- (void)heldEmpty:(UILongPressGestureRecognizer *)hold {
	if (hold.state == UIGestureRecognizerStateBegan) [self beginEditing];
}

// MARK: Nút + và nút nguồn

- (void)addTapped {
	if (self.page != 0) [self goToPage:0 animated:YES];
	[self beginEditing];
}

- (void)beginEditing {
	if (_editor || !_open || _expanded || _panelOpen) return;
	CPTap(UIImpactFeedbackStyleMedium);
	_editor = [[CPEditor alloc] initWithStage:self];
	__weak CPStage *weakSelf = self;
	_editor.finished = ^{
		CPStage *self = weakSelf;
		if (!self) return;
		self->_editor = nil;
		[self layoutChanged:NO];
		[UIView animateWithDuration:0.2 animations:^{ [self apply]; }];
	};
	[self insertSubview:_editor belowSubview:_menuLayer];
	[_editor begin];
	[UIView animateWithDuration:0.2 animations:^{ [self apply]; }];
}

- (void)powerTapped {
	CPTap(UIImpactFeedbackStyleMedium);
	id workspace = CPGet(CPClass(@"SBMainWorkspace"), @"sharedInstance");
	if (![workspace respondsToSelector:@selector(presentPowerDownTransientOverlay)]) { CPLog(@"Không mở được màn hình tắt nguồn"); return; }
	CPCallBool(CPGet(CPClass(@"SBControlCenterController"), @"sharedInstance"), @"dismissAnimated:", YES);
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CPCall(workspace, @"presentPowerDownTransientOverlay"); });
}

// MARK: Bảng Kết nối

- (void)openPanel {
	if (_panelOpen || _expanded || _editor) return;
	CPTap(UIImpactFeedbackStyleLight);
	if (!_panel) {
		_panel = [self layer:UIView.class];
		[self insertSubview:_panel belowSubview:_menuLayer];
		_panelPage = [CPConnectPage new];
		_panelPage.menuHost = _menuLayer;
		_panelPage.layer.allowsGroupOpacity = NO;
		[_panel addSubview:_panelPage];
		UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(panelTapped:)];
		tap.delegate = self;
		[_panel addGestureRecognizer:tap];
	}
	CGFloat x = self.gridOrigin.x;
	_panelPage.bounds = CGRectMake(0, 0, self.bounds.size.width - 2 * x, CPConnectPage.preferredHeight);
	_panelOpen = YES;
	_panelSpring.target = 1;
	[self wake];
}

- (void)panelTapped:(UITapGestureRecognizer *)tap {
	[self closePanel];
}

- (void)closePanel {
	if (!_panelOpen) return;
	_panelOpen = NO;
	_panelSpring.target = 0;
	[CPConnect.shared closeMenu];
	[self wake];
}

- (void)dropPanel {
	[_panel removeFromSuperview];
	_panel = nil;
	_panelPage = nil;
}

- (void)setPanelValue:(CGFloat)value {
	_panelSpring = (CPSpring){value, 0, value};
	if (value == 0) [self dropPanel];
}

- (void)posePanel:(CGFloat)amount {
	if (!_panel) return;
	CGFloat u = CPUnit(), scale = CPMix(0.62, 1, _panelSpring.value);
	CGPoint rest = CGPointMake(CGRectGetMidX(self.bounds), CP_PANEL_TOP * u + _panelPage.bounds.size.height / 2);
	CPTileView *source = _tiles[CPItemConnect];
	CGPoint from = source ? [_favorites convertPoint:source.center toView:self] : rest;
	_panelPage.center = CGPointMake(CPMix(CPMix(rest.x, from.x, 0.55), rest.x, _panelSpring.value), CPMix(CPMix(rest.y, from.y, 0.55), rest.y, _panelSpring.value));
	_panelPage.transform = CGAffineTransformMakeScale(scale, scale);
	_panelPage.alpha = CPRamp(amount, 0.2, 0.85);
	_panel.userInteractionEnabled = _panelOpen;
}

// MARK: Chạm

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
	if (!self.active || self.alpha < 0.01) return nil;
	UIView *view = [super hitTest:point withEvent:event];
	return view == self ? nil : view;
}

@end
