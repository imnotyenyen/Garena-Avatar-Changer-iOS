# Garena Avatar Changer cho iOS

Đổi ảnh đại diện Garena ngay trên iPhone. Giao diện SwiftUI, lõi Rust, **không cần máy Mac**: GitHub Actions build file IPA giúp bạn.

![iOS 16+](https://img.shields.io/badge/iOS-16%2B-black?logo=apple)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-7ACBFF)
![Rust](https://img.shields.io/badge/Core-Rust-B7410E?logo=rust)

<img src="docs/app-avatar.jpg" width="140" alt="Logo app">

Bản iOS do **Khổng Mạnh Yên (YOUNJ)** thực hiện, dựa trên [Garena-Avatar-Changer](https://github.com/Yakayna/Garena-Avatar-Changer) của Yakayna.

> [!WARNING]
> Dự án không chính thức, không liên kết với Garena. Chỉ dùng với tài khoản của chính bạn. Giao thức có thể thay đổi bất cứ lúc nào, và công cụ không chính thức có thể không nằm trong Điều khoản dịch vụ của Garena.

## Tính năng

- Chọn ảnh (kể cả HEIC), tự cắt giữa về 512 × 512.
- Hỗ trợ mã xác minh (captcha) của Garena.
- Giao diện sáng/tối, tự tối từ 18:00 đến 07:00.
- Tiếng Việt và tiếng Anh.

## Tự build IPA của riêng bạn

Bạn chỉ cần một tài khoản GitHub.

1. Bấm **Fork** ở góc trên trang repo này.
2. Trong repo vừa fork, mở tab **Actions** và bấm đồng ý bật workflow.
3. Chọn **Build IPA → Run workflow**.
4. Đợi đến khi có dấu tích xanh (có lúc phải xếp hàng chờ máy macOS).
5. Mở lần chạy đó, tải **GarenaAvatar-ipa** ở mục **Artifacts** rồi giải nén.

Bạn được file `GarenaAvatar-unsigned.ipa` (chưa ký).

## Cài vào iPhone

1. Trên máy tính, cài [Sideloadly](https://sideloadly.io) (Windows cần thêm iTunes bản tải từ Apple).
2. Cắm iPhone, bấm **Tin cậy**, kéo file IPA vào, nhập Apple ID rồi bấm **Start**.
3. Bật **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**.
4. Vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị** và tin cậy Apple ID của bạn.

Với Apple ID miễn phí, app hết hạn sau 7 ngày, bạn cài lại là được.

## Tuỳ biến thành app của bạn

Sửa xong thì commit, GitHub sẽ tự build lại.

| Muốn đổi | Sửa ở đâu |
| --- | --- |
| Tên app dưới biểu tượng | `CFBundleDisplayName` trong `ios/project.yml` |
| Mã định danh app | `PRODUCT_BUNDLE_IDENTIFIER` trong `ios/project.yml` |
| Biểu tượng app (1024 × 1024) | `ios/Assets.xcassets/AppIcon.appiconset/icon.png` |
| Logo trong app | `ios/Sources/logo.png` |
| Tên, liên hệ, thông tin ủng hộ, màu sắc | `ios/Sources/App.swift` |

## Lỗi thường gặp

- **`exit code 65`:** code Swift bị lỗi. Mở bước `xcodebuild` và tìm dòng có chữ `error:`.
- **`not acquired by Runner`:** GitHub đang thiếu máy, đợi rồi chạy lại.
- **Không còn máy Intel:** sửa `runs-on` trong `.github/workflows/ios.yml` thành `macos-latest`.

## Bảo mật

- App không ghi tài khoản hay mật khẩu vào máy.
- Dữ liệu gửi thẳng tới máy chủ Garena, không qua máy chủ trung gian. Một số kết nối tải ảnh và captcha dùng HTTP (không mã hoá).
- `vendor/sign_cos.wasm` là file đóng gói sẵn, không có mã nguồn. Nó chạy trong trình thông dịch, không có quyền truy cập tệp hay mạng.

## Cấu trúc

```text
src/                lõi Rust (src/ffi.rs là cầu nối sang Swift)
ios/                giao diện SwiftUI và cấu hình XcodeGen
vendor/             module ký gói tin
.github/workflows/  build IPA
```

## Giấy phép và ghi công

Mã nguồn gốc theo giấy phép [MIT](LICENSE) của Yakayna và cộng đồng. Khi fork, hãy giữ `LICENSE` và [NOTICE](NOTICE). `sign_cos.wasm` không thuộc MIT. Hình ảnh nhân vật trong app thuộc về tác giả gốc, không thuộc MIT.

Admin mong mọi người **không đem bản app này đi buôn bán**.

Liên hệ: [Zalo](https://zalo.me/0981309921) · Telegram `@younj_icloud`
