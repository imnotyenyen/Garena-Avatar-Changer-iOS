import SwiftUI
import PhotosUI
import AudioToolbox

@main struct GarenaAvatarApp: App {
    private let guardTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { _ in AntiTamper.checkAndExit() }
    init() { AntiTamper.checkAndExit() }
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

/// The crop editor already outputs an exact 512×512 PNG, so this just hands it to
/// Rust for final validation/encoding (no extra auto-cropping needed).
func finalizeCrop(_ png: Data) -> Data? {
    var n = 0
    let out = png.withUnsafeBytes { gat_prepare($0.bindMemory(to: UInt8.self).baseAddress, $0.count, &n) }
    guard let out else { return nil }
    defer { gat_free_bytes(out, n) }
    return Data(bytes: out, count: n)
}

let sky = Color(red: 0.62, green: 0.85, blue: 1.0)
let accent = Color(UIColor { $0.userInterfaceStyle == .dark
    ? UIColor(red: 0.55, green: 0.83, blue: 1, alpha: 1)
    : UIColor(red: 0.02, green: 0.47, blue: 0.76, alpha: 1) })

func t(_ vi: String, _ en: String) -> String { UserDefaults.standard.bool(forKey: "en") ? en : vi }

func message(_ code: String) -> String {
    switch code {
    case "login_rejected": return t("Sai tài khoản hoặc mật khẩu.", "Wrong account or password.")
    case "network_error": return t("Lỗi mạng, thử lại nhé.", "Network error, please retry.")
    case "captcha_fetch_failed": return t("Không tải được mã xác minh.", "Could not load the captcha.")
    case "invalid_image": return t("Ảnh không hợp lệ.", "Invalid image.")
    default: return t("Lỗi: ", "Error: ") + code
    }
}

/// A bundled picture; animated ones have several numbered frames.
struct Sticker: View {
    let name: String
    let width: CGFloat
    var frames = 1
    var body: some View {
        if frames == 1 {
            picture(0)
        } else {
            TimelineView(.periodic(from: .now, by: 0.12)) { time in
                picture(Int(time.date.timeIntervalSinceReferenceDate / 0.12) % frames)
            }
        }
    }
    func picture(_ i: Int) -> some View {
        Image(uiImage: bundleImage("\(name)\(i).png") ?? UIImage()).resizable().scaledToFit().frame(maxWidth: width)
    }
}

struct Floating: ViewModifier {
    @State private var up = false
    func body(content: Content) -> some View {
        content.offset(y: up ? -5 : 5)
            .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: up)
            .onAppear { up = true }
    }
}

struct SupportButton: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("en") private var en = false
    @State private var tick = 0
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if tick % 15 >= 10 {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(en ? "Contact support" : "Liên hệ hỗ trợ").font(.footnote.bold())
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .foregroundStyle(.black).background(sky, in: Capsule())
                    Circle().fill(sky).frame(width: 10, height: 10).padding(.trailing, 34)
                    Circle().fill(sky).frame(width: 6, height: 6).padding(.trailing, 44)
                }
                .transition(.scale(scale: 0.3, anchor: .bottomTrailing).combined(with: .opacity))
            }
            Button {
                beep()
                if let u = URL(string: zalo) { openURL(u) }
            } label: { Sticker(name: "hotro", width: 92, frames: 9).frame(width: 92) }
        }
        .padding(10)
        .onReceive(clock) { _ in withAnimation(.spring()) { tick += 1 } }
    }
}

