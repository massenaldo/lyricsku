import SwiftUI

/// "+0.5 s" on the overlay for 1.5 s after a sync offset change (spec 8).
struct OffsetToast: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                Capsule().fill(Color(red: 18 / 255, green: 19 / 255, blue: 22 / 255).opacity(0.9))
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 1))
    }
}
