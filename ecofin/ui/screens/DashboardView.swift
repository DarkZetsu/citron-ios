import SwiftUI

/// Dashboard — mirrors Android DashboardActivity (tableau-de-bord endpoint).
struct DashboardView: View {
    @State private var tableau: TableauDeBord?
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Chargement du tableau de bord…")
                } else if let t = tableau {
                    ScrollView {
                        VStack(spacing: 20) {
                            // Summary card
                            VStack(spacing: 8) {
                                Text("\(t.annee)")
                                    .font(.system(size: 32, weight: .bold))
                                Text("Examen budgétaire")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))

                            // Total fiches
                            HStack {
                                Image(systemName: "doc.text.fill")
                                Text("Total des fiches : \(t.total_fiches)")
                                Spacer()
                            }
                            .padding()

                            // Par statut
                            if !t.par_statut.isEmpty {
                                Section("Répartition par statut") {
                                    ForEach(t.par_statut.sorted(by: { $0.key < $1.key }), id: \.key) { (statut, count) in
                                        HStack {
                                            Text(statut)
                                            Spacer()
                                            Text("\(count)")
                                        }
                                    }
                                }
                            }

                            // Par pole
                            if !t.par_pole.isEmpty {
                                Section("Répartition par pôle") {
                                    ForEach(t.par_pole.sorted(by: { $0.key < $1.key }), id: \.key) { (pole, count) in
                                        HStack {
                                            Text(pole)
                                            Spacer()
                                            Text("\(count)")
                                        }
                                    }
                                }
                            }

                            // Alertes
                            if !t.alertes.isEmpty {
                                Section("Alertes (\(t.alertes.count))") {
                                    ForEach(t.alertes, id: \.type) { alerte in
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(alerte.titre)
                                                    .font(.headline)
                                                Spacer()
                                                Image(systemName: "exclamationmark.circle.fill")
                                                    .foregroundColor(.orange)
                                            }
                                            if !alerte.detail.isEmpty {
                                                Text(alerte.detail)
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                    }
                                }
                            }

                            // Resume
                            if !t.resume.isEmpty {
                                Section("Résumé") {
                                    Text(t.resume)
                                }
                            }
                        }
                        .padding()
                    }
                } else {
                    ContentUnavailableView(title: "Aucune donnée", description: "Le tableau de bord est indisponible.")
                }
            }
            .navigationTitle("Tableau de bord")
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        isLoading = true
        let result = await Repository.shared.tableauDeBord()
        switch result {
        case .Succes(let t):
            tableau = t
        default:
            break
        }
        isLoading = false
    }
}
