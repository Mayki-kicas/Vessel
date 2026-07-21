import SwiftUI
import AppKit

/// Panneau compact affiché depuis la barre des menus — accès rapide au statut
/// et aux conteneurs, dans l'esprit d'OrbStack.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()

            if model.containers.isEmpty {
                Text(model.systemRunning ? model.t("Aucun conteneur.") : model.t("Services arrêtés"))
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .padding()
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(model.containers) { container in
                            MenuBarRow(container: container)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 280)
            }

            Divider()
            footer
        }
        .frame(width: 300)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 1) {
                Text(statusText).font(.callout.weight(.medium))
                if model.systemRunning {
                    Text("\(runningCount)/\(model.containers.count) \(model.t("actifs"))  •  \(model.images.count) \(model.t("images"))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                Task { await model.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    private var runningCount: Int {
        model.containers.filter(\.isRunning).count
    }

    private var footer: some View {
        HStack {
            Button(model.t("Ouvrir ContainerUI")) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            Spacer()
            Button(model.t("Quitter")) { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    private var statusColor: Color {
        if !model.cliInstalled { return .orange }
        return model.systemRunning ? .green : .secondary
    }

    private var statusText: String {
        if !model.cliInstalled { return model.t("CLI introuvable") }
        return model.systemRunning ? model.t("Services actifs") : model.t("Services arrêtés")
    }
}

private struct MenuBarRow: View {
    let container: ContainerInfo
    @Environment(AppModel.self) private var model
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(container.isRunning ? Color.green : Color.secondary)
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                Text(container.id).font(.callout).lineLimit(1)
                Text(container.image).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if container.isRunning {
                Button { Task { await model.stop(container) } } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(.borderless)
                .help(model.t("Arrêter"))
            } else {
                Button { Task { await model.start(container) } } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(.borderless)
                .help(model.t("Démarrer"))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(hovering ? Color.primary.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .onHover { hovering = $0 }
    }
}
