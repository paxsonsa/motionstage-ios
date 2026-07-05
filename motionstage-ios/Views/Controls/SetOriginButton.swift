import SwiftUI

struct SetOriginButton: View {
    @Environment(MotionTrackingService.self) private var trackingService

    var body: some View {
        Button {
            trackingService.resetOrigin()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "scope")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.msHUD)
                Text("ZERO")
                    .font(.msControlLabel)
                    .foregroundStyle(Color.msHUDDim)
                    .tracking(0.5)
            }
            .frame(width: 44, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Color.msGridLine, lineWidth: 1)
            )
        }
    }
}

#if DEBUG
#Preview {
    PreviewHarness {
        SetOriginButton()
            .padding(40)
            .background(Color.msSurface)
    }
}
#endif
