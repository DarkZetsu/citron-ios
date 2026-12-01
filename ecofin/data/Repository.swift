import Foundation

/// Result wrapper — mirrors Android sealed interface Resultat<T>.
enum Resultat<T> {
    case Succes(T)
    case HorsLigne(T?)
    case Erreur(String, Int = 0)

    var value: T? {
        switch self {
        case .Succes(let v): return v
        case .HorsLigne(let v): return v
        case .Erreur: return nil
        }
    }

    var isSuccess: Bool {
        if case .Succes = self { return true }
        return false
    }
}

/// Data repository — mirrors Android Repository.kt.
/// Calls EcofinApi, parses JSON, persists auth + device state in UserDefaults.
final class Repository {

    static let shared = Repository()

    private let api = EcofinApi()
    private let stockage = StockageLocal()

    // ── Auth ─────────────────────────────────────────────────────────────

    func inscrire(username: String, motDePasse: String) async -> Resultat<Utilisateur> {
        do {
            let (code, data) = try await api.register(username: username, motDePasse: motDePasse)
            if (200...299).contains(code) {
                return .Succes(Utilisateur(id: "", username: username, nom_complet: username, role: "", email: nil, telephone: nil))
            }
            return .Erreur("HTTP \(code)")
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func connexion(username: String, motDePasse: String) async -> Resultat<Utilisateur> {
        do {
            let (code, data) = try await api.login(username: username, motDePasse: motDePasse)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            let conn = try JSONDecoder().decode(Connexion.self, from: data)
            api.bearerToken = conn.access_token
            return .Succes(conn.utilisateur)
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func utilisateurCourant() async -> Utilisateur? {
        do {
            let (code, data) = try await api.me()
            guard (200...299).contains(code) else { return nil }
            return try JSONDecoder().decode(Utilisateur.self, from: data)
        } catch {
            return nil
        }
    }

    func deconnecter() {
        api.bearerToken = nil
    }

    func idAppareil() -> String {
        DeviceConfig.deviceId
    }

    // ── Pôles ─────────────────────────────────────────────────────────────

    func poles() async -> Resultat<[Pole]> {
        do {
            let (code, data) = try await api.poles()
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            let rep = try JSONDecoder().decode(ReponsePoles.self, from: data)
            return .Succes(rep.poles)
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Fiches ─────────────────────────────────────────────────────────────

    func fiches(poleId: String? = nil, statut: String? = nil, q: String? = nil, limite: Int? = nil) async -> Resultat<[Fiche]> {
        do {
            let (code, data) = try await api.briefs(pole_id: poleId, statut: statut, q: q, limite: limite)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            let list = try JSONDecoder().decode([Fiche].self, from: data)
            return .Succes(list)
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func fiche(_ id: String) async -> Resultat<Fiche> {
        do {
            let (code, data) = try await api.brief(id)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(Fiche.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func creerFiche(corps: [String: Any]) async -> Resultat<Fiche> {
        do {
            let (code, data) = try await api.createBrief(corps)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(Fiche.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func transition(_ id: String, action: String, commentaire: String?) async -> Resultat<Fiche> {
        do {
            let (code, data) = try await api.transition(id, action: action, commentaire: commentaire)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(Fiche.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func commentaires(_ id: String) async -> [Commentaire] {
        do {
            let (code, data) = try await api.commentaires(id)
            guard (200...299).contains(code) else { return [] }
            return try JSONDecoder().decode([Commentaire].self, from: data)
        } catch {
            return []
        }
    }

    func ajouterCommentaire(_ id: String, contenu: String) async -> Resultat<Commentaire> {
        do {
            let (code, data) = try await api.ajouterCommentaire(id, contenu: contenu)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(Commentaire.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── KPI ───────────────────────────────────────────────────────────────

    func kpis(poleId: String? = nil) async -> Resultat<[Kpi]> {
        do {
            let (code, data) = try await api.kpis(pole_id: poleId)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode([Kpi].self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Tableau de bord ───────────────────────────────────────────────────

    func tableauDeBord() async -> Resultat<TableauDeBord> {
        do {
            let (code, data) = try await api.tableauDeBord()
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(TableauDeBord.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Auditions ─────────────────────────────────────────────────────────

    func auditions(aVenir: Bool = false) async -> Resultat<[Audition]> {
        do {
            let (code, data) = try await api.auditions(a_venir: aVenir)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode([Audition].self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Tâches ─────────────────────────────────────────────────────────────

    func taches(assigneA: String? = nil) async -> Resultat<[Tache]> {
        do {
            let (code, data) = try await api.taches(assigne_a: assigneA)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode([Tache].self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func majTache(_ id: String, statut: String) async -> Resultat<Tache> {
        do {
            let (code, data) = try await api.patchTache(id, statut: statut)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(Tache.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Documents ───────────────────────────────────────────────────────

    func documents(recherche: String? = nil) async -> Resultat<[DocumentEcofin]> {
        do {
            let (code, data) = try await api.documents(recherche: recherche)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode([DocumentEcofin].self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func televerserDocument(_ corps: [String: Any]) async -> Resultat<DocumentEcofin> {
        do {
            let (code, data) = try await api.televerserDocument(corps)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(DocumentEcofin.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Rapports ─────────────────────────────────────────────────────────

    func genererRapport(_ body: [String: Any]) async -> Resultat<ReponseRapport> {
        do {
            let (code, data) = try await api.genererRapport(body)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(ReponseRapport.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func rapport(_ id: String) async -> Resultat<ReponseRapport> {
        do {
            let (code, data) = try await api.rapport(id)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(ReponseRapport.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func telechargerRapport(_ id: String, format: String) async -> Resultat<Data> {
        do {
            let (code, data) = try await api.telechargerRapport(id, format: format)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(data)
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Synchronisation ─────────────────────────────────────────────────

    func synchroniser(items: [ElementSync]) async -> Resultat<ReponseSync> {
        let appareilId = idAppareil()
        let body: [String: Any] = [
            "appareil_id": appareilId,
            "items": items
        ]
        do {
            let (code, data) = try await api.syncPush(body)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(ReponseSync.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    func pullSync() async -> Resultat<ReponsePull> {
        let appareilId = idAppareil()
        do {
            let (code, data) = try await api.syncPull(appareilId)
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            return .Succes(try JSONDecoder().decode(ReponsePull.self, from: data))
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }

    // ── Consolidation & journal ─────────────────────────────────────────

    func consolidation() async -> Resultat<[String: Any]> {
        do {
            let (code, data) = try await api.consolidation()
            guard (200...299).contains(code) else { return .Erreur("HTTP \(code)") }
            if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                return .Succes(dict)
            }
            return .Erreur("Invalid consolidation response")
        } catch {
            return .Erreur(error.localizedDescription)
        }
    }
}
