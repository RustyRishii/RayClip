import SwiftUI

extension Color {
    // Black/white palette (60-30-10 via neutral contrast):
    // 60% black surfaces, 30% white primary text, 10% white-muted accents.
    static let rayClipPrimary = Color.white
    static let rayClipSecondary = Color.white.opacity(0.72)
    static let rayClipMuted = Color.white.opacity(0.5)
    static let rayClipDeep = Color.black

    // Existing names preserved to keep call sites stable.
    static let rayClipBrand = rayClipPrimary
    static let notchSurface: Color = .black

    // Softer-on-eye text for dark surfaces.
    static let notchTextPrimary = Color.white.opacity(0.95)
    static let notchTextSecondary = Color.white.opacity(0.78)
    static let notchTextTertiary = Color.white.opacity(0.58)

    static let rayClipDivider = Color.white.opacity(0.2)

    // Solid app background, taken from the second stop of the previous settings gradient.
    static let rayClipAppBackground = Color(red: 0.965, green: 0.965, blue: 0.97)
}

struct RayClipPhoneGlyph: View {
    var size: CGFloat = 22
    var color: Color = Color.black.opacity(0.54)

    var body: some View {
        let lineWidth = max(1.5, size * 0.08)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                .stroke(color, lineWidth: lineWidth)
                .frame(width: size * 0.62, height: size)
            Capsule()
                .fill(color)
                .frame(width: size * 0.18, height: lineWidth)
                .offset(y: -size * 0.34)
        }
        .frame(width: size, height: size)
    }
}
