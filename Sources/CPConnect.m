#import "CPConnect.h"
#import "CPMenu.h"

NSString *const CPConnectDidChange = @"CPConnectDidChange";

static NSString *OnOff(BOOL on) {
	BOOL vietnamese = [NSLocale.preferredLanguages.firstObject hasPrefix:@"vi"];
	return on ? (vietnamese ? @"Bật" : @"On") : (vietnamese ? @"Tắt" : @"Off");
}

@implementation CPConnect {
	UIViewController *_buttons[CPRadioCount];
	NSMutableSet<NSNumber *> *_observing;
	__weak UIViewController *_module, *_host;
	NSTimer *_poll;
	NSString *_signature;
	CPMenu *_menu;
	UIViewController *_source;   // menu gốc của iOS, ẩn đi, chỉ dùng để lấy danh sách và thao tác
	NSTimer *_menuPoll;
	NSString *_menuSignature, *_waitingFor;
	CPRadio _menuRadio;
}

+ (instancetype)shared {
	static CPConnect *shared;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ shared = [self new]; });
	return shared;
}

- (instancetype)init {
	if ((self = [super init])) _observing = [NSMutableSet new];
	return self;
}

static NSString *ButtonGetter(CPRadio radio) {
	switch (radio) {
		case CPRadioAirplane: return @"airplaneButton";
		case CPRadioWiFi: return @"wifiButton";
		case CPRadioBluetooth: return @"bluetoothButton";
		case CPRadioAirDrop: return @"airDropButton";
		case CPRadioCellular: return @"cellularDataButton";
		case CPRadioHotspot: return @"hotspotButton";
		default: return nil;
	}
}

- (void)startWithModule:(UIViewController *)module host:(UIViewController *)host {
	_host = host;
	if (module && module != _module) {
		_module = module;
		[module loadViewIfNeeded];
		NSMutableArray *found = [NSMutableArray new];
		for (CPRadio radio = 0; radio < CPRadioVPN; radio++) {
			id button = CPGet(module, ButtonGetter(radio));
			_buttons[radio] = [button isKindOfClass:UIViewController.class] ? button : nil;
			if (_buttons[radio]) [found addObject:ButtonGetter(radio)];
		}
		CPLog(@"Kết nối: có %@", [found componentsJoinedByString:@", "]);
	}
	for (CPRadio radio = 0; radio < CPRadioVPN; radio++) {
		// Nút nào iOS chưa theo dõi trạng thái (vì chỉ hiện khi mở rộng mô-đun) thì bật theo dõi giúp.
		if (!_buttons[radio]) continue;
		[_buttons[radio] loadViewIfNeeded];
		CPCall(_buttons[radio], @"startObservingStateChangesIfNecessary");
		[_observing addObject:@(radio)];
	}
	[_poll invalidate];
	__weak CPConnect *weakSelf = self;
	_poll = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) { [weakSelf refresh]; }];
	[NSRunLoop.mainRunLoop addTimer:_poll forMode:NSRunLoopCommonModes];
	_signature = nil;
	[self refresh];
}

- (void)stop {
	[_poll invalidate];
	_poll = nil;
	[_menu closeImmediately];
	[self dropSource];
	for (NSNumber *radio in _observing) CPCall(_buttons[radio.integerValue], @"stopObservingStateChangesIfNecessary");
	[_observing removeAllObjects];
}

- (void)refresh {
	NSMutableString *signature = [NSMutableString new];
	for (CPRadio radio = 0; radio < CPRadioCount; radio++) {
		[signature appendFormat:@"%d%d%@|", [self isOn:radio], [self isAvailable:radio], [self statusFor:radio]];
	}
	if ([signature isEqualToString:_signature]) return;
	_signature = signature;
	[NSNotificationCenter.defaultCenter postNotificationName:CPConnectDidChange object:self];
}

// MARK: Trạng thái

- (BOOL)supports:(CPRadio)radio {
	if (radio == CPRadioVPN) return YES;
	if (!_buttons[radio]) return NO;
	Class cls = _buttons[radio].class;
	return ![cls respondsToSelector:@selector(isSupported)] || CPBool(cls, @"isSupported");
}

