import SwiftUI

/// Tâches list — mirrors Android TachesActivity.
struct TachesView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var taches: [Tache] = []
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Chargement des tâches…")
                } else if taches.isEmpty {
                    ContentUnavailableView(title: "Aucune tâche", description: "Aucune tâche assignée.")
                } else {
                    List {
                        ForEach(taches, id: \.id) { tache in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(tache.titre)
                                        .font(.headline)
                                    Spacer()
                                    badge(tache.statut)
                                }
                                if let desc = tache.description, !desc.isEmpty {
                                    Text(desc)
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                HStack {
                                    Image(systemName: "person.crop.circle")
                                    Text(tache.assigne_nom ?? tache.assigne_a)
                                    Spacer()
                                    if let pole = tache.pole_nom, !pole.isEmpty {
                                        Text(pole)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                if let echeance = tache.date_echeance, !echeance.isEmpty {
                                    HStack {
                                        Image(systemName: "calendar.day.timezone.left")
                                        Text(echeance)
                                        Spacer()
                                    }
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                }

                                // Status toggle
                                Picker("Statut", selection: .init(
                                    get: { tache.statut },
                                    set: { newStatut in
                                        Task {
                                            await Repository.shared.majTache(tache.id, statut: newStatut)
                                            // Refresh list
                                            taches = (await Repository.shared.taches(assigneA: vm.currentUser?.id)).value ?? []
                                        }
                                    }
                                )) {
                                    Text("À faire").tag("A_FAIRE")
                                    Text("En cours").tag("EN_COURS")
                                    Text("Terminé").tag("TERMINE")
                                }
                                .pickerStyle(.segmented)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Tâches")
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func badge(_ statut: String) -> some View {
        let color: Color = statut == "TERMINE" ? .green :
                           (statut == "EN_COURS" ? .orange : .blue)
        let label = statut == "TERMINE" ? "Terminé" :
                    (statut == "EN_COURS" ? "En cours" : "À faire")
        return Text(label)
            .font(.caption2)
            .fontWeight(.semibold)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundColor(color)
    }

    private func load() async {
        isLoading = true
        let assigneA = vm.currentUser?.id
        let result = await Repository.shared.taches(assigneA: assigneA)
        switch result {
        case .Succes(let t):
            taches = t
        default:
            break
        }
        isLoading = false
    }
}
