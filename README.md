# Vessel

A native macOS (SwiftUI) GUI for [`container`](https://github.com/apple/container),
Apple's open-source tool that runs Linux containers on Apple Silicon — in the
spirit of OrbStack for Docker.

## Requirements

- Apple Silicon Mac, **macOS 26+**
- Xcode 26+
- The [`container`](https://github.com/apple/container) CLI installed
  (the app runs without it, but shows "CLI not found" and has nothing to drive)

## Running

Development:

```bash
swift build
swift run ContainerUI
```

As a real `.app` (Dock icon, menus, menu bar):

```bash
./scripts/bundle.sh --open   # → build/Vessel.app
```

## Architecture

Vessel drives `container` by **shelling out** to the CLI with `--format json`. The
CLI itself talks to its `container-apiserver` over XPC, so we sit on top of a
stable contract (the JSON output) rather than depending on internal APIs.

| Layer | File | Role |
|---|---|---|
| Service | `ContainerCLI.swift` | Runs the CLI, parses JSON, streams logs (`actor`) |
| Models | `Models.swift` | `ContainerInfo`, `ImageInfo`, `ContainerStats`, … (tolerant parsing) |
| State | `AppModel.swift` | `@Observable`, auto-refresh every 3s, actions |
| Views | `*View.swift` | `NavigationSplitView`: sidebar, list, detail + logs, images, … |

### Wrapped CLI commands

| Purpose | Command |
|---|---|
| List | `container list --all --format json` |
| Start / Stop | `container start <id>` / `container stop <id>` |
| Delete | `container delete [--force] <id>` |
| Create | `container run --detach …` |
| Shell | `container exec -it <id> sh` (in Terminal.app) |
| Logs (stream) | `container logs --follow [--boot] <id>` |
| Stats | `container stats --format json --no-stream <id>` |
| Images | `container image list --format json` |
| Pull / Delete image | `container image pull <ref>` / `container image delete <ref>` |
| Build | `container build --tag <t> --file <f> <context>` |
| Networks | `container network list/create/delete/inspect` |
| Volumes | `container volume list/create/delete/prune` |
| Registry | `container registry login/logout/list` |
| System status | `container system status` |

## Features

### Containers
- [x] List with status, image and IP (auto-refresh every 3s)
- [x] **Create** (full sheet: image, name, ports, volumes, env, CPUs, memory, network, `--rm`)
- [x] Start / stop / delete actions
- [x] **Shell** into a container (opens Terminal.app on `container exec -it … sh`)
- [x] Details via `container inspect`: host, networks, ports, volumes, env, command
- [x] **Clickable published ports** → open `http://localhost:<port>` in the browser
- [x] Real-time logs (streaming, auto-scroll) + **boot logs** toggle (`--boot`)
- [x] Live CPU/memory stat charts (polling `--no-stream`)

### Images / Networks / Volumes
- [x] Images: list, pull, delete, **build** from a Dockerfile (live output)
- [x] Networks: list, create (subnet/internal), delete, detailed inspect
- [x] Volumes: list, create (size), delete, prune + disk summary

### System & quality of life
- [x] **Settings**: default registry (`config.toml` + restart) and registry login/logout
- [x] **FR / EN language** switchable live (Settings → Language)
- [x] Enriched **MenuBarExtra** (running/total counters) + state-change **notifications**
- [x] Signed (ad-hoc) `.app` packaging + generated `.icns` icon + distributable **DMG**

## Localization

French is the base language: the French strings act as keys, translated to
English in [Localization.swift](Sources/ContainerUI/Localization.swift). Switching
is instant (no restart). Source code comments are in French.

## Scripts

| Script | Role |
|---|---|
| `scripts/bundle.sh` | Builds `Vessel.app` (icon + ad-hoc signing) |
| `scripts/make_icon.swift` | Generates `AppIcon.icns` via AppKit (no dependency) |
| `scripts/dmg.sh` | Produces a distributable DMG (+ notarization instructions) |

## Known limitations

- Streaming `container stats` only emits a single snapshot outside a TTY → we **poll** `--no-stream`.
- `container system df` / `system logs` are **plugins not installed** here → not exposed
  (disk usage is estimated app-side; boot logs replace the diagnostic).

## Roadmap

- Real notarization (requires an Apple Developer ID)
- Refined app icon / theming
- Direct XPC via `container`'s Swift libraries for lower latency

## License

[MIT](LICENSE) © 2026 Kicas
