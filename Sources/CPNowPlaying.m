#import "CPNowPlaying.h"
#import "CPMedia.h"

// MARK: - Nút và thanh kéo

@interface CPIconButton : UIButton
+ (instancetype)symbol:(NSString *)symbol size:(CGFloat)size target:(id)target action:(SEL)action;
@end

@implementation CPIconButton

+ (instancetype)symbol:(NSString *)symbol size:(CGFloat)size target:(id)target action:(SEL)action {
	CPIconButton *button = [self buttonWithType:UIButtonTypeCustom];
	button.tintColor = UIColor.whiteColor;
	button.adjustsImageWhenHighlighted = NO;
	[button setImage:CPSymbol(symbol, size, UIImageSymbolWeightSemibold) forState:UIControlStateNormal];
	[button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
	return button;
}

- (void)setHighlighted:(BOOL)highlighted {
	[super setHighlighted:highlighted];
	[UIView animateWithDuration:highlighted ? 0.1 : 0.4 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0
		options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
		self.transform = highlighted ? CGAffineTransformMakeScale(0.82, 0.82) : CGAffineTransformIdentity;
		self.imageView.alpha = highlighted ? 0.6 : 1;
	} completion:nil];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
	CGFloat dx = MAX(0, (44 - self.bounds.size.width) / 2), dy = MAX(0, (44 - self.bounds.size.height) / 2);
	return CGRectContainsPoint(CGRectInset(self.bounds, -dx, -dy), point);
}

@end

@interface CPBarSlider : UIControl
@property (nonatomic) CGFloat value;
@property (nonatomic, readonly) BOOL dragging;
@end

@implementation CPBarSlider {
	UIView *_track, *_fill;
	CGFloat _startValue, _startX;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	_track = [UIView new];
	_track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.24];
	_track.clipsToBounds = YES;
	_track.userInteractionEnabled = NO;
	_fill = [UIView new];
	_fill.backgroundColor = UIColor.whiteColor;
	[_track addSubview:_fill];
	[self addSubview:_track];
	return self;
}

- (void)setValue:(CGFloat)value {
	_value = CPClamp(value, 0, 1);
	[self setNeedsLayout];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat height = _dragging ? 12 : 7;
	_track.frame = CGRectMake(0, (self.bounds.size.height - height) / 2, self.bounds.size.width, height);
	_track.layer.cornerRadius = height / 2;
	_fill.frame = CGRectMake(0, 0, self.bounds.size.width * _value, height);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
	return CGRectContainsPoint(CGRectInset(self.bounds, -6, -12), point);
}

