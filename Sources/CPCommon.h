// Phần dùng chung: nhật ký, cài đặt, móc hàm an toàn, số đo và lò xo chuyển động.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

#ifndef CP_VERSION
#define CP_VERSION "thử"
#endif

#define CP_DOMAIN CFSTR("com.law.controlpages")

// --- Nhật ký trong RAM, xuất ra từ Cài đặt
void CPLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
NSString *CPLogText(void);

// --- Gọi API riêng của iOS: luôn kiểm tra có hàm đó rồi mới gọi
id CPGet(id object, NSString *selector);                  // hàm trả về đối tượng, không tham số
id CPGet1(id object, NSString *selector, id argument);    // hàm trả về đối tượng, một tham số đối tượng
BOOL CPBool(id object, NSString *selector);
void CPCall(id object, NSString *selector);
void CPCallBool(id object, NSString *selector, BOOL value);
void CPCallObject(id object, NSString *selector, id value);
id CPIvar(id object, const char *name);
Class CPClass(NSString *name);

// Móc một hàm. Trả về NO và không đổi gì nếu lớp hoặc hàm không tồn tại.
BOOL CPHook(Class cls, NSString *selector, IMP replacement, IMP *original);

// --- Cài đặt
typedef struct {
	BOOL enabled;
	BOOL glass;       // dùng kính của Liquid (Gl)ass khi có
	BOOL nowPlaying;  // trang Đang phát
	BOOL connectivity;  // trang Kết nối
} CPPreferences;
extern CPPreferences CPPrefs;
void CPLoadPreferences(void);
id CPReadPreference(NSString *key);
void CPWritePreference(NSString *key, id value);

// --- Số đo (pt), đo từ video mẫu trên iPhone X rồi co theo bề ngang màn hình
#define CP_CELL 64.0
#define CP_GAP (43.0 / 3.0)       // 14,33
#define CP_PITCH (CP_CELL + CP_GAP)
#define CP_MARGIN 38.0
#define CP_TOP 125.0              // hàng đầu của trang Yêu thích
#define CP_PANEL_TOP 99.0         // bảng Kết nối mở ra từ ô Kết nối
#define CP_RADIUS 36.0            // bo góc ô 2x2
#define CP_BADGE 37.0             // vòng biểu tượng trong ô lớn
#define CP_BADGE_CENTER 32.0
#define CP_MENU_WIDTH 226.0
#define CP_MENU_ROW 44.0

CGFloat CPUnit(void);             // 1,0 trên iPhone X; máy rộng hơn thì to hơn
CGRect CPCellFrame(int x, int y, int w, int h);  // khung trong lưới, tính từ góc trên trái của lưới
CGFloat CPTileRadius(CGSize size);

UIImage *CPSymbol(NSString *name, CGFloat size, UIImageSymbolWeight weight);
void CPTap(UIImpactFeedbackStyle style);

// --- Chuyển động
// Chạy một khối lệnh mỗi khung hình cho tới khi khối trả về NO.
@interface CPTicker : NSObject
+ (instancetype)run:(BOOL (^)(CFTimeInterval dt))block;
- (void)stop;
@property (nonatomic, readonly) BOOL running;
@end

typedef struct { CGFloat value, velocity, target; } CPSpring;
// Lò xo có tần số góc w (rad/s) và độ tắt dần z (1 = không nảy).
void CPSpringStep(CPSpring *spring, CGFloat w, CGFloat z, CFTimeInterval dt);
BOOL CPSpringSettled(const CPSpring *spring, CGFloat epsilon);

static inline CGFloat CPClamp(CGFloat v, CGFloat lo, CGFloat hi) { return v < lo ? lo : v > hi ? hi : v; }
static inline CGFloat CPMix(CGFloat a, CGFloat b, CGFloat t) { return a + (b - a) * t; }
// 0 khi v <= lo, 1 khi v >= hi, ở giữa thì mượt
static inline CGFloat CPRamp(CGFloat v, CGFloat lo, CGFloat hi) { CGFloat t = CPClamp((v - lo) / (hi - lo), 0, 1); return t * t * (3 - 2 * t); }
