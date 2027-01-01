#import "CPTile.h"

typedef NS_ENUM(NSInteger, CPRadio) {
	CPRadioAirplane, CPRadioWiFi, CPRadioBluetooth, CPRadioAirDrop, CPRadioCellular, CPRadioHotspot, CPRadioVPN, CPRadioCount
};

extern NSString *const CPConnectDidChange;

// Trạng thái và thao tác của các nút kết nối. Mượn đúng các nút của mô-đun Kết nối có sẵn trong iOS, nên hành vi
// (ngắt Wi-Fi tới ngày mai, hỏi mật khẩu mạng, hạn chế của hồ sơ cấu hình...) y như bản gốc.
@interface CPConnect : NSObject
+ (instancetype)shared;
// module: bộ điều khiển của mô-đun Kết nối gốc; host: nơi gắn tạm menu gốc để lấy danh sách mạng, thiết bị
- (void)startWithModule:(UIViewController *)module host:(UIViewController *)host;
- (void)stop;
- (BOOL)supports:(CPRadio)radio;
- (BOOL)isOn:(CPRadio)radio;
- (BOOL)isAvailable:(CPRadio)radio;
- (NSString *)symbolFor:(CPRadio)radio;
- (NSString *)titleFor:(CPRadio)radio;
- (NSString *)statusFor:(CPRadio)radio;
- (UIColor *)colorFor:(CPRadio)radio;
- (void)toggle:(CPRadio)radio;
- (BOOL)hasMenu:(CPRadio)radio;
- (void)openMenu:(CPRadio)radio fromTile:(CPTileView *)tile inView:(UIView *)view;
- (void)closeMenu;
@property (nonatomic, readonly) BOOL menuOpen;
@end

// Gắn một ô với một nút kết nối.
@interface CPRadioTile : CPTileView
- (instancetype)initWithRadio:(CPRadio)radio;
@property (nonatomic, readonly) CPRadio radio;
@property (nonatomic, weak) UIView *menuHost;
@end

// Ô Kết nối 2x2 ở trang Yêu thích: ba nút lớn và cụm bốn nút nhỏ. Chạm chỗ trống thì mở bảng Kết nối.
@interface CPConnectTile : CPTileView
@property (nonatomic, weak) UIView *menuHost;
@end

// Trang Kết nối, cũng dùng cho bảng mở ra từ ô Kết nối.
@interface CPConnectPage : UIView
@property (nonatomic, weak) UIView *menuHost;
@property (nonatomic, readonly) NSArray<CPRadioTile *> *tiles;
+ (CGFloat)preferredHeight;
@end