struct SettingsView: View {
    let dark: Bool
    @Environment(\.dismiss) private var dismiss
    @AppStorage("en") private var en = false
    @AppStorage("theme") private var theme = 0
    @AppStorage("logoIndex") private var logoIndex = 0
    @AppStorage("rememberAccount") private var rememberAccount = false
    @AppStorage("historyHidden") private var historyHidden = true
    @AppStorage("hapticStrength") private var hapticStrength = 2
    @State private var copied = false
    @State private var showQR = false
    @State private var accounts = SavedAccounts.list()
    @State private var history = HistoryStore.files()
    @State private var homeIcon = UIApplication.shared.alternateIconName
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Text(en ? "Settings" : "Cài đặt").font(.title2.bold())
                    Spacer()
                    Button { beep(); dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title) }
                }
                VStack(spacing: 8) {
                    Image(uiImage: bundleImage(logoFile(logoIndex)) ?? UIImage()).resizable()
                        .frame(width: 88, height: 88).clipShape(RoundedRectangle(cornerRadius: 24))
                    Text("Garena Avatar").font(.title3.bold())
                    Text("YOUNJ (YENIUOI) · iOS 1.4").font(.subheadline).foregroundStyle(.secondary)
                    Text("Admin: Khổng Mạnh Yên").font(.headline)
                    Text(en ? "Change your Garena avatar right on your iPhone." : "Đổi avatar Garena ngay trên iPhone.")
                }.frame(maxWidth: .infinity).card()
                VStack(alignment: .leading, spacing: 10) {
                    Text(en ? "Language" : "Ngôn ngữ").font(.headline)
                    Picker("", selection: $en) {
                        Text("Tiếng Việt").tag(false)
                        Text("English").tag(true)
                    }.pickerStyle(.segmented)
                    Text(en ? "Appearance" : "Giao diện").font(.headline)
                    Picker("", selection: $theme) {
                        Text(en ? "Auto" : "Tự động").tag(0)
                        Text(en ? "Light" : "Sáng").tag(1)
                        Text(en ? "Dark" : "Tối").tag(2)
                    }.pickerStyle(.segmented)
                    Text(en ? "Auto: dark from 18:00 to 07:00." : "Tự động: tối từ 18:00 đến 07:00.").font(.caption)
                    Text(en ? "Vibration on \"Change avatar\"" : "Độ rung khi bấm \"Đổi avatar\"").font(.headline).padding(.top, 4)
                    Picker("", selection: $hapticStrength) {
                        Text(en ? "Off" : "Tắt").tag(0)
                        Text(en ? "Light" : "Nhẹ").tag(1)
                        Text(en ? "Medium" : "Vừa").tag(2)
                        Text(en ? "Heavy" : "Mạnh").tag(3)
                    }.pickerStyle(.segmented)
                }.card()
                VStack(alignment: .leading, spacing: 10) {
                    Text(en ? "Logo" : "Biểu tượng").font(.headline)
                    HStack(spacing: 16) {
                        ForEach(0..<4, id: \.self) { i in
                            Button { beep(); logoIndex = i } label: {
                                VStack(spacing: 6) {
                                    Image(uiImage: bundleImage(logoFile(i)) ?? UIImage()).resizable()
                                        .frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 16))
                                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(logoIndex == i ? accent : .clear, lineWidth: 3))
                                    Text(logoNames()[i]).font(.caption2).foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }.card()
                VStack(alignment: .leading, spacing: 10) {
                    Text(en ? "Home Screen icon" : "Biểu tượng ngoài màn hình chính").font(.headline)
                    Text(en ? "Changes the real app icon on your Home Screen, like Telegram Premium's icon picker."
                            : "Đổi hẳn biểu tượng app ngoài màn hình chính, kiểu như bộ chọn icon của Telegram Premium.")
                        .font(.caption).foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            homeIconChoice(nil, en ? "Default" : "Mặc định", "logo.png")
                            homeIconChoice("Sky", en ? "Sky" : "Mây", "iconSky.png")
                            homeIconChoice("Rose", en ? "Rose" : "Hồng", "iconRose.png")
                            homeIconChoice("Lilac", en ? "Lilac" : "Tím", "iconLilac.png")
                            homeIconChoice("Peach", en ? "Peach" : "Đào", "iconPeach.png")
                        }
                    }
                }.card()
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(en ? "Remember account name" : "Ghi nhớ tên tài khoản", isOn: $rememberAccount)
                    Text(en ? "Only the account name is saved, after a successful change. The password is never saved."
                            : "Chỉ lưu tên tài khoản sau khi đổi avatar thành công. KHÔNG bao giờ lưu mật khẩu.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !accounts.isEmpty {
                        ForEach(accounts, id: \.self) { name in
                            HStack {
                                Text(name)
                                Spacer()
                                Button { beep(); SavedAccounts.remove(name); accounts = SavedAccounts.list() } label: {
                                    Image(systemName: "xmark.circle.fill")
                                }
                            }
                        }
                        Button(en ? "Clear all" : "Xoá tất cả") { beep(); SavedAccounts.clear(); accounts = [] }
                            .font(.footnote).foregroundStyle(.red)
                    }
                }.card()
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(en ? "Change history" : "Lịch sử ảnh đã đổi").font(.headline)
                        Spacer()
                        Button { beep(); historyHidden.toggle() } label: {
                            Image(systemName: historyHidden ? "eye.slash" : "eye")
                        }
                    }
                    if history.isEmpty {
                        Text(en ? "No photos yet." : "Chưa có ảnh nào.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                            ForEach(history, id: \.self) { name in
                                if let ui = HistoryStore.image(name) {
                                    Image(uiImage: ui).resizable().scaledToFill()
                                        .frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 12))
                                        .blur(radius: historyHidden ? 14 : 0)
                                }
                            }
                        }
                        Button(en ? "Clear history" : "Xoá lịch sử") { beep(); HistoryStore.clear(); history = [] }
                            .font(.footnote).foregroundStyle(.red)
                    }
                }.card()
                Label(en ? "Selling this app in any form is strictly forbidden." : "CẤM BUÔN BÁN DƯỚI MỌI HÌNH THỨC.",
                      systemImage: "hand.raised.fill")
                    .font(.headline).foregroundStyle(.red).multilineTextAlignment(.leading)
                    .card().overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.red.opacity(0.7), lineWidth: 2))
                VStack(spacing: 8) {
                    Sticker(name: "boba", width: 150).modifier(Floating())
                    HStack {
                        Sticker(name: "gold", width: 34)
                        Text(en ? "Buy YOUNJ a coffee" : "Ủng hộ YOUNJ LY CAFE").font(.title3.bold())
                        Sticker(name: "gold", width: 34)
                    }
                    Text("MB Bank").font(.headline).foregroundStyle(accent)
                    Text("150313").font(.system(size: 36, weight: .heavy, design: .monospaced))
                    Text((en ? "Account holder: " : "Chủ tài khoản: ") + "KHONG MANH YEN").font(.subheadline)
                    Button(copied ? (en ? "Copied!" : "Đã sao chép!") : (en ? "Copy account number" : "Sao chép số tài khoản")) {
                        beep()
                        UIPasteboard.general.string = "150313"
                        copied = true
                    }.buttonStyle(MainButton())
                    Button { beep(); showQR = true } label: {
                        Label(en ? "Show transfer QR" : "Xem QR chuyển khoản", systemImage: "qrcode")
                            .font(.subheadline.bold()).padding(.horizontal, 16).padding(.vertical, 10)
                            .background(Color.primary.opacity(0.09), in: Capsule())
                    }
                    Sticker(name: "heart", width: 110)
                }.frame(maxWidth: .infinity).card()
                Text("Copyright © 2027 Khổng Mạnh Yên. All rights reserved.")
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }.padding(18)
        }
        .sheet(isPresented: $showQR) { QRPopup() }
        .tint(accent)
        .preferredColorScheme(dark ? .dark : .light)
    }

    func homeIconChoice(_ key: String?, _ label: String, _ preview: String) -> some View {
        Button {
            beep()
            UIApplication.shared.setAlternateIconName(key) { _ in }
            homeIcon = key
        } label: {
            VStack(spacing: 6) {
                Image(uiImage: bundleImage(preview) ?? UIImage()).resizable()
                    .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(homeIcon == key ? accent : .clear, lineWidth: 3))
                Text(label).font(.caption2).foregroundStyle(.primary)
            }
        }
    }
}

