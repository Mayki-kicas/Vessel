import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @State private var domain = ""
    @State private var savingDomain = false
    @State private var domainNote: String?

    // Formulaire de login
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var loggingIn = false
    @State private var loginError: String?

    var body: some View {
        @Bindable var model = model

        Form {
            Section(model.t("Langue")) {
                Picker(model.t("Langue de l'interface"), selection: $model.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.display).tag(lang)
                    }
                }
            }

            Section(model.t("Registre par défaut")) {
                Text(model.t("Registre par défaut interrogé quand une image ne précise pas d'hôte."))
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    TextField(model.t("Domaine"), text: $domain, prompt: Text("docker.io"))
                    Button {
                        saveDomain()
                    } label: {
                        if savingDomain { ProgressView().controlSize(.small) }
                        else { Text(model.t("Enregistrer")) }
                    }
                    .disabled(domain.trimmingCharacters(in: .whitespaces).isEmpty || savingDomain)
                }
                if let domainNote {
                    Text(domainNote).font(.caption).foregroundStyle(.secondary)
                }
                Text(model.t("⚠️ L'enregistrement redémarre les services `container`."))
                    .font(.caption2).foregroundStyle(.secondary)
            }

            Section(model.t("Connexions aux registres")) {
                if model.registryLogins.isEmpty {
                    Text(model.t("Aucune connexion enregistrée.")).foregroundStyle(.secondary)
                }
                ForEach(model.registryLogins) { login in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(login.hostname).fontWeight(.medium)
                            if let user = login.username {
                                Text(user).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button(model.t("Déconnecter"), role: .destructive) {
                            Task { await model.registryLogout(login) }
                        }
                        .controlSize(.small)
                    }
                }
            }

            Section(model.t("Se connecter à un registre")) {
                TextField(model.t("Serveur"), text: $server, prompt: Text("docker.io, ghcr.io, …"))
                TextField(model.t("Utilisateur"), text: $username)
                SecureField(model.t("Mot de passe / token"), text: $password)
                if let loginError {
                    Label(loginError, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.red)
                }
                HStack {
                    Spacer()
                    Button {
                        login()
                    } label: {
                        if loggingIn { ProgressView().controlSize(.small) }
                        else { Text(model.t("Se connecter")) }
                    }
                    .disabled(!canLogin)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(model.t("Réglages"))
        .task {
            await model.loadRegistry()
            domain = model.registryDomain
        }
    }

    private var canLogin: Bool {
        !server.trimmingCharacters(in: .whitespaces).isEmpty
            && !username.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
            && !loggingIn
    }

    private func saveDomain() {
        let value = domain.trimmingCharacters(in: .whitespaces)
        Task {
            savingDomain = true
            domainNote = "Redémarrage des services…"
            let error = await model.setRegistryDomain(value)
            savingDomain = false
            domainNote = error ?? "Enregistré."
        }
    }

    private func login() {
        Task {
            loggingIn = true
            loginError = nil
            let error = await model.registryLogin(
                server: server.trimmingCharacters(in: .whitespaces),
                username: username.trimmingCharacters(in: .whitespaces),
                password: password
            )
            loggingIn = false
            if let error {
                loginError = error
            } else {
                password = ""
                loginError = nil
            }
        }
    }
}
