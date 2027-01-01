# KVietKey cho macOS — Kế hoạch sửa lỗi và tính năng mới

Ngày lập: 01/01/2027, dựa trên mã nguồn 1.0.0.

**Trạng thái:** giai đoạn 0 đến 4 đã xong phần mã và test tự động: cả 13 lỗi ở mục 2 và T1 đến T8 ở mục 3. Bản build là **1.0.1**. Spotlight đã thử bằng phím thật và đạt. **Chưa có kết quả thử** trong Chrome, Safari và các app khác, nên các lỗi ghi "chờ thử thật" chưa được coi là xong. Chỉ còn giai đoạn 5 (T9) chưa làm. Số dòng trong mục 2 là của mã trước khi sửa.

**Vấn đề cần giải quyết:** thỉnh thoảng, nhất là khi gõ nhanh, chữ tiếng Việt ra sai hoặc gõ bị khựng. Lỗi ít gặp và khó lặp lại.

## 1. Kết luận chính

- **Engine không chậm.** Mỗi phím mất khoảng 2 µs (p99 khoảng 10 µs), 44/44 test đều đạt.
- **Lỗi nhiều khả năng nằm ở lớp bắt và gửi phím.** Mọi việc đang chạy chung trên luồng giao diện: nhận phím, hỏi trình duyệt, chờ Electron, vẽ menu, lưu cài đặt. Một việc chậm thì phím phải chờ.
- **Nghi phạm số một khi gõ trong trình duyệt** là bước xử lý gợi ý tự hoàn thành (L1). Nó vừa có thể gây khựng, vừa có thể làm lặp chữ.
- **Có hai lỗi engine dễ bị nhầm là lỗi do gõ nhanh:** sửa lỗi bằng Backspace (L5) và từ tiếng Anh có chữ lặp (L6).
- **Chưa bắt được lỗi lúc nó xảy ra trên máy thật.** Vì vậy bước đầu tiên là thêm số đo, rồi sửa theo thứ tự ở mục 4.

## 2. Danh sách lỗi

Mức chắc chắn:
**Tái hiện** = đã chạy mô phỏng và thấy lỗi. **Đọc mã** = thấy rõ trong mã, chưa chạy trên app thật. **Nghi ngờ** = hợp lý nhưng cần số đo để xác nhận.

| # | Lỗi | Bạn sẽ thấy | Mức chắc chắn | Ưu tiên / trạng thái |
|---|---|---|---|---|
| L1 | Xử lý gợi ý trình duyệt chậm và dễ trượt | `được` → `dđưuươợc`, hoặc khựng | Tái hiện (mô phỏng) | Đã sửa mã, chờ thử thật |
| L2 | Bắt phím chạy trên luồng giao diện | Khựng ngắn khi máy bận, mở menu | Đọc mã | Đã sửa mã, chờ thử thật |
| L3 | Bộ đệm bị xóa giữa từ | `tiếng` → `tiêngs`, `việt` → `viêtj` | Tái hiện | Đã sửa |
| L4 | Phím tắt ⌃⇧ bị kích hoạt nhầm | Tự nhảy sang tiếng Anh | Tái hiện | Đã sửa |
| L5 | Sửa từ bằng Backspace làm mất khôi phục tiếng Anh | `server` → `sevẻr` | Tái hiện | Đã sửa |
| L6 | Từ tiếng Anh có chữ lặp bị mất chữ | `issue` → `isue`, `error` → `eror` | Tái hiện | Đã sửa |
| L7 | Thiếu ứng dụng trong danh sách tương thích | Lỗi chỉ ở Zalo, Claude, Postman… | Đọc mã | Đã sửa |
| L8 | Ô tìm kiếm Spotlight không được xử lý gợi ý | Lặp chữ giống L1 | Đọc mã | Đã sửa, đã thử thật |
| L9 | Hệ thống tắt bộ bắt phím mà app không đồng bộ lại | Một từ bị hỏng, hoặc ngừng gõ tiếng Việt | Tái hiện (mô phỏng) | Đã sửa |
| L10 | Mã phím mượn để gửi chữ trùng phím đang giữ | Thỉnh thoảng mất hẳn một cụm chữ | Nghi ngờ | Đã sửa mã, chờ thử thật |
| L11 | macOS cho app ngủ khi chạy nền | Khựng ở phím đầu sau lúc nghỉ | Nghi ngờ | Đã sửa mã, chờ thử thật |
| L12 | Ô mật khẩu: icon không báo đang tạm dừng | Icon vẫn là V nhưng không ra dấu | Nghi ngờ | Đã sửa mã, chờ thử thật |
| L13 | App mới luôn tự bật tiếng Việt | Đang tắt, sang app khác lại thành bật | Đọc mã | Đã sửa |

