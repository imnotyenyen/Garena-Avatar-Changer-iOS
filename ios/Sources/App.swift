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

let accent = Color(red: 0.49, green: 0.81, blue: 0.98)
let deep = Color(red: 0.05, green: 0.47, blue: 0.75)
let frames = ["career1": 1, "heart": 1, "boba": 1, "chao": 9, "hug": 1, "outfit1": 1, "outfit2": 1, "outfit3": 1, "outfit4": 1, "outfit5": 1, "outfit6": 1, "party": 1, "peek": 1, "phone": 1, "swim": 1]
let messagesEn = ["login_rejected": "Wrong account or password.", "network_error": "Network error, try again.", "captcha_fetch_failed": "Could not load the code.", "invalid_image": "Invalid photo."]

struct Sticker: View {
    let name: String
    let width: CGFloat
    @State private var up = false
    var body: some View {
        Group {
            if (frames[name] ?? 1) == 1 {
                picture(0)
            } else {
                TimelineView(.periodic(from: .now, by: 0.12)) { time in
                    picture(Int(time.date.timeIntervalSinceReferenceDate / 0.12) % (frames[name] ?? 1))
                }
            }
        }
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .offset(y: up ? -4 : 3)
        .onAppear { withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { up = true } }
    }
    func picture(_ n: Int) -> some View {
        Image(uiImage: UIImage(named: "\(name)\(n).png") ?? UIImage()).resizable().scaledToFit()
    }
}

