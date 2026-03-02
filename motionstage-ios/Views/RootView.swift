import SwiftUI

struct RootView: View {
    @Environment(MotionStageService.self) private var motionStageService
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
        .background(Color.msBackground)
        .ignoresSafeArea()
        .sheet(isPresented: $showConnectionSheet) {
            ConnectionSheet()
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView()
        }
        .statusBarHidden()
    }
}
