#import "CPCommon.h"
#import "CPGrid.h"

// Ô do tweak tự vẽ. Ô còn lại mang mã của mô-đun gốc iOS.
extern NSString *const CPItemConnect;   // thay cho mô-đun Kết nối gốc
extern NSString *const CPItemMedia;     // thay cho mô-đun Đang phát gốc
extern NSString *const CPNativeConnect, *const CPNativeMedia;

@interface CPItem : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic) CPCell cell;
@end

// Bố cục trang Yêu thích, lưu trong cài đặt của tweak. Không sửa danh sách nút của iOS,
// nên gỡ tweak ra là Trung tâm điều khiển trở về đúng như cũ.
@interface CPLayout : NSObject
@property (nonatomic, readonly) NSArray<CPItem *> *items;
@property (nonatomic, readonly) NSSet<NSString *> *hiddenIdentifiers;
+ (instancetype)shared;
- (void)load;
- (void)reset;
- (void)save;
// Các mô-đun gốc đang có trên máy, kèm cỡ gốc. Mô-đun mới thì tự xếp vào chỗ trống, mô-đun không còn thì bỏ qua lúc vẽ.
- (void)syncModules:(NSDictionary<NSString *, NSValue *> *)sizes order:(NSArray<NSString *> *)order;
- (BOOL)isVisible:(NSString *)identifier;
- (CPItem *)itemFor:(NSString *)identifier;
- (BOOL)place:(NSString *)identifier at:(CPCell)cell;   // dời hoặc đổi cỡ
- (BOOL)add:(NSString *)identifier width:(int)w height:(int)h;
- (void)remove:(NSString *)identifier;
- (NSArray<NSValue *> *)snapshot;
- (void)restore:(NSArray<NSValue *> *)snapshot;
@property (nonatomic, readonly) int rows;
+ (BOOL)isCustom:(NSString *)identifier;
+ (NSInteger)radioFor:(NSString *)identifier;      // số thứ tự CPRadio của ô kết nối lẻ, -1 nếu không phải
+ (NSArray<NSString *> *)customIdentifiers;
@end