struct SettingsView: View {
    @AppStorage("en") private var en = false
    @AppStorage("dark") private var dark = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(uiImage: UIImage(named: "logo.png") ?? UIImage())
                    .resizable().frame(width: 100, height: 100).clipShape(RoundedRectangle(cornerRadius: 26))
                Text("Garena Avatar").font(.title2.bold())
                Text("YOUNJ (YENIUOI), 1.0").foregroundStyle(.secondary)
                Text(en ? "Change your Garena avatar right on iPhone." : "Đổi avatar Garena ngay trên iPhone.")
                Label("Admin: Khổng Mạnh Yên", systemImage: "person.crop.circle.fill").font(.headline)
                Text("Zalo: 0981.309.921\nTelegram: @younj_icloud").multilineTextAlignment(.center)
                Picker("Language", selection: $en) {
                    Text("Tiếng Việt").tag(false)
                    Text("English").tag(true)
                }.pickerStyle(.segmented)
                Toggle(en ? "Dark mode" : "Giao diện tối", isOn: $dark)
                Sticker(name: "hug", width: 160)
                Button(en ? "Done" : "Xong") { beep(); dismiss() }.buttonStyle(MainButton())
            }
            .padding(24)
        }
        .tint(deep)
        .preferredColorScheme(dark ? .dark : .light)
    }
}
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
    @AppStorage("dark") private var dark = false
    @AppStorage("en") private var en = false
    @State private var settings = false
    @State private var party = false
    @State private var spin = false
    func t(_ vi: String, _ english: String) -> String { en ? english : vi }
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
                    Sticker(name: "peek", width: 150).padding(.bottom, -30).zIndex(1)
                    loginCard
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(1..<7, id: \.self) { Sticker(name: "outfit\($0)", width: 110) }
                        }.padding(.vertical, 8)
                    }
                    contactCard
                    warningCard
                    Sticker(name: "swim", width: UIScreen.main.bounds.width - 36)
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
        .overlay { if busy { ProgressView(t("Đang xử lý…", "Working…")).padding(28).glass() } }
        .overlay { if welcome { popup.transition(.scale(scale: 0.85).combined(with: .opacity)) } }
        .tint(deep)
        .sheet(isPresented: $settings) { SettingsView() }
        .overlay { if party { Sticker(name: "party", width: 300).allowsHitTesting(false).transition(.scale) } }
        .preferredColorScheme(dark ? .dark : .light)
        .onAppear { withAnimation(.spring(response: 0.7).delay(0.1)) { shown = true } }
        .onChange(of: item) { picked in
            Task {
                guard let raw = try? await picked?.loadTransferable(type: Data.self) else { return }
                let out = await onBigStack { prepare(raw) }
                withAnimation(.spring()) { image = out }
                show(out == nil ? t("Không đọc được ảnh.", "Could not read the photo.") : t("Ảnh đã sẵn sàng", "Photo ready"), out != nil)
            }
        }
    }

    var topBar: some View {
        HStack(spacing: 10) {
            Image(uiImage: UIImage(named: "logo.png") ?? UIImage())
                .resizable().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 11))
            Text("YOUNJ (YENIUOI)").font(.system(.headline, design: .rounded).weight(.heavy))
            Spacer()
            Button { beep(); settings = true } label: {
                Image(systemName: "gearshape.fill").frame(width: 40, height: 40).glass(20)
            }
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
            Text("AVATAR STUDIO").font(.caption.bold()).tracking(3).foregroundStyle(deep)
            Text("Garena Avatar").font(.system(.largeTitle, design: .rounded).bold())
            Text(t("Đổi ảnh đại diện Garena. Gọn nhẹ, không cần cài thêm gì.", "Change your Garena avatar. Light and simple, nothing else to install.")).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var photoCard: some View {
        PhotosPicker(selection: $item, matching: .images) {
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(AngularGradient(colors: [accent, .white, deep, .mint, accent], center: .center), lineWidth: 7)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                    Circle().fill(accent.opacity(0.18)).padding(10)
                    if let image, let ui = UIImage(data: image) {
                        Image(uiImage: ui).resizable().scaledToFill().clipShape(Circle()).padding(10)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Sticker(name: "phone", width: 140)
                    }
                }
                .frame(width: 200, height: 200)
                .overlay(alignment: .topTrailing) { Sticker(name: "heart", width: 58) }
                Text(image == nil ? t("Chạm để chọn ảnh", "Tap to pick a photo") : t("Ảnh đã sẵn sàng", "Photo ready")).font(.title3.bold())
                Text("512 × 512 px").font(.caption).foregroundStyle(.secondary)
                Label(image == nil ? t("Chọn ảnh", "Choose photo") : t("Đổi ảnh", "Change photo"), systemImage: "photo.badge.plus")
                    .font(.headline).foregroundStyle(Color.black)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(accent, in: Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(22)
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(deep.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [9, 7])))
            .glass()
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { beep() })
        .onAppear { withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { spin = true } }
    }

    var loginCard: some View {
        VStack(spacing: 12) {
            if let captcha {
                Image(uiImage: captcha.image).resizable().scaledToFit().frame(height: 80)
                TextField(t("Nhập mã trong ảnh", "Enter the code in the image"), text: $answer)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().field()
                Button(t("Xác minh", "Verify")) { beep(); verify() }.buttonStyle(MainButton()).disabled(answer.isEmpty)
                Button(t("Huỷ", "Cancel")) { beep(); gat_cancel(captcha.handle); self.captcha = nil }
            } else {
                HStack {
                    Image(systemName: "person")
                    TextField(t("Tài khoản Garena", "Garena account"), text: $account)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }.field()
                HStack {
                    Image(systemName: "lock")
                    Group {
                        if reveal { TextField(t("Mật khẩu", "Password"), text: $password) } else { SecureField(t("Mật khẩu", "Password"), text: $password) }
                    }
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button { beep(); reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye") }
                }.field()
                Button(t("Đổi avatar", "Change avatar")) { beep(); submit() }
                    .buttonStyle(MainButton())
                    .disabled(image == nil || account.isEmpty || password.isEmpty || busy)
            }
            Label(t("Tài khoản và mật khẩu KHÔNG được lưu. Các bạn yên tâm!", "Your account and password are NOT saved. No worries!"), systemImage: "checkmark.shield.fill")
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
            HStack { Text("Khổng Mạnh Yên").font(.title3.bold()); Spacer(); Sticker(name: "boba", width: 90) }
            Text(t("Admin của YOUNJ (YENIUOI), người làm bản iOS này để bạn đổi avatar Garena ngay trên iPhone.", "Admin of YOUNJ (YENIUOI), who made this iOS version so you can change your Garena avatar on iPhone."))
            Text(t("Cách dùng", "How to use")).font(.headline)
            Sticker(name: "career1", width: 34)
            Text(t("1. Chọn ảnh bạn thích.\n2. Nhập tài khoản và mật khẩu Garena.\n3. Bấm Đổi avatar, nhập mã xác minh nếu được hỏi.", "1. Pick a photo.\n2. Enter your Garena account and password.\n3. Tap Change avatar and enter the code if asked."))
            Text(t("Vì sao bạn có thể yên tâm", "Why you can feel safe")).font(.headline)
            Text(t("• App không ghi mật khẩu vào máy.\n• Đăng nhập gửi thẳng tới Garena, không qua máy chủ của admin.\n• Mã nguồn công khai để bạn tự kiểm tra. Riêng module ký gói tin (sign_cos.wasm) là file đóng gói sẵn.", "• The app never writes your password to the device.\n• Login goes straight to Garena, not through the admin's server.\n• The source is public. Only the packet signing module (sign_cos.wasm) is prebuilt."))
            link(t("Xem mã nguồn trên GitHub", "View source on GitHub"), "link", repo)
            link("Zalo: 0981.309.921", "message.fill", zalo)
            link("Telegram: @younj_icloud", "paperplane.fill", "https://t.me/younj_icloud")
            Text(t("Dựa trên dự án mã nguồn mở của Yakayna (giấy phép MIT).", "Based on Yakayna's open source project (MIT license).")).font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }

    var warningCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Warning", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.yellow)
            Text(t("Đây là dự án không chính thức, không liên kết với Garena. Chỉ dùng với tài khoản của chính bạn. Giao thức có thể thay đổi bất cứ lúc nào và việc dùng công cụ không chính thức có thể không nằm trong Điều khoản dịch vụ của Garena — hãy cân nhắc trước khi dùng.", "This is an unofficial project, not affiliated with Garena. Use it only with your own account. The protocol may change at any time, and unofficial tools may not be allowed by Garena's Terms of Service. Think before using it."))
                .font(.footnote)
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.yellow.opacity(0.6)))
    }

    var footer: some View {
        VStack(spacing: 10) {
            Text(t("Lưu ý: Mọi tài nguyên và liên kết trên website đều được sưu tầm từ cộng đồng. Bản quyền thuộc về tác giả gốc.", "Note: All resources and links on the website are collected from the community. Copyright belongs to the original authors."))
                .font(.footnote)
            Sticker(name: "heart", width: 70)
            Text("© 2027 Khổng Mạnh Yên").font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(LinearGradient(colors: [deep, accent, .mint], startPoint: .leading, endPoint: .trailing))
        }
        .multilineTextAlignment(.center)
        .padding(22).frame(maxWidth: .infinity).glass()
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(LinearGradient(colors: [deep, accent, .mint], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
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
                Sticker(name: "chao", width: 200)
                Text("Welcome!").font(.system(.largeTitle, design: .rounded).weight(.heavy)).foregroundStyle(deep)
                Text(t("Đổi avatar Garena trên iOS\nAdmin: KHỔNG MẠNH YÊN", "Garena avatar changer for iOS\nAdmin: KHỔNG MẠNH YÊN")).font(.headline)
                Text(t("Mở app, chọn ảnh, nhập tài khoản và mật khẩu Garena, bấm Đổi avatar. Toàn bộ phần khó (đăng nhập, ký gói tin, tải ảnh lên Garena) app tự lo.", "Open the app, pick a photo, enter your Garena login and tap Change avatar. The app handles the hard part: login, packet signing and upload."))
                Text("Zalo: 0981.309.921\nTelegram: @younj_icloud").font(.subheadline).foregroundStyle(.secondary)
                Button(t("Bắt đầu", "Start")) {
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
                show(t("Đã đổi avatar!", "Avatar changed!"), true)
                withAnimation(.spring()) { party = true }
                Task {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    withAnimation { party = false }
                }
            } else if r.code == "captcha_required", let h = r.handle,
                      let data = Data(base64Encoded: r.captcha_image ?? ""), let ui = UIImage(data: data) {
                captcha = (h, ui)
            } else {
                show((en ? messagesEn : messages)[r.code] ?? "Lỗi: \(r.code)", false)
            }
        }
    }
}
