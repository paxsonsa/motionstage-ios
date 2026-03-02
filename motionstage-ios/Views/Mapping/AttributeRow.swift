import SwiftUI

struct AttributeRow: View {
    let attribute: AttributeInfo

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(attribute.name)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                Text(attribute.type)
                    .font(.msLabel)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "arrow.right")
                .foregroundStyle(.secondary)
                .font(.caption)

            Text("--")
                .font(.msLabel)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}
