import XCTest
@testable import AcmeBank

/// Exercises `AuthService.login` through the real `APIClient` decode path
/// (a `URLProtocol` stub replaces the network, nothing else is faked), so
/// these cover both the status-code → `AuthError` mapping and the JSON keys
/// the generated `LoginResponse` model actually reads.
///
/// `LoginRequest`/`LoginResponse` are now the generated types (from the
/// `acme-mock-backend-home-v1` bundle, which carries both the home and login
/// schemas — see the contract-boundary note in `AuthService.swift`), so a
/// published-contract change is caught by the codegen conformance gate and
/// these tests are the complementary guard against *our* side drifting.
final class AuthServiceTests: XCTestCase {

    override func tearDown() {
        StubURLProtocol.responder = nil
        super.tearDown()
    }

    func test_login_on200_decodesPayloadIntoLoginResult() async throws {
        StubURLProtocol.responder = { _ in
            (200, Data(#"{"token":"tok-1","customerId":"cust-1","firstName":"Taylor"}"#.utf8))
        }

        let result = try await makeAuthService().login(
            username: "bankuser.one@acmebank.com",
            password: "Password123"
        )

        XCTAssertEqual(
            result,
            LoginResult(token: "tok-1", customerId: "cust-1", firstName: "Taylor")
        )
    }

    func test_login_sendsUsernameAndPasswordAsJSONBody() async throws {
        let sentBody = UncheckedBox<[String: String]?>(nil)
        StubURLProtocol.responder = { request in
            if let data = request.bodyData {
                sentBody.value = try? JSONDecoder().decode([String: String].self, from: data)
            }
            return (200, Data(#"{"token":"t","customerId":"c","firstName":"f"}"#.utf8))
        }

        _ = try await makeAuthService().login(
            username: "bankuser.one@acmebank.com",
            password: "Password123"
        )

        XCTAssertEqual(
            sentBody.value,
            ["username": "bankuser.one@acmebank.com", "password": "Password123"]
        )
    }

    /// The mapping `LoginViewModel` depends on for its "Incorrect username
    /// or password" message — it silently breaks if `APIClient`'s 401
    /// handling changes.
    func test_login_on401_mapsToInvalidCredentials() async {
        StubURLProtocol.responder = { _ in (401, Data(#"{"error":"unauthorized"}"#.utf8)) }

        await assertLoginThrows(.invalidCredentials)
    }

    func test_login_on500_mapsToServerError() async {
        StubURLProtocol.responder = { _ in (500, Data()) }

        await assertLoginThrows(.server)
    }

    /// A 200 whose body does not match the expected keys must surface as a
    /// coarse server error, not crash or decode into garbage.
    func test_login_onUndecodableSuccessBody_mapsToServerError() async {
        StubURLProtocol.responder = { _ in (200, Data(#"{"tokenz":"t"}"#.utf8)) }

        await assertLoginThrows(.server)
    }

    // MARK: - Helpers

    private func makeAuthService() -> AuthService {
        AuthService(
            apiClient: APIClient(session: URLSession(configuration: .stubbed))
        )
    }

    private func assertLoginThrows(
        _ expected: AuthError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await makeAuthService().login(username: "u", password: "p")
            XCTFail("expected login to throw \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? AuthError, expected, file: file, line: line)
        }
    }
}

// `StubURLProtocol`, `URLSessionConfiguration.stubbed`, `URLRequest.bodyData`
// and `UncheckedBox` now live in `Support/StubURLProtocol.swift`, shared with
// `HomeServiceTests`.