- (BOOL)isOn:(CPRadio)radio {
	if (radio == CPRadioVPN) return CPBool(CPGet(CPClass(@"SBTelephonyManager"), @"sharedTelephonyManager"), @"isUsingVPNConnection");
	return CPBool(_buttons[radio], @"isEnabled");
}

- (BOOL)isAvailable:(CPRadio)radio {
	return [self supports:radio] && (radio == CPRadioVPN || !CPBool(_buttons[radio], @"isInoperative"));
}

- (NSString *)symbolFor:(CPRadio)radio {
	switch (radio) {
		case CPRadioAirplane: return @"airplane";
		case CPRadioWiFi: return @"wifi";
		case CPRadioBluetooth: return @"bluetooth";
		case CPRadioAirDrop: return @"airdrop";
		case CPRadioCellular: return @"cellularbars";
		case CPRadioHotspot: return @"personalhotspot";
		default: return @"network";
	}
}

- (NSString *)titleFor:(CPRadio)radio {
	NSString *name = radio == CPRadioVPN ? nil : CPGet(_buttons[radio], @"displayName");
	if ([name isKindOfClass:NSString.class] && name.length > 0) return name;
	return @[@"Airplane Mode", @"Wi-Fi", @"Bluetooth", @"AirDrop", @"Cellular Data", @"Personal Hotspot", @"VPN"][radio];
}

- (NSString *)statusFor:(CPRadio)radio {
	NSString *status = nil;
	if (radio != CPRadioVPN) {
		status = CPGet(_buttons[radio], @"subtitleText");
		if (![status isKindOfClass:NSString.class] || status.length == 0) status = CPGet(_buttons[radio], @"subtitle");
	}
	return [status isKindOfClass:NSString.class] && status.length > 0 ? status : OnOff([self isOn:radio]);
}

- (UIColor *)colorFor:(CPRadio)radio {
	switch (radio) {
		case CPRadioAirplane: return UIColor.systemOrangeColor;
		case CPRadioCellular: case CPRadioHotspot: return UIColor.systemGreenColor;
		default: return [UIColor colorWithRed:0.04 green:0.52 blue:1 alpha:1];
	}
}

// MARK: Thao tác

- (id)context {
	for (CPRadio radio = 0; radio < CPRadioVPN; radio++) {
		id context = CPGet(_buttons[radio], @"contentModuleContext");
		if (context) return context;
	}
	return nil;
}

- (void)openSettings:(NSString *)address {
	id context = self.context;
	SEL sel = @selector(openURL:completionHandler:);
	if ([context respondsToSelector:sel]) ((void (*)(id, SEL, id, id))objc_msgSend)(context, sel, [NSURL URLWithString:address], nil);
}

- (void)toggle:(CPRadio)radio {
	CPTap(UIImpactFeedbackStyleMedium);
	if (radio == CPRadioVPN) {
		// iOS không cho tweak bật VPN khi thiếu quyền cấu hình mạng, nên mở đúng mục VPN trong Cài đặt.
		[self openSettings:@"prefs:root=General&path=VPN"];
		return;
	}
	UIViewController *button = _buttons[radio];
	SEL sel = @selector(buttonTapped:);
	if (![button respondsToSelector:sel]) return;
	((void (*)(id, SEL, id))objc_msgSend)(button, sel, CPGet(button, @"button"));
	for (NSNumber *delay in @[@0.05, @0.2, @0.45]) {
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refresh]; });
	}
}

// MARK: Menu

- (BOOL)hasMenu:(CPRadio)radio {
	return (radio == CPRadioWiFi || radio == CPRadioBluetooth || radio == CPRadioAirDrop) && [self supports:radio];
}

