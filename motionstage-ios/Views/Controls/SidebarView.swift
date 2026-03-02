import SwiftUI

struct SidebarView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Binding var showConnectionSheet: Bool
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Connection indicator
            Button {
                showConnectionSheet = true
            } label: {
                Circle()
                    .fill(connectionColor)
                    .frame(width: 12, height: 12)
                    .padding(16)
            }
            .padding(.top, 4)

            Divider().background(Color.msGridLine)

            Spacer()

            // Live toggle
            LiveButton()

            Spacer().frame(height: 16)

            // Record button
            RecordButton()

            Spacer().frame(height: 16)

            // Reset button
            ResetButton()

            Spacer()

            Divider().background(Color.msGridLine)

            // Settings
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20))
                    .foregroundStyle(Color.msHUD)
                    .frame(width: 64, height: 48)
            }
            .padding(.bottom, 4)
        }
        .safeAreaPadding(.vertical)
        .frame(width: 64)
        .background(Color.msSurface)
    }

    private var connectionColor: Color {
        switch motionStageService.connectionState {
        case .disconnected: .gray
        case .connecting: .yellow
        case .connected: .green
        case .error: .red
        }
    }
}
