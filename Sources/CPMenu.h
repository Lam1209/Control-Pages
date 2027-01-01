#import "CPTile.h"

@interface CPMenuEntry : NSObject
@property (nonatomic, copy) NSString *title, *subtitle;
@property (nonatomic, strong) UIImage *icon;   // bên phải: khóa, vạch sóng
@property (nonatomic) BOOL selected, busy;
@property (nonatomic) BOOL keepsOpen;          // chọn xong vẫn để menu mở (đang nối mạng, nối tai nghe)
@property (nonatomic, copy) void (^action)(void);
+ (instancetype)title:(NSString *)title action:(void (^)(void))action;
@end

// Menu của một ô: ô co thành giọt nước, trôi ra rồi nở thành menu; khi đóng thì chạy ngược lại.
@interface CPMenu : UIView
+ (instancetype)openFromTile:(CPTileView *)tile inView:(UIView *)host entries:(NSArray<CPMenuEntry *> *)entries;
@property (nonatomic, copy) NSArray<CPMenuEntry *> *entries;  // đổi được khi menu đang mở, khung tự co giãn theo
@property (nonatomic, copy) void (^closed)(void);
@property (nonatomic, readonly) BOOL closing;
- (void)close;
- (void)closeImmediately;
@end