- (void)setDragging:(BOOL)dragging {
	_dragging = dragging;
	[self setNeedsLayout];
	[UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ [self layoutIfNeeded]; } completion:nil];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
	_startValue = _value;
	_startX = [touch locationInView:self].x;
	[self setDragging:YES];
	return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
	self.value = _startValue + ([touch locationInView:self].x - _startX) / MAX(self.bounds.size.width, 1);
	[self sendActionsForControlEvents:UIControlEventValueChanged];
	return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
	[self setDragging:NO];
	[self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
	[self setDragging:NO];
	[self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}

@end

static UIImageView *ArtworkView(CGFloat radius) {
	UIImageView *view = [UIImageView new];
	view.contentMode = UIViewContentModeScaleAspectFill;
	view.clipsToBounds = YES;
	view.layer.cornerRadius = radius;
	view.layer.cornerCurve = kCACornerCurveContinuous;
	view.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
	view.tintColor = [UIColor colorWithWhite:1 alpha:0.35];
	return view;
}

static void SetArtwork(UIImageView *view, UIImage *image, CGFloat size) {
	view.contentMode = image ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
	view.image = image ?: CPSymbol(@"music.note", size, UIImageSymbolWeightMedium);
}

static UILabel *Label(CGFloat size, UIFontWeight weight, CGFloat alpha) {
	UILabel *label = [UILabel new];
	label.font = [UIFont systemFontOfSize:size weight:weight];
	label.textColor = [UIColor colorWithWhite:1 alpha:alpha];
	return label;
}

static NSString *NotPlaying(void) {
	// Dùng chữ của chính iOS để đúng ngôn ngữ máy
	NSBundle *bundle = [NSBundle bundleForClass:CPClass(@"MRUNowPlayingViewController") ?: UIView.class];
	NSString *text = [bundle localizedStringForKey:@"NOT_PLAYING" value:@"" table:@"MediaControls"];
	if (text.length == 0 || [text isEqualToString:@"NOT_PLAYING"]) {
		return [NSLocale.preferredLanguages.firstObject hasPrefix:@"vi"] ? @"Không phát" : @"Not Playing";
	}
	return text;
}

// MARK: - Ô nhỏ

@implementation CPNowPlayingTile {
	UIImageView *_artwork;
	UILabel *_name, *_artist;
	CPIconButton *_play, *_next, *_previous, *_route;
	UIView *_routeCircle;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	self.content.userInteractionEnabled = YES;
	self.badge.hidden = YES;
	_artwork = ArtworkView(10);
	_name = Label(15, UIFontWeightSemibold, 1);
	_artist = Label(13, UIFontWeightRegular, 0.6);
	_play = [CPIconButton symbol:@"play.fill" size:20 target:self action:@selector(play)];
	_next = [CPIconButton symbol:@"forward.fill" size:15 target:self action:@selector(next)];
	_previous = [CPIconButton symbol:@"backward.fill" size:15 target:self action:@selector(previous)];
	_routeCircle = [UIView new];
	_routeCircle.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
	_routeCircle.userInteractionEnabled = NO;
	_route = [CPIconButton symbol:@"airplayaudio" size:17 target:self action:@selector(route)];
	for (UIView *view in @[_artwork, _name, _artist, _previous, _play, _next, _routeCircle, _route]) [self.content addSubview:view];
	[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CPMediaDidChange object:nil];
	self.accessibilityLabel = @"Đang phát";
	self.isAccessibilityElement = NO;
	[self refresh];
	return self;
}

- (void)play { CPTap(UIImpactFeedbackStyleLight); [CPMedia.shared togglePlay]; }
- (void)next { [CPMedia.shared next]; }
- (void)previous { [CPMedia.shared previous]; }
- (void)route { if (_routeTapped) _routeTapped(); }

- (void)refresh {
	CPMedia *media = CPMedia.shared;
	_name.text = media.hasTrack ? media.title : NotPlaying();
	_name.alpha = media.hasTrack ? 1 : 0.5;
	_artist.text = media.artist;
	SetArtwork(_artwork, media.artwork, 18);
	[_play setImage:CPSymbol(media.playing ? @"pause.fill" : @"play.fill", 20, UIImageSymbolWeightSemibold) forState:UIControlStateNormal];
	_next.alpha = _previous.alpha = media.hasTrack ? 1 : 0.4;
	_route.tintColor = media.routeName ? [UIColor colorWithRed:0.35 green:0.7 blue:1 alpha:1] : UIColor.whiteColor;
	[self setNeedsLayout];
}

- (void)layoutContent {
	CGSize size = self.bounds.size;
	CGFloat unit = CPUnit(), circle = CP_BADGE * unit;
	BOOL row = size.height < CP_PITCH * unit, wide = size.width > 2.5 * CP_PITCH * unit;
	_previous.hidden = row;
	_artist.hidden = row && _artist.text.length == 0;
	if (row) {
		CGFloat art = 45 * unit, mid = size.height / 2;
		_artwork.frame = CGRectMake(9 * unit, mid - art / 2, art, art);
		_artwork.layer.cornerRadius = 15 * unit;
		_routeCircle.frame = CGRectMake(size.width - 27 * unit - circle / 2, mid - circle / 2, circle, circle);
		_play.frame = CGRectMake(size.width - 105 * unit - 18, mid - 18, 36, 36);
		_next.frame = CGRectMake(size.width - 66 * unit - 15, mid - 18, 30, 36);
		CGFloat x = 64 * unit, width = CGRectGetMinX(_play.frame) - x - 6;
		if (_artist.hidden) {
			_name.frame = CGRectMake(x, mid - 10, width, 20);
		} else {
			_name.frame = CGRectMake(x, mid - 18, width, 19);
			_artist.frame = CGRectMake(x, mid + 1, width, 17);
		}
	} else {
		CGFloat art = (wide ? 62 : 46) * unit, inset = 14 * unit;
		_artwork.frame = CGRectMake(inset, inset, art, art);
		_artwork.layer.cornerRadius = 12 * unit;
		_routeCircle.frame = CGRectMake(size.width - inset - circle, inset, circle, circle);
		CGFloat x = wide ? CGRectGetMaxX(_artwork.frame) + 12 : inset;
		CGFloat y = wide ? inset + art / 2 - 19 : CGRectGetMaxY(_artwork.frame) + 6;
		CGFloat width = (wide ? CGRectGetMinX(_routeCircle.frame) - 8 : size.width - inset) - x;
		_name.frame = CGRectMake(x, y, width, 19);
		_artist.frame = CGRectMake(x, y + 19, width, 17);
		CGFloat mid = size.height - 26 * unit, gap = wide ? 74 * unit : 42 * unit;
		_play.frame = CGRectMake(size.width / 2 - 18, mid - 18, 36, 36);
		_previous.frame = CGRectMake(size.width / 2 - gap - 18, mid - 18, 36, 36);
		_next.frame = CGRectMake(size.width / 2 + gap - 18, mid - 18, 36, 36);
	}
	_routeCircle.layer.cornerRadius = circle / 2;
	_route.frame = _routeCircle.frame;
}

@end

// MARK: - Thẻ lớn

@implementation CPNowPlayingCard {
	UIView *_content, *_pill;
	UIImageView *_artwork, *_quiet, *_loud;
	UILabel *_name, *_artist, *_elapsed, *_remaining, *_routeLabel;
	UIImageView *_routeIcon;
	CPIconButton *_play, *_next, *_previous;
	CPBarSlider *_progress, *_volume;
	NSTimer *_timer;
}

+ (CGSize)preferredSize {
	return CGSizeMake(297 * CPUnit(), 536 * CPUnit());
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	_glass = [CPGlassView new];
	[self addSubview:_glass];
	_content = [UIView new];
	[self addSubview:_content];
	_artwork = ArtworkView(14);
	_name = Label(18, UIFontWeightSemibold, 1);
	_artist = Label(16, UIFontWeightRegular, 0.6);
	_elapsed = Label(12, UIFontWeightMedium, 0.5);
	_remaining = Label(12, UIFontWeightMedium, 0.5);
	_elapsed.font = _remaining.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
	_remaining.textAlignment = NSTextAlignmentRight;
	_previous = [CPIconButton symbol:@"backward.fill" size:25 target:self action:@selector(previous)];
	_play = [CPIconButton symbol:@"play.fill" size:36 target:self action:@selector(play)];
	_next = [CPIconButton symbol:@"forward.fill" size:25 target:self action:@selector(next)];
	_progress = [CPBarSlider new];
	[_progress addTarget:self action:@selector(tick) forControlEvents:UIControlEventValueChanged];
	[_progress addTarget:self action:@selector(seek) forControlEvents:UIControlEventEditingDidEnd];
	_progress.accessibilityLabel = @"Vị trí trong bài";
	_volume = [CPBarSlider new];
	[_volume addTarget:self action:@selector(volumeMoved) forControlEvents:UIControlEventValueChanged];
	_volume.accessibilityLabel = @"Âm lượng";
	_quiet = [[UIImageView alloc] initWithImage:CPSymbol(@"speaker.fill", 12, UIImageSymbolWeightMedium)];
	_loud = [[UIImageView alloc] initWithImage:CPSymbol(@"speaker.wave.3.fill", 12, UIImageSymbolWeightMedium)];
	_quiet.tintColor = _loud.tintColor = [UIColor colorWithWhite:1 alpha:0.55];
	_pill = [UIView new];
	_pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
	[_pill addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(route)]];
	_routeIcon = [[UIImageView alloc] initWithImage:CPSymbol(@"airplayaudio", 14, UIImageSymbolWeightSemibold)];
	_routeIcon.tintColor = UIColor.whiteColor;
	_routeLabel = Label(13, UIFontWeightSemibold, 1);
	[_pill addSubview:_routeIcon];
	[_pill addSubview:_routeLabel];
	for (UIView *view in @[_artwork, _name, _artist, _progress, _elapsed, _remaining, _previous, _play, _next, _quiet, _volume, _loud, _pill]) [_content addSubview:view];
	[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CPMediaDidChange object:nil];
	[self refresh];
	return self;
}

