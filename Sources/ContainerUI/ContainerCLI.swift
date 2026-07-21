import Foundation

/// Erreur remontée quand la CLI `container` échoue ou est introuvable.
struct CLIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Couche d'accès à la CLI `container` d'Apple.
///
/// Toute la communication se fait par shell-out sur le binaire `container`
/// avec `--format json` quand c'est possible. `container` parle lui-même à
/// son `container-apiserver` via XPC ; on reste donc au-dessus d'un contrat
/// stable (la sortie JSON) plutôt que de dépendre d'APIs internes.
actor ContainerCLI {
    static let shared = ContainerCLI()

    private let launchPath: String
    private let argPrefix: [String]

    /// `true` si un binaire `container` absolu a été trouvé à l'installation.
    let isInstalled: Bool

    init() {
        let candidates = [
            "/usr/local/bin/container",
            "/opt/homebrew/bin/container"
        ]
        if let found = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            launchPath = found
            argPrefix = []
            isInstalled = true
        } else {
            // Repli : laisser `env` résoudre `container` via le PATH.
            launchPath = "/usr/bin/env"
            argPrefix = ["container"]
            isInstalled = false
        }
    }

    // MARK: - Exécution bas niveau

    private struct Result {
        let stdout: Data
        let stderr: String
        let code: Int32
    }

    private func makeProcess(_ args: [String]) -> Process {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: launchPath)
        proc.arguments = argPrefix + args
        return proc
    }

    /// Lance la CLI et attend la fin. À réserver aux commandes à sortie bornée
    /// (list, inspect, images, stats) — pas au streaming de logs.
    @discardableResult
    private func run(_ args: [String]) async throws -> Result {
        try await withCheckedThrowingContinuation { cont in
            let proc = makeProcess(args)
            let outPipe = Pipe()
            let errPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = errPipe

            proc.terminationHandler = { p in
                let out = outPipe.fileHandleForReading.readDataToEndOfFile()
                let err = String(
                    data: errPipe.fileHandleForReading.readDataToEndOfFile(),
                    encoding: .utf8
                ) ?? ""
                cont.resume(returning: Result(stdout: out, stderr: err, code: p.terminationStatus))
            }

            do {
                try proc.run()
            } catch {
                cont.resume(throwing: CLIError(
                    message: "Impossible de lancer `container` : \(error.localizedDescription)"
                ))
            }
        }
    }

    /// Comme `run`, mais lève une `CLIError` si le code de sortie est non nul.
    @discardableResult
    private func runChecked(_ args: [String]) async throws -> Data {
        let result = try await run(args)
        guard result.code == 0 else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw CLIError(message: detail.isEmpty
                ? "`container \(args.joined(separator: " "))` a échoué (code \(result.code))."
                : detail)
        }
        return result.stdout
    }

    /// Comme `runChecked`, mais alimente l'entrée standard du process (utilisé
    /// pour `--password-stdin`, afin de ne jamais exposer le mot de passe en
    /// argument de ligne de commande).
    @discardableResult
    private func runChecked(_ args: [String], stdin: String) async throws -> Data {
        let result: Result = try await withCheckedThrowingContinuation { cont in
            let proc = makeProcess(args)
            let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
            proc.standardInput = inPipe
            proc.standardOutput = outPipe
            proc.standardError = errPipe

            proc.terminationHandler = { p in
                let out = outPipe.fileHandleForReading.readDataToEndOfFile()
                let err = String(
                    data: errPipe.fileHandleForReading.readDataToEndOfFile(),
                    encoding: .utf8
                ) ?? ""
                cont.resume(returning: Result(stdout: out, stderr: err, code: p.terminationStatus))
            }
            do {
                try proc.run()
                inPipe.fileHandleForWriting.write(Data(stdin.utf8))
                inPipe.fileHandleForWriting.closeFile()
            } catch {
                cont.resume(throwing: CLIError(message: error.localizedDescription))
            }
        }
        guard result.code == 0 else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw CLIError(message: detail.isEmpty ? "Échec (code \(result.code))." : detail)
        }
        return result.stdout
    }

    /// Chemin (ou nom) du binaire à utiliser dans un Terminal externe.
    nonisolated var executableForShell: String {
        argPrefix.isEmpty ? launchPath : (argPrefix.first ?? "container")
    }

    // MARK: - Système

    /// Vérifie que les services `container` tournent (apiserver joignable).
    func systemIsRunning() async -> Bool {
        guard let result = try? await run(["system", "status"]) else { return false }
        return result.code == 0
    }

    func systemStart() async throws {
        try await runChecked(["system", "start"])
    }

    func systemStop() async throws {
        try await runChecked(["system", "stop"])
    }

    // MARK: - Registre

    /// Lit le domaine de registre par défaut depuis `system property ls`.
    func registryDomain() async -> String {
        guard let data = try? await runChecked(["system", "property", "ls"]),
              let text = String(data: data, encoding: .utf8) else { return "docker.io" }
        var inRegistry = false
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") { inRegistry = (trimmed == "[registry]") }
            else if inRegistry, trimmed.hasPrefix("domain") {
                // domain = "docker.io"
                if let eq = trimmed.firstIndex(of: "=") {
                    return trimmed[trimmed.index(after: eq)...]
                        .trimmingCharacters(in: CharacterSet(charactersIn: " \""))
                }
            }
        }
        return "docker.io"
    }

    /// Écrit le domaine par défaut dans ~/.config/container/config.toml
    /// (fichier utilisateur prioritaire) puis redémarre le service.
    func setRegistryDomain(_ domain: String) async throws {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/container", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("config.toml")

        let existing = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let updated = Self.upsertRegistryDomain(in: existing, domain: domain)
        try updated.write(to: file, atomically: true, encoding: .utf8)

        // Redémarrage pour recharger la config.
        try? await systemStop()
        try await systemStart()
    }

    /// Met à jour (ou insère) `[registry] domain = "…"` sans toucher au reste.
    static func upsertRegistryDomain(in toml: String, domain: String) -> String {
        let domainLine = "domain = \"\(domain)\""
        var lines = toml.isEmpty ? [] : toml.components(separatedBy: "\n")

        guard let headerIdx = lines.firstIndex(where: {
            $0.trimmingCharacters(in: .whitespaces) == "[registry]"
        }) else {
            // Section absente : on l'ajoute.
            if !lines.isEmpty, lines.last?.isEmpty == false { lines.append("") }
            lines.append("[registry]")
            lines.append(domainLine)
            return lines.joined(separator: "\n") + "\n"
        }

        // Cherche une ligne `domain =` dans la section, avant la section suivante.
        var i = headerIdx + 1
        while i < lines.count {
            let t = lines[i].trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("[") { break }               // section suivante
            if t.hasPrefix("domain") {
                lines[i] = domainLine
                return lines.joined(separator: "\n")
            }
            i += 1
        }
        lines.insert(domainLine, at: headerIdx + 1)     // pas de domain : on insère
        return lines.joined(separator: "\n")
    }

    func registryLogins() async throws -> [RegistryLogin] {
        let data = try await runChecked(["registry", "list", "--format", "json"])
        return RegistryLogin.parse(data)
    }

    func registryLogin(server: String, username: String, password: String) async throws {
        try await runChecked(
            ["registry", "login", "--username", username, "--password-stdin", server],
            stdin: password
        )
    }

    func registryLogout(server: String) async throws {
        try await runChecked(["registry", "logout", server])
    }

    // MARK: - Conteneurs

    func listContainers() async throws -> [ContainerInfo] {
        let data = try await runChecked(["list", "--all", "--format", "json"])
        return ContainerInfo.parse(data)
    }

    /// Crée et démarre un conteneur (`container run -d …`).
    func runContainer(_ spec: RunSpec) async throws {
        var args = ["run", "--detach"]
        if spec.removeOnStop { args.append("--rm") }
        if !spec.name.isEmpty { args += ["--name", spec.name] }
        for p in spec.ports where !p.isEmpty { args += ["--publish", p] }
        for v in spec.volumes where !v.isEmpty { args += ["--volume", v] }
        for e in spec.env where !e.isEmpty { args += ["--env", e] }
        if !spec.cpus.isEmpty { args += ["--cpus", spec.cpus] }
        if !spec.memory.isEmpty { args += ["--memory", spec.memory] }
        if !spec.network.isEmpty { args += ["--network", spec.network] }
        args.append(spec.image)
        args += spec.command
        try await runChecked(args)
    }

    func start(id: String) async throws {
        try await runChecked(["start", id])
    }

    func stop(id: String) async throws {
        try await runChecked(["stop", id])
    }

    func delete(id: String, force: Bool) async throws {
        var args = ["delete"]
        if force { args.append("--force") }
        args.append(id)
        try await runChecked(args)
    }

    func inspect(id: String) async throws -> ContainerDetail? {
        let data = try await runChecked(["inspect", id])
        return ContainerDetail.parse(data)
    }

    func stats(id: String) async throws -> ContainerStats? {
        let data = try await runChecked(["stats", "--format", "json", "--no-stream", id])
        return (try? JSONDecoder().decode([ContainerStats].self, from: data))?.first
    }

    // MARK: - Images

    func listImages() async throws -> [ImageInfo] {
        let data = try await runChecked(["image", "list", "--format", "json"])
        return ImageInfo.parse(data)
    }

    func pullImage(reference: String) async throws {
        try await runChecked(["image", "pull", reference])
    }

    func deleteImage(reference: String) async throws {
        try await runChecked(["image", "delete", reference])
    }

    // MARK: - Réseaux

    func listNetworks() async throws -> [NetworkInfo] {
        let data = try await runChecked(["network", "list", "--format", "json"])
        return NetworkInfo.parse(data)
    }

    func createNetwork(name: String, subnet: String?, internalOnly: Bool) async throws {
        var args = ["network", "create"]
        if internalOnly { args.append("--internal") }
        if let subnet, !subnet.isEmpty { args += ["--subnet", subnet] }
        args.append(name)
        try await runChecked(args)
    }

    func deleteNetwork(name: String) async throws {
        try await runChecked(["network", "delete", name])
    }

    func inspectNetwork(name: String) async throws -> NetworkDetail? {
        let data = try await runChecked(["network", "inspect", name])
        return NetworkDetail.parse(data)
    }

    // MARK: - Volumes

    func listVolumes() async throws -> [VolumeInfo] {
        let data = try await runChecked(["volume", "list", "--format", "json"])
        return VolumeInfo.parse(data)
    }

    func createVolume(name: String, size: String) async throws {
        var args = ["volume", "create"]
        if !size.isEmpty { args += ["-s", size] }
        args.append(name)
        try await runChecked(args)
    }

    func deleteVolume(name: String) async throws {
        try await runChecked(["volume", "delete", name])
    }

    func pruneVolumes() async throws {
        try await runChecked(["volume", "prune"])
    }

    // MARK: - Build (streaming)

    /// Construit une image et streame la sortie du builder ligne par ligne.
    /// La progression est envoyée sur stderr par la CLI : on fusionne les deux.
    nonisolated func buildStream(spec: BuildSpec) -> AsyncStream<String> {
        var args = ["build", "--progress", "plain"]
        if !spec.tag.isEmpty { args += ["--tag", spec.tag] }
        if !spec.dockerfile.isEmpty { args += ["--file", spec.dockerfile] }
        if spec.noCache { args.append("--no-cache") }
        for a in spec.buildArgs where !a.isEmpty { args += ["--build-arg", a] }
        args.append(spec.contextDir)

        let exe = launchPath
        let prefix = argPrefix

        return AsyncStream { continuation in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: exe)
            proc.arguments = prefix + args
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            let handle = pipe.fileHandleForReading

            handle.readabilityHandler = { h in
                let data = h.availableData
                guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
                for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                    continuation.yield(String(line))
                }
            }
            proc.terminationHandler = { p in
                handle.readabilityHandler = nil
                continuation.yield(p.terminationStatus == 0
                    ? "\n✅ Build terminé."
                    : "\n❌ Build échoué (code \(p.terminationStatus)).")
                continuation.finish()
            }
            continuation.onTermination = { _ in
                handle.readabilityHandler = nil
                if proc.isRunning { proc.terminate() }
            }
            do { try proc.run() } catch {
                continuation.yield("⚠️ \(error.localizedDescription)")
                continuation.finish()
            }
        }
    }

    // MARK: - Logs (streaming)

    /// Renvoie un flux asynchrone de lignes de logs. Le processus sous-jacent
    /// est arrêté automatiquement quand la tâche consommatrice est annulée.
    nonisolated func logStream(id: String, follow: Bool, boot: Bool = false) -> AsyncStream<String> {
        let args: [String] = {
            var a = ["logs"]
            if boot { a.append("--boot") }
            if follow { a.append("--follow") }
            a.append(id)
            return a
        }()

        return AsyncStream { continuation in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: launchPath)
            proc.arguments = argPrefix + args

            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            let handle = pipe.fileHandleForReading

            handle.readabilityHandler = { h in
                let data = h.availableData
                guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
                for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                    continuation.yield(String(line))
                }
            }

            proc.terminationHandler = { _ in
                handle.readabilityHandler = nil
                continuation.finish()
            }

            continuation.onTermination = { _ in
                handle.readabilityHandler = nil
                if proc.isRunning { proc.terminate() }
            }

            do {
                try proc.run()
            } catch {
                continuation.yield("⚠️ Impossible de lire les logs : \(error.localizedDescription)")
                continuation.finish()
            }
        }
    }
}
