import Foundation

// MARK: - Container

/// Un conteneur tel que renvoyé par `container list --all --format json`.
///
/// Le schéma exact de `container` peut évoluer : on décode donc de façon
/// tolérante (voir `ContainerInfo.parse`) plutôt qu'avec un `Codable` strict,
/// pour ne jamais faire échouer toute la liste à cause d'un champ inattendu.
struct ContainerInfo: Identifiable, Hashable {
    let id: String
    let status: String
    let image: String
    let address: String?

    var isRunning: Bool { status.lowercased() == "running" }

    /// Parse la sortie JSON de `container list`. Best-effort et défensif.
    static func parse(_ data: Data) -> [ContainerInfo] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let array = root as? [[String: Any]]
        else { return [] }

        return array.compactMap { obj in
            let config = obj["configuration"] as? [String: Any]
            let id = (config?["id"] as? String)
                ?? (obj["id"] as? String)
            guard let id else { return nil }

            // `status` est un objet { state, startedDate, networks } en 1.x
            // (une simple chaîne dans les versions plus anciennes).
            let statusObj = obj["status"] as? [String: Any]
            let status = (statusObj?["state"] as? String)
                ?? (obj["status"] as? String)
                ?? "unknown"

            // L'image peut être une chaîne ou un objet { reference: "..." }.
            let image: String
            if let ref = config?["image"] as? String {
                image = ref
            } else if let imgObj = config?["image"] as? [String: Any],
                      let ref = imgObj["reference"] as? String {
                image = ref
            } else {
                image = "—"
            }

            // L'adresse IP vit sous status.networks[].ipv4Address.
            let statusNetworks = statusObj?["networks"] as? [[String: Any]]
            let address = (statusNetworks?.first?["ipv4Address"] as? String)
                ?? (statusNetworks?.first?["address"] as? String)

            return ContainerInfo(id: id, status: status, image: image, address: address)
        }
    }
}

// MARK: - Image

/// Une image OCI telle que renvoyée par `container image list --format json`.
struct ImageInfo: Identifiable, Hashable {
    let id: String          // reference (name:tag) — sert aussi d'identité
    let reference: String
    let digest: String?
    let sizeBytes: Int64?

    static func parse(_ data: Data) -> [ImageInfo] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let array = root as? [[String: Any]]
        else { return [] }

        return array.compactMap { obj in
            let config = obj["configuration"] as? [String: Any]
            let reference = (config?["name"] as? String)
                ?? (obj["reference"] as? String)
                ?? (obj["name"] as? String)
                ?? (obj["repoTags"] as? [String])?.first
            guard let reference else { return nil }

            let descriptor = config?["descriptor"] as? [String: Any]
            let digest = (descriptor?["digest"] as? String)
                ?? (obj["digest"] as? String)
                ?? (obj["id"] as? String)

            // La taille utile est la somme des variantes (le descriptor ne porte
            // que la taille de l'index de manifeste, ~10 Ko).
            var size: Int64?
            if let variants = obj["variants"] as? [[String: Any]] {
                let total = variants.reduce(Int64(0)) { acc, v in
                    acc + ((v["size"] as? NSNumber)?.int64Value ?? 0)
                }
                if total > 0 { size = total }
            }
            if size == nil {
                size = (descriptor?["size"] as? NSNumber)?.int64Value
            }

            return ImageInfo(id: reference, reference: reference, digest: digest, sizeBytes: size)
        }
    }
}

// MARK: - Container detail (inspect)

/// Détails d'un conteneur issus de `container inspect <id>`.
///
/// Le parsing est volontairement tolérant : `mounts`, `resources`, `hostname`
/// et `networks` sont documentés, tandis que l'emplacement exact de
/// l'environnement, des ports publiés et de la commande peut varier — on
/// essaie donc plusieurs chemins candidats et on affiche ce qu'on trouve.
struct ContainerDetail: Hashable {
    var hostname: String?
    var cpus: Int?
    var memoryBytes: Int64?
    var networks: [NetworkDetail] = []
    var mounts: [MountDetail] = []
    var environment: [String] = []   // "CLE=VALEUR"
    var ports: [PortMapping] = []
    var command: [String] = []

    struct PortMapping: Hashable, Identifiable {
        let hostPort: Int
        let containerPort: Int
        let proto: String
        var id: String { "\(hostPort):\(containerPort)/\(proto)" }
        var display: String { "\(hostPort):\(containerPort)/\(proto)" }
        /// URL locale exploitable dans un navigateur (HTTP uniquement).
        var url: URL? { URL(string: "http://localhost:\(hostPort)") }
    }

    struct NetworkDetail: Hashable, Identifiable {
        let network: String
        let address: String?
        let gateway: String?
        let hostname: String?
        var id: String { network }
    }

    struct MountDetail: Hashable, Identifiable {
        let source: String
        let destination: String
        let type: String?
        var id: String { "\(source)→\(destination)" }
    }

    static func parse(_ data: Data) -> ContainerDetail? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let first = (root as? [[String: Any]])?.first
        else { return nil }

