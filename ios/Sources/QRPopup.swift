import SwiftUI

/// Shows the YOUNJ LY CAFE transfer QR, opened from the Settings donate card.
struct QRPopup: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Text(t("Quét để ủng hộ", "Scan to support")).font(.title3.bold())
            Image(uiImage: bundleImage("qr.png") ?? UIImage())
                .resizable().scaledToFit()
                .frame(maxWidth: 280)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
            Text("MB Bank · 150313 · KHONG MANH YEN")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(t("Đóng", "Close")) { beep(); dismiss() }.buttonStyle(MainButton())
        }
        .padding(28)
    }
}