### L1. Xử lý gợi ý của trình duyệt

Ở trình duyệt, mỗi lần cần xóa chữ để thêm dấu, app hỏi trình duyệt xem có vùng nào đang bôi chọn không ([EventSender.swift:29](App/Input/EventSender.swift:29)).

- **Gây khựng:** có hai lần hỏi, mỗi lần chờ tối đa 50 ms, nên xấu nhất khoảng 100 ms cho một phím. Trong lúc đó mọi phím khác phải xếp hàng.
- **Gây sai chữ:** khi gõ nhanh, trình duyệt có thể chưa xử lý xong phím trước nên trả lời theo trạng thái cũ. Nếu bỏ sót gợi ý, lệnh xóa đầu tiên chỉ xóa phần gợi ý, và chữ bị lặp:

| Phím gõ | Ra sai | Đúng |
|---|---|---|
| `dduwowcj` | `dđưuươợc` | `được` |
| `vieetj` | `vieêệt` | `việt` |
| `nhaf` | `nhaà` | `nhà` |

- **Rủi ro ngược lại:** nếu câu trả lời cũ nói "đang có vùng chọn" trong khi đã hết, app gửi phím xóa xuôi và có thể mất một ký tự bên phải con trỏ.

**Đã sửa:**
1. Không còn hỏi ứng dụng nào trong lúc xử lý phím. Ô đang focus được dò ở luồng nền sau mỗi lần click, phím tắt, Return, Tab, Esc hoặc đổi app ([FocusTracker.swift](App/Input/FocusTracker.swift)). Riêng ⌘L, ⌘T, ⌘N được đoán trước để gõ ngay vẫn đúng.
2. Ở thanh địa chỉ, app gửi một ký tự tạm (U+202F) để thay phần gợi ý rồi xóa thêm một lần. Không còn dùng phím xóa xuôi nên không thể mất ký tự bên phải con trỏ.
3. Ô nhập trong trang web không bị áp cách này.

Đã kiểm tra bằng thanh địa chỉ giả tự điền gợi ý, chưa kiểm tra trên trình duyệt thật. Cách này đang bật theo công tắc "Sửa lỗi lặp chữ do gợi ý" trong mục Nâng cao. **Phải thử đạt trên Chrome, Safari và Edge thật trước khi phát hành 1.0.1 rộng rãi**, nếu không thì tắt mặc định.

### L2. Bắt phím trên luồng giao diện

Bộ bắt phím gắn vào luồng chính ([EventTapManager.swift:36](App/Input/EventTapManager.swift:36)). Các việc sau cùng chặn phím:

- Vẽ menu và cửa sổ cài đặt, cập nhật icon.
- Lưu cài đặt và phát âm thanh mỗi lần chuyển Việt/Anh.
- Quét danh sách cửa sổ khi bật "Tự tắt khi toàn màn hình".
- Chờ Electron ([EventSender.swift:34](App/Input/EventSender.swift:34)): cài 1,5 ms nhưng đo thực tế khoảng 1,9 ms mỗi bước. Phím nặng nhất trong bộ thử có 8 bước, tức khoảng 15 ms.

**Đã sửa:** bộ bắt phím chạy trên luồng riêng ưu tiên cao, dùng bản chụp cài đặt; lưu cài đặt, âm thanh và giao diện đẩy về luồng chính. Test cho thấy luồng giao diện bị kẹt hẳn thì vẫn gõ và chuyển V/E được. Độ trễ chờ Electron vẫn còn nhưng không còn chặn giao diện.

### L3. Bộ đệm bị xóa giữa từ

App xóa từ đang gõ mỗi khi có thông báo đổi app, đổi Space hoặc đổi **bất kỳ** cài đặt nào ([InputController.swift:76](App/Input/InputController.swift:76), [dòng 82](App/Input/InputController.swift:82)). Thông báo đổi app đến trễ, nên nếu bạn ⌘Tab rồi gõ ngay thì bộ đệm bị xóa khi đã gõ vài chữ.

Mô phỏng xóa ở mọi vị trí trong 16 từ: **49/85 trường hợp ra sai**.

