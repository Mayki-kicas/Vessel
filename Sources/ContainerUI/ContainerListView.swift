import SwiftUI

struct ContainerListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        List(selection: $model.selectedContainerID) {
            if model.containers.isEmpty {
                Text("Aucun conteneur.")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.containers) { container in
                ContainerRow(container: container)
                    .tag(container.id)
            }
        }
        .navigationTitle("Conteneurs")
        .navigationSplitViewColumnWidth(min: 280, ideal: 340)
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Rafraîchir")
            }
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
            Button { Task { await model.stop(container) } } label: {
                Image(systemName: "stop.fill")
            }
            .help("Arrêter")
        } else {
            Button { Task { await model.start(container) } } label: {
                Image(systemName: "play.fill")
            }
            .help("Démarrer")
        }
        Button(role: .destructive) { Task { await model.delete(container) } } label: {
            Image(systemName: "trash")
        }
        .help("Supprimer")
    }
}
