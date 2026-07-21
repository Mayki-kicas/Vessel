import SwiftUI

struct LogsView: View {
    let container: ContainerInfo
    @Environment(AppModel.self) private var model

    @State private var lines: [LogLine] = []
    @State private var autoScroll = true
    @State private var bootLogs = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(model.t("Logs")).font(.headline)
                Toggle(model.t("Boot"), isOn: $bootLogs)
                    .toggleStyle(.button)
                    .controlSize(.small)
                    .help(model.t("Afficher les logs de démarrage (--boot)"))
                Spacer()
                Toggle(model.t("Défilement auto"), isOn: $autoScroll)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                Button {
                    lines.removeAll()
                } label: {
                    Image(systemName: "clear")
                }
                .help(model.t("Effacer"))
            }
            .padding(.horizontal).padding(.vertical, 8)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(lines) { line in
                            Text(line.text)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                        }
                    }
                    .padding(8)
                }
                .background(Color(nsColor: .textBackgroundColor))
                .onChange(of: lines.count) {
                    guard autoScroll, let last = lines.last else { return }
                    withAnimation(.linear(duration: 0.1)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
        .task(id: "\(container.id)-\(bootLogs)") {
            lines.removeAll()
            for await chunk in model.logStream(for: container, boot: bootLogs) {
                lines.append(LogLine(text: chunk))
                if lines.count > 5000 {
                    lines.removeFirst(lines.count - 5000)
                }
            }
        }
    }
}

struct LogLine: Identifiable {
    let id = UUID()
    let text: String
}