- (UIViewController *)makeSource:(CPRadio)radio {
	UIViewController *button = _buttons[radio], *source = nil;
	SEL sel = @selector(presentedViewControllerForContentModuleDetailClickPresentationInteractionController:);
	if ([button respondsToSelector:sel]) source = ((id (*)(id, SEL, id))objc_msgSend)(button, sel, nil);
	if (![source isKindOfClass:UIViewController.class]) {
		NSString *name = radio == CPRadioWiFi ? @"CCUIWiFiMenuModuleViewController" : radio == CPRadioBluetooth ? @"CCUIBluetoothMenuModuleViewController" : @"CCUIAirDropMenuModuleViewController";
		source = [[CPClass(name) alloc] initWithNibName:nil bundle:nil];
		CPCallObject(source, @"setContentModuleContext:", self.context);
	}
	return source;
}

- (void)attachSource:(UIViewController *)source {
	UIViewController *host = _host;
	if (!source || !host) return;
	_source = source;
	[host addChildViewController:source];
	source.view.frame = CGRectMake(0, 0, 270, 400);
	source.view.alpha = 0.011;  // phải nằm trong cửa sổ thì iOS mới dò mạng và thiết bị
	source.view.userInteractionEnabled = NO;
	source.view.accessibilityElementsHidden = YES;
	BOOL forwards = host.shouldAutomaticallyForwardAppearanceMethods;
	if (!forwards) [source beginAppearanceTransition:YES animated:NO];
	[host.view insertSubview:source.view atIndex:0];
	if (!forwards) [source endAppearanceTransition];
	[source didMoveToParentViewController:host];
}

- (void)dropSource {
	UIViewController *source = _source;
	_source = nil;
	[_menuPoll invalidate];
	_menuPoll = nil;
	if (!source) return;
	BOOL forwards = source.parentViewController.shouldAutomaticallyForwardAppearanceMethods;
	[source willMoveToParentViewController:nil];
	if (!forwards) [source beginAppearanceTransition:NO animated:NO];
	[source.view removeFromSuperview];
	if (!forwards) [source endAppearanceTransition];
	[source removeFromParentViewController];
}

- (CPMenuEntry *)entryForItem:(id)item radio:(CPRadio)radio {
	NSString *title = CPGet(item, @"title");
	if (![title isKindOfClass:NSString.class] || title.length == 0 || CPBool(item, @"isPlaceholder")) return nil;
	CPMenuEntry *entry = [CPMenuEntry new];
	entry.title = title;
	entry.selected = CPBool(item, @"isSelected");
	entry.busy = CPBool(item, @"isBusy");
	// Nối mạng và nối tai nghe mất vài giây: giữ menu mở để thấy vòng xoay, xong thì tự đóng.
	entry.keepsOpen = radio != CPRadioAirDrop && !entry.selected;
	__weak CPConnect *weakSelf = self;
	entry.action = ^{
		CPConnect *self = weakSelf;
		if (!self) return;
		self->_waitingFor = title;
		CPBool(item, @"performAction");
		[self refreshMenu];
	};
	return entry;
}

- (NSArray<CPMenuEntry *> *)entriesFromSource:(CPRadio)radio {
	NSMutableArray *entries = [NSMutableArray new];
	id items = CPIvar(_source, "_menuItems");
	for (id item in [items isKindOfClass:NSArray.class] ? [items copy] : @[]) {
		CPMenuEntry *entry = [self entryForItem:item radio:radio];
		if (entry) [entries addObject:entry];
	}
	id footer = CPGet(CPIvar(_source, "_footerButtonView"), @"menuItem");
	CPMenuEntry *last = CPBool(_source, @"hasFooterButton") ? [self entryForItem:footer radio:radio] : nil;
	if (last) {
		last.selected = NO;
		last.keepsOpen = NO;
		[entries addObject:last];
	}
	return entries;
}

- (BOOL)menuOpen {
	return _menu && !_menu.closing;
}

