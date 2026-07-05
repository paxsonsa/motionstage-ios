import MotionStageClient
import SwiftUI

struct RootView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService
    @State private var showConnectionSheet = false
    @State private var showSettings = false
    @State private var settingsInitialTab: SettingsView.SettingsTab = .connection

    var body: some View {
        HStack(spacing: 0) {
            ViewportView(
                onConnectTapped: {
                    showConnectionSheet = true
                },
                onTrackSettingsTapped: {
                    settingsInitialTab = .motion
                    showSettings = true
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SidebarView(
                showConnectionSheet: $showConnectionSheet,
                showSettings: $showSettings
            )
        }
        .background(Color.msBackground)
        .sheet(isPresented: $showConnectionSheet) {
            ConnectionSheet()
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView(initialTab: settingsInitialTab)
        }
        .onChange(of: motionStageService.isConnected) {
            videoStreamingService.updateConnectionState(isConnected: motionStageService.isConnected)
            if !motionStageService.isConnected {
                videoStreamingService.stop()
            }
        }
        .onChange(of: showSettings) {
            if !showSettings {
                settingsInitialTab = .connection
            }
        }
        .statusBarHidden()
    }
}

// MARK: - Workflow Previews

#if DEBUG

#Preview("1. Launch — Connect", traits: .landscapeLeft) {
    PreviewHarness {
        RootView()
    }
}

#Preview("2. Connected — Idle", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview-abc123"),
        sample: PreviewData.stillSample,
        focalLength: 35,
        focusDistance: 2.0,
        aperture: 4.0
    ) {
        RootView()
    }
}

#Preview("3. Live Streaming", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview-abc123"),
        mode: .live,
        sample: PreviewData.activeSample,
        timecode: 8.7,
        focalLength: 50,
        focusDistance: 1.5,
        aperture: 2.8
    ) {
        RootView()
    }
}

#Preview("4. Recording Take", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview-abc123"),
        mode: .recording,
        sample: PreviewData.activeSample,
        timecode: 64.5,
        focalLength: 85,
        focusDistance: 3.0,
        aperture: 1.8
    ) {
        RootView()
    }
}

#endif
