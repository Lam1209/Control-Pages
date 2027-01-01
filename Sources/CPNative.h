#import "CPCommon.h"

// Thông tin và phần trang trí cho các mô-đun gốc của iOS.
@interface CPNative : NSObject
+ (NSString *)nameOf:(NSString *)identifier;
+ (UIImage *)iconOf:(NSString *)identifier;              // biểu tượng trong Cài đặt của mô-đun
+ (NSArray<NSString *> *)availableIdentifiers;           // mọi mô-đun máy này dùng được, kể cả chưa bật
+ (void)enable:(NSString *)identifier;                   // thêm vào Trung tâm điều khiển của iOS nếu chưa có
// Cỡ cho phép của một ô, mỗi phần tử là CGSize (số cột, số hàng)
+ (NSArray<NSValue *> *)sizesFor:(NSString *)identifier controller:(UIViewController *)container current:(CGSize)current;
// Ô nút gốc rộng hơn 1x1: dời biểu tượng sang trái và ghi tên bên cạnh
+ (void)decorate:(UIView *)moduleView controller:(UIViewController *)container identifier:(NSString *)identifier width:(int)w height:(int)h;
+ (void)buttonStateChanged:(UIView *)buttonView;
@end
