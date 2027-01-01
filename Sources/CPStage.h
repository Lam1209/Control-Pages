#import "CPCommon.h"

@class CPTileView;

// Sân khấu của các trang: nằm trên lớp nút gốc trong Trung tâm điều khiển. Giữ ba trang, biểu tượng trang, nút + và nút
// nguồn, bảng Kết nối. Chỗ trống thì cho chạm xuyên qua, nên nút gốc và cử chỉ đóng của iOS vẫn chạy như cũ.
@interface CPStage : UIView
+ (instancetype)stageForController:(UIViewController *)overlay create:(BOOL)create;
@property (nonatomic, readonly, weak) UIViewController *controller;  // CCUIModularControlCenterOverlayViewController
@property (nonatomic, readonly) BOOL active;         // đang dọc và đã bật; nằm ngang thì trả lại bố cục gốc của iOS
@property (nonatomic, readonly) NSInteger page;
@property (nonatomic, readonly) BOOL editing;
@property (nonatomic, readonly) UIView *favorites;   // chứa các ô tự vẽ của trang Yêu thích
@property (nonatomic, readonly) NSDictionary<NSString *, CPTileView *> *tiles;
@property (nonatomic, readonly) CGPoint gridOrigin;  // góc lưới trên màn hình

- (void)opened;
- (void)closed;
- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;  // 0 = đóng, 1 = mở hẳn
- (void)modulesDidLayout;
- (void)modulesChanged;                              // iOS vừa nạp thêm hoặc bớt mô-đun
- (NSString *)identifierOfModule:(id)module;         // mô-đun hoặc khung chứa của nó -> tên
- (void)willExpand:(NSString *)identifier;
- (void)willCollapse:(NSString *)identifier;
- (void)didCollapse:(NSString *)identifier;
- (BOOL)blocksNativeGesture:(UIGestureRecognizer *)gesture;
- (void)layoutChanged:(BOOL)animated;                // bố cục đổi: xếp lại cả ô gốc lẫn ô tự vẽ

- (void)goToPage:(NSInteger)page animated:(BOOL)animated;
- (void)openPanel;
- (void)closePanel;

// Ô gốc đang nằm đâu trong cửa sổ bố cục của iOS. Trả về NO nếu để iOS tự tính.
- (BOOL)frame:(CGRect *)frame forModule:(NSString *)identifier inCollection:(UIView *)collection;
- (UIView *)moduleView:(NSString *)identifier;
- (NSArray<NSString *> *)moduleIdentifiers;
@end
