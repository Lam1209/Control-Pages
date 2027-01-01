#import "CPCommon.h"

// Tự tắt khi SpringBoard lỗi liên tiếp. Mỗi lúc dễ lỗi (vừa khởi động, đang mở Trung tâm điều khiển) để lại một dấu,
// qua được thì xóa. SpringBoard chết giữa chừng thì dấu còn đó, lần khởi động sau biết mà đếm.
@interface CPSafety : NSObject
+ (BOOL)allowsLaunch;          // gọi một lần lúc khởi động; NO thì không móc gì cả
+ (void)controlCenterWillOpen;
+ (void)controlCenterDidClose;
+ (NSString *)status;
@end
