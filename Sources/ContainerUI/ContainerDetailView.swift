import SwiftUI

struct ContainerDetailView: View {
    let container: ContainerInfo
    @Environment(AppModel.self) private var model
    @State private var stats: ContainerStats?
    @State private var detail: ContainerDetail?
    @State private var tab: DetailTab = .overview

    enum DetailTab: String, CaseIterable, Identifiable {
        case overview = "Aperçu"
        case stats = "Stats"
        case logs = "Logs"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            Picker("", selection: $tab) {
                ForEach(DetailTab.allCases) { Text(model.t($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal).padding(.vertical, 8)
            Divider()

            switch tab {
            case .overview:
                OverviewTab(detail: detail)
            case .stats:
                StatsGraphView(container: container)
            case .logs:
                LogsView(container: container)
            }
        }
        .navigationTitle(container.id)
        .task(id: container.id) {
            // Vide immédiatement pour ne pas afficher les infos du conteneur
            // précédent pendant le chargement du nouvel inspect/stats.
            stats = nil
            detail = nil
            stats = await model.stats(for: container)
            detail = await model.inspect(container)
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
                InfoItem(label: model.t("Image"), value: container.image)
                InfoItem(label: model.t("Adresse IP"), value: container.address ?? "—")
                if let stats {
                    InfoItem(label: model.t("Mémoire"), value: ByteFormat.string(stats.memoryUsageBytes))
                    InfoItem(label: model.t("Processus"), value: stats.numProcesses.map(String.init) ?? "—")
                }
            }
        }
        .padding()
    }

    @ViewBuilder private var controls: some View {
        if container.isRunning {
            Button { model.openShell(for: container) } label: {
                Label(model.t("Shell"), systemImage: "terminal")
            }
            Button { Task { await model.stop(container) } } label: {
                Label(model.t("Arrêter"), systemImage: "stop.fill")
            }
        } else {
            Button { Task { await model.start(container) } } label: {
                Label(model.t("Démarrer"), systemImage: "play.fill")
            }
        }
        Button(role: .destructive) { Task { await model.delete(container) } } label: {
            Label(model.t("Supprimer"), systemImage: "trash")
        }
    }
}

// MARK: - Aperçu (inspect)

struct OverviewTab: View {
    let detail: ContainerDetail?
    @Environment(\.openURL) private var openURL
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let detail {
                    if let hostname = detail.hostname {
                        Section(title: model.t("Hôte")) {
                            KeyValue(model.t("Hostname"), hostname)
                            if let cpus = detail.cpus { KeyValue(model.t("CPUs"), "\(cpus)") }
                            KeyValue(model.t("Mémoire allouée"), ByteFormat.string(detail.memoryBytes))
                        }
                    }

                    if !detail.networks.isEmpty {
                        Section(title: model.t("Réseaux")) {
                            ForEach(detail.networks) { net in
                                KeyValue(net.network, [net.address, net.gateway.map { "gw \($0)" }]
                                    .compactMap { $0 }.joined(separator: "  •  "))
                            }
                        }
                    }

                    if !detail.ports.isEmpty {
                        Section(title: model.t("Ports publiés")) {
                            ForEach(detail.ports) { port in
                                HStack {
                                    Text(port.display).monospaced().font(.callout)
                                    if let url = port.url {
                                        Button {
                                            openURL(url)
                                        } label: {
                                            Label(model.t("Ouvrir"), systemImage: "safari")
                                                .labelStyle(.titleAndIcon)
                                        }
                                        .controlSize(.small)
                                        .help("Ouvrir http://localhost:\(port.hostPort)")
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }

                    if !detail.mounts.isEmpty {
                        Section(title: model.t("Volumes")) {
                            ForEach(detail.mounts) { m in
                                KeyValue(m.source, "→ \(m.destination)")
                            }
                        }
                    }

                    if !detail.command.isEmpty {
                        Section(title: model.t("Commande")) {
                            Text(detail.command.joined(separator: " "))
                                .monospaced().font(.callout).textSelection(.enabled)
                        }
                    }

                    if !detail.environment.isEmpty {
                        Section(title: model.t("Environnement")) {
                            ForEach(detail.environment, id: \.self) { env in
                                Text(env).monospaced().font(.caption).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                } else {
                    ProgressView().padding()
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func Section(title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content()
        }
    }

    private func KeyValue(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(key).foregroundStyle(.secondary).frame(width: 160, alignment: .leading)
            Text(value).textSelection(.enabled)
            Spacer()
        }
        .font(.callout)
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
