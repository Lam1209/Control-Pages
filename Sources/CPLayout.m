#import "CPLayout.h"

NSString *const CPItemConnect = @"cp.connect";
NSString *const CPItemMedia = @"cp.media";
NSString *const CPNativeConnect = @"com.apple.control-center.ConnectivityModule";
NSString *const CPNativeMedia = @"com.apple.mediaremote.controlcenter.nowplaying";

@implementation CPItem
@end

@implementation CPLayout {
	NSMutableArray<CPItem *> *_items;
	NSMutableSet<NSString *> *_hidden, *_present;
}

+ (instancetype)shared {
	static CPLayout *shared;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		shared = [self new];
		[shared load];
	});
	return shared;
}

+ (BOOL)isCustom:(NSString *)identifier {
	return [identifier hasPrefix:@"cp."];
}

static NSArray<NSString *> *RadioIdentifiers(void) {  // cùng thứ tự với CPRadio
	return @[@"cp.airplane", @"cp.wifi", @"cp.bluetooth", @"cp.airdrop", @"cp.cellular", @"cp.hotspot", @"cp.vpn"];
}

+ (NSInteger)radioFor:(NSString *)identifier {
	NSUInteger i = [RadioIdentifiers() indexOfObject:identifier];
	return i == NSNotFound ? -1 : (NSInteger)i;
}

+ (NSArray<NSString *> *)customIdentifiers {
	return [@[CPItemConnect, CPItemMedia] arrayByAddingObjectsFromArray:RadioIdentifiers()];
}

- (NSArray<CPItem *> *)items { return _items; }
- (NSSet<NSString *> *)hiddenIdentifiers { return _hidden; }

- (void)addItem:(NSString *)identifier cell:(CPCell)cell {
	CPItem *item = [CPItem new];
	item.identifier = identifier;
	item.cell = cell;
	[_items addObject:item];
}

// Bố cục trong video mẫu
- (void)useDefaults {
	_items = [NSMutableArray new];
	_hidden = [NSMutableSet new];
	static const struct { const char *identifier; CPCell cell; } defaults[] = {
		{"cp.media", {0, 0, 4, 1}},
		{"cp.connect", {2, 1, 2, 2}},
		{"com.apple.control-center.OrientationLockModule", {0, 2, 1, 1}},
		{"cp.wifi", {1, 2, 1, 1}},
		{"com.apple.FocusUIModule", {0, 3, 2, 1}},
		{"com.apple.control-center.DisplayModule", {2, 3, 1, 2}},
		{"com.apple.mediaremote.controlcenter.audio", {3, 3, 1, 2}},
		{"com.apple.shazamkit.controlcenter.ShazamModule", {0, 4, 1, 1}},
		{"com.apple.control-center.MuteModule", {1, 4, 1, 1}},
		{"com.apple.control-center.FlashlightModule", {0, 5, 2, 1}},
		{"com.apple.control-center.CameraModule", {2, 5, 1, 1}},
		{"com.apple.mediaremote.controlcenter.airplaymirroring", {3, 5, 1, 1}},
		{"com.apple.control-center.LowPowerModule", {0, 6, 1, 1}},
		{"com.apple.replaykit.controlcenter.screencapture", {1, 6, 1, 1}},
		{"com.apple.control-center.CalculatorModule", {2, 6, 1, 1}},
		{"com.apple.control-center.AppearanceModule", {0, 7, 1, 1}},
	};
	for (size_t i = 0; i < sizeof defaults / sizeof *defaults; i++) [self addItem:@(defaults[i].identifier) cell:defaults[i].cell];
}

- (void)load {
	[self useDefaults];
	NSArray *saved = CPReadPreference(@"layout");
	NSArray *hidden = CPReadPreference(@"hidden");
	if (![saved isKindOfClass:NSArray.class]) return;
	// Đọc cẩn thận: dữ liệu hỏng hoặc chồng lên nhau thì bỏ ô đó, không để sập.
	_items = [NSMutableArray new];
	for (NSDictionary *entry in saved) {
		if (![entry isKindOfClass:NSDictionary.class] || ![entry[@"id"] isKindOfClass:NSString.class] || [self itemFor:entry[@"id"]]) continue;
		int v[4], k = 0;
		for (NSString *key in @[@"x", @"y", @"w", @"h"]) v[k++] = [entry[key] respondsToSelector:@selector(intValue)] ? [entry[key] intValue] : -1;
		CPCell cell = {v[0], v[1], v[2], v[3]};
		if (!cp_cell_inside(cell) || _items.count >= CP_MAX_ITEMS) continue;
		BOOL clash = NO;
		for (CPItem *other in _items) clash |= cp_cell_overlap(other.cell, cell);
		if (!clash) [self addItem:entry[@"id"] cell:cell];
	}
	_hidden = [NSMutableSet new];
	for (id identifier in [hidden isKindOfClass:NSArray.class] ? hidden : @[]) if ([identifier isKindOfClass:NSString.class]) [_hidden addObject:identifier];
}

- (void)save {
	NSMutableArray *saved = [NSMutableArray new];
	for (CPItem *item in _items) [saved addObject:@{@"id": item.identifier, @"x": @(item.cell.x), @"y": @(item.cell.y), @"w": @(item.cell.w), @"h": @(item.cell.h)}];
	CPWritePreference(@"layout", saved);
	CPWritePreference(@"hidden", _hidden.allObjects);
}

