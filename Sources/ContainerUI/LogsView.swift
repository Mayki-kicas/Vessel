import SwiftUI

struct LogsView: View {
    let container: ContainerInfo
    @Environment(AppModel.self) private var model

    @State private var lines: [LogLine] = []
    @State private var autoScroll = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Logs").font(.headline)
                Spacer()
                Toggle("Défilement auto", isOn: $autoScroll)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                Button {
                    lines.removeAll()
                } label: {
                    Image(systemName: "clear")
                }
                .help("Effacer")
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
        .task(id: container.id) {
            lines.removeAll()
            for await chunk in model.logStream(for: container) {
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
