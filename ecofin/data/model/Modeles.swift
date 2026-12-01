import Foundation

// ── Utilisateur & rôles ──────────────────────────────────────────────────

enum Role: String, CaseIterable {
    case PRESIDENT = "PRESIDENT"
    case VICE_PRESIDENT = "VICE_PRESIDENT"
    case RAPPORTEUR_GENERAL = "RAPPORTEUR_GENERAL"
    case SC_PRESIDENT = "SC_PRESIDENT"
    case RAPPORTEUR = "RAPPORTEUR"
    case SENATEUR = "SENATEUR"
    case SECRETAIRE = "SECRETAIRE"
    case ADMIN = "ADMIN"

    var libelle: String {
        switch self {
        case .PRESIDENT: return "Président de la Commission financière"
        case .VICE_PRESIDENT: return "Vice-président de la Commission"
        case .RAPPORTEUR_GENERAL: return "Rapporteur général"
        case .SC_PRESIDENT: return "Président de sous-commission"
        case .RAPPORTEUR: return "Rapporteur de sous-commission"
        case .SENATEUR: return "Sénateur membre de commission"
        case .SECRETAIRE: return "Secrétariat technique"
        case .ADMIN: return "Administrateur de la plateforme"
        }
    }

    /// Le Bureau de la Commission dispose du pouvoir de validation (art. 46 R.I.).
    var estDirection: Bool {
        self == .PRESIDENT || self == .VICE_PRESIDENT || self == .RAPPORTEUR_GENERAL
    }

    static func de(_ valeur: String?) -> Role {
        guard let v = valeur, let r = Role(rawValue: v) else { return .SENATEUR }
        return r
    }
}

struct Utilisateur: Codable {
    let id: String
    let username: String
    let nom_complet: String
    let role: String
    let email: String?
    let telephone: String?

    var roleEnum: Role { Role.de(role) }

    var initiales: String {
        let mots = nom_complet.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        let suffix = Array(mots.suffix(2))
        return suffix.map { $0.prefix(1).uppercased() }.joined()
    }
}

struct Connexion: Codable {
    let access_token: String
    let token_type: String
    let expires_in: Int
    let utilisateur: Utilisateur
}

// ── Pôles (sous-commissions) ─────────────────────────────────────────────

struct Pole: Codable, Identifiable {
    let id: String
    let code: String
    let nom: String
    let type_pole: String
    let lecture: Bool
    let edition: Bool
}

struct ReponsePoles: Codable {
    let poles: [Pole]
    let role: String
    let nom: String
}

// ── Fiche de synthèse ────────────────────────────────────────────────────

enum StatutFiche: String, CaseIterable {
    case BROUILLON = "BROUILLON"
    case SOUMIS = "SOUMIS"
    case EN_REVISION = "EN_REVISION"
    case APPROUVE = "APPROUVE"
    case REJETE = "REJETE"
    case PUBLIE = "PUBLIE"

    var libelle: String {
        switch self {
        case .BROUILLON: return "Brouillon"
        case .SOUMIS: return "Soumis au Bureau"
        case .EN_REVISION: return "En révision"
        case .APPROUVE: return "Approuvé"
        case .REJETE: return "Rejeté"
        case .PUBLIE: return "Publié"
        }
    }

    static func de(_ valeur: String?) -> StatutFiche {
        guard let v = valeur else { return .BROUILLON }
        return StatutFiche(rawValue: v) ?? .BROUILLON
    }
}

enum Recommandation: String, CaseIterable {
    case APPROUVER = "APPROUVER"
    case AMENDER = "AMENDER"
    case DEMANDER_AUDIT = "DEMANDER_AUDIT"
    case AJOURNER = "AJOURNER"
    case REJETER = "REJETER"
    case INFORMATION = "INFORMATION"

    var libelle: String {
        switch self {
        case .APPROUVER: return "Approuver"
        case .AMENDER: return "Amender"
        case .DEMANDER_AUDIT: return "Demander un audit"
        case .AJOURNER: return "Ajourner"
        case .REJETER: return "Rejeter"
        case .INFORMATION: return "Information"
        }
    }

    static func de(_ valeur: String?) -> Recommandation {
        guard let v = valeur else { return .INFORMATION }
        return Recommandation(rawValue: v) ?? .INFORMATION
    }
}

enum Gravite: String {
    case BASSE = "BASSE"
    case NORMALE = "NORMALE"
    case HAUTE = "HAUTE"
}

