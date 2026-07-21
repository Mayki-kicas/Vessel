import SwiftUI

struct ContainerListView: View {
    @Environment(AppModel.self) private var model
    @State private var showingCreate = false

    var body: some View {
        @Bindable var model = model

        List(selection: $model.selectedContainerID) {
            if model.containers.isEmpty {
                Text(model.t("Aucun conteneur."))
                    .foregroundStyle(.secondary)
            }
            ForEach(model.containers) { container in
                ContainerRow(container: container)
                    .tag(container.id)
            }
        }
        .navigationTitle(model.t("Conteneurs"))
        .navigationSplitViewColumnWidth(min: 280, ideal: 340)
        .toolbar {
            ToolbarItem {
                Button {
                    showingCreate = true
                } label: {
                    Image(systemName: "plus")
                }
                .help(model.t("Nouveau conteneur"))
            }
            ToolbarItem {
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(model.t("Rafraîchir"))
            }
        }
        .sheet(isPresented: $showingCreate) {
            CreateContainerSheet()
        }
    }
}

struct ContainerRow: View {
    let container: ContainerInfo
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(container.isRunning ? Color.green : Color.secondary)
                .frame(width: 9, height: 9)

            VStack(alignment: .leading, spacing: 2) {
                Text(container.id)
                    .fontWeight(.medium)
                Text(container.image)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let address = container.address {
                Text(address)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            actions
        }
        .padding(.vertical, 3)
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        if container.isRunning {
            Button { model.openShell(for: container) } label: {
                Image(systemName: "terminal")
            }
            .help(model.t("Ouvrir un shell"))
            Button { Task { await model.stop(container) } } label: {
                Image(systemName: "stop.fill")
            }
            .help(model.t("Arrêter"))
        } else {
            Button { Task { await model.start(container) } } label: {
                Image(systemName: "play.fill")
            }
            .help(model.t("Démarrer"))
        }
        Button(role: .destructive) { Task { await model.delete(container) } } label: {
            Image(systemName: "trash")
        }
        .help(model.t("Supprimer"))
    }
}