**Đã sửa:** đổi cài đặt chỉ xóa từ khi cách gõ thật sự đổi. Khi có thông báo đổi app, từ bắt đầu trong vòng 1 giây sau ⌘Tab, click hoặc Return được giữ lại vì nó thuộc về app mới. Nếu app khác tự giành focus thì vẫn xóa, để không xóa nhầm chữ ở app đó.

### L4. Phím tắt ⌃⇧ bị kích hoạt nhầm

Khi đã giữ ⌃⇧, mọi thay đổi phím bổ trợ đều tính là "đã bấm phím tắt" ([InputController.swift:127](App/Input/InputController.swift:127)):

| Thao tác | Số lần chuyển V/E | Đúng ra |
|---|---|---|
| ⌘⇧⌃4 (chụp màn hình), bấm ⌘ trước | 1 | 0 |
| ⌃⇧⌘4, bấm ⌘ sau cùng | 2 | 0 |
| ⌃⇧ + click chuột | 1 | 0 |

Trạng thái sai còn được nhớ theo app, nên lần sau mở lại app đó vẫn là tiếng Anh.

**Đã sửa ở cả hai bản:** có thêm phím bổ trợ, phím thường hoặc click thì hủy, và bỏ qua cho tới khi nhả hết phím. Vẫn chuyển ngay khi nhả phím đầu tiên như cũ (không đợi nhả hết) để không bị trễ.

### L5. Sửa từ bằng Backspace

Sau Backspace, app bỏ các phím gốc đã nhớ và ngừng khôi phục tiếng Anh ([Engine.swift, `backspace()`](Packages/VietEngine/Sources/VietEngine/Engine.swift:118)).

- Gõ `serc⌫ver` ra `sevẻr`, đúng ra là `server`.
- Gõ `windoe⌫ws` ra `ưindớ`, đúng ra là `windows`.

**Đã sửa ở cả hai bản:** sau mỗi lần xóa, app tìm lại chuỗi phím gốc của phần còn lại bằng cách bỏ bớt phím rồi gõ thử lại (p99 dưới 0,2 ms). Sửa kèm lỗi lệch màn hình: `thuowng⌫⌫r` trước đây ra `thưở`.

### L6. Từ tiếng Anh có chữ lặp

Gõ lặp phím dấu được hiểu là "hủy dấu", và khi đã hủy thì app không khôi phục nữa ([Engine.swift, `processBreak()`](Packages/VietEngine/Sources/VietEngine/Engine.swift:103)).

- `issue` → `isue`, `error` → `eror`, `array` → `aray`, `tomorrow` → `tômrơ`, `password` → `păsỏd`.

**Đã sửa ở cả hai bản, khác với dự định ban đầu.** Quy tắc chung sẽ làm hỏng mẹo gõ `tesst` để ra `test`, nên app dùng danh sách từ tiếng Anh có chữ lặp ([EnglishWords.swift](Packages/VietEngine/Sources/VietEngine/EnglishWords.swift)), nhận cả dạng thêm đuôi như `issues`, `assigned`.

Không đưa `off`, `ass`, `hiss` vào danh sách vì nhiều người gõ chúng để ra `of`, `as`, `his`. Từ chưa có trong danh sách vẫn mất chữ như cũ.

### L7. Thiếu ứng dụng trong danh sách tương thích

Các app sau trên máy bạn là Electron nhưng chưa có trong [AppMonitor.swift:61](App/AppMonitor.swift:61), nên không được áp độ trễ tương thích: **Zalo, Claude, Postman, Termius, pgAdmin 4, OpenLens**.

Danh sách trình duyệt cũng thiếu Cốc Cốc, Opera GX, Zen.

**Đã sửa:** nhận diện Electron qua framework bên trong app, và trình duyệt qua việc đăng ký mở liên kết https. Đã kiểm tra đúng với sáu app trên cùng Chrome, Safari, VS Code trên máy bạn. Chỉnh độ trễ riêng từng app để lại cho T4.

### L8 đến L13

- **L8, Spotlight:** Spotlight không đổi app phía trước, nên app áp nhầm quy tắc của app trước đó. **Đã sửa:** nhận ra Spotlight (đoán ngay khi bấm ⌘Space), xử lý gợi ý như L1, bỏ bảng mã riêng và độ trễ của app phía sau. Chế độ V/E vẫn giữ theo app phía sau như trước.
  - **Sửa lần hai (người dùng báo `tieêng vieêt` trên macOS 27):** lần đầu không có tác dụng vì từ macOS 27 khung Spotlight do `Siri AI.app` (`com.apple.campo`) vẽ. Nay app nhận ra khung này qua danh sách cửa sổ đang hiện. Gợi ý ở đây hiện lại sau mọi ký tự gõ thêm, nên ký tự tạm không đủ: app gửi một phím xóa xuôi trước. Nếu con trỏ đã bị dời thì dùng lại ký tự tạm để không mất chữ bên phải. **Người dùng đã thử trên Spotlight thật (macOS 27): ra đúng chữ.**
