import SwiftUI

/// Root of the view hierarchy: shows `LoginView` when there is no session,
/// and the Landing Screen (`HomeView`) once one exists.
struct RootView: View {
    @EnvironmentObject private var sessionStore: SessionStore

    var body: some View {
        Group {
            if let session = sessionStore.session {
                // Composition root for the Landing Screen: the bearer token
                // comes from the session established at login, which is why
                // `LiveHomeService` takes it at construction time instead of
                // depending on `SessionStore` itself. `.id(session.token)`
                // gives a new session a fresh view model (and a fresh fetch).
                HomeView(
                    viewModel: HomeViewModel(
                        homeService: LiveHomeService(token: session.token),
                        sessionStore: sessionStore
                    )
                )
                .id(session.token)
            } else {
                LoginView(viewModel: LoginViewModel(sessionStore: sessionStore))
            }
        }
    }
}

#Preview {
    RootView()
        .environmentObject(SessionStore())
}
