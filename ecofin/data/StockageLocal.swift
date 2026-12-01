import Foundation

/// Local storage — mirrors Android StockageLocal.kt (DataStore/SharedPreferences).
/// Wraps UserDefaults with typed helpers for the keys the app uses.
final class StockageLocal {
    static let shared = StockageLocal()

    private let defaults = UserDefaults.standard

    func idAppareil() -> String {
        DeviceConfig.deviceId
    }

    // Auth
    func setToken(_ token: String) {
        defaults.set(token, forKey: "citron.auth.token")
    }
    func token() -> String? {
        defaults.string(forKey: "citron.auth.token")
    }
    func clearToken() {
        defaults.removeObject(forKey: "citron.auth.token")
    }

    // Last user
    func setUtilisateur(_ u: Utilisateur) {
        if let data = try? JSONEncoder().encode(u) {
            defaults.set(data, forKey: "citron.auth.user")
        }
    }
    func utilisateur() -> Utilisateur? {
        guard let data = defaults.data(forKey: "citron.auth.user") else { return nil }
        return try? JSONDecoder().decode(Utilisateur.self, from: data)
    }

    // Pending sync queue
    func enfiler(_ element: ElementSync) {
        var queue = fetchQueue()
        queue.append(element)
        if let data = try? JSONEncoder().encode(queue) {
            defaults.set(data, forKey: "citron.sync.queue")
        }
    }
    func fetchQueue() -> [ElementSync] {
        guard let data = defaults.data(forKey: "citron.sync.queue") else { return [] }
        return (try? JSONDecoder().decode([ElementSync].self, from: data)) ?? []
    }
    func viderQueue() {
        defaults.removeObject(forKey: "citron.sync.queue")
    }

    // Pending documents
    func ajouterDocument(_ d: DocumentEnAttente) {
        var docs = fetchDocuments()
        docs.append(d)
        if let data = try? JSONEncoder().encode(docs) {
            defaults.set(data, forKey: "citron.documents.attente")
        }
    }
    func fetchDocuments() -> [DocumentEnAttente] {
        guard let data = defaults.data(forKey: "citron.documents.attente") else { return [] }
        return (try? JSONDecoder().decode([DocumentEnAttente].self, from: data)) ?? []
    }
}
