#import "CPLibrary.h"
#import "CPConnect.h"
#import "CPLayout.h"
#import "CPNative.h"
#import "CPTile.h"

@interface CPLibraryCell : UIControl
@property (nonatomic, copy) NSString *identifier;
@end

@implementation CPLibraryCell

- (instancetype)initWithIdentifier:(NSString *)identifier size:(CGSize)size {
	if (!(self = [super initWithFrame:(CGRect){CGPointZero, size}])) return nil;
	_identifier = [identifier copy];
	CGFloat u = CPUnit(), side = 56 * u;
	CGRect circle = CGRectMake((size.width - side) / 2, 0, side, side);
	UIImage *icon = [CPLayout isCustom:identifier] ? nil : [CPNative iconOf:identifier];
	if (icon) {
		UIImageView *image = [[UIImageView alloc] initWithFrame:CGRectInset(circle, 4 * u, 4 * u)];
		image.image = icon;
		image.contentMode = UIViewContentModeScaleAspectFit;
		image.layer.cornerRadius = image.bounds.size.width * 0.5;
		image.layer.masksToBounds = YES;
		[self addSubview:image];
	} else {
		NSInteger radio = [CPLayout radioFor:identifier];
		CPBadge *badge = [[CPBadge alloc] initWithFrame:circle];
		badge.symbol = radio >= 0 ? [CPConnect.shared symbolFor:radio] : [identifier isEqualToString:CPItemMedia] ? @"music.note"
			: [identifier isEqualToString:CPItemConnect] ? @"antenna.radiowaves.left.and.right" : @"square.grid.2x2";
		badge.userInteractionEnabled = NO;
		[self addSubview:badge];
	}
	UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(2, side + 4 * u, size.width - 4, 30 * u)];
	label.font = [UIFont systemFontOfSize:11.5 * u weight:UIFontWeightMedium];
	label.textColor = UIColor.whiteColor;
	label.textAlignment = NSTextAlignmentCenter;
	label.numberOfLines = 2;
	label.text = [CPNative nameOf:identifier];
	[self addSubview:label];
	self.isAccessibilityElement = YES;
	self.accessibilityLabel = label.text;
	self.accessibilityTraits = UIAccessibilityTraitButton;
	return self;
}

- (void)setHighlighted:(BOOL)highlighted {
	[super setHighlighted:highlighted];
	[UIView animateWithDuration:0.15 animations:^{ self.transform = highlighted ? CGAffineTransformMakeScale(0.9, 0.9) : CGAffineTransformIdentity; }];
}

@end

@implementation CPLibrary {
	UIView *_sheet;
	CPGlassView *_glass;
	UIScrollView *_scroll;
	UILabel *_title, *_note;
	BOOL _closing;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	CGFloat u = CPUnit(), height = MIN(frame.size.height * 0.62, 500 * u);
	_sheet = [[UIView alloc] initWithFrame:CGRectMake(10 * u, frame.size.height - height - 10 * u, frame.size.width - 20 * u, height)];
	_glass = [[CPGlassView alloc] initOverTiles:YES];
	_glass.frame = _sheet.bounds;
	_glass.radius = 36 * u;
	[_sheet addSubview:_glass];
	_title = [[UILabel alloc] initWithFrame:CGRectMake(24 * u, 16 * u, _sheet.bounds.size.width - 90 * u, 28 * u)];
	_title.text = @"Thêm nút";
	_title.font = [UIFont systemFontOfSize:20 * u weight:UIFontWeightBold];
	_title.textColor = UIColor.whiteColor;
	[_sheet addSubview:_title];
	UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
	close.frame = CGRectMake(_sheet.bounds.size.width - 56 * u, 8 * u, 44 * u, 44 * u);
	close.tintColor = [UIColor colorWithWhite:1 alpha:0.75];
	close.accessibilityLabel = @"Đóng";
	[close setImage:CPSymbol(@"xmark.circle.fill", 24, UIImageSymbolWeightRegular) forState:UIControlStateNormal];
	[close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
	[_sheet addSubview:close];
	_scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 56 * u, _sheet.bounds.size.width, height - 56 * u)];
	_scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
	_scroll.layer.cornerRadius = 36 * u;
	_scroll.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
	_scroll.clipsToBounds = YES;
	[_sheet addSubview:_scroll];
	_note = [[UILabel alloc] initWithFrame:CGRectInset(_scroll.frame, 30 * u, 0)];
	_note.textColor = [UIColor colorWithWhite:1 alpha:0.7];
	_note.font = [UIFont systemFontOfSize:15 * u];
	_note.textAlignment = NSTextAlignmentCenter;
	_note.numberOfLines = 0;
	_note.hidden = YES;
	[_sheet addSubview:_note];
	[self addSubview:_sheet];
	UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
	[_sheet addGestureRecognizer:pan];
	[self reload];
	return self;
}

