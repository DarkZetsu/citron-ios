import SwiftUI

/// Profile screen — mirrors Android ProfilActivity.
struct ProfilView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        NavigationStack {
            if let user = vm.currentUser {
                List {
                    Section("Informations") {
                        LabeledContent("Identifiant", value: user.id)
                        LabeledContent("Identifiant utilisateur", value: user.username)
                        LabeledContent("Nom complet", value: user.nom_complet)
                        LabeledContent("Rôle", value: user.roleEnum.libelle)
                        if let email = user.email, !email.isEmpty {
                            LabeledContent("Email", value: email)
                        }
                        if let tel = user.telephone, !tel.isEmpty {
                            LabeledContent("Téléphone", value: tel)
                        }
                    }

                    Section("Appareil") {
                        LabeledContent("Nom de l'appareil", value: DeviceConfig.deviceName)
                        LabeledContent("ID de l'appareil", value: DeviceConfig.deviceId)
                        LabeledContent("Version de l'app", value: ServerApi.appVersion)
                    }

                    Section {
                        Button(role: .destructive) {
                            vm.logout()
                        } label: {
                            Label("Déconnexion", systemImage: "arrow.right.arrow.left")
                        }
                    }
                }
                .navigationTitle("Profil")
            } else {
                ContentUnavailableView(Text("Non connecté"), description: Text("Vous n'êtes pas connecté."))
            }
        }
    }
}
