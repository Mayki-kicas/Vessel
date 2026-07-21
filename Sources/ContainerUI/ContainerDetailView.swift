import SwiftUI

struct ContainerDetailView: View {
    let container: ContainerInfo
    @Environment(AppModel.self) private var model
    @State private var stats: ContainerStats?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            LogsView(container: container)
        }
        .navigationTitle(container.id)
        .task(id: container.id) {
            stats = await model.stats(for: container)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle()
                    .fill(container.isRunning ? Color.green : Color.secondary)
                    .frame(width: 11, height: 11)
                Text(container.id).font(.title2.bold())
                Text(container.status)
                    .font(.caption)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
                Spacer()
                controls
            }

            HStack(spacing: 24) {
                InfoItem(label: "Image", value: container.image)
                InfoItem(label: "Adresse IP", value: container.address ?? "—")
                if let stats {
                    InfoItem(label: "Mémoire", value: ByteFormat.string(stats.memoryUsageBytes))
                    InfoItem(label: "Processus", value: stats.numProcesses.map(String.init) ?? "—")
                }
            }
        }
        .padding()
    }

    @ViewBuilder private var controls: some View {
        if container.isRunning {
            Button { Task { await model.stop(container) } } label: {
                Label("Arrêter", systemImage: "stop.fill")
            }
        } else {
            Button { Task { await model.start(container) } } label: {
                Label("Démarrer", systemImage: "play.fill")
            }
        }
        Button(role: .destructive) { Task { await model.delete(container) } } label: {
            Label("Supprimer", systemImage: "trash")
        }
    }
}

struct InfoItem: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.monospaced()).lineLimit(1)
        }
    }
}