        let config = first["configuration"] as? [String: Any] ?? [:]
        let statusObj = first["status"] as? [String: Any]
        let statusNetworks = statusObj?["networks"] as? [[String: Any]]
        var detail = ContainerDetail()

        // Pas de configuration.hostname : on prend celui du réseau (status, ou
        // options du réseau de config).
        detail.hostname = (statusNetworks?.first?["hostname"] as? String)
            ?? ((config["networks"] as? [[String: Any]])?.first?["options"] as? [String: Any])?["hostname"] as? String

        if let resources = config["resources"] as? [String: Any] {
            detail.cpus = (resources["cpus"] as? NSNumber)?.intValue
            detail.memoryBytes = (resources["memoryInBytes"] as? NSNumber)?.int64Value
        }

        // Les adresses vivent sous status.networks (ipv4Address / ipv4Gateway).
        if let nets = statusNetworks {
            detail.networks = nets.map {
                NetworkDetail(
                    network: ($0["network"] as? String) ?? "—",
                    address: ($0["ipv4Address"] as? String) ?? ($0["address"] as? String),
                    gateway: ($0["ipv4Gateway"] as? String) ?? ($0["gateway"] as? String),
                    hostname: $0["hostname"] as? String
                )
            }
        }

        if let mounts = config["mounts"] as? [[String: Any]] {
            detail.mounts = mounts.compactMap {
                let source = ($0["source"] as? String) ?? ($0["hostPath"] as? String)
                let dest = ($0["destination"] as? String) ?? ($0["containerPath"] as? String)
                guard let source, let dest else { return nil }
                return MountDetail(source: source, destination: dest, type: $0["type"] as? String)
            }
        }

        // Environnement : tableau de "K=V" ou dictionnaire, sous divers chemins.
        detail.environment = firstStringList(
            in: config,
            atOneOf: ["environment", "env"],
            underProcessKeys: ["initProcess", "process"],
            processKeys: ["environment", "env"]
        )

        // Commande : executable + arguments, sous le process d'init.
        for pKey in ["initProcess", "process"] {
            if let proc = config[pKey] as? [String: Any] {
                if let args = proc["arguments"] as? [String] {
                    if let exe = proc["executable"] as? String { detail.command = [exe] + args }
                    else { detail.command = args }
                    break
                }
            }
        }

        // Ports publiés : configuration.publishedPorts
        // [{ hostAddress, hostPort, containerPort, proto }].
        if let arr = config["publishedPorts"] as? [[String: Any]] {
            detail.ports = arr.compactMap { p in
                guard let host = (p["hostPort"] as? NSNumber)?.intValue,
                      let ctr = (p["containerPort"] as? NSNumber)?.intValue
                else { return nil }
                return PortMapping(
                    hostPort: host,
                    containerPort: ctr,
                    proto: (p["proto"] as? String) ?? "tcp"
                )
            }
        }

        return detail
    }

    private static func firstStringList(
        in config: [String: Any],
        atOneOf topKeys: [String],
        underProcessKeys processContainers: [String],
        processKeys: [String]
    ) -> [String] {
        func asStringList(_ value: Any?) -> [String]? {
            if let arr = value as? [String] { return arr }
            if let dict = value as? [String: String] { return dict.map { "\($0)=\($1)" } }
            return nil
        }
        for key in topKeys {
            if let list = asStringList(config[key]) { return list }
        }
        for pKey in processContainers {
            guard let proc = config[pKey] as? [String: Any] else { continue }
            for key in processKeys {
                if let list = asStringList(proc[key]) { return list }
            }
        }
        return []
    }
}

// MARK: - Volume

/// Un volume (`container volume list --format json`).
struct VolumeInfo: Identifiable, Hashable {
    let id: String          // name
    let name: String
    let driver: String?
    let format: String?
    let sizeBytes: Int64?
    let source: String?

    static func parse(_ data: Data) -> [VolumeInfo] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let array = root as? [[String: Any]]
        else { return [] }
        return array.compactMap { obj in
            let config = obj["configuration"] as? [String: Any]
            let name = (config?["name"] as? String) ?? (obj["id"] as? String)
            guard let name else { return nil }
            return VolumeInfo(
                id: name,
                name: name,
                driver: config?["driver"] as? String,
                format: config?["format"] as? String,
                sizeBytes: (config?["sizeInBytes"] as? NSNumber)?.int64Value,
                source: config?["source"] as? String
            )
        }
    }
}

// MARK: - Registry

/// Une connexion à un registre (`container registry list --format json`).
struct RegistryLogin: Identifiable, Hashable {
    let hostname: String
    let username: String?
    var id: String { hostname }

    static func parse(_ data: Data) -> [RegistryLogin] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let array = root as? [[String: Any]]
        else { return [] }
        return array.compactMap { obj in
            guard let host = (obj["hostname"] as? String) ?? (obj["host"] as? String)
            else { return nil }
            return RegistryLogin(hostname: host, username: obj["username"] as? String)
        }
    }
}

// MARK: - Run spec (création de conteneur)

