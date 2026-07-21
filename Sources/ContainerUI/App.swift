import SwiftUI

@main
struct ContainerUIApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 560)
                .task { await model.start() }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
    }
}

enum Category: String, CaseIterable, Identifiable {
    case containers
    case images

    var id: String { rawValue }

    var label: String {
        switch self {
        case .containers: "Conteneurs"
        case .images: "Images"
        }
    }

    var symbol: String {
        switch self {
        case .containers: "shippingbox"
        case .images: "square.stack.3d.up"
        }
    }
}