let repo = "https://github.com/imnotyenyen/Garena-Avatar-Changer-iOS"
let zalo = "https://zalo.me/0981309921"

func beep() { AudioServicesPlaySystemSound(1057) }

/// 0 = off, 1 = light, 2 = medium, 3 = heavy. Used only on the "Đổi avatar" button,
/// as asked, and adjustable from Settings.
func hapticBump() {
    let level = UserDefaults.standard.object(forKey: "hapticStrength") as? Int ?? 2
    guard level > 0 else { return }
    let style: UIImpactFeedbackGenerator.FeedbackStyle = level == 1 ? .light : level == 2 ? .medium : .heavy
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

/// Looks up a bundled picture kept in the Images folder reference (see project.yml),
/// falling back to the flat bundle root in case it was added there instead.
func bundleImage(_ file: String) -> UIImage? {
    if let path = Bundle.main.path(forResource: file, ofType: nil, inDirectory: "Images") {
        return UIImage(contentsOfFile: path)
    }
    return UIImage(named: file)
}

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
    @AppStorage("theme") private var theme = 0
    @AppStorage("en") private var en = false
    @State private var hour = Calendar.current.component(.hour, from: Date())
    @State private var settings = false
    @State private var done = false
    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    private var dark: Bool { theme == 2 || (theme == 0 && (hour >= 18 || hour < 7)) }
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
    @AppStorage("logoIndex") private var logoIndex = 0
    @AppStorage("rememberAccount") private var rememberAccount = false
    @State private var cropSource: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [sky.opacity(dark ? 0.2 : 0.55), Color(.systemBackground), Color(.systemBackground)],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    header
                    photoCard
                    loginCard
                    contactCard
                    warningCard
                    footer
                    Sticker(name: "swim", width: 700)
                }
                .padding(18)
                .padding(.bottom, 70)
                .offset(y: shown ? 0 : 30)
                .opacity(shown ? 1 : 0)
            }
            .scrollDismissesKeyboard(.interactively)
            .id(en)
        }
        .safeAreaInset(edge: .top) { topBar }
        .overlay(alignment: .bottomTrailing) { SupportButton() }
        .overlay(alignment: .top) { toastView }
        .overlay { if busy { ProgressView("Đang xử lý…").padding(28).glass() } }
        .overlay { if welcome { popup.transition(.scale(scale: 0.85).combined(with: .opacity)) } }
        .overlay { if done { celebration.transition(.scale.combined(with: .opacity)) } }
        .sheet(isPresented: $settings) { SettingsView(dark: dark) }
        .onReceive(clock) { hour = Calendar.current.component(.hour, from: $0) }
        .tint(accent)
        .preferredColorScheme(dark ? .dark : .light)
        .onAppear { withAnimation(.spring(response: 0.7).delay(0.1)) { shown = true } }
        .onChange(of: item) { picked in
            Task {
                guard let raw = try? await picked?.loadTransferable(type: Data.self), let ui = UIImage(data: raw) else {
                    show(t("Không đọc được ảnh.", "Could not read the image."), false)
                    return
                }
                cropSource = ui
            }
        }
        .fullScreenCover(isPresented: Binding(get: { cropSource != nil }, set: { if !$0 { cropSource = nil } })) {
            if let src = cropSource {
                CropEditor(source: src, onDone: finishCrop, onCancel: { cropSource = nil })
            }
        }
    }

    func finishCrop(_ png: Data) {
        cropSource = nil
        Task {
            let out = await onBigStack { finalizeCrop(png) }
            withAnimation(.spring()) { image = out }
            show(out == nil ? t("Ảnh không hợp lệ.", "Invalid image.") : t("Ảnh đã sẵn sàng", "Image ready"), out != nil)
        }
    }

    var topBar: some View {
        HStack(spacing: 10) {
            Image(uiImage: bundleImage(logoFile(logoIndex)) ?? UIImage())
                .resizable().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 11))
            Text("YOUNJ (YENIUOI)").font(.system(.headline, design: .rounded).weight(.heavy))
            Spacer()
            Button {
                beep()
                withAnimation(.easeInOut) { theme = dark ? 1 : 2 }
            } label: {
                Image(systemName: dark ? "sun.max.fill" : "moon.fill").frame(width: 40, height: 40).glass(20)
            }
            Button { beep(); settings = true } label: {
                Image(systemName: "gearshape.fill").frame(width: 40, height: 40).glass(20)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .glass(30)
        .padding(.horizontal, 12)
    }

    var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("KHỔNG MẠNH YÊN").font(.caption.bold()).tracking(3).foregroundStyle(accent)
            Text("Garena Avatar").font(.system(.largeTitle, design: .rounded).bold())
            Text(t("Đổi ảnh đại diện Garena. Gọn nhẹ, không cần cài thêm gì.", "Change your Garena avatar. Light and simple.")).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) { Sticker(name: "peek", width: 96).offset(y: -12) }
    }

    var photoCard: some View {
        PhotosPicker(selection: $item, matching: .images) {
            VStack(spacing: 14) {
                photoStage
                Label(image == nil ? t("Chọn ảnh từ thư viện", "Choose from library") : t("Đổi ảnh khác", "Change photo"),
                      systemImage: "photo.on.rectangle.angled")
                    .font(.headline).foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(LinearGradient(colors: [sky, Color(red: 0.4, green: 0.72, blue: 1)], startPoint: .leading, endPoint: .trailing), in: Capsule())
                    .shadow(color: sky.opacity(0.6), radius: 12, y: 5)
                HStack {
                    ForEach(["512 × 512", "HEIC · PNG · JPG", t("Tự căn giữa", "Auto crop")], id: \.self) { chip in
                        Text(chip).font(.caption2.bold()).foregroundStyle(Color.primary)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(sky.opacity(0.25), in: Capsule())
                    }
                }
            }
        }
        .simultaneousGesture(TapGesture().onEnded { beep() })
        .card()
    }

    var photoStage: some View {
        ZStack {
            LinearGradient(colors: dark
                ? [Color(red: 0.07, green: 0.14, blue: 0.32), Color(red: 0.2, green: 0.45, blue: 0.7)]
                : [Color(red: 0.5, green: 0.78, blue: 1), Color(red: 0.88, green: 0.96, blue: 1)],
                startPoint: .top, endPoint: .bottom)
            decor(dark ? "moon.stars.fill" : "sun.max.fill", 34, -122, -140, .yellow)
            decor("cloud.fill", 70, 112, -118, .white.opacity(0.8))
            decor("cloud.fill", 100, -118, 118, .white.opacity(0.7))
            decor("cloud.fill", 80, 124, 140, .white.opacity(0.55))
            decor("sparkles", 28, 126, -30, .white)
            decor("sparkle", 22, -132, -34, .white)

            RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.55))
                .frame(width: 210, height: 256).rotationEffect(.degrees(-10)).offset(x: -16)
            RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.75))
                .frame(width: 210, height: 256).rotationEffect(.degrees(8)).offset(x: 16)

            VStack(spacing: 8) {
                ZStack {
                    Color(red: 0.86, green: 0.94, blue: 1)
                    if let image, let ui = UIImage(data: image) {
                        Image(uiImage: ui).resizable().scaledToFill()
                            .transition(.scale(scale: 1.3).combined(with: .opacity))
                    } else {
                        Sticker(name: "phone", width: 196).modifier(Floating())
                    }
                }
                .frame(width: 204, height: 204)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                Text(image == nil ? t("Chạm để thêm ảnh 📸", "Tap to add a photo 📸") : t("Xinh quá đi! 💙", "Looking great! 💙"))
                    .font(.system(.subheadline, design: .rounded).weight(.heavy))
                    .foregroundStyle(Color(red: 0.1, green: 0.25, blue: 0.45))
            }
            .padding(10).padding(.bottom, 4)
            .background(.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 3).fill(sky.opacity(0.85))
                    .frame(width: 84, height: 24).rotationEffect(.degrees(-4)).offset(y: -12)
            }
            .rotationEffect(.degrees(image == nil ? -3 : 2))
            .shadow(color: .black.opacity(0.25), radius: 18, y: 10)

            if image != nil {
                Sticker(name: "phone", width: 112).modifier(Floating())
                    .offset(x: 100, y: 112)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 340)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.6), lineWidth: 1.5))
    }

    func decor(_ symbol: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat, _ color: Color) -> some View {
        Image(systemName: symbol).font(.system(size: size)).foregroundStyle(color).offset(x: x, y: y)
    }

    var loginCard: some View {
        VStack(spacing: 12) {
            if let captcha {
                Image(uiImage: captcha.image).resizable().scaledToFit().frame(height: 80)
                TextField(t("Nhập mã trong ảnh", "Type the code"), text: $answer)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().field()
                Button(t("Xác minh", "Verify")) { beep(); verify() }.buttonStyle(MainButton()).disabled(answer.isEmpty)
                Button(t("Huỷ", "Cancel")) { beep(); gat_cancel(captcha.handle); self.captcha = nil }
            } else {
                if !SavedAccounts.list().isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(SavedAccounts.list(), id: \.self) { name in
                                Button(name) { beep(); account = name }
                                    .font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(sky.opacity(0.22), in: Capsule())
                            }
                        }
                    }
                }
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
                Button(t("Đổi avatar", "Change avatar")) { beep(); hapticBump(); submit() }
                    .buttonStyle(MainButton())
                    .disabled(image == nil || account.isEmpty || password.isEmpty || busy)
            }
            Label(t("Tài khoản và mật khẩu KHÔNG được lưu. Các bạn yên tâm!", "Your account and password are NOT saved."), systemImage: "checkmark.shield.fill")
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
            Sticker(name: "hug", width: 170).frame(maxWidth: .infinity)
            Text(t("Admin của YOUNJ (YENIUOI), người làm bản iOS này để bạn đổi avatar Garena ngay trên iPhone.", "Admin of YOUNJ (YENIUOI), maker of this iOS version."))
            Text(t("Cách dùng", "How to use")).font(.headline)
            Text(t("1. Chọn ảnh bạn thích.\n2. Nhập tài khoản và mật khẩu Garena.\n3. Bấm Đổi avatar, nhập mã xác minh nếu được hỏi.", "1. Pick a photo.\n2. Enter your Garena account and password.\n3. Tap Change avatar, solve the captcha if asked."))
            Text(t("Vì sao bạn có thể yên tâm", "Why you can relax")).font(.headline)
            Text(t("• App không ghi mật khẩu vào máy.\n• Đăng nhập gửi thẳng tới Garena, không qua máy chủ của admin.\n• Mã nguồn công khai để bạn tự kiểm tra. Riêng module ký gói tin (sign_cos.wasm) là file đóng gói sẵn.", "• The app does not store your password.\n• Login goes straight to Garena, not through the admin.\n• The source is public. The signing module (sign_cos.wasm) is a prebuilt binary."))
            link(t("Xem mã nguồn trên GitHub", "Source code on GitHub"), "link", repo)
            link("Zalo: 0981.309.921", "message.fill", zalo)
            link("Telegram: @younj_icloud", "paperplane.fill", "https://t.me/younj_icloud")
            Text("Dựa trên dự án mã nguồn mở của Yakayna (giấy phép MIT).").font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }

    var warningCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Warning", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.yellow)
            Text(t("Đây là dự án không chính thức, không liên kết với Garena. Chỉ dùng với tài khoản của chính bạn. Giao thức có thể thay đổi bất cứ lúc nào và việc dùng công cụ không chính thức có thể không nằm trong Điều khoản dịch vụ của Garena — hãy cân nhắc trước khi dùng.", "Unofficial project, not affiliated with Garena. Use only with your own account. The protocol may change at any time, and unofficial tools may not be allowed by Garena's Terms of Service."))
                .font(.footnote)
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.yellow.opacity(0.6)))
    }

    var footer: some View {
        VStack(spacing: 10) {
            Text(t("Lưu ý: Mọi tài nguyên và liên kết trên website đều được sưu tầm từ cộng đồng. Bản quyền thuộc về tác giả gốc.", "Note: resources and links are collected from the community. Rights belong to the original authors."))
                .font(.footnote)
            Text("© 2027 Khổng Mạnh Yên").font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(LinearGradient(colors: [accent, .pink, .purple], startPoint: .leading, endPoint: .trailing))
        }
        .multilineTextAlignment(.center)
        .padding(22).frame(maxWidth: .infinity).glass()
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(LinearGradient(colors: [accent, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
    }

    var celebration: some View {
        VStack(spacing: 14) {
            Sticker(name: "party", width: 230).modifier(Floating())
            Text(t("Đã đổi avatar! 🎉", "Avatar changed! 🎉")).font(.title2.bold())
            Button("OK") { beep(); withAnimation { done = false } }.buttonStyle(MainButton())
        }.padding(24).glass(34).padding(28)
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
        VStack(spacing: 12) {
                Sticker(name: "chao", width: 240, frames: 9).frame(height: 120)
                Text("Welcome!").font(.system(.largeTitle, design: .rounded).weight(.heavy)).foregroundStyle(accent)
                Text(t("Đổi avatar Garena trên iOS", "Garena avatar changer for iOS") + "\nAdmin: KHỔNG MẠNH YÊN").font(.headline)
                Text(t("Mở app, chọn ảnh, nhập tài khoản và mật khẩu Garena, bấm Đổi avatar. Toàn bộ phần khó (đăng nhập, ký gói tin, tải ảnh lên Garena) app tự lo.", "Pick a photo, sign in and tap Change avatar. The app handles the rest."))
                Text("Zalo: 0981.309.921\nTelegram: @younj_icloud").font(.subheadline).foregroundStyle(.secondary)
                Button(t("Bắt đầu", "Start")) {
                    beep()
                    withAnimation(.spring()) { welcome = false }
                }.buttonStyle(MainButton())
        }
        .multilineTextAlignment(.center)
        .padding(24).glass(34).padding(24)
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
                if rememberAccount { SavedAccounts.add(account.trimmingCharacters(in: .whitespaces)) }
                if let image { HistoryStore.save(image) }
                password = ""
                withAnimation(.spring()) { done = true }
            } else if r.code == "captcha_required", let h = r.handle,
                      let data = Data(base64Encoded: r.captcha_image ?? ""), let ui = UIImage(data: data) {
                captcha = (h, ui)
            } else {
                show(message(r.code), false)
            }
        }
    }
}