- (void)play { CPTap(UIImpactFeedbackStyleLight); [CPMedia.shared togglePlay]; }
- (void)next { [CPMedia.shared next]; }
- (void)previous { [CPMedia.shared previous]; }
- (void)route { if (_routeTapped) _routeTapped(); }
- (void)volumeMoved { CPMedia.shared.volume = _volume.value; }

- (void)seek {
	CPMedia *media = CPMedia.shared;
	if (media.duration > 0) [media seek:_progress.value * media.duration];
}

- (void)setActive:(BOOL)active {
	if (_active == active) return;
	_active = active;
	[_timer invalidate];
	_timer = nil;
	if (!active) return;
	__weak CPNowPlayingCard *weakSelf = self;
	_timer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) { [weakSelf tick]; }];
	[NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
	[self tick];
}

static NSString *Clock(NSTimeInterval time) {
	NSInteger seconds = (NSInteger)floor(time);
	if (seconds >= 3600) return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)seconds / 3600, (long)seconds / 60 % 60, (long)seconds % 60];
	return [NSString stringWithFormat:@"%ld:%02ld", (long)seconds / 60, (long)seconds % 60];
}

- (void)tick {
	CPMedia *media = CPMedia.shared;
	BOOL known = media.hasTrack && media.duration > 0;
	_progress.enabled = known;
	if (!known) {
		_progress.value = 0;
		_elapsed.text = _remaining.text = @"--:--";
		return;
	}
	if (!_progress.dragging) _progress.value = media.elapsed / media.duration;
	NSTimeInterval now = _progress.value * media.duration;
	_elapsed.text = Clock(now);
	_remaining.text = [@"-" stringByAppendingString:Clock(MAX(media.duration - now, 0))];
}

