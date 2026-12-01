import Foundation

/// HTTP API client — mirrors Android EcofinApi.kt (Retrofit) + EcofinAuthInterceptor.
/// Talks to the same FastAPI backend over the same tunnels.
final class EcofinApi {

    // ── Auth state ────────────────────────────────────────────────────────
    var bearerToken: String? {
        get { UserDefaults.standard.string(forKey: "citron.auth.token") }
        set {
            if let v = newValue { UserDefaults.standard.set(v, forKey: "citron.auth.token") }
            else { UserDefaults.standard.removeObject(forKey: "citron.auth.token") }
            UserDefaults.standard.synchronize()
        }
    }

    // ── Core request engine (mirrors Retrofit + OkHttp interceptor) ───────
    @discardableResult
    func request(
        method: String,
        path: String,
        base: String? = nil,
        query: [String: String]? = nil,
        body: [String: Any]? = nil
    ) async throws -> (Int, Data) {
        let baseUrl = (base ?? ServerConfig.FINANCE_API_BASE_URL).trimmingCharacters(in: .whitespacesAndNewlines)
        let fullUrlStr = "\(baseUrl)\(path)"
        guard var components = URLComponents(string: fullUrlStr) else {
            throw URLError(.badURL)
        }
        if let query {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = ServerConfig.CONNECT_TIMEOUT
        if let token = bearerToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, resp) = try await URLSession.shared.data(for: req)
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    // ── Auth ─────────────────────────────────────────────────────────────

    func register(username: String, motDePasse: String) async throws -> (Int, Data) {
        return try await request(method: "POST", path: "auth/register",
                          body: ["username": username, "password": motDePasse])
    }

    func login(username: String, motDePasse: String) async throws -> (Int, Data) {
        return try await request(method: "POST", path: "auth/login",
                          body: ["username": username, "password": motDePasse])
    }

    func me() async throws -> (Int, Data) {
        return try await request(method: "GET", path: "auth/me")
    }

    func poles() async throws -> (Int, Data) {
        return try await request(method: "GET", path: "auth/poles")
    }

    // ── Briefs (fiches) ───────────────────────────────────────────────────

    func briefs(pole_id: String? = nil, statut: String? = nil, q: String? = nil, limite: Int? = nil) async throws -> (Int, Data) {
        var query: [String: String] = [:]
        if let pole_id { query["pole_id"] = pole_id }
        if let statut { query["statut"] = statut }
        if let q { query["q"] = q }
        if let limite { query["limite"] = String(limite) }
        return try await request(method: "GET", path: "briefs", query: query)
    }

    func brief(_ id: String) async throws -> (Int, Data) {
        return try await request(method: "GET", path: "briefs/\(id)")
    }

    func createBrief(_ body: [String: Any]) async throws -> (Int, Data) {
        return try await request(method: "POST", path: "briefs", body: body)
    }

    func patchBrief(_ id: String, body: [String: Any]) async throws -> (Int, Data) {
        return try await request(method: "PATCH", path: "briefs/\(id)", body: body)
    }

    func transition(_ id: String, action: String, commentaire: String?) async throws -> (Int, Data) {
        var body: [String: Any] = ["action": action]
        if let commentaire { body["commentaire"] = commentaire }
        return try await request(method: "POST", path: "briefs/\(id)/transition", body: body)
    }

    func commentaires(_ id: String) async throws -> (Int, Data) {
        return try await request(method: "GET", path: "briefs/\(id)/commentaires")
    }

    func ajouterCommentaire(_ id: String, contenu: String) async throws -> (Int, Data) {
        return try await request(method: "POST", path: "briefs/\(id)/commentaires",
                          body: ["contenu": contenu])
    }

    // ── KPI ───────────────────────────────────────────────────────────────

    func kpis(pole_id: String? = nil, annee: Int? = nil) async throws -> (Int, Data) {
        var query: [String: String] = [:]
        if let pole_id { query["pole_id"] = pole_id }
        if let annee { query["annee"] = String(annee) }
        return try await request(method: "GET", path: "kpi", query: query)
    }

    // ── Tableau de bord ───────────────────────────────────────────────────

    func tableauDeBord(annee: Int? = nil) async throws -> (Int, Data) {
        var query: [String: String] = [:]
        if let annee { query["annee"] = String(annee) }
        return try await request(method: "GET", path: "tableau-de-bord", query: query)
    }

    // ── Auditions ─────────────────────────────────────────────────────────

    func auditions(a_venir: Bool = false, pole_id: String? = nil) async throws -> (Int, Data) {
        var query: [String: String] = [:]
        if a_venir { query["a_venir"] = "true" }
        if let pole_id { query["pole_id"] = pole_id }
        return try await request(method: "GET", path: "auditions", query: query)
    }

    // ── Tâches ─────────────────────────────────────────────────────────────

    func taches(statut: String? = nil, assigne_a: String? = nil) async throws -> (Int, Data) {
        var query: [String: String] = [:]
        if let statut { query["statut"] = statut }
        if let assigne_a { query["assigne_a"] = assigne_a }
        return try await request(method: "GET", path: "taches", query: query)
    }

    func patchTache(_ id: String, statut: String) async throws -> (Int, Data) {
        return try await request(method: "PATCH", path: "taches/\(id)", body: ["statut": statut])
    }

    // ── Documents ───────────────────────────────────────────────────────

    func documents(recherche: String? = nil) async throws -> (Int, Data) {
        var query: [String: String] = [:]
        if let recherche { query["recherche"] = recherche }
        return try await request(method: "GET", path: "documents", query: query)
    }

    func televerserDocument(_ body: [String: Any]) async throws -> (Int, Data) {
        return try await request(method: "POST", path: "documents", body: body)
    }

    // ── Rapports ─────────────────────────────────────────────────────────

    func genererRapport(_ body: [String: Any]) async throws -> (Int, Data) {
        return try await request(method: "POST", path: "rapports", body: body)
    }

    func rapport(_ id: String) async throws -> (Int, Data) {
        return try await request(method: "GET", path: "rapports/\(id)")
    }

    func telechargerRapport(_ id: String, format: String) async throws -> (Int, Data) {
        return try await request(method: "GET", path: "rapports/\(id)/telecharger/\(format)")
    }

    // ── Synchronisation ─────────────────────────────────────────────────

    func syncPull(_ appareilId: String) async throws -> (Int, Data) {
        return try await request(method: "GET", path: "sync/pull", query: ["appareil_id": appareilId])
    }

    func syncPush(_ body: [String: Any]) async throws -> (Int, Data) {
        return try await request(method: "POST", path: "sync/push", body: body)
    }

    // ── Consolidation & journal ─────────────────────────────────────────

    func consolidation() async throws -> (Int, Data) {
        return try await request(method: "GET", path: "consolidation")
    }

    func journalValidations() async throws -> (Int, Data) {
        return try await request(method: "GET", path: "journal/validations")
    }
}
