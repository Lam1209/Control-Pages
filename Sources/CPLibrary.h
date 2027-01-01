#import "CPCommon.h"

// Thư viện "Thêm nút": trượt lên từ mép dưới, liệt kê các nút chưa có trên trang.
@interface CPLibrary : UIView
@property (nonatomic, copy) BOOL (^picked)(NSString *identifier);  // trả về NO khi trang đã hết chỗ
@property (nonatomic, copy) void (^closed)(void);
- (void)open;
- (void)close;
- (void)reload;
@end
