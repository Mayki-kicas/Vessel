import SwiftUI
import Charts

/// Graphiques temps réel CPU / mémoire pour un conteneur.
///
/// `container stats` renvoie `cpuUsageUsec` de façon *cumulative* : on calcule
/// donc un pourcentage CPU à partir du delta entre deux échantillons rapporté
/// au temps écoulé.
struct StatsGraphView: View {
    let container: ContainerInfo
    @Environment(AppModel.self) private var model

    @State private var samples: [Sample] = []
    @State private var last: (cpu: Int64, time: Date)?

    private let window = 60          // nb de points conservés
    private let interval = 1.5       // secondes entre deux mesures

    struct Sample: Identifiable {
        let id = UUID()
        let t: Date
        let cpuPercent: Double
        let memBytes: Int64
        let memLimit: Int64?
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !container.isRunning {
                    ContentUnavailableView(
                        model.t("Conteneur arrêté"),
                        systemImage: "pause.circle",
                        description: Text(model.t("Démarrez le conteneur pour collecter des statistiques."))
                    )
                    .frame(maxWidth: .infinity)
                } else if samples.isEmpty {
                    ProgressView(model.t("Collecte des statistiques…"))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    cpuChart
                    memChart
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: container.id) {
            samples = []
            last = nil
            await poll()
        }
    }

    // MARK: - Polling
    //
    // `container stats --format json` sans `--no-stream` n'émet qu'un seul
    // snapshot en mode non-interactif (le flux continu est réservé au TTY) :
    // on interroge donc le snapshot documenté à intervalle régulier.

    private func ingest(_ s: ContainerStats) {
        let now = Date()
        var cpuPercent = 0.0
        if let last, let cpu = s.cpuUsageUsec {
            let deltaCPU = Double(cpu - last.cpu)                        // µs CPU
            let deltaWall = now.timeIntervalSince(last.time) * 1_000_000 // µs écoulées
            if deltaWall > 0 {
                cpuPercent = max(0, min(1000, deltaCPU / deltaWall * 100))
            }
        }
        if let cpu = s.cpuUsageUsec { last = (cpu, now) }
        samples.append(Sample(
            t: now,
            cpuPercent: cpuPercent,
            memBytes: s.memoryUsageBytes ?? 0,
            memLimit: s.memoryLimitBytes
        ))
        if samples.count > window {
            samples.removeFirst(samples.count - window)
        }
    }

    // MARK: - Graphiques

    private var cpuChart: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("CPU").font(.headline)
                Spacer()
                Text(String(format: "%.1f %%", samples.last?.cpuPercent ?? 0))
                    .monospacedDigit().foregroundStyle(.blue)
            }
            Chart(samples) { s in
                AreaMark(x: .value("t", s.t), y: .value("CPU %", s.cpuPercent))
                    .foregroundStyle(.blue.opacity(0.15))
                LineMark(x: .value("t", s.t), y: .value("CPU %", s.cpuPercent))
                    .foregroundStyle(.blue)
                    .interpolationMethod(.monotone)
            }
            .chartYScale(domain: 0...maxCPU)
            .chartXAxis(.hidden)
            .frame(height: 140)
        }
    }

    private var memChart: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(model.t("Mémoire")).font(.headline)
                Spacer()
                Text(memoryLabel).monospacedDigit().foregroundStyle(.green)
            }
            Chart(samples) { s in
                AreaMark(x: .value("t", s.t), y: .value("Mo", Double(s.memBytes)))
                    .foregroundStyle(.green.opacity(0.15))
                LineMark(x: .value("t", s.t), y: .value("Mo", Double(s.memBytes)))
                    .foregroundStyle(.green)
                    .interpolationMethod(.monotone)
            }
            .chartYScale(domain: 0...maxMem)
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(ByteFormat.string(Int64(v)))
                        }
                    }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 140)
        }
    }

    private var maxCPU: Double {
        max(10, (samples.map(\.cpuPercent).max() ?? 0) * 1.2)
    }

    private var maxMem: Double {
        if let limit = samples.last?.memLimit, limit > 0 { return Double(limit) }
        return max(1, Double(samples.map(\.memBytes).max() ?? 1) * 1.3)
    }

    private var memoryLabel: String {
        guard let s = samples.last else { return "—" }
        let used = ByteFormat.string(s.memBytes)
        if let limit = s.memLimit, limit > 0 {
            return "\(used) / \(ByteFormat.string(limit))"
        }
        return used
    }

    // MARK: - Polling

    private func poll() async {
        while !Task.isCancelled {
            if container.isRunning, let s = await model.stats(for: container) {
                ingest(s)
            }
            try? await Task.sleep(for: .seconds(interval))
        }
    }
}
