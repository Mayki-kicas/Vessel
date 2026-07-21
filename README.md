# ContainerUI

Une interface graphique native macOS (SwiftUI) pour [`container`](https://github.com/apple/container),
l'outil open-source d'Apple qui exécute des conteneurs Linux sur Apple Silicon — dans l'esprit
d'OrbStack pour Docker.

## Prérequis

- Mac Apple Silicon, **macOS 26+**
- Xcode 26+
- La CLI [`container`](https://github.com/apple/container) installée
  (l'app fonctionne sans, mais affiche « CLI introuvable » et n'a rien à piloter)

## Lancer

```bash
swift build
swift run ContainerUI
```

## Architecture

L'app pilote `container` par **shell-out** sur la CLI avec `--format json`. La CLI parle
elle-même à son `container-apiserver` via XPC : on reste donc au-dessus d'un contrat stable
(la sortie JSON) plutôt que de dépendre d'APIs internes.

| Couche | Fichier | Rôle |
|---|---|---|
| Service | `ContainerCLI.swift` | Exécute la CLI, parse le JSON, streame les logs (`actor`) |
| Modèles | `Models.swift` | `ContainerInfo`, `ImageInfo`, `ContainerStats` (parsing tolérant) |
| État | `AppModel.swift` | `@Observable`, rafraîchissement auto toutes les 3 s, actions |
| Vues | `*View.swift` | `NavigationSplitView` : sidebar, liste, détail + logs, images |

### Commandes CLI encapsulées

| Fonction | Commande |
|---|---|
| Lister | `container list --all --format json` |
| Démarrer / Arrêter | `container start <id>` / `container stop <id>` |
| Supprimer | `container delete [--force] <id>` |
| Logs (stream) | `container logs --follow <id>` |
| Stats | `container stats --format json --no-stream <id>` |
| Images | `container image list --format json` |
| Pull / Delete image | `container image pull <ref>` / `container image delete <ref>` |
| Statut système | `container system status` |

## Fonctionnalités (MVP)

- [x] Liste des conteneurs avec statut, image et IP (rafraîchissement auto)
- [x] Actions start / stop / delete
- [x] Logs en temps réel (streaming, auto-scroll)
- [x] Gestion des images (liste, pull, delete)

## Pistes suivantes

- Détails avancés (ports, volumes, variables d'env) via `container inspect`
- Graphiques de stats CPU/mémoire en direct (`container stats` streaming)
- Gestion des réseaux (`container network`)
- Menu bar / statut global, icône dans la barre des menus
- Packaging en `.app` signé (bundle Xcode ou `swift build` + `Info.plist`)
- Option XPC direct via les libs Swift de `container` pour plus de réactivité
