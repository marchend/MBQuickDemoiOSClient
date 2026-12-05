import Foundation

/// The result of a successful login.
struct LoginResult: Equatable {
    let token: String
    let customerId: String
    let firstName: String
}

/// Errors surfaced by `AuthServiceProtocol.login`. Deliberately coarse —
/// `LoginViewModel` only needs to distinguish "bad credentials" from
/// "anything else went wrong" to pick the right inline message.
enum AuthError: Error, Equatable {
    case invalidCredentials
    case server
}

/// Abstraction over authentication so `LoginViewModel` can depend on a
/// protocol (and be unit-tested against a stub) instead of concrete
/// networking.
protocol AuthServiceProtocol {
    func login(username: String, password: String) async throws -> LoginResult
}

// MARK: - Wire DTOs
//
// `LoginRequest` / `LoginResponse` are the generated OpenAPI models from
// `Generated/acme-mock-backend-home-v1/.../Models/`, which match the
// published `acme-mock-backend` login contract (`{ "username", "password" }`
// request, `{ "token", "customerId", "firstName" }` response). Decoding
// straight into the generated types means a contract change (renamed key,
// newly nullable field, added enum case) is caught by the codegen
// conformance gate instead of silently drifting.
//
// CONTRACT BOUNDARY (raised in PR #3 review): the published spec we generate
// from, `contracts/acme-mock-backend-home-v1.openapi.yaml`, is ONE document
// that describes BOTH boundaries -- `/api/home` ("Contract:
// acme-mock-backend-home-v1") and `/api/login` ("Contract:
// acme-mock-backend-login-v1") -- and the generator emitted one bundle,
// named for the home contract, containing both schema sets. The login types
// therefore live under a `-home-v1` path. Two consequences, recorded here so
// the next reader does not have to rediscover them:
//
//  1. `.contractgen.json` holds a single `specSha` for that one document, so
//     a change to EITHER boundary bumps it and the conformance gate cannot
//     say which one moved. Treat a specSha bump as "re-check both".
//  2. If `Generated/acme-mock-backend-login-v1/` is ever published as its own
//     bundle, it will emit `public struct LoginRequest`/`LoginResponse` into
//     this same module -> duplicate symbols. The fix at that point is to
//     consume the login types from the login bundle and stop compiling the
//     home bundle's copies (the two bundles must not both be listed in
//     `project.yml`), which is why this file does not alias or re-export
//     them.
//
// Renaming to match reality is a publisher-side decision: `Generated/` is
// agent-immutable here, and renaming only the spec file would leave the spec
// name disagreeing with the generated tree it produced. Splitting the
// document (or renaming both together) belongs with the contract owner.

/// Live implementation of `AuthServiceProtocol`, backed by `APIClient`.
struct AuthService: AuthServiceProtocol {
    private let apiClient: APIClient

    init(apiClient: APIClient = APIClient()) {
        self.apiClient = apiClient
    }

    func login(username: String, password: String) async throws -> LoginResult {
        let requestBody = LoginRequest(username: username, password: password)

        do {
            let response: LoginResponse = try await apiClient.post(
                path: "/api/login",
                body: requestBody
            )
            return LoginResult(
                token: response.token,
                customerId: response.customerId,
                firstName: response.firstName
            )
        } catch APIError.unauthorized {
            throw AuthError.invalidCredentials
        } catch {
            throw AuthError.server
        }
    }
}
