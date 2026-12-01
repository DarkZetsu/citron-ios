import SwiftUI

/// Pôles list — mirrors Android PolesActivity.
struct PolesView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            List {
                ForEach(vm.poles) { pole in
                    NavigationLink(destination: BriefsView(poleId: pole.id, poleNom: pole.nom)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pole.nom)
                                .font(.headline)
                            Text(pole.code)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            if !pole.lecture {
                                Text("Lecture non autorisée")
                                    .font(.caption2)
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Pôles")
            .task {
                await vm.loadPoles()
                isLoading = false
            }
            .overlay {
                if isLoading {
                    ProgressView("Chargement des pôles…")
                }
            }
        }
    }
}
