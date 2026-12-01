import SwiftUI

/// KPI list — mirrors Android KpiActivity.
struct KpiView: View {
    @State private var kpis: [Kpi] = []
    @State private var selectedPole: String? = nil
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Chargement des indicateurs…")
                } else if kpis.isEmpty {
                    ContentUnavailableView(title: "Aucun KPI", description: "Aucun indicateur de performance disponible.")
                } else {
                    List {
                        ForEach(kpis) { kpi in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(kpi.libelle)
                                        .font(.headline)
                                    Spacer()
                                    statusBadge(kpi)
                                }
                                HStack {
                                    Text(kpi.code_kpi)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    if let val = kpi.valeur {
                                        Text("\(val) \(kpi.unite)")
                                            .font(.title3)
                                            .fontWeight(.bold)
                                    }
                                }
                                if let ref = kpi.valeur_reference {
                                    Text("Référence : \(ref) \(kpi.unite)")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                if let ministere = kpi.ministere, !ministere.isEmpty {
                                    Text(ministere)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Indicateurs")
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func statusBadge(_ kpi: Kpi) -> some View {
        let color: Color = kpi.estRouge ? .red : (kpi.estAmbre ? .orange : .green)
        let label = kpi.estRouge ? "ROUGE" : (kpi.estAmbre ? "AMBRE" : "VERT")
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
        let result = await Repository.shared.kpis(poleId: selectedPole)
        switch result {
        case .Succes(let k):
            kpis = k
        default:
            break
        }
        isLoading = false
    }
}
