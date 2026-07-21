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

            let status = (obj["status"] as? String) ?? "unknown"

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

            let networks = obj["networks"] as? [[String: Any]]
            let address = networks?.first?["address"] as? String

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
            let reference = (obj["reference"] as? String)
                ?? (obj["name"] as? String)
                ?? (obj["repoTags"] as? [String])?.first
            guard let reference else { return nil }

            let digest = (obj["digest"] as? String)
                ?? ((obj["descriptor"] as? [String: Any])?["digest"] as? String)

            let size = (obj["size"] as? NSNumber)?.int64Value
                ?? ((obj["descriptor"] as? [String: Any])?["size"] as? NSNumber)?.int64Value

            return ImageInfo(id: reference, reference: reference, digest: digest, sizeBytes: size)
        }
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
