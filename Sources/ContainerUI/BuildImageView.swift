import SwiftUI
import AppKit

struct BuildImageSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var contextDir = ""
    @State private var dockerfile = ""
    @State private var tag = ""
    @State private var noCache = false
    @State private var buildArgsText = ""

    @State private var isBuilding = false
    @State private var finished = false
    @State private var output: [LogLine] = []

    private var canBuild: Bool {
        !contextDir.trimmingCharacters(in: .whitespaces).isEmpty
            && !tag.trimmingCharacters(in: .whitespaces).isEmpty
            && !isBuilding
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.t("Construire une image")).font(.title3.bold())

            Form {
                Section(model.t("Source")) {
                    HStack {
                        TextField(model.t("Dossier de contexte"), text: $contextDir,
                                  prompt: Text("Dockerfile"))
                        Button(model.t("Choisir…")) { pickFolder() }
                    }
                    HStack {
                        TextField(model.t("Dockerfile (optionnel)"), text: $dockerfile,
                                  prompt: Text("<context>/Dockerfile"))
                        Button(model.t("Choisir…")) { pickFile() }
                    }
                }
                Section(model.t("Image")) {
                    TextField(model.t("Tag"), text: $tag, prompt: Text("ex. mon-app:latest"))
                    Toggle(model.t("Ignorer le cache (--no-cache)"), isOn: $noCache)
                    TextField(model.t("Build-args (CLE=VALEUR, séparés par virgule)"), text: $buildArgsText)
                }
            }
            .formStyle(.grouped)
            .disabled(isBuilding)

            if !output.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(output) { line in
                                Text(line.text)
                                    .font(.system(.caption2, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                            }
                        }
                        .padding(6)
                    }
                    .background(Color(nsColor: .textBackgroundColor))
                    .frame(height: 200)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                    .onChange(of: output.count) {
                        if let last = output.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            HStack {
                Spacer()
                Button(finished ? model.t("Fermer") : model.t("Annuler"), role: finished ? nil : .cancel) {
                    dismiss()
                }
                .disabled(isBuilding)
                Button {
                    build()
                } label: {
                    if isBuilding { ProgressView().controlSize(.small) }
                    else { Text(model.t("Construire")) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canBuild)
            }
        }
        .padding()
        .frame(width: 560)
    }

    private func build() {
        let spec = BuildSpec(
            contextDir: contextDir.trimmingCharacters(in: .whitespaces),
            dockerfile: dockerfile.trimmingCharacters(in: .whitespaces),
            tag: tag.trimmingCharacters(in: .whitespaces),
            noCache: noCache,
            buildArgs: buildArgsText.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        )
        output.removeAll()
        finished = false
        Task {
            isBuilding = true
            for await line in model.buildStream(spec: spec) {
                output.append(LogLine(text: line))
            }
            isBuilding = false
            finished = true
            await model.refresh()
        }
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url {
            contextDir = url.path
        }
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            dockerfile = url.path
        }
    }
}