/// Paramètres pour `container run`. Toujours détaché (`-d`) : une GUI ne peut
/// pas s'attacher à un process interactif de façon utile.
struct RunSpec {
    var image: String = ""
    var name: String = ""
    var removeOnStop: Bool = false     // --rm
    var ports: [String] = []           // "8080:80"
    var volumes: [String] = []         // "/host:/ctr"
    var env: [String] = []             // "CLE=VALEUR"
    var cpus: String = ""              // "2"
    var memory: String = ""            // "1G"
    var network: String = ""           // nom de réseau, vide = défaut
    var command: [String] = []         // arguments après l'image
}

// MARK: - Build spec

/// Paramètres pour `container build`.
struct BuildSpec {
    var contextDir: String = ""
    var dockerfile: String = ""     // chemin explicite, sinon <context>/Dockerfile
    var tag: String = ""
    var noCache: Bool = false
    var buildArgs: [String] = []    // "CLE=VALEUR"
}

// MARK: - Network

/// Un réseau tel que renvoyé par `container network list --format json`.
struct NetworkInfo: Identifiable, Hashable {
    let id: String          // name
    let name: String
    let subnet: String?
    let gateway: String?
    let mode: String?

    static func parse(_ data: Data) -> [NetworkInfo] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let array = root as? [[String: Any]]
        else { return [] }

        return array.compactMap { obj in
            let config = obj["configuration"] as? [String: Any]
            let statusObj = obj["status"] as? [String: Any]
            let name = (config?["name"] as? String)
                ?? (obj["name"] as? String)
                ?? (obj["id"] as? String)
                ?? (config?["id"] as? String)
            guard let name else { return nil }

            // subnet/gateway sont sous status.ipv4Subnet / status.ipv4Gateway.
            let subnet = (statusObj?["ipv4Subnet"] as? String)
                ?? (obj["subnet"] as? String)
                ?? (config?["subnet"] as? String)
            let gateway = (statusObj?["ipv4Gateway"] as? String)
                ?? (obj["gateway"] as? String)
                ?? (config?["gateway"] as? String)
            let mode = (config?["mode"] as? String)
                ?? (obj["mode"] as? String)
                ?? (config?["internal"] as? Bool).map { $0 ? "internal" : "nat" }

            return NetworkInfo(id: name, name: name, subnet: subnet, gateway: gateway, mode: mode)
        }
    }
}

/// Détail d'un réseau issu de `container network inspect <name>`.
///
/// On expose les champs reconnus + le JSON brut (pretty-printed) : ainsi rien
/// n'est perdu même si le schéma exact diffère de nos hypothèses — utile pour
/// caler les modèles sur la sortie réelle.
struct NetworkDetail: Hashable {
    let name: String
    let subnet: String?
    let gateway: String?
    let mode: String?
    let internalOnly: Bool?
    let labels: [String]        // "clé=valeur"
    let rawJSON: String

    static func parse(_ data: Data) -> NetworkDetail? {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return nil }
        let obj: [String: Any]
        if let arr = root as? [[String: Any]], let first = arr.first {
            obj = first
        } else if let single = root as? [String: Any] {
            obj = single
        } else {
            return nil
        }

        let config = obj["configuration"] as? [String: Any]
        let statusObj = obj["status"] as? [String: Any]
        let name = (config?["name"] as? String)
            ?? (obj["name"] as? String)
            ?? (obj["id"] as? String)
            ?? (config?["id"] as? String)
            ?? "—"
        let subnet = (statusObj?["ipv4Subnet"] as? String)
            ?? (obj["subnet"] as? String) ?? (config?["subnet"] as? String)
        let gateway = (statusObj?["ipv4Gateway"] as? String)
            ?? (obj["gateway"] as? String) ?? (config?["gateway"] as? String)
        let internalOnly = (config?["internal"] as? Bool) ?? (obj["internal"] as? Bool)
        let mode = (config?["mode"] as? String)
            ?? (obj["mode"] as? String)
            ?? internalOnly.map { $0 ? "internal" : "nat" }

        var labels: [String] = []
        if let dict = (obj["labels"] as? [String: String]) ?? (config?["labels"] as? [String: String]) {
            labels = dict.map { "\($0)=\($1)" }.sorted()
        }

        let pretty = (try? JSONSerialization.data(
            withJSONObject: obj,
            options: [.prettyPrinted, .sortedKeys]
        )).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        return NetworkDetail(
            name: name, subnet: subnet, gateway: gateway, mode: mode,
            internalOnly: internalOnly, labels: labels, rawJSON: pretty
        )
    }
}

// MARK: - Stats

/// Statistiques de `container stats --format json --no-stream <id>`.
struct ContainerStats: Codable, Identifiable, Hashable {
    let id: String
    let memoryUsageBytes: Int64?
    let memoryLimitBytes: Int64?
    let cpuUsageUsec: Int64?
    let networkRxBytes: Int64?
    let networkTxBytes: Int64?
    let numProcesses: Int?
}

// MARK: - Formatting helpers

enum ByteFormat {
    static func string(_ bytes: Int64?) -> String {
        guard let bytes else { return "—" }
        let f = ByteCountFormatter()
        f.countStyle = .binary
        return f.string(fromByteCount: bytes)
    }
}