- **Gõ móc một lần:** `dduwocj`, `nguwoif`, `thuwongf` trước đây không ra chữ ở mọi app. Nay `o` sau `ư` tự thành `ơ`, ở cả hai bản. Từ tiếng Anh như `two`, `word` không bị ảnh hưởng.
- **L9, bộ bắt phím bị tắt:** app bật lại nhưng không xóa bộ đệm cũ ([EventTapManager.swift:51](App/Input/EventTapManager.swift:51)). Log 3 ngày gần nhất trên máy bạn không có lần nào, nên đây **chưa phải nghi phạm chính**. **Đã sửa:** xóa bộ đệm khi bị tắt, kiểm tra mỗi 5 giây và sau khi máy thức dậy, tự bắt phím lại khi quyền Trợ năng được cấp lại. Từ đang gõ đúng lúc đó vẫn có thể hỏng.
- **L10, mã phím mượn:** mã phím đầu tiên được mượn là `J`, cũng là phím dấu nặng ([EventSender.swift:13](App/Input/EventSender.swift:13)). Khi máy trễ, trạng thái phím thật và luồng sự kiện có thể lệch nhau. **Đã sửa:** tự theo dõi phím nhấn/nhả theo luồng sự kiện, và đẩy `J F X R` xuống cuối danh sách.
- **L11, app ngủ nền:** chưa có khai báo nào ngăn App Nap. **Đã sửa:** khai báo `ProcessInfo.beginActivity` khi đang bắt phím, máy vẫn ngủ được bình thường. Hiệu quả chưa đo, cần so số liệu Chẩn đoán.
- **L12, ô mật khẩu:** trạng thái chỉ được kiểm tra khi có phím, nhưng lúc đó hệ thống có thể không gửi phím cho app. **Đã sửa:** kiểm tra thêm khi đổi app, đổi ô nhập và mỗi 5 giây; menu hiện tên app liên quan. Tên này chỉ là gợi ý: khi thử, macOS báo app mẹ chứ không phải tiến trình thật sự bật chế độ bảo mật.
- **L13, app mới:** giá trị mặc định luôn là bật ([InputController.swift:90](App/Input/InputController.swift:90)). **Đã sửa:** thêm lựa chọn trong trang Ứng dụng, mặc định tắt để không đổi thói quen hiện có.

## 3. Đề xuất tính năng mới

Xếp theo lợi ích cho người viết tiếng Việt xen tiếng Anh và hay dùng công cụ lập trình.

| # | Tính năng | Lợi ích | Công sức | Đề xuất |
|---|---|---|---|---|
| T1 | Gõ xen tiếng Anh thông minh | Bớt phải chuyển V/E liên tục | Lớn | **Làm trước** |
| T2 | Sửa dấu từ vừa gõ xong | Xóa dấu cách là gõ tiếp được dấu | Vừa | **Làm trước** |
| T3 | Trang Chẩn đoán | Tìm được nguyên nhân lỗi hiếm gặp | Vừa | **Làm trước** |
| T4 | Hồ sơ theo app tự nhận diện | Ít phải chỉnh tay | Vừa | **Làm trước** |
| T5 | Gõ tắt nâng cao | Nhập nhanh ngày giờ, mẫu câu nhiều dòng | Vừa | Nên làm |
| T6 | Công cụ văn bản nhanh | Bỏ dấu, tạo slug, đổi hoa/thường, chuyển mã | Nhỏ | Nên làm |
| T7 | Báo V/E gần con trỏ khi chuyển | Biết ngay đang ở chế độ nào | Nhỏ | Nên làm |
| T8 | Sao lưu và chuyển cài đặt | Dùng chung giữa máy Mac và Windows | Nhỏ | Nên làm |
| T9 | Chế độ InputMethodKit | Không cần gửi phím xóa | Rất lớn | Nghiên cứu sau |

### T1. Gõ xen tiếng Anh thông minh

Trong danh sách 206 từ tiếng Anh tôi tự chọn để thử, **64 từ bị biến đổi sai** với cài đặt mặc định: `data` → `dât`, `keep` → `kêp`, `test` → `tét`. Đây không phải tỷ lệ trên văn bản thật.