- (void)openMenu:(CPRadio)radio fromTile:(CPTileView *)tile inView:(UIView *)view {
	if (self.menuOpen || !view || !tile) return;
	[_menu closeImmediately];
	[self dropSource];
	_menuRadio = radio;
	_waitingFor = nil;
	[self attachSource:[self makeSource:radio]];
	NSArray *entries = [self entriesFromSource:radio];
	CPLog(@"Menu %@: nguồn %@, %lu dòng", [self titleFor:radio], NSStringFromClass(_source.class), (unsigned long)entries.count);
	if (entries.count == 0) {
		__weak CPConnect *weakSelf = self;
		NSString *address = radio == CPRadioWiFi ? @"prefs:root=WIFI" : radio == CPRadioBluetooth ? @"prefs:root=Bluetooth" : @"prefs:root=General&path=AIRDROP_LINK";
		entries = @[[CPMenuEntry title:[[self titleFor:radio] stringByAppendingString:@"…"] action:^{ [weakSelf openSettings:address]; }]];
	}
	_menuSignature = nil;
	_menu = [CPMenu openFromTile:tile inView:view entries:entries];
	__weak CPConnect *weakSelf = self;
	_menu.closed = ^{
		CPConnect *self = weakSelf;
		if (!self) return;
		self->_menu = nil;
		// Đang hỏi mật khẩu Wi-Fi thì chưa được gỡ menu gốc, vì bảng hỏi do nó mở ra.
		if (!self->_source.presentedViewController) [self dropSource];
		[self refresh];
	};
	_menuPoll = [NSTimer timerWithTimeInterval:0.35 repeats:YES block:^(NSTimer *timer) { [weakSelf refreshMenu]; }];
	[NSRunLoop.mainRunLoop addTimer:_menuPoll forMode:NSRunLoopCommonModes];
}

- (void)refreshMenu {
	if (!_menu) {
		if (_source && !_source.presentedViewController) [self dropSource];
		return;
	}
	if (_menu.closing || !_source) return;
	NSArray<CPMenuEntry *> *entries = [self entriesFromSource:_menuRadio];
	if (entries.count == 0) return;
	NSMutableString *signature = [NSMutableString new];
	BOOL connected = NO;
	for (CPMenuEntry *entry in entries) {
		[signature appendFormat:@"%@%d%d|", entry.title, entry.selected, entry.busy];
		if (_waitingFor && entry.selected && !entry.busy && [entry.title isEqualToString:_waitingFor]) connected = YES;
	}
	if (![signature isEqualToString:_menuSignature]) {
		_menuSignature = signature;
		_menu.entries = entries;
	}
	if (connected) {
		_waitingFor = nil;
		CPMenu *menu = _menu;
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [menu close]; });
	}
}

- (void)closeMenu {
	[_menu close];
}

@end

// MARK: - Ô của từng nút

@implementation CPRadioTile

- (instancetype)initWithRadio:(CPRadio)radio {
	if (!(self = [super initWithFrame:CGRectZero])) return nil;
	_radio = radio;
	__weak CPRadioTile *weakSelf = self;
	self.iconTapped = ^(CPTileView *tile) { [CPConnect.shared toggle:radio]; };
	void (^menu)(CPTileView *) = ^(CPTileView *tile) { [CPConnect.shared openMenu:radio fromTile:tile inView:weakSelf.menuHost]; };
	if (radio == CPRadioWiFi || radio == CPRadioBluetooth || radio == CPRadioAirDrop) {
		self.bodyTapped = menu;
		self.held = menu;
	}
	self.symbol = [CPConnect.shared symbolFor:radio];
	self.onColor = [CPConnect.shared colorFor:radio];
	[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CPConnectDidChange object:nil];
	[self refresh];
	return self;
}

- (void)refresh {
	CPConnect *connect = CPConnect.shared;
	self.title = [connect titleFor:_radio];
	self.subtitle = [connect statusFor:_radio];
	self.on = [connect isOn:_radio];
	self.available = [connect isAvailable:_radio];
	self.showsChevron = [connect hasMenu:_radio] && self.on;
}

@end

@implementation CPConnectTile {
	NSArray<CPBadge *> *_badges;
	NSArray<NSNumber *> *_radios;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	self.badge.hidden = YES;
	_radios = @[@(CPRadioAirplane), @(CPRadioAirDrop), @(CPRadioWiFi), @(CPRadioCellular), @(CPRadioBluetooth), @(CPRadioHotspot), @(CPRadioVPN)];
	NSMutableArray *badges = [NSMutableArray new];
	for (NSNumber *radio in _radios) {
		CPBadge *badge = [CPBadge new];
		badge.symbol = [CPConnect.shared symbolFor:radio.integerValue];
		badge.onColor = [CPConnect.shared colorFor:radio.integerValue];
		[self.content addSubview:badge];
		[badges addObject:badge];
	}
	_badges = badges;
	self.accessibilityLabel = @"Kết nối";
	[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CPConnectDidChange object:nil];
	[self refresh];
	return self;
}

