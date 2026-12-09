import SwiftUI

enum DesignStyle {
    static let panelRadius: CGFloat = 16
    static let panelSpacing: CGFloat = 8
    static let windowBackground = Color(red: 0.067, green: 0.067, blue: 0.075)
    static let fieldBackground = Color.white.opacity(0.07)
    static let hairline = Color.white.opacity(0.08)
    static let secondaryText = Color(red: 0.92, green: 0.92, blue: 0.96).opacity(0.7)
}

extension View {
    func glassPanel() -> some View {
        self
            .glassEffect(.regular.tint(.black.opacity(0.35)), in: .rect(cornerRadius: DesignStyle.panelRadius))
            .overlay(RoundedRectangle(cornerRadius: DesignStyle.panelRadius).strokeBorder(DesignStyle.hairline))
    }

    func valuePill() -> some View {
        self
            .monospacedDigit()
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(DesignStyle.fieldBackground, in: .rect(cornerRadius: 6))
    }
}

struct BackdropView: View {
    let image: CGImage?

    var body: some View {
        ZStack {
            DesignStyle.windowBackground
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .blur(radius: 70)
                    .saturation(1.4)
                    .brightness(-0.3)
            }
        }
        .ignoresSafeArea()
    }
}