- **Phím khôi phục:** một phím tắt đổi từ vừa gõ giữa bản có dấu và phím gốc. Làm trước vì đơn giản và luôn đúng ý bạn.
- **Từ điển nhỏ có sẵn trong app:** tự trả lại tiếng Anh khi kết quả tiếng Việt không có nghĩa, như `dât`, `kêp`.
- **Không tự đoán từ nhập nhằng:** `car`/`cả`, `of`/`ò`, `list`/`lít` đều hợp lệ, nên để phím khôi phục xử lý.
- **Danh sách riêng:** thêm từ bạn muốn luôn giữ nguyên.

**Đã làm:** phím khôi phục là ⌃⌥Z (đổi được). Từ điển lọc bằng từ điển tiếng Anh và tiếng Việt của macOS. Trong 206 từ thử, số từ sai giảm từ 64 xuống 41, và 41 từ này đều trùng từ tiếng Việt thật. Kiểm tra vét cạn 6.015 âm tiết tiếng Việt với 16.168 cách gõ: không âm tiết nào hỏng vì từ điển.

### T2. Sửa dấu từ vừa gõ xong

Trước đây `tieeng ⌫s` ra `tiêngs`. Nay app nhớ từ gần nhất trong bộ nhớ, và khi bạn xóa dấu cách thì nạp lại từ đó để ra `tiếng`. Từ này bị quên ngay khi click, di chuyển con trỏ hoặc đổi app.

### T3. Trang Chẩn đoán

- Độ trễ bắt phím (trung bình, p99, lớn nhất), số lần bộ bắt phím bị tắt, số lần bộ đệm bị xóa.
- App đang giữ chế độ nhập bảo mật, bộ gõ khác đang chạy, nguồn nhập của macOS có phải tiếng Việt không.
- Ô gõ thử và nút xuất báo cáo. **Báo cáo chỉ có số liệu, không có nội dung gõ.**

### T4. Hồ sơ theo app

Tự nhận diện loại app (L7), cho chỉnh độ trễ và cách gửi phím từng app, kèm gợi ý sẵn: Terminal và trình soạn mã mặc định tiếng Anh.

### T5 đến T9

T5 đến T8 đã làm, khác hoặc rõ hơn đề xuất ở vài điểm: xuống dòng trong gõ tắt gửi bằng ⇧Return để không gửi nhầm tin nhắn; gõ tắt có `{con trỏ}` thì không thêm dấu cách; phím tắt mở công cụ văn bản mặc định chưa đặt; file sao lưu từ hệ khác không ghi đè phím tắt và quy tắc app. Biến có: `{ngày}`, `{giờ}`, `{thứ}`, `{clipboard}`, `{con trỏ}`.

- **T5:** biến `{ngày}`, `{giờ}`, `{clipboard}`, nội dung nhiều dòng, vị trí con trỏ sau khi mở rộng, nhập danh sách từ EVKey và OpenKey.
- **T6:** mở rộng mục "Chuyển mã văn bản đã copy" sẵn có, thêm phím tắt.
- **T7:** bảng nhỏ tự ẩn, tắt được.
- **T8:** xuất/nhập một file gồm cài đặt, gõ tắt và quy tắc app.
- **T9:** cách gõ chính thống của macOS, giải quyết tận gốc L1 và L8 vì không phải gửi phím xóa. Đổi lại phải viết lại lớp nhập liệu, nên chỉ làm nếu giai đoạn 1 và 2 chưa đủ.

## 4. Thứ tự thực hiện

| Giai đoạn | Nội dung | Xong khi |
|---|---|---|
| 0. Đo (**xong mã, chờ số đo**) | Bộ đếm độ trễ và sự kiện (lõi của T3) | Có số đo từ vài ngày dùng thật |
| 1. Sửa nhanh (**xong mã**) | L3, L4, L5, L6, L7, L9, L13 | Mỗi lỗi có test hồi quy, bảng ở mục 2 ra đúng |
| 2. Sửa độ trễ (**xong mã, chờ thử thật**) | L2, L1, L8, L10, L11, L12 | Đạt các ngưỡng ở mục 5 |
| 3. Phát hành 1.1 (**xong mã, gộp vào 1.0.1**) | T2, T3, T4, phím khôi phục của T1 | Chạy đủ bộ kiểm thử phím thật |
| 4. Bản 1.2 (**xong mã, gộp vào 1.0.1**) | Từ điển T1, T5 đến T8 | Danh sách 206 từ giảm rõ số từ sai, không hỏng từ tiếng Việt nào |
| 5. Nghiên cứu | T9 | Có bản thử và quyết định làm hay không |

