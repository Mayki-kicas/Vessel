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

    // MARK: - Système

    /// Vérifie que les services `container` tournent (apiserver joignable).
    func systemIsRunning() async -> Bool {
        guard let result = try? await run(["system", "status"]) else { return false }
        return result.code == 0
    }

    func systemStart() async throws {
        try await runChecked(["system", "start"])
    }

    // MARK: - Conteneurs

    func listContainers() async throws -> [ContainerInfo] {
        let data = try await runChecked(["list", "--all", "--format", "json"])
        return ContainerInfo.parse(data)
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

    // MARK: - Logs (streaming)

    /// Renvoie un flux asynchrone de lignes de logs. Le processus sous-jacent
    /// est arrêté automatiquement quand la tâche consommatrice est annulée.
    nonisolated func logStream(id: String, follow: Bool) -> AsyncStream<String> {
        let args: [String] = {
            var a = ["logs"]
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
