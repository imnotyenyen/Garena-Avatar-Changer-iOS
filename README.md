# Garena Avatar Changer

Đổi avatar Garena trên Android — gọn nhẹ, không cần root, Termux, Node.js hay cài thêm gói nào.

[![Tải APK](https://img.shields.io/badge/APK-v1.0.0-E8894A?logo=android&logoColor=white)](https://github.com/Yakayna/Garena-Avatar-Changer/releases/latest)
![Android 9+](https://img.shields.io/badge/Android-9%2B%20(API%2028)-3DDC84?logo=android&logoColor=white)
![Rust core](https://img.shields.io/badge/Core-Rust-B7410E?logo=rust&logoColor=white)
![UI](https://img.shields.io/badge/UI-Compose%20%2B%20Miuix-FF7A45)
![License](https://img.shields.io/badge/License-MIT-blue)

<img src="docs/app-avatar.jpg" width="150" align="right" alt="Ảnh đại diện của Garena Avatar Changer" />

**Một ứng dụng Android duy nhất.** Mở app, chọn ảnh, nhập tài khoản và mật khẩu Garena, bấm
**Đổi avatar**. Toàn bộ phần khó — đăng nhập, ký gói tin, tải ảnh lên Garena — nằm trong lõi
Rust biên dịch sẵn trong APK. Giao diện dùng Jetpack Compose và thư viện
[Miuix](https://github.com/compose-miuix-ui/miuix) theo phong cách HyperOS.

> [!WARNING]
> **Đây là dự án không chính thức**, không liên kết với Garena. Chỉ dùng với tài khoản của chính
> bạn. Giao thức có thể thay đổi bất cứ lúc nào và việc dùng công cụ không chính thức có thể
> không nằm trong Điều khoản dịch vụ của Garena — hãy cân nhắc trước khi dùng.

<p align="center">
  <img src="docs/screenshot-main.png" width="310" alt="Giao diện Garena Avatar Changer trên Xiaomi Mi 10S, chế độ tối" />
  <br />
  <sub>Ảnh chụp trên Xiaomi Mi 10S (Android 15), chế độ tối.</sub>
</p>

## Tính năng

- **Chỉ một APK**: không cần cài Python, Node.js, Termux hay module root.
- **Ba bước**: chọn ảnh → nhập tài khoản/mật khẩu → đổi avatar.
- **Tối ưu ảnh tự động**: xoay theo EXIF, cắt vuông ở giữa, đưa về 512 × 512 px trước khi tải lên.
  Hỗ trợ JPG, PNG, WebP, GIF, BMP; ảnh HEIC/HEIF hoặc ảnh quá lớn được xử lý qua bộ giải mã của Android.
- **Xác minh Garena**: nếu máy chủ yêu cầu captcha, app hiện đúng ảnh xác minh và cho nhập lại.
- **Giao diện Miuix**: theo sáng/tối của hệ thống, thẻ bo tròn, trường nhập, nút và hộp thoại Miuix.
- **Không lưu thông tin đăng nhập xuống thiết bị**: không ghi mật khẩu ra tệp, không
  SharedPreferences, không log, không analytics, không quảng cáo. Mật khẩu bị xoá khỏi màn hình
  sau khi thành công.
- **Không xin quyền thừa**: chỉ `INTERNET`; ảnh được chọn qua trình chọn ảnh của hệ thống nên
  không cần quyền đọc bộ nhớ.

## Tải và dùng

1. Tải APK ở mục [**Releases**](https://github.com/Yakayna/Garena-Avatar-Changer/releases/latest).
2. Mở APK và cho phép cài đặt từ nguồn này nếu Android hỏi.
3. Mở **Garena Avatar**, chạm **Chọn ảnh** và chọn ảnh đại diện.
4. Nhập tài khoản và mật khẩu Garena, bấm **Đổi avatar**.
5. Nếu Garena yêu cầu mã xác minh, nhập mã trong ảnh rồi bấm **Xác minh**.
6. Khi thấy **Đã đổi avatar!**, mở Garena và tải lại trang cá nhân để xem ảnh mới.

**Yêu cầu:** Android 9 trở lên (API 28), kết nối Internet. APK hỗ trợ `arm64-v8a`,
`armeabi-v7a` và `x86_64`. Không hỗ trợ thiết bị chỉ có `x86` 32-bit.

> [!NOTE]
> Ảnh đại diện mới có thể cần một lúc hoặc cần đăng nhập lại Garena mới hiển thị. Nếu tài khoản
> của bạn có xác minh hai lớp/OTP riêng của Garena, luồng đăng nhập này có thể không đi qua được.

## Quyền riêng tư và bảo mật

- Tài khoản, mật khẩu và ảnh chỉ được gửi **trực tiếp từ máy bạn đến các máy chủ Garena**:
  `mconnect.gxx.garenanow.com:19000`, `f.gxx.garenanow.com` và `captcha.garena.com`.
  Không có máy chủ trung gian, không telemetry, không SDK quảng cáo.
- Mật khẩu nằm trong bộ nhớ trong lúc đang đổi avatar và bị xoá khỏi ô nhập sau khi thành công.
  Ứng dụng không ghi mật khẩu xuống tệp, không sao lưu dữ liệu app (`allowBackup=false`).
- Lõi Rust chỉ mở kết nối mạng đến các địa chỉ trên. Module ký WebAssembly chạy trong trình thông
  dịch Wasmi và chỉ được cấp hai hàm host: nguồn ngẫu nhiên của hệ điều hành và đồng hồ. Nó không
  có quyền truy cập tệp, tiến trình hay mạng.
- APK phát hành được ký bằng khóa release (APK Signature Scheme v3, RSA 4096-bit). Chứng thư
  SHA-256: `71:E3:B7:55:15:59:B6:F8:35:53:83:FB:73:4C:0E:8B:A3:E6:E0:70:CE:41:86:D3:FC:11:4A:E9:66:78:23:52`.
- **Lưu ý về giao thức Garena:** theo luồng gốc, hai endpoint tải ảnh và captcha dùng HTTP (không
  TLS); đăng nhập đi qua giao thức nhị phân GXX. App chỉ cho phép cleartext đến đúng ba tên miền
  Garena ở trên, nhưng dữ liệu ảnh/captcha trên đường truyền phụ thuộc vào hạ tầng Garena.
- Bạn có thể tự kiểm tra mã nguồn và tự build APK; không có mã nhị phân đóng nào ngoài
  `vendor/sign_cos.wasm` được ghi rõ trong [NOTICE](NOTICE).

## Cách hoạt động

| Lớp | Vai trò |
| --- | --- |
| `android/` | Activity, ViewModel, giao diện Compose + Miuix, chọn ảnh, hộp thoại captcha/thành công, lớp JNI mỏng `Native.java`. |
| `src/` | Lõi Rust: đọc/chuẩn hoá ảnh, HTTP upload/captcha, khung TCP GXX, máy trạng thái đăng nhập → đổi avatar, phiên captcha, cầu JNI. |
| `vendor/sign_cos.wasm` | Module ký/dựng gói tin Garena có sẵn, được nạp bằng Wasmi (không thực thi mã máy lạ). |

Luồng: ảnh → Rust cắt vuông 512 × 512 → đăng nhập GXX (3 vòng, module WASM ký) → chuẩn bị form
upload → tải lên `f.gxx.garenanow.com` → gửi yêu cầu cập nhật qua GXX → nhận `upload_complete`.
Nếu Garena trả `captcha_required`, phiên được giữ lại theo handle và tiếp tục sau khi bạn nhập captcha.

## Tự build

Yêu cầu: Rust ≥ 1.88, `cargo-ndk` 4.1.2, JDK 17, Python 3.10+, Android SDK Platform `37.0`,
Build-Tools `36.1.0`, NDK `29.0.14206865`.

```bash
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
cargo install cargo-ndk --version 4.1.2 --locked

export ANDROID_HOME=/duong/dan/Android/Sdk
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/29.0.14206865"
export JAVA_HOME=/duong/dan/jdk-17

python3 scripts/build_android.py --release \
  --out Final/GarenaAvatarChanger-v1.0.0.apk
```

Script tự build `.so` cho ba ABI bằng `cargo ndk`, gọi Gradle wrapper (Compose + Miuix) và sao chép
APK ra thư mục đích. Trên Windows cần MSVC Build Tools (Desktop development with C++) hoặc toolchain
GNU + MinGW64. Nếu không đặt biến môi trường ký, bản release sẽ được ký bằng debug keystore và
script sẽ cảnh báo.

### Ký bản phát hành

```bash
export ANDROID_KEYSTORE_PATH=/duong/dan/release.p12
export ANDROID_KEYSTORE_PASSWORD=...
export ANDROID_KEY_ALIAS=garena-avatar
export ANDROID_KEY_PASSWORD=...
python3 scripts/build_android.py --release --out Final/GarenaAvatarChanger-v1.0.0.apk
```

Không commit keystore hay mật khẩu. Workflow GitHub Actions dùng các secret
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
`ANDROID_KEY_PASSWORD` khi build tag `v*`. Pull request và nhánh `main` chỉ tạo APK ký debug để
kiểm thử.

### Kiểm thử

```bash
cargo test --locked
```

Repo có 18 unit test cho backend WASM, khung GXX, HTTP (Content-Length/chunked), xử lý ảnh, JSON
API và xoá phiên captcha. Quá trình phát triển còn gọi thử đăng nhập tới Garena bằng tài khoản giả
và nhận đúng phản hồi `login_rejected`; APK được kiểm tra manifest/quyền/JNI/chữ ký.

**Đã kiểm thử end-to-end trên máy thật** (Xiaomi Mi 10S, Android 15, arm64-v8a): chọn ảnh JPG →
đăng nhập → upload header và 3 chunk ảnh → Garena trả `upload_complete` → giao diện báo thành công
và xoá mật khẩu khỏi ô nhập. Nhánh captcha đã được hiện thực theo client gốc nhưng chưa xuất hiện
trong lần kiểm thử này.

## Cấu trúc repo

```text
src/                 lõi Rust (backend, client, api, image_processing, http, gxx, jni_bridge)
vendor/              sign_cos.wasm (binary có sẵn — xem NOTICE)
android/             ứng dụng Android: Kotlin + Jetpack Compose + Miuix
scripts/             build_android.py, gen_icons.py
tests/fixtures/      ảnh mẫu cho unit test
docs/                ảnh đại diện nguồn
.github/workflows/   CI: test Rust → build 3 ABI → ký → release khi gắn tag
```

## Giới hạn đã biết

- Phụ thuộc giao thức và máy chủ Garena; Garena thay đổi là app có thể ngừng hoạt động.
- Tài khoản có xác minh bổ sung, OTP riêng hoặc bị Garena yêu cầu bước khác có thể không đổi được.
- Nhánh captcha được hiện thực theo client gốc nhưng chưa được kiểm thử thực tế.
- App không chạy nền: hãy giữ app mở đến khi có thông báo thành công.
- Giao diện hiện bằng tiếng Việt.

## Giấy phép và ghi công

Mã nguồn gốc trong repo này theo giấy phép [MIT](LICENSE). **Ngoại lệ:** `vendor/sign_cos.wasm`
được cung cấp dưới dạng binary từ tài liệu gốc, không kèm mã nguồn/giấy phép và không thuộc MIT;
ảnh `docs/app-avatar.jpg` do chủ dự án cung cấp. Xem [NOTICE](NOTICE) để biết chi tiết.

Giao diện sử dụng [Miuix](https://github.com/compose-miuix-ui/miuix) (Apache-2.0 — xem
[licenses/Miuix-APACHE-2.0.txt](licenses/Miuix-APACHE-2.0.txt)). Các thư viện Rust: `image`,
`wasmi`, `jni`, `serde`, `serde_json`, `base64`, `getrandom` (giấy phép trong crate tương ứng,
phiên bản khoá trong `Cargo.lock`). Garena là thương hiệu của Garena Online; dự án này độc lập và
không được Garena bảo trợ.

---

**English:** An unofficial Android 9+ app that changes your Garena avatar using a Rust core and a
Compose + Miuix interface. No root, Termux or Node.js is required. Credentials are sent directly to
Garena and are not persisted. Download the APK from Releases, or build it yourself with
`scripts/build_android.py`. See [NOTICE](NOTICE) for the prebuilt signing module and artwork.
