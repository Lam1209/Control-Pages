#import "CPTile.h"

// Ô Đang phát trong trang Yêu thích: 4x1, 2x2 hoặc 4x2.
@interface CPNowPlayingTile : CPTileView
@property (nonatomic, copy) void (^routeTapped)(void);
@end

// Thẻ lớn của trang Đang phát.
@interface CPNowPlayingCard : UIView
@property (nonatomic, copy) void (^routeTapped)(void);
@property (nonatomic, readonly) CPGlassView *glass;
@property (nonatomic) BOOL active;  // trang đang hiện: cập nhật thời gian mỗi nửa giây
+ (CGSize)preferredSize;
@end
