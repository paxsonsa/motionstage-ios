import MotionStageClient
import SwiftUI

/// Live mapping editor backed by the operator-plane wire ops. Lists the active
/// scene's objects/attributes as target pickers, shows existing mappings with
/// ownership, and lets the user create own-device mappings / remove their own.
/// The mapping list reflects server-confirmed state (folded `MappingCreated` /
/// `MappingRemoved` events), not optimistic local edits.
struct MappingView: View {
    @Environment(MotionStageService.self) private var service

    @State private var sourceOutput: String = StandardAttributes.all.first ?? ""
    @State private var targetObjectID: UUID?
    @State private var targetAttribute: String?
    @State private var isCreating = false
    @State private var removingID: UUID?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !service.isConnected {
                disconnectedState
            } else {
                existingMappingsSection
                createMappingSection
                if let errorMessage {
                    errorBanner(errorMessage)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: activeScene?.id) { _, _ in syncSelection() }
        .onAppear { syncSelection() }
    }

    // MARK: - Derived

    private var activeScene: SceneEntry? {
        service.sceneState.activeSceneEntry
    }

    private var objects: [SceneObjectEntry] {
        activeScene?.objects ?? []
    }

    private var selectedObject: SceneObjectEntry? {
        guard let targetObjectID else { return nil }
        return objects.first { $0.objectID == targetObjectID }
    }

    private var attributes: [SceneAttributeEntry] {
        selectedObject?.attributes ?? []
    }

    private var canCreate: Bool {
        service.isConnected
            && !sourceOutput.isEmpty
            && targetObjectID != nil
            && targetAttribute != nil
            && !isCreating
    }

    // MARK: - Sections

    private var disconnectedState: some View {
        VStack(spacing: 10) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Color.msHUDMuted)
            Text("Connect to a server to manage mappings")
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .foregroundStyle(Color.msHUDDim)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    private var existingMappingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("ACTIVE MAPPINGS")

            if service.sceneState.mappings.isEmpty {
                Text("No mappings yet")
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color.msHUDDim)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 12)
                    .background(Color.msSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                VStack(spacing: 1) {
                    ForEach(service.sceneState.mappings) { mapping in
                        MappingRow(
                            mapping: mapping,
                            targetObjectName: service.sceneState.objectName(mapping.targetObject),
                            owner: service.sceneState.owner(of: mapping, myDeviceID: service.deviceUUID),
                            isBusy: removingID == mapping.mappingID,
                            onRemove: { remove(mapping) }
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var createMappingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("NEW MAPPING (THIS DEVICE)")

            pickerRow("Source Output") {
                Picker("Source Output", selection: $sourceOutput) {
                    ForEach(StandardAttributes.all, id: \.self) { output in
                        Text(output).tag(output)
                    }
                }
                .pickerStyle(.menu)
                .tint(Color.msHUDBright)
            }

            pickerRow("Target Object") {
                Picker("Target Object", selection: $targetObjectID) {
                    Text("Select…").tag(UUID?.none)
                    ForEach(objects) { object in
                        Text(object.name).tag(UUID?.some(object.objectID))
                    }
                }
                .pickerStyle(.menu)
                .tint(Color.msHUDBright)
                .disabled(objects.isEmpty)
            }

            pickerRow("Target Attribute") {
                Picker("Target Attribute", selection: $targetAttribute) {
                    Text("Select…").tag(String?.none)
                    ForEach(attributes) { attribute in
                        Text(attribute.name).tag(String?.some(attribute.name))
                    }
                }
                .pickerStyle(.menu)
                .tint(Color.msHUDBright)
                .disabled(attributes.isEmpty)
            }

            Button(action: create) {
                HStack(spacing: 8) {
                    if isCreating { ProgressView().controlSize(.mini) }
                    Text("CREATE MAPPING")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .tracking(1.5)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(canCreate ? Color.msLive : Color.msHUDMuted)
                )
            }
            .buttonStyle(.plain)
            .disabled(!canCreate)
        }
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Color.msHUDDim)
            .tracking(2)
    }

    private func pickerRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Color.msHUDDim)
                .tracking(1)
            Spacer()
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.msSurface)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func errorBanner(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12, weight: .regular, design: .monospaced))
            .foregroundStyle(Color.msRecording)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6).fill(Color.msRecording.opacity(0.08))
            )
    }

    // MARK: - Actions

    /// Keep object/attribute selections valid as the scene snapshot changes.
    private func syncSelection() {
        if let targetObjectID, !objects.contains(where: { $0.objectID == targetObjectID }) {
            self.targetObjectID = nil
        }
        if targetObjectID == nil {
            targetObjectID = objects.first?.objectID
        }
        if let targetAttribute, !attributes.contains(where: { $0.name == targetAttribute }) {
            self.targetAttribute = nil
        }
        if targetAttribute == nil {
            targetAttribute = attributes.first?.name
        }
    }

    private func create() {
        guard let targetObjectID, let targetAttribute else { return }
        errorMessage = nil
        isCreating = true
        Task {
            defer { isCreating = false }
            do {
                // The mapping list updates from the folded MappingCreated event;
                // we only await the server's confirmation / typed rejection here.
                _ = try await service.createMapping(
                    sourceOutput: sourceOutput,
                    targetObject: targetObjectID,
                    targetAttribute: targetAttribute
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func remove(_ mapping: MappingEntry) {
        errorMessage = nil
        removingID = mapping.mappingID
        Task {
            defer { removingID = nil }
            do {
                try await service.removeMapping(mapping.mappingID)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Disconnected") {
    PreviewHarness {
        ScrollView { MappingView() }
            .background(Color.msBackground)
    }
}

#endif