- (void)reset {
	CPWritePreference(@"layout", nil);
	CPWritePreference(@"hidden", nil);
	[self useDefaults];
}

- (CPItem *)itemFor:(NSString *)identifier {
	for (CPItem *item in _items) if ([item.identifier isEqualToString:identifier]) return item;
	return nil;
}

- (BOOL)isVisible:(NSString *)identifier {
	if (![self itemFor:identifier]) return NO;
	return [CPLayout isCustom:identifier] || !_present || [_present containsObject:identifier];
}

// Chỉ các ô đang hiện mới chiếm chỗ; ô của mô-đun đã tắt được giữ vị trí nhưng nhường chỗ nếu cần.
- (int)collect:(CPCell *)cells items:(NSMutableArray<CPItem *> *)items {
	int count = 0;
	for (CPItem *item in _items) {
		if (![self isVisible:item.identifier] || count >= CP_MAX_ITEMS) continue;
		cells[count++] = item.cell;
		[items addObject:item];
	}
	return count;
}

- (void)syncModules:(NSDictionary<NSString *, NSValue *> *)sizes order:(NSArray<NSString *> *)order {
	_present = [NSMutableSet setWithArray:sizes.allKeys];
	// Mô-đun vừa bật lại có thể đè lên ô đã xếp vào chỗ cũ của nó: dời nó đi.
	for (CPItem *item in [_items copy]) {
		if (![self isVisible:item.identifier]) continue;
		for (CPItem *other in _items) {
			if (other == item) break;
			if (![self isVisible:other.identifier] || !cp_cell_overlap(item.cell, other.cell)) continue;
			CPCell cell = item.cell;
			[_items removeObject:item];
			CPCell cells[CP_MAX_ITEMS], found;
			int count = [self collect:cells items:[NSMutableArray new]];
			if (cp_grid_find(cells, count, cell.w, cell.h, cell.x, cell.y, &found)) [self addItem:item.identifier cell:found];
			break;
		}
	}
	for (NSString *identifier in order) {
		if (!sizes[identifier] || [_hidden containsObject:identifier] || [self itemFor:identifier]) continue;
		if ([identifier isEqualToString:CPNativeConnect] || [identifier isEqualToString:CPNativeMedia]) continue;
		CGSize size = sizes[identifier].CGSizeValue;
		int w = (int)CPClamp(size.width, 1, CP_COLS), h = (int)CPClamp(size.height, 1, 4);
		if (![self add:identifier width:w height:h]) CPLog(@"Hết chỗ cho %@ (%dx%d)", identifier, w, h);
	}
}

- (BOOL)place:(NSString *)identifier at:(CPCell)cell {
	CPCell cells[CP_MAX_ITEMS];
	NSMutableArray<CPItem *> *items = [NSMutableArray new];
	int count = [self collect:cells items:items], index = -1;
	for (int i = 0; i < count; i++) if ([items[i].identifier isEqualToString:identifier]) index = i;
	if (!cp_grid_place(cells, count, index, cell)) return NO;
	for (int i = 0; i < count; i++) items[i].cell = cells[i];
	return YES;
}

- (BOOL)add:(NSString *)identifier width:(int)w height:(int)h {
	CPCell cells[CP_MAX_ITEMS], found;
	int count = [self collect:cells items:[NSMutableArray new]];
	CPItem *old = [self itemFor:identifier];
	if (old && [self isVisible:identifier]) return YES;
	if (_items.count >= CP_MAX_ITEMS || !cp_grid_find(cells, count, w, h, 0, 0, &found)) return NO;
	// Xếp theo thứ tự đọc: chỗ trống đầu tiên từ trên xuống
	BOOL placed = NO;
	for (int y = 0; y + h <= CP_ROWS && !placed; y++) {
		for (int x = 0; x + w <= CP_COLS && !placed; x++) {
			CPCell cell = {x, y, w, h};
			BOOL clash = NO;
			for (int i = 0; i < count; i++) clash |= cp_cell_overlap(cells[i], cell);
			if (!clash) { found = cell; placed = YES; }
		}
	}
	if (old) [_items removeObject:old];
	[self addItem:identifier cell:found];
	[_hidden removeObject:identifier];
	return YES;
}

- (void)remove:(NSString *)identifier {
	CPItem *item = [self itemFor:identifier];
	if (item) [_items removeObject:item];
	if (![CPLayout isCustom:identifier]) [_hidden addObject:identifier];
}

- (NSArray<NSValue *> *)snapshot {
	NSMutableArray *values = [NSMutableArray new];
	for (CPItem *item in _items) {
		CPCell cell = item.cell;
		[values addObject:[NSValue valueWithBytes:&cell objCType:@encode(CPCell)]];
	}
	return values;
}

- (void)restore:(NSArray<NSValue *> *)snapshot {
	if (snapshot.count != _items.count) return;
	[_items enumerateObjectsUsingBlock:^(CPItem *item, NSUInteger i, BOOL *stop) {
		CPCell cell;
		[snapshot[i] getValue:&cell size:sizeof cell];
		item.cell = cell;
	}];
}

- (int)rows {
	int rows = 0;
	for (CPItem *item in _items) if ([self isVisible:item.identifier]) rows = MAX(rows, item.cell.y + item.cell.h);
	return rows;
}

@end
