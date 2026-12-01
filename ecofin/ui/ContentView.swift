import SwiftUI

/// Root content view — mirrors Android's Conteneur navigation.
/// Bottom tab bar: Accueil (Dashboard), Pôles, Indicateurs, Auditions, Tâches, Profil.
struct ContentView: View {
    @EnvironmentObject var vm: AppViewModel

    enum Tab: Hashable {
        case accueil, poles, kpi, auditions, taches, profil
    }

    @State private var selectedTab: Tab = .accueil

    var body: some View {
        if !vm.isAuthenticated {
            AuthView()
        } else {
            TabView(selection: $selectedTab) {
                DashboardView()
                    .tabItem {
                        Label("Accueil", systemImage: "house")
                    }
                    .tag(Tab.accueil)

                PolesView()
                    .tabItem {
                        Label("Pôles", systemImage: "square.stack.3d.layer")
                    }
                    .tag(Tab.poles)

                KpiView()
                    .tabItem {
                        Label("Indicators", systemImage: "chart.bar.fill")
                    }
                    .tag(Tab.kpi)

                AuditionsView()
                    .tabItem {
                        Label("Auditions", systemImage: "person.2.crop.circle")
                    }
                    .tag(Tab.auditions)

                TachesView()
                    .tabItem {
                        Label("Tâches", systemImage: "checklist")
                    }
                    .tag(Tab.taches)

                ProfilView()
                    .tabItem {
                        Label("Profil", systemImage: "person.crop.circle")
                    }
                    .tag(Tab.profil)
            }
        }
    }
}

/// Shared empty-state view — replacement for ContentUnavailableView (iOS 17+).
struct EmptyStateView: View {
    let title: String
    let description: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.system(size: 36))
                .foregroundColor(.secondary)
            Text(title)
                .font(.headline)
            Text(description)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity)
    }
}
