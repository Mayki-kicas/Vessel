import Foundation

/// Langue de l'interface. Le français est la langue de base : les chaînes
/// françaises présentes dans le code servent de clés, traduites vers l'anglais
/// via la table ci-dessous.
enum AppLanguage: String, CaseIterable, Identifiable {
    case fr
    case en

    var id: String { rawValue }
    var display: String {
        switch self {
        case .fr: "Français"
        case .en: "English"
        }
    }
}

enum Translations {
    /// Table français → anglais. Une clé absente retombe sur le français.
    static let en: [String: String] = [
        // Catégories / navigation
        "Conteneurs": "Containers",
        "Images": "Images",
        "Réseaux": "Networks",
        "Volumes": "Volumes",
        "Réglages": "Settings",

        // Placeholders
        "Sélectionnez « Images » pour gérer vos images OCI.": "Select “Images” to manage your OCI images.",
        "Sélectionnez « Réseaux » pour gérer vos réseaux.": "Select “Networks” to manage your networks.",
        "Sélectionnez « Volumes » pour gérer le stockage persistant.": "Select “Volumes” to manage persistent storage.",
        "Réglages du registre et des connexions.": "Registry and login settings.",
        "Sélectionnez un conteneur pour voir ses détails et logs.": "Select a container to see its details and logs.",
        "Rien à afficher": "Nothing to show",

        // Système / footer
        "Erreur": "Error",
        "CLI `container` introuvable": "`container` CLI not found",
        "Services actifs": "Services running",
        "Services arrêtés": "Services stopped",
        "Démarrer": "Start",
        "CLI introuvable": "CLI not found",

        // Actions communes
        "Rafraîchir": "Refresh",
        "Arrêter": "Stop",
        "Supprimer": "Delete",
        "Créer": "Create",
        "Annuler": "Cancel",
        "Fermer": "Close",
        "Enregistrer": "Save",
        "Ouvrir": "Open",
        "Inspecter": "Inspect",
        "Déconnecter": "Log out",
        "Se connecter": "Log in",

        // Conteneurs
        "Aucun conteneur.": "No containers.",
        "Nouveau conteneur": "New container",
        "Ouvrir un shell": "Open a shell",
        "Shell": "Shell",

        // Détail conteneur
        "Aperçu": "Overview",
        "Stats": "Stats",
        "Logs": "Logs",
        "Image": "Image",
        "Adresse IP": "IP address",
        "Mémoire": "Memory",
        "Processus": "Processes",
        "Hôte": "Host",
        "Hostname": "Hostname",
        "CPUs": "CPUs",
        "Mémoire allouée": "Allocated memory",
        "Ports publiés": "Published ports",
        "Commande": "Command",
        "Environnement": "Environment",
        "Boot": "Boot",
        "Afficher les logs de démarrage (--boot)": "Show boot logs (--boot)",
        "Défilement auto": "Auto-scroll",
        "Effacer": "Clear",
        "connexion…": "connecting…",

        // Stats
        "Conteneur arrêté": "Container stopped",
        "Démarrez le conteneur pour collecter des statistiques.": "Start the container to collect statistics.",
        "Collecte des statistiques…": "Collecting statistics…",

        // Création conteneur
        "Image (requis)": "Image (required)",
        "Référence": "Reference",
        "Nom (optionnel)": "Name (optional)",
        "Nom": "Name",
        "Réseau & ports": "Network & ports",
        "Réseau": "Network",
        "Par défaut": "Default",
        "Ports": "Ports",
        "Ressources": "Resources",
        "Volumes ": "Volumes ",
        "Montages": "Mounts",
        "Variables d'environnement": "Environment variables",
        "Avancé": "Advanced",
        "Commande (optionnel)": "Command (optional)",
        "Supprimer à l'arrêt (--rm)": "Remove on stop (--rm)",
        "Création… (le pull de l'image peut prendre un moment)": "Creating… (pulling the image may take a while)",
        "Échec de la création du conteneur.": "Container creation failed.",
        "Image introuvable ou privée. Vérifiez le nom et le tag (ex. docker.io/library/nginx:latest).":
            "Image not found or private. Check the name and tag (e.g. docker.io/library/nginx:latest).",
        "Ce nom de conteneur est déjà utilisé.": "This container name is already in use.",
        "Problème de réseau — vérifiez le réseau sélectionné.": "Network problem — check the selected network.",
        "Impossible de joindre le registre (connexion réseau ?).": "Cannot reach the registry (network connection?).",

        // Images
        "Aucune image.": "No images.",
        "Construire une image": "Build an image",
        "Pull": "Pull",
        "Supprimer l'image": "Delete image",

        // Build
        "Source": "Source",
        "Dossier de contexte": "Context folder",
        "Dockerfile (optionnel)": "Dockerfile (optional)",
        "Choisir…": "Choose…",
        "Tag": "Tag",
        "Ignorer le cache (--no-cache)": "Ignore cache (--no-cache)",
        "Build-args (CLE=VALEUR, séparés par virgule)": "Build args (KEY=VALUE, comma-separated)",
        "Construire": "Build",
        "remplace la commande de l'image": "overrides the image command",

        // Réseaux
        "Aucun réseau défini.": "No networks defined.",
        "Créer un réseau": "Create a network",
        "Nouveau réseau": "New network",
        "Sous-réseau (optionnel)": "Subnet (optional)",
        "Réseau interne (sans accès sortant)": "Internal network (no outbound access)",
        "Supprimer le réseau": "Delete network",
        "Mode": "Mode",
        "Sous-réseau": "Subnet",
        "Gateway": "Gateway",
        "Interne": "Internal",
        "Labels": "Labels",
        "JSON brut": "Raw JSON",
        "Inspection…": "Inspecting…",
        "oui": "yes",
        "non": "no",
        "actifs": "running",
        "images": "images",
        "Ouvrir ContainerUI": "Open ContainerUI",
        "Quitter": "Quit",

        // Volumes
        "Aucun volume.": "No volumes.",
        "Créer un volume": "Create a volume",
        "Purger les volumes inutilisés": "Prune unused volumes",
        "Nouveau volume": "New volume",
        "Taille (optionnel)": "Size (optional)",

        // Réglages
        "Registre par défaut": "Default registry",
        "Domaine": "Domain",
        "Connexions aux registres": "Registry logins",
        "Aucune connexion enregistrée.": "No saved logins.",
        "Se connecter à un registre": "Log in to a registry",
        "Serveur": "Server",
        "Utilisateur": "Username",
        "Mot de passe / token": "Password / token",
        "Langue": "Language",
        "Langue de l'interface": "Interface language",
        "Redémarrage des services…": "Restarting services…",
        "Enregistré.": "Saved.",
        "Registre par défaut interrogé quand une image ne précise pas d'hôte.":
            "Default registry used when an image reference omits the host.",
        "⚠️ L'enregistrement redémarre les services `container`.":
            "⚠️ Saving restarts the `container` services.",
    ]
}
