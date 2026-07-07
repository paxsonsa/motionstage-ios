import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: SettingsTab

    init(initialTab: SettingsTab = .connection) {
        _selectedTab = State(initialValue: initialTab)
    }

    enum SettingsTab: String, CaseIterable {
        case connection = "Connection"
        case motion = "Motion"
        case attributes = "Camera"
        case mapping = "Mapping"
    }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                settingsSidebar
                Rectangle().fill(Color.msGridLine.opacity(0.4)).frame(width: 0.5)
                settingsDetail
            }
            .background(Color.msBackground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.msSurface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Color.msHUD)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var settingsSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                settingsTabButton(tab)
            }
        }
        .padding(.top, 12)
        .frame(minWidth: 180, maxWidth: 180, maxHeight: .infinity, alignment: .top)
        .background(Color.msSurface)
    }

    private func settingsTabButton(_ tab: SettingsTab) -> some View {
        Button {
            selectedTab = tab
        } label: {
            let isSelected = selectedTab == tab
            HStack(spacing: 10) {
                // Tab icon
                Image(systemName: tabIcon(tab))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isSelected ? Color.msLive : Color.msHUDDim)
                    .frame(width: 20)

                Text(tab.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.msHUDBright : Color.msHUD)

                Spacer()

                // Selection indicator bar
                if isSelected {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.msLive)
                        .frame(width: 3, height: 20)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(isSelected ? Color.msLive.opacity(0.08) : Color.clear)
        }
        .buttonStyle(.plain)
    }

    private func tabIcon(_ tab: SettingsTab) -> String {
        switch tab {
        case .connection: "antenna.radiowaves.left.and.right"
        case .motion: "move.3d"
        case .attributes: "camera.aperture"
        case .mapping: "point.3.connected.trianglepath.dotted"
        }
    }

    private var settingsDetail: some View {
        ScrollView {
            switch selectedTab {
            case .connection:
                ConnectionSettingsView()
            case .motion:
                MotionSettingsView()
            case .attributes:
                AttributeSettingsView()
            case .mapping:
                MappingView()
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Connection Tab", traits: .landscapeLeft) {
    PreviewHarness(connection: .connected(sessionID: "preview-abc123")) {
        SettingsView()
    }
}

#Preview("Camera Tab", traits: .landscapeLeft) {
    PreviewHarness(connection: .connected(sessionID: "preview")) {
        SettingsView()
    }
}

#endif
