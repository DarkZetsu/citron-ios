import SwiftUI

/// Fiche detail — mirrors Android FicheActivity (transitions + comments).
struct FicheView: View {
    @State private var fiche: Fiche
    @State private var commentaires: [Commentaire] = []
    @State private var newCommentaire = ""
    @State private var isLoading = true

    init(fiche: Fiche) {
        _fiche = State(initialValue: fiche)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header
                VStack(alignment: .leading, spacing: 8) {
                    Text(fiche.objet)
                        .font(.title3)
                        .fontWeight(.bold)
                    HStack(spacing: 8) {
                        badge(fiche.statutEnum.libelle, color: .blue)
                        if fiche.estUrgente {
                            badge("Urgent", color: .red)
                        }
                        badge(fiche.recommandationEnum.libelle, color: .purple)
                    }
                }

                // Body
                Section("Fait constaté") {
                    Text(fiche.fait_constate)
                }

                if let chiffre = fiche.chiffre_principal {
                    Section("Chiffre principal") {
                        Text("\(chiffre) \(fiche.unite ?? "")")
                    }
                }
                if let valeur = fiche.valeur_attendue {
                    Section("Valeur attendue") {
                        Text("\(valeur) \(fiche.unite ?? "")")
                    }
                }
                if let ecart = fiche.ecart_pourcent {
                    Section("Écart") {
                        Text("\(ecart)%")
                    }
                }

                if let question = fiche.question_audition, !question.isEmpty {
                    Section("Question d'audition") {
                        Text(question)
                    }
                }
                if let justif = fiche.justification_recommandation, !justif.isEmpty {
                    Section("Justification") {
                        Text(justif)
                    }
                }

                // Transitions
                Section("Transitions") {
                    TransitionPicker(fiche: $fiche) { updated in
                        fiche = updated
                    }
                }

                // Comments
                Section("Commentaires (\(commentaires.count))") {
                    ForEach(commentaires) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(c.auteur_nom ?? "Anonyme")
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                Spacer()
                                Text(c.created_at)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Text(c.contenu)
                                .font(.body)
                        }
                        .padding(.vertical, 4)
                    }

                    HStack {
                        TextField("Ajouter un commentaire…", text: $newCommentaire)
                            .textFieldStyle(.roundedBorder)
                        Button("Poster") {
                            addCommentaire()
                        }
                        .disabled(newCommentaire.isEmpty)
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Fiche")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundColor(color)
    }

    private func load() async {
        isLoading = false
        commentaires = await Repository.shared.commentaires(fiche.id)
    }

    private func addCommentaire() {
        let text = newCommentaire.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            await Repository.shared.ajouterCommentaire(fiche.id, contenu: text)
            commentaires = await Repository.shared.commentaires(fiche.id)
            newCommentaire = ""
        }
    }
}

struct TransitionPicker: View {
    @Binding var fiche: Fiche
    @State private var selectedAction: Recommandation?
    @State private var commentText = ""
    let onUpdate: (Fiche) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Action", selection: $selectedAction) {
                Text("— Choisir une action —").tag(Recommandation?.none)
                ForEach(Recommandation.allCases, id: \.self) { r in
                    Text(r.libelle).tag(Recommandation?.some(r))
                }
            }
            TextField("Commentaire (optionnel)", text: $commentText)
                .textFieldStyle(.roundedBorder)
            Button("Valider la transition") {
                guard let action = selectedAction else { return }
                Task {
                    if let updated = await Repository.shared.transition(fiche.id, action: action.rawValue, commentaire: commentText.isEmpty ? nil : commentText) {
                        if case .Succes(let f) = updated {
                            fiche = f
                            onUpdate(f)
                        }
                    }
                }
            }
            .disabled(selectedAction == nil)
        }
    }
}
