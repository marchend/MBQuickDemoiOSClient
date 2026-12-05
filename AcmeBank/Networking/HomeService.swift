import Foundation

/// Errors surfaced by `HomeServiceProtocol.fetchHome`. Deliberately coarse
/// (mirrors `AuthError`): `HomeViewModel` only needs to distinguish
/// "the session is no longer valid" (401) from "anything else went wrong",
/// so it can clear the session in the first case and show a generic retry
/// message in the second.
enum HomeServiceError: Error, Equatable {
    case unauthorized
    case server
}

/// Abstraction over the `GET /api/home` call so `HomeViewModel` can depend
/// on a protocol (and be unit-tested against a stub) instead of concrete
/// networking.
protocol HomeServiceProtocol {
    func fetchHome() async throws -> HomeResponse
}

/// Live implementation of `HomeServiceProtocol`, backed by `APIClient`.
///
/// The bearer token is captured at construction time rather than threaded
/// through `fetchHome()`: the composition root (`RootView`, wired in PR 2)
/// already has the current `Session` in hand whenever it builds a
/// `HomeService` for a signed-in `HomeView`, so there is no need for this
/// service to depend on `SessionStore` itself \u2014 it stays a pure, narrow
/// networking wrapper.
struct LiveHomeService: HomeServiceProtocol {
    private let apiClient: APIClient
    private let token: String

    init(apiClient: APIClient = APIClient(), token: String) {
        self.apiClient = apiClient
        self.token = token
    }

    func fetchHome() async throws -> HomeResponse {
        do {
            return try await apiClient.get(
                path: "/api/home",
                headers: ["Authorization": "Bearer \(token)"]
            )
        } catch APIError.unauthorized {
            throw HomeServiceError.unauthorized
        } catch {
            throw HomeServiceError.server
        }
    }
}
