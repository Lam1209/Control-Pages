#import "CPCommon.h"

@class CPStage, CPItem;

// Chế độ sắp xếp trang Yêu thích: kéo để dời, nút trừ để xóa, khung góc để đổi cỡ, "Thêm nút" để mở thư viện.
@interface CPEditor : UIView
- (instancetype)initWithStage:(CPStage *)stage;
@property (nonatomic, copy) void (^finished)(void);
- (void)begin;
- (void)finish;
- (void)modulesChanged;                        // iOS vừa nạp thêm hoặc bớt mô-đun
- (BOOL)owns:(NSString *)identifier;           // ô đang được ngón tay kéo, sân khấu đừng đặt lại chỗ
- (CPItem *)frozenCellFor:(NSString *)identifier;  // ô gốc đang kéo thì giữ khung cũ cho tới khi thả
@end