struct Fiche: Codable, Identifiable {
    let id: String
    let client_uid: String?
    let pole_id: String
    let auteur_id: String
    let objet: String
    let ministere_concerne: String?
    let reference_budgetaire: String?
    let fait_constate: String
    let chiffre_principal: Double?
    let unite: String?
    let valeur_attendue: Double?
    let ecart_pourcent: Double?
    let annee_budgetaire: Int?
    let anomalie: String?
    let gravite: String
    let question_audition: String?
    let destinataire_audition: String?
    let recommandation: String
    let justification_recommandation: String?
    let statut: String
    let priorite: String
    let date_audition_prevue: String?
    let echeance_legale: String?
    let version: Int
    let pole_nom: String?
    let auteur_nom: String?
    let nb_commentaires: Int
    let nb_documents: Int

    var statutEnum: StatutFiche { StatutFiche.de(statut) }
    var recommandationEnum: Recommandation { Recommandation.de(recommandation) }
    var estUrgente: Bool { gravite == "HAUTE" }
}

struct Commentaire: Codable, Identifiable {
    let id: String
    let brief_id: String
    let auteur_id: String
    let auteur_nom: String?
    let contenu: String
    let type_commentaire: String
    let created_at: String
}

// ── KPI ───────────────────────────────────────────────────────────────────

struct Kpi: Codable, Identifiable {
    let id: String
    let pole_id: String?
    let code_kpi: String
    let libelle: String
    let unite: String
    let valeur: Double?
    let valeur_reference: Double?
    let sens: String
    let annee: Int
    let ministere: String?
    let statut: String
    let source_donnee: String?

    var estRouge: Bool { statut == "ROUGE" }
    var estAmbre: Bool { statut == "AMBRE" }
    var estVert: Bool { statut == "VERT" }
}

// ── Tableau de bord ──────────────────────────────────────────────────────

struct Alerte: Codable {
    let type: String
    let titre: String
    let detail: String
    let ministere: String?
    let pole: String?
    let statut: String
    let priorite: String
}

struct TableauDeBord: Codable {
    let annee: Int
    let total_fiches: Int
    let par_pole: [String: Int]
    let par_statut: [String: Int]
    let par_recommandation: [String: Int]
    let alertes: [Alerte]
    let kpis: [Kpi]
    let resume: String
}

// ── Auditions & tâches ────────────────────────────────────────────────────

struct Audition: Codable {
    let id: String
    let titre: String
    let pole_id: String?
    let invite: String
    let fonction_invite: String?
    let institution: String?
    let date_audition: String
    let duree_minutes: Int
    let lieu: String?
    let statut: String
    let pole_nom: String?
}

struct Tache: Codable {
    let id: String
    let titre: String
    let description: String?
    let pole_id: String?
    let assigne_a: String
    let statut: String
    let priorite: String
    let date_echeance: String?
    let pole_nom: String?
    let assigne_nom: String?
}

// ── Documents ────────────────────────────────────────────────────────────

struct DocumentEcofin: Codable {
    let id: String
    let titre: String
    let type_document: String
    let pole_id: String?
    let brief_id: String?
    let nom_fichier: String
    let mime_type: String
    let taille_octets: Int
    let annee: Int?
    let ministere: String?
    let statut: String
    let source: String
    let version: Int
    let created_at: String
}

struct DocumentEnAttente: Codable {
    let client_uid: String
    let chemin_fichier: String
    let nom_fichier: String
    let utilisateur_id: String
    let mime_type: String
    let titre: String
    let type_document: String
    let pole_id: String?
    let brief_id: String?
    let texte_ocr: String?
    let annee: Int?
    let ministere: String?
}

// ── Synchronisation ───────────────────────────────────────────────────────

struct Transition: Codable {
    let action: String
    let commentaire: String?
    let appareil: String?
}

struct ElementSync: Codable {
    let entite: String
    let client_uid: String
    let payload: [String: String]
    let version_locale: Int
    let action: String
}

struct ElementSyncEnAttente: Codable {
    let utilisateur_id: String?
    let element: ElementSync
}

struct RequeteSync: Codable {
    let appareil_id: String
    let items: [ElementSync]
}

struct ConflitSync: Codable {
    let client_uid: String
    let version_serveur: Int
    let version_locale: Int
    let raison: String
}

struct RejetSync: Codable {
    let client_uid: String
    let motif: String
}

struct ReponseSync: Codable {
    let acceptes: [String]
    let conflits: [ConflitSync]
    let rejets: [RejetSync]
}

struct ReponsePull: Codable {
    let briefs: [Fiche]
    let tasks: [Tache]
    let hearings: [Audition]
    let kpis: [Kpi]
    let horodatage_serveur: String
}

struct ReponseRapport: Codable {
    let id: String
    let titre: String
    let nb_fiches: Int
    let statut: String
    let erreurs: [String]
    let pdf: String?
    let docx: String?
    let annee: Int?
    let session: String?
    let type_examen: String?
    let resume_executif: String?
}