Giai đoạn 1 đi trước giai đoạn 2 vì thay đổi nhỏ, ít rủi ro và có thể xử lý một phần lớn lỗi bạn đang gặp.

Sửa engine (L5, L6, T1, T2) phải làm ở cả Swift và C#, rồi xuất lại test vector để hai bản gõ giống nhau.

## 5. Kiểm thử

**Ngưỡng cần đạt** (mục tiêu đề xuất, chỉnh lại sau khi có số đo giai đoạn 0):
- Xử lý một phím: p99 dưới 2 ms ở app thường, dưới 20 ms ở Electron. Test giả lập đạt dưới 0,5 ms ở app thường (không tính thời gian gửi phím); số đo thật xem trong Chẩn đoán.
- Không còn lệnh hỏi app khác trong lúc xử lý phím. **Đạt.**
- Gõ văn bản mẫu 4.106 ký tự ở nhịp 4, 8 và 30 ms, có chồng phím: 0 chỗ khác.

**Đã có:** test `InputController` bằng phím giả lập trong `--selftest` ([InputSelfTest.swift](App/InputSelfTest.swift)), test hồi quy engine chạy trên cả Swift và C#.

**Cần bổ sung:**
- Bài thử phím thật trong Chrome, Safari, Zalo, VS Code, Claude và Spotlight. Hiện chỉ có TextEdit và ô trong chính app.
- Bài thử khi máy tải nặng và khi đổi app liên tục.

**Chưa chạy khi lập kế hoạch:** các bài gõ phím thật trong `tools/stress`, vì chúng thoát KVietKey đang chạy và chiếm bàn phím. Thời gian hỏi trình duyệt ở L1 cũng chưa đo được vì cần quyền Trợ năng.

**Thử tay cho giai đoạn 2** (gõ nhanh, liền tay):

| Ở đâu | Làm gì | Phải ra |
|---|---|---|
| Chrome, Safari, Edge | ⌘L rồi gõ ngay `dduwowcj vieetj` | `được việt`, không lặp chữ |
| Chrome | Click giữa một địa chỉ có sẵn rồi gõ `vieetj` | Chữ bên phải con trỏ còn nguyên |
| Google Docs, ô tìm kiếm trong trang | Gõ một câu tiếng Việt | Đúng, không nháy |
| Spotlight | ⌘Space rồi gõ ngay `tieengs vieetj dduwocj` | `tiếng việt được` |
| Zalo, Claude, VS Code | Gõ một câu dài | Đúng, không khựng |
| App bất kỳ | Gõ trong lúc mở menu KVietKey và cửa sổ Cài đặt | Phím không bị chờ |
| Ô mật khẩu | Click vào ô | Icon có gạch chéo trong vài giây |
| App bất kỳ | Gõ `car `, bấm ⌃⌥Z | `cả` đổi thành `car`, bấm lại thì đổi về |
| Zalo, Slack | Gõ tắt có nhiều dòng | Xuống dòng, không gửi tin |
| App bất kỳ | Bấm ⌃⇧ | Bảng V/E hiện gần con trỏ rồi tự ẩn |

## 6. Ghi lại khi gặp lỗi

Mở **Cài đặt → Chẩn đoán** và bấm "Sao chép báo cáo". Số liệu lưu ở `~/Library/Application Support/KVietKey/stats.json`, chỉ có số đếm, thời gian và mã các app bị chậm.

Lần tới gặp lỗi, ba thông tin này giúp khoanh vùng nhanh nhất:

1. **Đang ở app nào**, ô nào (thanh địa chỉ, khung chat, trình soạn mã).
2. **Gõ gì và ra gì**, ví dụ muốn `được` mà ra `dđược`.
3. **Ngay trước đó làm gì**: đổi app, chụp màn hình, xóa chữ, máy vừa thức dậy.

| Dấu hiệu | Nghĩ tới |
|---|---|
| Chữ bị lặp trong trình duyệt | L1, L8 |
| Chữ cái dấu còn nguyên ở cuối (`viêtj`) | L3 |
| Tự nhiên không ra dấu nữa | L4, L9, L12 |
| Mất hẳn vài chữ | L10 |
| Khựng rồi chữ ra dồn một lúc | L2, L1, L11 |
| Chỉ sai ở từ tiếng Anh | L5, L6, T1 |
