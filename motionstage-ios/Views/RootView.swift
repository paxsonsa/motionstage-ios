import SwiftUI

struct RootView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService
    @State private var showConnectionSheet = false
    @State private var showSettings = false

    var body: some View {
        HStack(spacing: 0) {
            ViewportView {
                showConnectionSheet = true
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SidebarView(
                showConnectionSheet: $showConnectionSheet,
                showSettings: $showSettings
            )
        }
        .background(Color.msBackground.ignoresSafeArea())
        .sheet(isPresented: $showConnectionSheet) {
            ConnectionSheet()
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView()
        }
        .onChange(of: motionStageService.isConnected) {
            videoStreamingService.updateConnectionState(isConnected: motionStageService.isConnected)
            if !motionStageService.isConnected {
                videoStreamingService.stop()
            }
        }
        .statusBarHidden()
    }
}
