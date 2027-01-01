# Control Pages

Mã nguồn tweak **Control Pages**: Trung tâm điều khiển nhiều trang kiểu iOS 18 và 26, cho iPhone chạy iOS 16. Có hai bản: **RootHide** và **rootless**.

Tác giả: **Law**. Made with Claude.

## Có gì

- **Ba trang trượt dọc:** Yêu thích, Đang phát, Kết nối. Vuốt lên hoặc xuống để đổi trang, hoặc chạm biểu tượng ở cạnh phải.
- **Sắp xếp:** ở trang Yêu thích, bấm dấu **+** hoặc nhấn giữ chỗ trống. Kéo để dời, nút trừ để xóa, khung góc để đổi cỡ, **Thêm nút** để mở thư viện. Chạm chỗ trống để xong.
- **Menu giọt nước** cho Wi-Fi, Bluetooth, AirDrop: chạm biểu tượng để bật tắt, chạm tên để mở menu.
- **Nền kính** của Liquid (Gl)ass nếu máy có cài, không thì dùng nền mờ của iOS.
- **Nút gốc vẫn là nút gốc:** tweak chỉ đổi chỗ đứng, không viết lại. Gỡ tweak ra thì Trung tâm điều khiển trở về như cũ.

## Cài đặt

Cần có: iPhone đang jailbreak trên iOS 16, **ElleKit** và **PreferenceLoader** cài từ Sileo.

1. Mở https://lam1209.github.io/Control-Pages/ trên iPhone, bấm **Thêm repo vào Sileo**. Hoặc trong Sileo, chọn **Nguồn**, bấm dấu **+** rồi dán địa chỉ đó.
2. Tìm **Control Pages** trong Sileo → cài → **Respring**.
3. Vào **Cài đặt → Control Pages** để bật tắt, ẩn bớt trang hoặc xếp lại từ đầu.

Hoặc mở **Releases** của repo này, tải đúng một file rồi chia sẻ sang Sileo:

- `Control-Pages_..._RootHide.deb`: Dopamine bản RootHide.
- `Control-Pages_..._Rootless.deb`: Dopamine, palera1n rootless.

Không dùng chung với tweak khác cũng đổi bố cục Trung tâm điều khiển.

## Nếu bị lỗi

- SpringBoard lỗi **2 lần liên tiếp** lúc khởi động hoặc lúc mở Trung tâm điều khiển thì tweak **tự tắt**, máy dùng lại bình thường. Muốn thử lại: bật công tắc trong **Cài đặt → Control Pages** rồi Respring.
- Gửi lỗi: mở Trung tâm điều khiển một lần, làm lại thao tác bị lỗi, rồi bấm **Gửi nhật ký** trong Cài đặt. Nhật ký không có mật khẩu hay tên mạng.

## Đã thử tới đâu

Mỗi lần sửa mã, GitHub tự chạy tweak trong SpringBoard của iPhone X ảo, iOS 16.4 (`Tests/thu.m`): mở, vuốt, chạm, kéo bằng sự kiện cảm ứng, đo vị trí từng ô, chụp ảnh, rồi cố ý làm sập SpringBoard hai lần để thử phần tự tắt.

Máy ảo **không có** Wi-Fi, Bluetooth, AirDrop, sóng di động, nhạc, và không cài được Liquid (Gl)ass. Những phần đó chỉ thử được trên máy thật.

## Các phần của mã

| File | Việc |
| --- | --- |
| `Sources/Tweak.m` | nối vào Trung tâm điều khiển của iOS |
| `Sources/CPStage.m` | ba trang, chuyển trang, biểu tượng trang, bảng Kết nối |
| `Sources/CPMenu.m` | menu giọt nước |
| `Sources/CPConnect.m` | các nút kết nối, mượn nút gốc của iOS |
| `Sources/CPNowPlaying.m`, `CPMedia.m` | ô và trang Đang phát |
| `Sources/CPEditor.m`, `CPLibrary.m` | sắp xếp và thư viện Thêm nút |
| `Sources/CPLayout.m`, `CPGrid.c` | bố cục và phép xếp lưới |
| `Sources/CPGlass.m` | nền kính |
| `Sources/CPSafety.m` | tự tắt khi lỗi liên tiếp |

Sửa một file trên GitHub rồi bấm **Commit changes** là GitHub tự build lại. Nhánh `main` thì đưa lên Releases và nguồn Sileo, nhánh khác chỉ build và chạy thử.

Kính lỏng là của tweak Liquid (Gl)ass (dylv.liquidass). Control Pages chỉ gọi tới nó khi máy có cài, không chép mã của nó.
