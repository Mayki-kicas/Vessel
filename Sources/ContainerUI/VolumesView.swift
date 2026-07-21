import SwiftUI

struct VolumesView: View {
    @Environment(AppModel.self) private var model
    @State private var showingCreate = false

    /// Somme des tailles allouées + total des images (petit récap « df »).
    private var summary: String {
        let volTotal = model.volumes.reduce(Int64(0)) { $0 + ($1.sizeBytes ?? 0) }
        let imgTotal = model.images.reduce(Int64(0)) { $0 + ($1.sizeBytes ?? 0) }
        return "Volumes : \(ByteFormat.string(volTotal)) alloués  •  "
            + "Images : \(ByteFormat.string(imgTotal))"
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    if model.volumes.isEmpty {
                        Text(model.t("Aucun volume.")).foregroundStyle(.secondary)
                    }
                    ForEach(model.volumes) { volume in
                        VolumeRow(volume: volume)
                    }
                } footer: {
                    Text(summary).font(.caption)
                }
            }
        }
        .navigationTitle(model.t("Volumes"))
        .toolbar {
            ToolbarItem {
                Button { showingCreate = true } label: { Image(systemName: "plus") }
                    .help(model.t("Créer un volume"))
            }
            ToolbarItem {
                Button { Task { await model.pruneVolumes() } } label: {
                    Image(systemName: "trash.slash")
                }
                .help(model.t("Purger les volumes inutilisés"))
            }
            ToolbarItem {
                Button { Task { await model.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(model.t("Rafraîchir"))
            }
        }
        .sheet(isPresented: $showingCreate) { CreateVolumeSheet() }
    }
}

struct VolumeRow: View {
    let volume: VolumeInfo
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Image(systemName: "externaldrive.fill").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(volume.name).fontWeight(.medium)
                Text([volume.driver, volume.format,
                      volume.sizeBytes.map { "max \(ByteFormat.string($0))" }]
                    .compactMap { $0 }.joined(separator: "  •  "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(role: .destructive) {
                Task { await model.deleteVolume(volume) }
            } label: {
                Image(systemName: "trash")
            }
            .help(model.t("Supprimer"))
        }
        .padding(.vertical, 3)
    }
}

struct CreateVolumeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var size = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.t("Nouveau volume")).font(.title3.bold())
            Form {
                TextField(model.t("Nom"), text: $name, prompt: Text("ex. data"))
                TextField(model.t("Taille (optionnel)"), text: $size, prompt: Text("ex. 10G"))
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(model.t("Annuler"), role: .cancel) { dismiss() }
                Button(model.t("Créer")) {
                    let n = name.trimmingCharacters(in: .whitespaces)
                    let s = size.trimmingCharacters(in: .whitespaces)
                    Task { await model.createVolume(name: n, size: s) }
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
