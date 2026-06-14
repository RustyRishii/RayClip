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
}
