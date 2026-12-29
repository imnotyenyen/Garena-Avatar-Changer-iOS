import SwiftUI
import PhotosUI
import AudioToolbox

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
    "captcha_fetch_failed": "Không tải được mã xác minh.",
    "invalid_image": "Ảnh không hợp lệ."
]

let accent = Color(red: 1.0, green: 0.55, blue: 0.3)
let repo = "https://github.com/imnotyenyen/Garena-Avatar-Changer-iOS"
let zalo = "https://zalo.me/0981309921"

func beep() { AudioServicesPlaySystemSound(1057) }

extension View {
    @ViewBuilder func glass(_ radius: CGFloat = 26) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius))
        } else {
            background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius))
        }
    }
    func card() -> some View { padding(18).frame(maxWidth: .infinity, alignment: .leading).glass() }
    func field() -> some View { padding(16).background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 18)) }
}

struct MainButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(enabled ? Color.black : Color.secondary)
            .background(enabled ? accent : Color.primary.opacity(0.1), in: Capsule())
            .shadow(color: enabled ? accent.opacity(0.45) : .clear, radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct ContentView: View {
    @AppStorage("dark") private var dark = true
    @Environment(\.openURL) private var openURL
    @State private var item: PhotosPickerItem?
    @State private var image: Data?
    @State private var account = ""
    @State private var password = ""
    @State private var reveal = false
    @State private var answer = ""
    @State private var captcha: (handle: UInt64, image: UIImage)?
    @State private var busy = false
    @State private var welcome = true
    @State private var shown = false
    @State private var toast: (text: String, good: Bool)?
    @State private var toastID = 0

    var body: some View {
        ZStack {
            LinearGradient(colors: [accent.opacity(dark ? 0.22 : 0.3), Color(.systemBackground), Color(.systemBackground)],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    header
                    photoCard
                    loginCard
                    contactCard
                    warningCard
                    footer
                }
                .padding(18)
                .padding(.bottom, 70)
                .offset(y: shown ? 0 : 30)
                .opacity(shown ? 1 : 0)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .top) { topBar }
        .overlay(alignment: .bottomTrailing) { support }
        .overlay(alignment: .top) { toastView }
        .overlay { if busy { ProgressView("Đang xử lý…").padding(28).glass() } }
        .overlay { if welcome { popup.transition(.scale(scale: 0.85).combined(with: .opacity)) } }
        .tint(accent)
        .preferredColorScheme(dark ? .dark : .light)
        .onAppear { withAnimation(.spring(response: 0.7).delay(0.1)) { shown = true } }
        .onChange(of: item) { picked in
            Task {
                guard let raw = try? await picked?.loadTransferable(type: Data.self) else { return }
                let out = await onBigStack { prepare(raw) }
                withAnimation(.spring()) { image = out }
                show(out == nil ? "Không đọc được ảnh." : "Ảnh đã sẵn sàng", out != nil)
            }
        }
    }

    var topBar: some View {
        HStack(spacing: 10) {
            Image(uiImage: UIImage(named: "logo.png") ?? UIImage())
                .resizable().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 11))
            Text("YOUNJ (YENIUOI)").font(.system(.headline, design: .rounded).weight(.heavy))
            Spacer()
            Button {
                beep()
                withAnimation(.easeInOut) { dark.toggle() }
            } label: {
                Image(systemName: dark ? "sun.max.fill" : "moon.fill").frame(width: 40, height: 40).glass(20)
            }
            .accessibilityLabel("Đổi giao diện sáng tối")
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .glass(30)
        .padding(.horizontal, 12)
    }

    var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("AVATAR STUDIO").font(.caption.bold()).tracking(3).foregroundStyle(accent)
            Text("Garena Avatar").font(.system(.largeTitle, design: .rounded).bold())
            Text("Đổi ảnh đại diện Garena. Gọn nhẹ, không cần cài thêm gì.").foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var photoCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Color.primary.opacity(0.07)
                if let image, let ui = UIImage(data: image) {
                    Image(uiImage: ui).resizable().scaledToFill().transition(.scale.combined(with: .opacity))
                } else {
                    Image(systemName: "person.crop.square.badge.camera").font(.largeTitle)
                }
            }
            .frame(width: 108, height: 108)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            VStack(alignment: .leading, spacing: 8) {
                Text(image == nil ? "Chọn ảnh của bạn" : "Ảnh đã sẵn sàng").font(.headline)
                Text("512 × 512 px, tự động căn giữa").font(.caption).foregroundStyle(.secondary)
                PhotosPicker(selection: $item, matching: .images) {
                    Label(image == nil ? "Chọn ảnh" : "Đổi ảnh", systemImage: "square.and.pencil")
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.primary.opacity(0.09), in: Capsule())
                }
                .simultaneousGesture(TapGesture().onEnded { beep() })
            }
        }
        .card()
    }

    var loginCard: some View {
        VStack(spacing: 12) {
            if let captcha {
                Image(uiImage: captcha.image).resizable().scaledToFit().frame(height: 80)
                TextField("Nhập mã trong ảnh", text: $answer)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().field()
                Button("Xác minh") { beep(); verify() }.buttonStyle(MainButton()).disabled(answer.isEmpty)
                Button("Huỷ") { beep(); gat_cancel(captcha.handle); self.captcha = nil }
            } else {
                HStack {
                    Image(systemName: "person")
                    TextField("Tài khoản Garena", text: $account)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }.field()
                HStack {
                    Image(systemName: "lock")
                    Group {
                        if reveal { TextField("Mật khẩu", text: $password) } else { SecureField("Mật khẩu", text: $password) }
                    }
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button { beep(); reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye") }
                }.field()
                Button("Đổi avatar") { beep(); submit() }
                    .buttonStyle(MainButton())
                    .disabled(image == nil || account.isEmpty || password.isEmpty || busy)
            }
            Label("Tài khoản và mật khẩu KHÔNG được lưu. Các bạn yên tâm!", systemImage: "checkmark.shield.fill")
                .font(.subheadline.bold()).foregroundStyle(.green)
                .padding(14).frame(maxWidth: .infinity)
                .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
        }
        .card()
    }

    func link(_ title: String, _ icon: String, _ url: String) -> some View {
        Button {
            beep()
            if let u = URL(string: url) { openURL(u) }
        } label: {
            Label(title, systemImage: icon).font(.subheadline.bold()).frame(maxWidth: .infinity, alignment: .leading).field()
        }
    }

    var contactCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Khổng Mạnh Yên").font(.title3.bold())
            Text("Admin của YOUNJ (YENIUOI), người làm bản iOS này để bạn đổi avatar Garena ngay trên iPhone.")
            Text("Cách dùng").font(.headline)
            Text("1. Chọn ảnh bạn thích.\n2. Nhập tài khoản và mật khẩu Garena.\n3. Bấm Đổi avatar, nhập mã xác minh nếu được hỏi.")
            Text("Vì sao bạn có thể yên tâm").font(.headline)
            Text("• App không ghi mật khẩu vào máy.\n• Đăng nhập gửi thẳng tới Garena, không qua máy chủ của admin.\n• Mã nguồn công khai để bạn tự kiểm tra. Riêng module ký gói tin (sign_cos.wasm) là file đóng gói sẵn.")
            link("Xem mã nguồn trên GitHub", "link", repo)
            link("Zalo: 0981.309.921", "message.fill", zalo)
            link("Telegram: @younj_icloud", "paperplane.fill", "https://t.me/younj_icloud")
            Text("Dựa trên dự án mã nguồn mở của Yakayna (giấy phép MIT).").font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }

    var warningCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Warning", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.yellow)
            Text("Đây là dự án không chính thức, không liên kết với Garena. Chỉ dùng với tài khoản của chính bạn. Giao thức có thể thay đổi bất cứ lúc nào và việc dùng công cụ không chính thức có thể không nằm trong Điều khoản dịch vụ của Garena — hãy cân nhắc trước khi dùng.")
                .font(.footnote)
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.yellow.opacity(0.6)))
    }

    var footer: some View {
        VStack(spacing: 10) {
            Text("Lưu ý: Mọi tài nguyên và liên kết trên website đều được sưu tầm từ cộng đồng. Bản quyền thuộc về tác giả gốc.")
                .font(.footnote)
            Text("© 2027 Khổng Mạnh Yên").font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(LinearGradient(colors: [accent, .pink, .purple], startPoint: .leading, endPoint: .trailing))
        }
        .multilineTextAlignment(.center)
        .padding(22).frame(maxWidth: .infinity).glass()
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(LinearGradient(colors: [accent, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
    }

    var support: some View {
        Button {
            beep()
            if let u = URL(string: zalo) { openURL(u) }
        } label: {
            TimelineView(.periodic(from: .now, by: 0.12)) { time in
                let n = Int(time.date.timeIntervalSinceReferenceDate / 0.12) % 9
                Image(uiImage: UIImage(named: "hotro\(n).png") ?? UIImage()).resizable().scaledToFit().frame(width: 92)
            }
        }
        .padding(10)
        .accessibilityLabel("Hỗ trợ qua Zalo")
    }

    @ViewBuilder var toastView: some View {
        if let toast {
            Label(toast.text, systemImage: toast.good ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .font(.subheadline.bold()).foregroundStyle(toast.good ? Color.green : Color.red)
                .padding(16).glass(28).padding(.top, 62).padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    var popup: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                Text("Welcome!").font(.system(.largeTitle, design: .rounded).weight(.heavy)).foregroundStyle(accent)
                Text("Đổi avatar Garena trên iOS\nAdmin: KHỔNG MẠNH YÊN").font(.headline)
                Text("Mở app, chọn ảnh, nhập tài khoản và mật khẩu Garena, bấm Đổi avatar. Toàn bộ phần khó (đăng nhập, ký gói tin, tải ảnh lên Garena) app tự lo.")
                Text("Zalo: 0981.309.921\nTelegram: @younj_icloud").font(.subheadline).foregroundStyle(.secondary)
                Button("Bắt đầu") {
                    beep()
                    withAnimation(.spring()) { welcome = false }
                }.buttonStyle(MainButton())
            }
            .multilineTextAlignment(.center)
            .padding(24).glass(34).padding(24)
        }
    }

    func show(_ text: String, _ good: Bool) {
        toastID += 1
        let id = toastID
        withAnimation(.spring()) { toast = (text, good) }
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if id == toastID { withAnimation { toast = nil } }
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
        Task {
            let r = await onBigStack(work)
            busy = false
            answer = ""
            captcha = nil
            if r.ok {
                password = ""
                show("Đã đổi avatar!", true)
            } else if r.code == "captcha_required", let h = r.handle,
                      let data = Data(base64Encoded: r.captcha_image ?? ""), let ui = UIImage(data: data) {
                captcha = (h, ui)
            } else {
                show(messages[r.code] ?? "Lỗi: \(r.code)", false)
            }
        }
    }
}