- (void)refresh {
	CPMedia *media = CPMedia.shared;
	_name.text = media.hasTrack ? media.title : NotPlaying();
	_name.alpha = media.hasTrack ? 1 : 0.5;
	_artist.text = media.artist;
	SetArtwork(_artwork, media.artwork, 72);
	_next.alpha = _previous.alpha = media.hasTrack ? 1 : 0.4;
	[_play setImage:CPSymbol(media.playing ? @"pause.fill" : @"play.fill", 36, UIImageSymbolWeightSemibold) forState:UIControlStateNormal];
	if (!_volume.dragging) _volume.value = media.volume;
	_routeLabel.text = media.routeName ?: UIDevice.currentDevice.model;
	[self tick];
	[self setNeedsLayout];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGSize size = self.bounds.size;
	CGFloat unit = CPUnit(), inset = 22 * unit, width = size.width - inset * 2;
	_glass.frame = _content.frame = self.bounds;
	_glass.radius = CP_RADIUS * unit;
	_artwork.frame = CGRectMake(inset, inset, width, width);
	CGFloat y = inset + width + 12 * unit;
	_name.frame = CGRectMake(inset, y, width, 23 * unit);
	_artist.frame = CGRectMake(inset, y + 23 * unit, width, 21 * unit);
	_progress.frame = CGRectMake(inset, 353 * unit - 10, width, 20);
	_elapsed.frame = CGRectMake(inset, 364 * unit, 80, 16);
	_remaining.frame = CGRectMake(size.width - inset - 80, 364 * unit, 80, 16);
	CGFloat mid = 413 * unit;
	_play.frame = CGRectMake(size.width / 2 - 28, mid - 28, 56, 56);
	_previous.frame = CGRectMake(size.width / 2 - 70 * unit - 28, mid - 28, 56, 56);
	_next.frame = CGRectMake(size.width / 2 + 70 * unit - 28, mid - 28, 56, 56);
	CGFloat volume = 462 * unit;
	_quiet.center = CGPointMake(inset + 6, volume);
	_loud.center = CGPointMake(size.width - inset - 8, volume);
	_volume.frame = CGRectMake(inset + 22, volume - 10, width - 48, 20);
	CGSize text = [_routeLabel sizeThatFits:CGSizeMake(160 * unit, 20)];
	CGFloat pill = MIN(text.width, 170 * unit) + 46, height = 30 * unit;
	_pill.frame = CGRectMake((size.width - pill) / 2, 500 * unit - height / 2, pill, height);
	_pill.layer.cornerRadius = height / 2;
	_routeIcon.center = CGPointMake(20, height / 2);
	_routeLabel.frame = CGRectMake(33, 0, pill - 44, height);
}

@end
