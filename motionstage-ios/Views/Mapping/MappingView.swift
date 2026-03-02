import SwiftUI

struct MappingView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Output Attributes")
                .font(.headline)
                .padding(.horizontal)

            List {
                ForEach(AttributeInfo.standardAttributes) { attr in
                    AttributeRow(attribute: attr)
                }
            }
            .listStyle(.plain)
        }
        .background(Color.msBackground)
    }
}

struct AttributeInfo: Identifiable {
    let id: String
    let name: String
    let type: String

    static let standardAttributes: [AttributeInfo] = [
        AttributeInfo(id: "motion.position", name: "motion.position", type: "Vec3f"),
        AttributeInfo(id: "motion.rotation", name: "motion.rotation", type: "Quatf"),
        AttributeInfo(id: "motion.velocity", name: "motion.velocity", type: "Vec3f"),
        AttributeInfo(id: "camera.focal_length", name: "camera.focal_length", type: "Float32"),
        AttributeInfo(id: "camera.focus_distance", name: "camera.focus_distance", type: "Float32"),
        AttributeInfo(id: "camera.aperture", name: "camera.aperture", type: "Float32"),
    ]
}
