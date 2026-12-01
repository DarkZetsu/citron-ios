import SwiftUI

/// Briefs list — mirrors Android BriefsActivity.
struct BriefsView: View {
    let poleId: String
    let poleNom: String
    @State private var fiches: [Fiche] = []
    @State private var searchText = ""
    @State private var selectedStatut: String? = nil
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Chargement des fiches…")
                } else if fiches.isEmpty {
                    ContentUnavailableView(title: "Aucune fiche", description: "Aucune fiche de synthèse pour ce pôle.")
                } else {
                    List {
                        ForEach(filtered) { fiche in
                            NavigationLink(destination: FicheView(fiche: fiche)) {
                                FicheRow(fiche: fiche)
                            }
                        }
                    }
                }
            }
            .navigationTitle(poleNom)
            .searchable(text: $searchText, prompt: "Rechercher une fiche…")
            .toolbar {
                Menu("Statut") {
                    Button("Toutes") { selectedStatut = nil }
                    ForEach(StatutFiche.allCases, id: \.self) { statut in
                        Button(statut.libelle) { selectedStatut = statut.rawValue }
                    }
                }
            }
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private var filtered: [Fiche] {
        fiches.filter { f in
            if let s = selectedStatut, f.statut != s { return false }
            if !searchText.isEmpty {
                let q = searchText.lowercased()
                return f.objet.lowercased().contains(q) ||
                       f.fait_constate.lowercased().contains(q)
            }
            return true
        }
    }

    private func load() async {
        isLoading = true
        let result = await Repository.shared.fiches(poleId: poleId, q: searchText.isEmpty ? nil : searchText,
                                                     statut: selectedStatut)
        switch result {
        case .Succes(let f):
            fiches = f
        default:
            break
        }
        isLoading = false
    }
}

struct FicheRow: View {
    let fiche: Fiche

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(fiche.objet)
                    .font(.headline)
                    .lineLimit(2)
                Spacer()
                if fiche.estUrgente {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                }
            }
            HStack(spacing: 8) {
                Label(fiche.statutEnum.libelle, systemImage: "arrow.right.circle")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if fiche.nb_commentaires > 0 {
                    Label("\(fiche.nb_commentaires)", systemImage: "message")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if fiche.nb_documents > 0 {
                    Label("\(fiche.nb_documents)", systemImage: "doc")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}
