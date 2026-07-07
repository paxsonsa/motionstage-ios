import SwiftUI

/// A single live mapping: source output → target object/attribute, with an
/// ownership badge and (for this device's own mappings) a remove control.
struct MappingRow: View {
    let mapping: MappingEntry
    let targetObjectName: String?
    let owner: MappingOwner
    var isBusy: Bool = false
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(mapping.sourceOutput)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.msHUDBright)

                    Image(systemName: "arrow.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)

                    Text(targetLabel)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.msHUD)
                }

                HStack(spacing: 6) {
                    ownerBadge
                    if mapping.lock {
                        Label("LOCKED", systemImage: "lock.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color.msWarning)
                    }
                }
            }

            Spacer()

            if owner == .thisDevice, let onRemove {
                Button(action: onRemove) {
                    if isBusy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.msRecording)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color.msSurface)
    }

    private var targetLabel: String {
        let object = targetObjectName ?? String(mapping.targetObject.uuidString.prefix(8))
        return "\(object).\(mapping.targetAttribute)"
    }

    private var ownerBadge: some View {
        let (text, color) = owner == .thisDevice
            ? ("THIS DEVICE", Color.msConnected)
            : ("OTHER", Color.msHUDMuted)
        return Text(text)
            .font(.system(size: 8, weight: .bold))
            .tracking(1)
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 3).fill(color.opacity(0.12))
            )
    }
}
