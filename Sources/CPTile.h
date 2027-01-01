#import "CPGlass.h"

// Vòng biểu tượng tròn, tô màu khi đang bật.
@interface CPBadge : UIView
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic) CGFloat symbolSize;     // theo tỉ lệ đường kính, mặc định 0,5
@property (nonatomic, getter=isOn) BOOL on;
@property (nonatomic) BOOL plain;             // không vẽ vòng nền
@property (nonatomic, strong) UIColor *onColor;
@end

// Một ô do tweak tự vẽ: nền kính, biểu tượng, tên và trạng thái. Tự đổi bố cục theo cỡ 1x1, 2x1, 4x1, 2x2.
@interface CPTileView : UIView
@property (nonatomic, readonly) CPGlassView *glass;
@property (nonatomic, readonly) UIView *content;
@property (nonatomic, readonly) CPBadge *badge;
@property (nonatomic, copy) NSString *symbol, *title, *subtitle;
@property (nonatomic, getter=isOn) BOOL on;
@property (nonatomic, strong) UIColor *onColor;
@property (nonatomic) BOOL available;         // mờ đi khi chức năng không dùng được
@property (nonatomic) BOOL showsChevron;      // dấu mũi tên lên xuống sau dòng trạng thái: ô có menu
@property (nonatomic, copy) void (^iconTapped)(CPTileView *tile);
@property (nonatomic, copy) void (^bodyTapped)(CPTileView *tile);  // nil thì chạm đâu cũng như chạm biểu tượng
@property (nonatomic, copy) void (^held)(CPTileView *tile);
@property (nonatomic, readonly) BOOL compact;  // ô 1x1
- (void)press:(BOOL)down;                     // ô sáng và phồng nhẹ
- (void)layoutContent;                        // lớp con tự xếp nội dung
@end
