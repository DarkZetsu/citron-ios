import SwiftUI

/// Login / register screen — mirrors Android AuthActivity.
struct AuthView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var mode: Mode = .login
    @State private var username = ""
    @State private var password = ""
    @State private var errorMsg = ""
    @State private var isLoading = false

    enum Mode { case login, register }

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 56))
                .foregroundColor(.green)
            Text("Citron")
                .font(.largeTitle)
                .fontWeight(.bold)

            Picker("Mode", selection: $mode) {
                Text("Connexion").tag(Mode.login)
                Text("Inscription").tag(Mode.register)
            }
            .pickerStyle(.segmented)

            VStack(spacing: 12) {
                TextField("Identifiant", text: $username)
                    .textInputAutocapitalization(.never)
                    .textFieldStyle(.roundedBorder)
                SecureField("Mot de passe", text: $password)
                    .textFieldStyle(.roundedBorder)
            }

            if !errorMsg.isEmpty {
                Text(errorMsg)
                    .foregroundColor(.red)
                    .font(.footnote)
            }

            Button(action: submit) {
                if isLoading {
                    ProgressView()
                } else {
                    Text(mode == .login ? "Se connecter" : "S'inscrire")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isLoading || username.isEmpty || password.isEmpty)
        }
        .padding()
    }

    private func submit() {
        isLoading = true
        errorMsg = ""
        Task {
            let ok = mode == .login
                ? await vm.login(username: username, password: password)
                : await vm.register(username: username, password: password)
            if ok && mode == .login {
                // Success — AppViewModel will switch isAuthenticated
            } else if !ok {
                errorMsg = mode == .login ? "Identifiants incorrects" : "Inscription échouée"
            }
            isLoading = false
        }
    }
}
