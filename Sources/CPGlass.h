#import "CPCommon.h"

// Nền kính của một ô hoặc của menu. Dùng kính của Liquid (Gl)ass nếu máy có, không thì dùng nền mờ của iOS.
@interface CPGlassView : UIView
@property (nonatomic) CGFloat radius;
@property (nonatomic) CGFloat glow;      // 0..1: sáng lên khi chạm
@property (nonatomic) CGFloat fill;      // 0..1: phủ trắng khi nút đang bật
@property (nonatomic) BOOL morphing;     // đang đổi hình liên tục: bo góc tròn đều, không tính lại kính mỗi khung hình
- (instancetype)initOverTiles:(BOOL)solid; // nằm đè lên các ô khác: làm mờ cả ô bên dưới. solid = luôn dùng nền mờ của iOS
+ (NSString *)kind;                      // tên loại nền đang dùng, để ghi nhật ký
@end