- (void)refresh {
	[_radios enumerateObjectsUsingBlock:^(NSNumber *radio, NSUInteger i, BOOL *stop) {
		self->_badges[i].on = [CPConnect.shared isOn:radio.integerValue];
		self->_badges[i].alpha = [CPConnect.shared isAvailable:radio.integerValue] ? 1 : 0.4;
	}];
}

- (void)layoutContent {
	// Tỉ lệ theo ô 142 pt: ba vòng 51 pt, cụm nhỏ bốn vòng 23 pt
	CGFloat k = MIN(self.bounds.size.width, self.bounds.size.height) / 142.33;
	static const CGFloat centers[][3] = {{39, 39, 51}, {103, 39, 51}, {39, 103, 51}, {89.5, 89.5, 23}, {117, 89.5, 23}, {89.5, 117, 23}, {117, 117, 23}};
	[_badges enumerateObjectsUsingBlock:^(CPBadge *badge, NSUInteger i, BOOL *stop) {
		CGFloat side = centers[i][2] * k;
		badge.frame = CGRectMake(centers[i][0] * k - side / 2, centers[i][1] * k - side / 2, side, side);
	}];
}

// Ba nút lớn: chạm để bật tắt, giữ để mở menu. Chỗ còn lại, gồm cả cụm nút nhỏ, mở bảng Kết nối.
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	CGPoint point = [touches.anyObject locationInView:self];
	for (NSUInteger i = 0; i < 3; i++) {
		if (!CGRectContainsPoint(CGRectInset(_badges[i].frame, -4, -4), point)) continue;
		self.iconTapped = ^(CPTileView *tile) { [CPConnect.shared toggle:[((CPConnectTile *)tile)->_radios[i] integerValue]]; };
		void (^body)(CPTileView *) = self.bodyTapped;
		self.bodyTapped = nil;
		[super touchesEnded:touches withEvent:event];
		self.bodyTapped = body;
		return;
	}
	self.iconTapped = self.bodyTapped;
	[super touchesEnded:touches withEvent:event];
}

@end

// MARK: - Trang Kết nối

@implementation CPConnectPage

+ (CGFloat)preferredHeight {
	return CGRectGetMaxY(CPCellFrame(0, 6, 4, 1));
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	NSMutableArray *tiles = [NSMutableArray new];
	for (NSNumber *radio in @[@(CPRadioAirplane), @(CPRadioWiFi), @(CPRadioAirDrop), @(CPRadioCellular), @(CPRadioBluetooth), @(CPRadioHotspot), @(CPRadioVPN)]) {
		CPRadioTile *tile = [[CPRadioTile alloc] initWithRadio:radio.integerValue];
		[self addSubview:tile];
		[tiles addObject:tile];
	}
	_tiles = tiles;
	return self;
}

- (void)setMenuHost:(UIView *)host {
	_menuHost = host;
	for (CPRadioTile *tile in _tiles) tile.menuHost = host;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	static const int cells[][4] = {{0, 0, 4, 1}, {0, 1, 2, 2}, {2, 1, 2, 2}, {0, 3, 2, 2}, {2, 3, 2, 2}, {0, 5, 4, 1}, {0, 6, 4, 1}};
	[_tiles enumerateObjectsUsingBlock:^(CPRadioTile *tile, NSUInteger i, BOOL *stop) {
		CGRect frame = CPCellFrame(cells[i][0], cells[i][1], cells[i][2], cells[i][3]);
		tile.bounds = (CGRect){CGPointZero, frame.size};
		tile.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
	}];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
	UIView *view = [super hitTest:point withEvent:event];
	return view == self ? nil : view;
}

@end
