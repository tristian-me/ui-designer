import SwiftUI

extension View {
    func workspaceError(_ workspace: Workspace) -> some View {
        alert("Project Error", isPresented: Binding {
            workspace.errorMessage != nil
        } set: { presented in
            if !presented {
                workspace.errorMessage = nil
            }
        }) {
            Button("OK", role: .cancel) { workspace.errorMessage = nil }
        } message: {
            Text(workspace.errorMessage ?? "")
        }
    }
}
