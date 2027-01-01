#import "CPCommon.h"

extern NSString *const CPMediaDidChange;

// Bài đang phát và âm lượng, lấy từ MediaRemote và AVSystemController của iOS.
@interface CPMedia : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSString *title, *artist;
@property (nonatomic, readonly) UIImage *artwork;
@property (nonatomic, readonly) BOOL playing, hasTrack;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) NSTimeInterval elapsed;  // tính tới đúng lúc gọi
@property (nonatomic) float volume;
@property (nonatomic, readonly) NSString *routeName;     // tên loa đang dùng, nil nếu là iPhone
- (void)start;
- (void)stop;
- (void)togglePlay;
- (void)next;
- (void)previous;
- (void)seek:(NSTimeInterval)time;
@end
