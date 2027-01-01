#import "CPMedia.h"
#import <AVFoundation/AVFoundation.h>
#import <dlfcn.h>

NSString *const CPMediaDidChange = @"CPMediaDidChange";

@implementation CPMedia {
	void (*_getInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
	void (*_getPlaying)(dispatch_queue_t, void (^)(Boolean));
	Boolean (*_send)(unsigned int, CFDictionaryRef);
	void (*_setElapsed)(double);
	void (*_register)(dispatch_queue_t);
	BOOL _started, _registered;
	NSTimeInterval _elapsedAtStamp, _rate;
	NSDate *_stamp;
	NSData *_artworkData;
	float _volume;
}

+ (instancetype)shared {
	static CPMedia *shared;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ shared = [self new]; });
	return shared;
}

- (instancetype)init {
	if (!(self = [super init])) return nil;
	void *remote = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
	if (remote) {
		_getInfo = dlsym(remote, "MRMediaRemoteGetNowPlayingInfo");
		_getPlaying = dlsym(remote, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
		_send = dlsym(remote, "MRMediaRemoteSendCommand");
		_setElapsed = dlsym(remote, "MRMediaRemoteSetElapsedTime");
		_register = dlsym(remote, "MRMediaRemoteRegisterForNowPlayingNotifications");
	}
	CPLog(@"Nhạc: thông tin=%d trạng thái=%d điều khiển=%d tua=%d", _getInfo != NULL, _getPlaying != NULL, _send != NULL, _setElapsed != NULL);
	return self;
}

- (id)volumeController {
	return CPGet(CPClass(@"AVSystemController"), @"sharedAVSystemController");
}

// Chỉ nghe thông báo khi Trung tâm điều khiển đang mở, đóng lại thì thôi để không tốn pin.
- (void)start {
	if (_started) return;
	_started = YES;
	if (!_registered && _register) {
		_registered = YES;
		_register(dispatch_get_main_queue());
	}
	NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
	for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"]) {
		[center addObserver:self selector:@selector(refresh) name:name object:nil];
	}
	[center addObserver:self selector:@selector(volumeChanged:) name:@"AVSystemController_SystemVolumeDidChangeNotification" object:nil];
	[center addObserver:self selector:@selector(changed) name:AVAudioSessionRouteChangeNotification object:nil];
	[self readVolume];
	[self refresh];
}

- (void)stop {
	_started = NO;
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)refresh {
	if (!_getInfo || !_getPlaying) return;
	__weak CPMedia *weakSelf = self;
	_getPlaying(dispatch_get_main_queue(), ^(Boolean playing) {
		CPMedia *self = weakSelf;
		if (!self) return;
		self->_playing = playing;
		self->_getInfo(dispatch_get_main_queue(), ^(CFDictionaryRef info) {
			[weakSelf apply:(__bridge NSDictionary *)info];
		});
	});
}

- (void)apply:(NSDictionary *)info {
	NSString *(^text)(NSString *) = ^NSString *(NSString *key) {
		id value = info[key];
		return [value isKindOfClass:NSString.class] && [value length] > 0 ? value : nil;
	};
	double (^number)(NSString *) = ^double(NSString *key) {
		id value = info[key];
		return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0;
	};
	_title = text(@"kMRMediaRemoteNowPlayingInfoTitle");
	_artist = text(@"kMRMediaRemoteNowPlayingInfoArtist");
	_hasTrack = _title != nil;
	_duration = number(@"kMRMediaRemoteNowPlayingInfoDuration");
	_elapsedAtStamp = number(@"kMRMediaRemoteNowPlayingInfoElapsedTime");
	_rate = number(@"kMRMediaRemoteNowPlayingInfoPlaybackRate");
	id stamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
	_stamp = [stamp isKindOfClass:NSDate.class] ? stamp : [NSDate date];
	NSData *data = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
	if (![data isKindOfClass:NSData.class] || data.length == 0) data = nil;
	if (data != _artworkData && ![data isEqualToData:_artworkData]) {
		_artworkData = data;
		_artwork = data ? [UIImage imageWithData:data] : nil;
	}
	[self changed];
}

- (void)changed {
	dispatch_async(dispatch_get_main_queue(), ^{
		[NSNotificationCenter.defaultCenter postNotificationName:CPMediaDidChange object:self];
	});
}

- (NSTimeInterval)elapsed {
	NSTimeInterval value = _elapsedAtStamp;
	if (_playing && _stamp) value += -_stamp.timeIntervalSinceNow * (_rate > 0 ? _rate : 1.0);
	return _duration > 0 ? CPClamp(value, 0, _duration) : MAX(value, 0);
}

- (void)command:(unsigned int)command {
	if (_send) _send(command, NULL);
}

- (void)togglePlay {
	[self command:2];
	_elapsedAtStamp = self.elapsed;
	_stamp = [NSDate date];
	_playing = !_playing;  // đổi nút ngay, iOS báo lại trạng thái thật sau đó
	[self changed];
}

- (void)next { [self command:4]; }
- (void)previous { [self command:5]; }

- (void)seek:(NSTimeInterval)time {
	if (!_setElapsed) return;
	_setElapsed(time);
	_elapsedAtStamp = time;
	_stamp = [NSDate date];
}

- (NSString *)routeName {
	AVAudioSessionPortDescription *port = AVAudioSession.sharedInstance.currentRoute.outputs.firstObject;
	if (!port || [port.portType isEqualToString:AVAudioSessionPortBuiltInSpeaker] || [port.portType isEqualToString:AVAudioSessionPortBuiltInReceiver]) return nil;
	return port.portName;
}

// MARK: Âm lượng

- (void)readVolume {
	id controller = [self volumeController];
	SEL sel = @selector(getVolume:forCategory:);
	float value = 0;
	if ([controller respondsToSelector:sel] && ((BOOL (*)(id, SEL, float *, id))objc_msgSend)(controller, sel, &value, @"Audio/Video")) _volume = value;
	else _volume = AVAudioSession.sharedInstance.outputVolume;
}

- (void)volumeChanged:(NSNotification *)note {
	dispatch_async(dispatch_get_main_queue(), ^{
		[self readVolume];
		[self changed];
	});
}

- (float)volume {
	return _volume;
}

- (void)setVolume:(float)volume {
	_volume = CPClamp(volume, 0, 1);
	id controller = [self volumeController];
	SEL sel = @selector(setVolumeTo:forCategory:);
	if ([controller respondsToSelector:sel]) ((BOOL (*)(id, SEL, float, id))objc_msgSend)(controller, sel, _volume, @"Audio/Video");
}

@end
