import Foundation
import Observation
import UserNotifications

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
    var networks: [NetworkInfo] = []
    var volumes: [VolumeInfo] = []
    var selectedContainerID: String?

    // Suivi d'état pour les notifications (id -> état).
    private var lastStates: [String: String] = [:]
    private var notificationsReady = false

    // Registre
    var registryDomain = "docker.io"
    var registryLogins: [RegistryLogin] = []

    // Langue de l'interface (persistée dans les préférences).
    private static let langKey = "app.language"
    var language: AppLanguage = AppModel.initialLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: AppModel.langKey) }
    }

    private static var initialLanguage: AppLanguage {
        if let raw = UserDefaults.standard.string(forKey: langKey),
           let lang = AppLanguage(rawValue: raw) {
            return lang
        }
        return (Locale.preferredLanguages.first?.hasPrefix("en") ?? false) ? .en : .fr
    }

    /// Traduit une chaîne de base (française) selon la langue courante.
    func t(_ key: String) -> String {
        language == .fr ? key : (Translations.en[key] ?? key)
    }

    private var refreshTask: Task<Void, Never>?
    private var hasStarted = false

    var selectedContainer: ContainerInfo? {
        containers.first { $0.id == selectedContainerID }
    }

    // MARK: - Cycle de vie

    /// Idempotent : peut être appelé par la fenêtre et par le menu bar sans
    /// démarrer deux boucles de rafraîchissement.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        cliInstalled = cli.isInstalled
        requestNotifications()
        await refresh()
        startAutoRefresh()
    }

    // MARK: - Notifications

    /// N'active les notifications que dans un vrai bundle .app (sinon
    /// UNUserNotificationCenter n'est pas disponible, ex. via `swift run`).
    private func requestNotifications() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            Task { @MainActor in self.notificationsReady = ok }
        }
    }

    private func detectStateChanges(_ new: [ContainerInfo]) {
        var current: [String: String] = [:]
        for c in new { current[c.id] = c.status }
        defer { lastStates = current }
        guard notificationsReady, !lastStates.isEmpty else { return }

        for (id, state) in current where lastStates[id] != state {
            let title = lastStates[id] == nil ? "Nouveau conteneur" : "Conteneur \(id)"
            notify(title, "\(id) — \(state)")
        }
        for id in lastStates.keys where current[id] == nil {
            notify("Conteneur supprimé", id)
        }
    }

    private func notify(_ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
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
            networks = []
            volumes = []
            return
        }
        async let c = safeContainers()
        async let i = safeImages()
        async let n = safeNetworks()
        async let v = safeVolumes()
        let newContainers = await c
        detectStateChanges(newContainers)
        containers = newContainers
        images = await i
        networks = await n
        volumes = await v
    }

    private func safeContainers() async -> [ContainerInfo] {
        do { return try await cli.listContainers() }
        catch { report(error); return containers }
    }

    private func safeImages() async -> [ImageInfo] {
        do { return try await cli.listImages() }
        catch { report(error); return images }
    }

    private func safeNetworks() async -> [NetworkInfo] {
        do { return try await cli.listNetworks() }
        catch { report(error); return networks }
    }

    private func safeVolumes() async -> [VolumeInfo] {
        do { return try await cli.listVolumes() }
        catch { report(error); return volumes }
    }

    // MARK: - Actions système

    func startSystem() async {
        do { try await cli.systemStart(); await refresh() }
        catch { report(error) }
    }

    // MARK: - Actions conteneur

    /// Crée un conteneur. Renvoie `nil` en cas de succès, sinon le message
    /// d'erreur — affiché **dans la fiche** (l'alerte globale serait masquée
    /// par la feuille modale).
    func createContainer(_ spec: RunSpec) async -> String? {
        do {
            try await cli.runContainer(spec)
            await refresh()
            return nil
        } catch {
            return (error as? CLIError)?.message ?? error.localizedDescription
        }
    }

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

    // MARK: - Actions réseau

    func createNetwork(name: String, subnet: String?, internalOnly: Bool) async {
        await perform {
            try await self.cli.createNetwork(name: name, subnet: subnet, internalOnly: internalOnly)
        }
    }

    func deleteNetwork(_ network: NetworkInfo) async {
        await perform { try await self.cli.deleteNetwork(name: network.name) }
    }

    func inspectNetwork(_ network: NetworkInfo) async -> NetworkDetail? {
        try? await cli.inspectNetwork(name: network.name)
    }

    // MARK: - Registre

    func loadRegistry() async {
        registryDomain = await cli.registryDomain()
        registryLogins = (try? await cli.registryLogins()) ?? []
    }

    /// Change le domaine par défaut (écrit config.toml + redémarre le service).
    /// Renvoie `nil` si succès, sinon le message d'erreur.
    func setRegistryDomain(_ domain: String) async -> String? {
        do {
            try await cli.setRegistryDomain(domain)
            await loadRegistry()
            await refresh()
            return nil
        } catch {
            return (error as? CLIError)?.message ?? error.localizedDescription
        }
    }

    func registryLogin(server: String, username: String, password: String) async -> String? {
        do {
            try await cli.registryLogin(server: server, username: username, password: password)
            await loadRegistry()
            return nil
        } catch {
            return (error as? CLIError)?.message ?? error.localizedDescription
        }
    }

    func registryLogout(_ login: RegistryLogin) async {
        do { try await cli.registryLogout(server: login.hostname); await loadRegistry() }
        catch { report(error) }
    }

    // MARK: - Shell

    /// Ouvre un shell interactif dans le conteneur via Terminal.app.
    func openShell(for container: ContainerInfo) {
        let bin = cli.executableForShell
        let inner = "\(bin) exec -it \(container.id) sh"
        let escaped = inner.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
        do script "\(escaped)"
        activate
        end tell
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        try? proc.run()
    }

    func stats(for container: ContainerInfo) async -> ContainerStats? {
        try? await cli.stats(id: container.id)
    }

    func inspect(_ container: ContainerInfo) async -> ContainerDetail? {
        try? await cli.inspect(id: container.id)
    }

    // MARK: - Logs

    nonisolated func logStream(for container: ContainerInfo, boot: Bool = false) -> AsyncStream<String> {
        cli.logStream(id: container.id, follow: true, boot: boot)
    }

    nonisolated func buildStream(spec: BuildSpec) -> AsyncStream<String> {
        cli.buildStream(spec: spec)
    }

    // MARK: - Actions volume

    func createVolume(name: String, size: String) async {
        await perform { try await self.cli.createVolume(name: name, size: size) }
    }

    func deleteVolume(_ volume: VolumeInfo) async {
        await perform { try await self.cli.deleteVolume(name: volume.name) }
    }

    func pruneVolumes() async {
        await perform { try await self.cli.pruneVolumes() }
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
