import SwiftUI

struct ImagesView: View {
    @Environment(AppModel.self) private var model
    @State private var pullReference = ""
    @State private var isPulling = false
    @State private var showingBuild = false

    var body: some View {
        VStack(spacing: 0) {
            pullBar
            Divider()
            List {
                if model.images.isEmpty {
                    Text(model.t("Aucune image.")).foregroundStyle(.secondary)
                }
                ForEach(model.images) { image in
                    ImageRow(image: image)
                }
            }
        }
        .navigationTitle(model.t("Images"))
        .toolbar {
            ToolbarItem {
                Button { showingBuild = true } label: {
                    Image(systemName: "hammer")
                }
                .help(model.t("Construire une image"))
            }
            ToolbarItem {
                Button { Task { await model.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(model.t("Rafraîchir"))
            }
        }
        .sheet(isPresented: $showingBuild) { BuildImageSheet() }
    }

    private var pullBar: some View {
        HStack {
            TextField("ex. docker.io/library/alpine:latest", text: $pullReference)
                .textFieldStyle(.roundedBorder)
                .onSubmit(pull)
            Button {
                pull()
            } label: {
                if isPulling { ProgressView().controlSize(.small) }
                else { Label(model.t("Pull"), systemImage: "arrow.down.circle") }
            }
            .disabled(pullReference.trimmingCharacters(in: .whitespaces).isEmpty || isPulling)
        }
        .padding()
    }

    private func pull() {
        let ref = pullReference.trimmingCharacters(in: .whitespaces)
        guard !ref.isEmpty, !isPulling else { return }
        Task {
            isPulling = true
            await model.pullImage(ref)
            isPulling = false
            pullReference = ""
        }
    }
}

struct ImageRow: View {
    let image: ImageInfo
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Image(systemName: "square.stack.3d.up.fill")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(image.reference).fontWeight(.medium).lineLimit(1)
                if let digest = image.digest {
                    Text(digest)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(ByteFormat.string(image.sizeBytes))
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(role: .destructive) {
                Task { await model.deleteImage(image) }
            } label: {
                Image(systemName: "trash")
            }
            .help(model.t("Supprimer l'image"))
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button(role: .destructive) {
                Task { await model.deleteImage(image) }
            } label: {
                Label(model.t("Supprimer"), systemImage: "trash")
            }
        }
    }
}
