import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    private let cli = ContainerCLI.shared

    // État général
    var systemRunning = false
    var cliInstalled = true
    var lastError: String?

    // Données
    var containers: [ContainerInfo] = []
    var images: [ImageInfo] = []
    var selectedContainerID: String?

    private var refreshTask: Task<Void, Never>?

    var selectedContainer: ContainerInfo? {
        containers.first { $0.id == selectedContainerID }
    }

    // MARK: - Cycle de vie

    func start() async {
        cliInstalled = cli.isInstalled
        await refresh()
        startAutoRefresh()
    }

    private func startAutoRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { break }
                await self?.refresh()
            }
        }
    }

    func stopAutoRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    // MARK: - Chargement

    func refresh() async {
        systemRunning = await cli.systemIsRunning()
        guard systemRunning else {
            containers = []
            images = []
            return
        }
        async let c = safeContainers()
        async let i = safeImages()
        containers = await c
        images = await i
    }

    private func safeContainers() async -> [ContainerInfo] {
        do { return try await cli.listContainers() }
        catch { report(error); return containers }
    }

    private func safeImages() async -> [ImageInfo] {
        do { return try await cli.listImages() }
        catch { report(error); return images }
    }

    // MARK: - Actions système

    func startSystem() async {
        do { try await cli.systemStart(); await refresh() }
        catch { report(error) }
    }

    // MARK: - Actions conteneur

    func start(_ container: ContainerInfo) async {
        await perform { try await self.cli.start(id: container.id) }
    }

    func stop(_ container: ContainerInfo) async {
        await perform { try await self.cli.stop(id: container.id) }
    }

    func delete(_ container: ContainerInfo) async {
        await perform { try await self.cli.delete(id: container.id, force: container.isRunning) }
    }

    // MARK: - Actions image

    func pullImage(_ reference: String) async {
        await perform { try await self.cli.pullImage(reference: reference) }
    }

    func deleteImage(_ image: ImageInfo) async {
        await perform { try await self.cli.deleteImage(reference: image.reference) }
    }

    func stats(for container: ContainerInfo) async -> ContainerStats? {
        try? await cli.stats(id: container.id)
    }

    // MARK: - Logs

    nonisolated func logStream(for container: ContainerInfo) -> AsyncStream<String> {
        cli.logStream(id: container.id, follow: true)
    }

    // MARK: - Helpers

    private func perform(_ action: @escaping () async throws -> Void) async {
        do {
            try await action()
            await refresh()
        } catch {
            report(error)
        }
    }

    private func report(_ error: Error) {
        lastError = (error as? CLIError)?.message ?? error.localizedDescription
    }
}
