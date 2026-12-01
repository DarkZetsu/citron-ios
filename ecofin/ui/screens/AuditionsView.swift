import SwiftUI

/// Auditions list — mirrors Android AuditionsActivity.
struct AuditionsView: View {
    @State private var auditions: [Audition] = []
    @State private var aVenir: Bool = false
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Chargement des auditions…")
                } else if auditions.isEmpty {
                    ContentUnavailableView(title: "Aucune audition", description: "Aucune audition prévue.")
                } else {
                    List {
                        ForEach(auditions, id: \.id) { audition in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(audition.titre)
                                        .font(.headline)
                                    Spacer()
                                    badge(audition.statut)
                                }
                                HStack {
                                    Image(systemName: "person.2")
                                    Text(audition.invite)
                                    Spacer()
                                }
                                .font(.subheadline)

                                if let fonction = audition.fonction_invite, !fonction.isEmpty {
                                    Text(fonction)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                if let institution = audition.institution, !institution.isEmpty {
                                    Text(institution)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                HStack {
                                    Image(systemName: "calendar")
                                    Text(audition.date_audition)
                                    Spacer()
                                    Text("\(audition.duree_minutes) min")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                if let pole = audition.pole_nom, !pole.isEmpty {
                                    Text("Pôle : \(pole)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Auditions")
            .toolbar {
                Toggle("À venir", isOn: $aVenir)
                    .onChange(of: aVenir) { _ in Task { await load() } }
            }
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func badge(_ statut: String) -> some View {
        let color: Color = statut == "ANNULE" ? .red :
                           (statut == "TERMINEE" ? .gray : .blue)
        return Text(statut)
            .font(.caption2)
            .fontWeight(.semibold)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundColor(color)
    }

    private func load() async {
        isLoading = true
        let result = await Repository.shared.auditions(aVenir: aVenir)
        switch result {
        case .Succes(let a):
            auditions = a
        default:
            break
        }
        isLoading = false
    }
}
