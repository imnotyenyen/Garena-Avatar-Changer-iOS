import SwiftUI
import PhotosUI

@main struct GarenaAvatarApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct Reply: Decodable {
    let ok: Bool
    let code: String
    let handle: UInt64?
    let captcha_image: String?
}

/// Runs blocking Rust work on a thread with a large stack (wasm needs it).
func onBigStack<T>(_ work: @escaping () -> T) async -> T {
    await withCheckedContinuation { done in
        let thread = Thread { done.resume(returning: work()) }
        thread.stackSize = 8 << 20
        thread.start()
    }
}

func decode(_ p: UnsafeMutablePointer<CChar>?) -> Reply {
    defer { gat_free_string(p) }
    if let p, let r = try? JSONDecoder().decode(Reply.self, from: Data(String(cString: p).utf8)) { return r }
    return Reply(ok: false, code: "internal_error", handle: nil, captcha_image: nil)
}

/// Center-crops to 512x512 (handles HEIC and rotation), then lets Rust validate it.
func prepare(_ raw: Data) -> Data? {
    guard let img = UIImage(data: raw) else { return nil }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let side: CGFloat = 512
    let k = side / min(img.size.width, img.size.height)
    let size = CGSize(width: img.size.width * k, height: img.size.height * k)
    let png = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).pngData { ctx in
        UIColor.white.setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
        img.draw(in: CGRect(origin: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2), size: size))
    }
    var n = 0
    let out = png.withUnsafeBytes { gat_prepare($0.bindMemory(to: UInt8.self).baseAddress, $0.count, &n) }
    guard let out else { return nil }
    defer { gat_free_bytes(out, n) }
    return Data(bytes: out, count: n)
}

let messages = [
    "login_rejected": "Sai tài khoản hoặc mật khẩu.",
    "network_error": "Lỗi mạng, thử lại nhé.",
    "captcha_fetch_error": "Không tải được mã xác minh.",
    "invalid_image": "Ảnh không hợp lệ."
]

struct ContentView: View {
    @State private var item: PhotosPickerItem?
    @State private var image: Data?
    @State private var account = ""
    @State private var password = ""
    @State private var answer = ""
    @State private var captcha: (handle: UInt64, image: UIImage)?
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let image, let ui = UIImage(data: image) {
                        Image(uiImage: ui).resizable().scaledToFit().frame(maxHeight: 200).frame(maxWidth: .infinity)
                    }
                    PhotosPicker("Chọn ảnh", selection: $item, matching: .images)
                }
                Section {
                    TextField("Tài khoản Garena", text: $account)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Mật khẩu", text: $password)
                    Button("Đổi avatar", action: submit)
                        .disabled(image == nil || account.isEmpty || password.isEmpty || captcha != nil)
                }
                if let captcha {
                    Section("Xác minh") {
                        Image(uiImage: captcha.image).resizable().scaledToFit().frame(height: 80)
                        TextField("Nhập mã trong ảnh", text: $answer)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Xác minh", action: verify).disabled(answer.isEmpty)
                        Button("Huỷ", role: .cancel) {
                            gat_cancel(captcha.handle)
                            self.captcha = nil
                        }
                    }
                }
                if busy { ProgressView() }
                if !status.isEmpty { Text(status) }
            }
            .disabled(busy)
            .navigationTitle("Garena Avatar")
            .onChange(of: item) { picked in
                Task {
                    guard let raw = try? await picked?.loadTransferable(type: Data.self) else { return }
                    image = await onBigStack { prepare(raw) }
                    status = image == nil ? "Không đọc được ảnh." : ""
                }
            }
        }
    }

    func submit() {
        guard let image else { return }
        let user = account.trimmingCharacters(in: .whitespaces), pass = password
        run {
            image.withUnsafeBytes {
                decode(gat_change(user, pass, $0.bindMemory(to: UInt8.self).baseAddress, $0.count))
            }
        }
    }

    func verify() {
        guard let handle = captcha?.handle else { return }
        let text = answer
        run { decode(gat_captcha(handle, text)) }
    }

    func run(_ work: @escaping () -> Reply) {
        busy = true
        status = ""
        Task {
            let r = await onBigStack(work)
            busy = false
            answer = ""
            captcha = nil
            if r.ok {
                password = ""
                status = "Đã đổi avatar!"
            } else if r.code == "captcha_required", let h = r.handle,
                      let data = Data(base64Encoded: r.captcha_image ?? ""), let ui = UIImage(data: data) {
                captcha = (h, ui)
            } else {
                status = messages[r.code] ?? "Lỗi: \(r.code)"
            }
        }
    }
}
