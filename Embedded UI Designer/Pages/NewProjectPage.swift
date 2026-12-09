import AppKit
import SwiftUI

struct NewProjectPage: View {
    let create: (DesignProject, URL, String, ESPIDFProjectOptions) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var filename = "main.yaml"
    @State private var display = DisplaySettings()
    @State private var firmware = ESPIDFProjectOptions()
    @State private var folder: URL?
    @State private var creationError: String?
    @FocusState private var nameFocused: Bool

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var yamlFilename: String? { ProjectFiles.yamlFilename(filename) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New Project").font(.title2.bold())
            Form {
                TextField("Project Name", text: $name, prompt: Text("Defaults to filename"))
                    .focused($nameFocused)
                TextField("YAML Filename", text: $filename)

                if yamlFilename == nil {
                    Text("Enter a valid filename without a folder path.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Picker("Screen Shape", selection: $display.shape) {
                    ForEach(DisplayShape.allCases) { Text($0.rawValue).tag($0) }
                }
                NumberField(display.shape == .circular ? "Diameter (px)" : "Width (px)",
                            value: $display.width, range: 1...4096)
                if display.shape == .rectangular {
                    NumberField("Height (px)", value: $display.height, range: 1...4096)
                }

                Picker("Color Depth", selection: $display.depth) {
                    ForEach(ColorDepth.allCases) { Text($0.title).tag($0) }
                }
                Section("ESP-IDF Hardware") {
                    Toggle("Touch Screen", isOn: $firmware.touchScreen)
                    NumberField("Number of Buttons", value: $firmware.buttonCount,
                                range: ESPIDFProjectOptions.buttonRange)
                }
                LabeledContent("Project Folder") {
                    VStack(alignment: .trailing, spacing: 4) {
                        Button("Choose Folder…", action: chooseFolder)
                        Text(folder?.path(percentEncoded: false) ?? "No folder selected")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            .formStyle(.grouped)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create", action: createProject)
                    .keyboardShortcut(.defaultAction)
                    .disabled(yamlFilename == nil || folder == nil)
            }
        }
        .padding(24)
        .frame(width: 430)
        .onAppear { nameFocused = true }
        .alert("Couldn’t Create Project", isPresented: Binding {
            creationError != nil
        } set: { presented in
            if !presented {
                creationError = nil
            }
        }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(creationError ?? "")
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Choose Folder"
        panel.directoryURL = folder

        if panel.runModal() == .OK {
            folder = panel.url
        }
    }

    private func createProject() {
        var settings = display

        if settings.shape == .circular {
            settings.height = settings.width
        }

        guard let folder, let filename = yamlFilename, settings.isValid else {
            return
        }

        let projectName = cleanName.isEmpty ? (filename as NSString).deletingPathExtension : cleanName

        do {
            try create(DesignProject(name: projectName, display: settings), folder, filename, firmware)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            creationError = "The selected folder already contains a file or directory needed for this project. Choose another folder or resolve the conflicting name."
        } catch {
            creationError = error.localizedDescription
        }
    }
}
