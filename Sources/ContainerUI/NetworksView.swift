import SwiftUI

struct NetworksView: View {
    @Environment(AppModel.self) private var model
    @State private var showingCreate = false

    var body: some View {
        VStack(spacing: 0) {
            List {
                if model.networks.isEmpty {
                    Text(model.t("Aucun réseau défini.")).foregroundStyle(.secondary)
                }
                ForEach(model.networks) { network in
                    NetworkRow(network: network)
                }
            }
        }
        .navigationTitle(model.t("Réseaux"))
        .toolbar {
            ToolbarItem {
                Button { showingCreate = true } label: {
                    Image(systemName: "plus")
                }
                .help(model.t("Créer un réseau"))
            }
            ToolbarItem {
                Button { Task { await model.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(model.t("Rafraîchir"))
            }
        }
        .sheet(isPresented: $showingCreate) {
            CreateNetworkSheet()
        }
    }
}

struct NetworkRow: View {
    let network: NetworkInfo
    @Environment(AppModel.self) private var model
    @State private var showingInspect = false

    var body: some View {
        HStack {
            Image(systemName: "network")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(network.name).fontWeight(.medium)
                    if let mode = network.mode {
                        Text(mode)
                            .font(.caption2)
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                }
                Text([network.subnet.map { "subnet \($0)" },
                      network.gateway.map { "gw \($0)" }]
                    .compactMap { $0 }.joined(separator: "  •  "))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showingInspect = true
            } label: {
                Image(systemName: "info.circle")
            }
            .help(model.t("Inspecter"))
            Button(role: .destructive) {
                Task { await model.deleteNetwork(network) }
            } label: {
                Image(systemName: "trash")
            }
            .help(model.t("Supprimer le réseau"))
            // `default` est le réseau intégré : on évite de le supprimer.
            .disabled(network.name == "default")
        }
        .padding(.vertical, 3)
        .sheet(isPresented: $showingInspect) {
            NetworkInspectSheet(network: network)
        }
    }
}

struct NetworkInspectSheet: View {
    let network: NetworkInfo
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var detail: NetworkDetail?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(network.name, systemImage: "network").font(.title3.bold())
                Spacer()
                Button(model.t("Fermer")) { dismiss() }.keyboardShortcut(.cancelAction)
            }

            if let detail {
                VStack(alignment: .leading, spacing: 6) {
                    row(model.t("Mode"), detail.mode ?? "—")
                    row(model.t("Sous-réseau"), detail.subnet ?? "—")
                    row(model.t("Gateway"), detail.gateway ?? "—")
                    row(model.t("Interne"), detail.internalOnly.map { $0 ? model.t("oui") : model.t("non") } ?? "—")
                    if !detail.labels.isEmpty {
                        row(model.t("Labels"), detail.labels.joined(separator: ", "))
                    }
                }

                Text(model.t("JSON brut")).font(.headline)
                ScrollView {
                    Text(detail.rawJSON)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .background(Color(nsColor: .textBackgroundColor))
                .frame(height: 240)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            } else {
                ProgressView(model.t("Inspection…")).frame(maxWidth: .infinity).padding()
            }
        }
        .padding()
        .frame(width: 480)
        .task { detail = await model.inspectNetwork(network) }
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(key).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
            Text(value).textSelection(.enabled)
            Spacer()
        }
        .font(.callout)
    }
}

struct CreateNetworkSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var subnet = ""
    @State private var internalOnly = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.t("Nouveau réseau")).font(.title3.bold())

            Form {
                TextField(model.t("Nom"), text: $name, prompt: Text("ex. backend"))
                TextField(model.t("Sous-réseau (optionnel)"), text: $subnet, prompt: Text("ex. 192.168.100.0/24"))
                Toggle(model.t("Réseau interne (sans accès sortant)"), isOn: $internalOnly)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button(model.t("Annuler"), role: .cancel) { dismiss() }
                Button(model.t("Créer")) {
                    let trimmed = name.trimmingCharacters(in: .whitespaces)
                    let sub = subnet.trimmingCharacters(in: .whitespaces)
                    Task {
                        await model.createNetwork(
                            name: trimmed,
                            subnet: sub.isEmpty ? nil : sub,
                            internalOnly: internalOnly
                        )
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 420)
    }
}
