import SwiftUI

struct SetOriginButton: View {
    @Environment(MotionTrackingService.self) private var trackingService

    var body: some View {
        Button {
            trackingService.resetOrigin()
        } label: {
            Image(systemName: "scope")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.msHUD)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.msHUD.opacity(0.4), lineWidth: 1)
                )
        }
    }
}
