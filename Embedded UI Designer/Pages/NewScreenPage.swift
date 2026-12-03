import SwiftUI

struct NewScreenPage: View {
    let usedIDs: Set<String>
    let add: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var customID: String?
    @FocusState private var nameFocused: Bool

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var screenID: Binding<String> {
        Binding { customID ?? DesignScreen.suggestedID(for: name) } set: { customID = $0 }
    }
    private var cleanID: String { screenID.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool { !cleanName.isEmpty && DesignScreen.isValidID(cleanID) && !usedIDs.contains(cleanID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Screen").font(.title2.bold())
            Form {
                TextField("Name", text: $name).focused($nameFocused)
                TextField("Screen ID", text: screenID)
            }
            .formStyle(.grouped)
            .fixedSize(horizontal: false, vertical: true)

            Text(usedIDs.contains(cleanID)
                 ? "This screen ID is already in use."
                 : "Use up to 64 letters, digits, and underscores. Start with a letter or underscore.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Screen") {
                    guard canAdd else {
                        return
                    }

                    add(cleanName, cleanID)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canAdd)
            }
        }
        .padding(24)
        .frame(width: 400)
        .onAppear { nameFocused = true }
    }
}
