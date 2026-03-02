import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: SettingsTab = .connection

    enum SettingsTab: String, CaseIterable {
        case connection = "Connection"
        case motion = "Motion"
        case attributes = "Attributes"
    }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                sidebarView
                Divider()
                detailView
            }
            .background(Color.msBackground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
    
    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                sidebarButton(for: tab)
            }
        }
        .padding(.top, 12)
        .frame(minWidth: 180, maxWidth: 180, maxHeight: .infinity, alignment: .top)
        .background(Color.msSurface)
    }
    
    private func sidebarButton(for tab: SettingsTab) -> some View {
        Button {
            selectedTab = tab
        } label: {
            let isSelected = selectedTab == tab
            Text(tab.rawValue)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .white : Color.msHUD)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(isSelected ? Color.msLive.opacity(0.3) : Color.clear)
        }
        .buttonStyle(.plain)
    }
    
    private var detailView: some View {
        ScrollView {
            switch selectedTab {
            case .connection:
                ConnectionSettingsView()
            case .motion:
                MotionSettingsView()
            case .attributes:
                AttributeSettingsView()
            }
        }
        .frame(maxWidth: .infinity)
    }
}
