import SwiftUI

@main
struct ContainerUIApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 560)
                .task { await model.start() }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)

        MenuBarExtra("ContainerUI", systemImage: "shippingbox.fill") {
            MenuBarView()
                .environment(model)
                .task { await model.start() }
        }
        .menuBarExtraStyle(.window)
    }
}

enum Category: String, CaseIterable, Identifiable {
    case containers
    case images
    case networks
    case volumes
    case settings

    var id: String { rawValue }

    var label: String {
        switch self {
        case .containers: "Conteneurs"
        case .images: "Images"
        case .networks: "Réseaux"
        case .volumes: "Volumes"
        case .settings: "Réglages"
        }
    }

    var symbol: String {
        switch self {
        case .containers: "shippingbox"
        case .images: "square.stack.3d.up"
        case .networks: "network"
        case .volumes: "externaldrive"
        case .settings: "gearshape"
        }
    }
}
