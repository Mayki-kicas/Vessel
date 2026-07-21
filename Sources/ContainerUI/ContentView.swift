import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var category: Category? = .containers

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            List(Category.allCases, selection: $category) { item in
                Label(item.label, systemImage: item.symbol)
                    .tag(item)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
            .safeAreaInset(edge: .bottom) { SystemFooter() }
        } content: {
            switch category ?? .containers {
            case .containers: ContainerListView()
            case .images: ImagesView()
            }
        } detail: {
            if category == .images {
                PlaceholderView(text: "Sélectionnez « Images » pour gérer vos images OCI.")
            } else if let container = model.selectedContainer {
                ContainerDetailView(container: container)
            } else {
                PlaceholderView(text: "Sélectionnez un conteneur pour voir ses détails et logs.")
            }
        }
        .alert(
            "Erreur",
            isPresented: Binding(
                get: { model.lastError != nil },
                set: { if !$0 { model.lastError = nil } }
            ),
            presenting: model.lastError
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0) }
    }
}

// MARK: - Footer d'état système

struct SystemFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            if !model.cliInstalled {
                Label("CLI `container` introuvable", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)
            } else if model.systemRunning {
                Label("Services actifs", systemImage: "circle.fill")
                    .foregroundStyle(.green)
                    .font(.caption)
            } else {
                HStack {
                    Label("Services arrêtés", systemImage: "circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Spacer()
                    Button("Démarrer") { Task { await model.startSystem() } }
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
}

// MARK: - Placeholder

struct PlaceholderView: View {
    let text: String
    var body: some View {
        ContentUnavailableView {
            Label("Rien à afficher", systemImage: "shippingbox")
        } description: {
            Text(text)
        }
    }
}
