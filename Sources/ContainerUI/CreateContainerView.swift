import SwiftUI

struct CreateContainerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var image = ""
    @State private var name = ""
    @State private var portsText = ""      // "8080:80, 9090:90"
    @State private var volumesText = ""    // "/host:/ctr, …"
    @State private var envText = ""        // une paire CLE=VALEUR par ligne
    @State private var cpus = ""
    @State private var memory = ""
    @State private var network = ""        // "" = défaut
    @State private var commandText = ""
    @State private var removeOnStop = false

    @State private var isCreating = false
    @State private var errorMessage: String?

    private var canCreate: Bool {
        !image.trimmingCharacters(in: .whitespaces).isEmpty && !isCreating
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(model.t("Nouveau conteneur")).font(.title3.bold())

            Form {
                Section(model.t("Image")) {
                    TextField(model.t("Référence"), text: $image,
                              prompt: Text("docker.io/library/nginx:latest"))
                    TextField(model.t("Nom (optionnel)"), text: $name, prompt: Text("ex. web"))
                }

                Section(model.t("Réseau & ports")) {
                    Picker(model.t("Réseau"), selection: $network) {
                        Text(model.t("Par défaut")).tag("")
                        ForEach(model.networks) { net in
                            Text(net.name).tag(net.name)
                        }
                    }
                    TextField(model.t("Ports"), text: $portsText,
                              prompt: Text("8080:80, …"))
                }

                Section(model.t("Ressources")) {
                    TextField(model.t("CPUs"), text: $cpus, prompt: Text("ex. 2"))
                    TextField(model.t("Mémoire"), text: $memory, prompt: Text("ex. 1G"))
                }

                Section(model.t("Volumes")) {
                    TextField(model.t("Montages"), text: $volumesText,
                              prompt: Text("/host:/ctr, …"))
                }

                Section(model.t("Variables d'environnement")) {
                    TextEditor(text: $envText)
                        .font(.system(.body, design: .monospaced))
                        .frame(height: 60)
                        .overlay(alignment: .topLeading) {
                            if envText.isEmpty {
                                Text("CLE=VALEUR").foregroundStyle(.tertiary)
                                    .padding(.horizontal, 5).padding(.vertical, 8)
                                    .allowsHitTesting(false)
                            }
                        }
                }

                Section(model.t("Avancé")) {
                    TextField(model.t("Commande (optionnel)"), text: $commandText,
                              prompt: Text(model.t("remplace la commande de l'image")))
                    Toggle(model.t("Supprimer à l'arrêt (--rm)"), isOn: $removeOnStop)
                }
            }
            .formStyle(.grouped)

            if isCreating {
                Label(model.t("Création… (le pull de l'image peut prendre un moment)"),
                      systemImage: "arrow.down.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if let errorMessage {
                VStack(alignment: .leading, spacing: 4) {
                    Label(friendlyHeadline(errorMessage), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                    Text(errorMessage)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.red)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
            }

            HStack {
                Spacer()
                Button(model.t("Annuler"), role: .cancel) { dismiss() }.disabled(isCreating)
                Button(model.t("Créer")) { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
        }
        .padding()
        .frame(width: 520)
    }

    private func create() {
        let spec = RunSpec(
            image: image.trimmingCharacters(in: .whitespaces),
            name: name.trimmingCharacters(in: .whitespaces),
            removeOnStop: removeOnStop,
            ports: splitList(portsText),
            volumes: splitList(volumesText),
            env: splitLines(envText),
            cpus: cpus.trimmingCharacters(in: .whitespaces),
            memory: memory.trimmingCharacters(in: .whitespaces),
            network: network,
            command: commandText.split(separator: " ").map(String.init)
        )
        Task {
            isCreating = true
            errorMessage = nil
            let error = await model.createContainer(spec)
            isCreating = false
            if let error {
                errorMessage = error
            } else {
                dismiss()
            }
        }
    }

    /// Traduit les erreurs courantes en explication claire, en gardant le
    /// détail technique en dessous.
    private func friendlyHeadline(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("401") || lower.contains("unauthorized")
            || lower.contains("404") || lower.contains("not found")
            || lower.contains("manifest") {
            return model.t("Image introuvable ou privée. Vérifiez le nom et le tag (ex. docker.io/library/nginx:latest).")
        }
        if lower.contains("already in use") || lower.contains("already exists") {
            return model.t("Ce nom de conteneur est déjà utilisé.")
        }
        if lower.contains("network") {
            return model.t("Problème de réseau — vérifiez le réseau sélectionné.")
        }
        if lower.contains("no such") || lower.contains("no route")
            || lower.contains("connection") || lower.contains("timeout") {
            return model.t("Impossible de joindre le registre (connexion réseau ?).")
        }
        return model.t("Échec de la création du conteneur.")
    }

    /// Sépare par virgule (ports, volumes).
    private func splitList(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Sépare par ligne (variables d'environnement).
    private func splitLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
