import SwiftUI
import Combine

/// App-level view model — manages auth state and global navigation.
/// Mirrors Android's Conteneur + activity routing.
final class AppViewModel: ObservableObject {
    @Published var isAuthenticated: Bool = false
    @Published var currentUser: Utilisateur?
    @Published var poles: [Pole] = []

    init() {
        // Restore session from UserDefaults
        if let user = StockageLocal.shared.utilisateur() {
            currentUser = user
            isAuthenticated = true
        }
        // Load poles if authenticated
        if isAuthenticated {
            Task { await loadPoles() }
        }
    }

    func login(username: String, password: String) async -> Bool {
        let result = await Repository.shared.connexion(username: username, motDePasse: password)
        switch result {
        case .Succes(let user):
            currentUser = user
            StockageLocal.shared.setUtilisateur(user)
            isAuthenticated = true
            await loadPoles()
            return true
        default:
            return false
        }
    }

    func register(username: String, password: String) async -> Bool {
        let result = await Repository.shared.inscrire(username: username, motDePasse: password)
        return result.isSuccess
    }

    func logout() {
        Repository.shared.deconnecter()
        StockageLocal.shared.clearToken()
        currentUser = nil
        isAuthenticated = false
        poles = []
    }

    func loadPoles() async {
        let result = await Repository.shared.poles()
        switch result {
        case .Succes(let p):
            poles = p
        default:
            break
        }
    }
}