- (NSArray<NSString *> *)missing {
	CPLayout *layout = CPLayout.shared;
	NSMutableArray *custom = [NSMutableArray new], *native = [NSMutableArray new];
	for (NSString *identifier in [CPLayout customIdentifiers]) {
		if ([layout isVisible:identifier]) continue;
		NSInteger radio = [CPLayout radioFor:identifier];
		if (radio >= 0 && ![CPConnect.shared supports:radio]) continue;
		[custom addObject:identifier];
	}
	// Các mô-đun do iOS tự bật khi cần thì không đưa vào danh sách
	NSSet *internal = [NSSet setWithArray:@[CPNativeConnect, CPNativeMedia, @"com.apple.springboard.SensitiveUIModule", @"com.apple.springboard.ContinuousExposeModule",
		@"com.apple.replaykit.VideoConferenceControlCenterModule", @"com.apple.replaykit.AudioConferenceControlCenterModule"]];
	for (NSString *identifier in [CPNative availableIdentifiers]) {
		if ([layout isVisible:identifier] || [internal containsObject:identifier]) continue;
		[native addObject:identifier];
	}
	[native sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [[CPNative nameOf:a] localizedStandardCompare:[CPNative nameOf:b]]; }];
	return [custom arrayByAddingObjectsFromArray:native];
}

- (void)reload {
	for (UIView *view in [_scroll.subviews copy]) if ([view isKindOfClass:CPLibraryCell.class]) [view removeFromSuperview];
	CGFloat u = CPUnit(), margin = 14 * u, width = (_scroll.bounds.size.width - 2 * margin) / 4, height = 102 * u;
	NSArray *missing = [self missing];
	[missing enumerateObjectsUsingBlock:^(NSString *identifier, NSUInteger i, BOOL *stop) {
		CPLibraryCell *cell = [[CPLibraryCell alloc] initWithIdentifier:identifier size:CGSizeMake(width, height - 8 * u)];
		cell.frame = CGRectMake(margin + width * (i % 4), 6 * u + height * (i / 4), width, height - 8 * u);
		[cell addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
		[self->_scroll addSubview:cell];
	}];
	_scroll.contentSize = CGSizeMake(_scroll.bounds.size.width, 6 * u + height * ((missing.count + 3) / 4) + 20 * u);
	_note.hidden = missing.count > 0;
	_note.text = @"Mọi nút đều đã có trên trang.";
}

- (void)pick:(CPLibraryCell *)cell {
	if (_closing) return;
	if (_picked && _picked(cell.identifier)) { [self close]; return; }
	_title.text = @"Hết chỗ, hãy xóa bớt nút";
}

- (CGAffineTransform)away { return CGAffineTransformMakeTranslation(0, _sheet.bounds.size.height + 30); }

- (void)open {
	_sheet.transform = self.away;
	[UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self->_sheet.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)close {
	if (_closing) return;
	_closing = YES;
	self.userInteractionEnabled = NO;
	[UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{ self->_sheet.transform = self.away; } completion:^(BOOL done) { [self removeFromSuperview]; }];
	if (_closed) _closed();
}

- (void)panned:(UIPanGestureRecognizer *)pan {
	CGFloat y = MAX(0, [pan translationInView:self].y);
	if (pan.state == UIGestureRecognizerStateChanged) _sheet.transform = CGAffineTransformMakeTranslation(0, y);
	else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
		if (y > 120 || [pan velocityInView:self].y > 700) [self close];
		else [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ self->_sheet.transform = CGAffineTransformIdentity; } completion:nil];
	}
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (!CGRectContainsPoint(_sheet.frame, [touches.anyObject locationInView:self])) [self close];
}

@end
