import XCTest
@testable import AcmeBank

/// Exercises `LiveHomeService.fetchHome` through the real `APIClient.get`
/// path with a `URLProtocol` stub in place of the network (the pattern
/// `AuthServiceTests` established for login), so the seam the unit tests
/// could not reach is covered:
///
/// - the outgoing request really carries `Authorization: Bearer <token>`
///   (a typo in the field name or the scheme would otherwise pass every
///   test in the suite, and the app would 401 against the real backend),
/// - `APIError.unauthorized` → `HomeServiceError.unauthorized`, the one
///   branch with a security-visible consequence (a missed 401 keeps a dead
///   session alive instead of clearing it),
/// - `APIClient.get`'s 2xx/401/default switch, which had no direct coverage.
///
/// The 200 payload is the literal example from
/// `contracts/acme-mock-backend-home-v1.openapi.yaml` — captured, not
/// invented — decoded into the generated `HomeResponse` model.
final class HomeServiceTests: XCTestCase {

    private static let token = "mock-token-cust-1002"

    override func tearDown() {
        StubURLProtocol.responder = nil
        super.tearDown()
    }

    // MARK: - Request shape

    func test_fetchHome_sendsBearerTokenAuthorizationHeader() async throws {
        let authorization = UncheckedBox<String?>(nil)
        StubURLProtocol.responder = { request in
            authorization.value = request.value(forHTTPHeaderField: "Authorization")
            return (200, Data(Self.homeFixtureJSON.utf8))
        }

        _ = try await makeService().fetchHome()

        XCTAssertEqual(authorization.value, "Bearer \(Self.token)")
    }

    func test_fetchHome_issuesAGetAgainstTheHomePath() async throws {
        let method = UncheckedBox<String?>(nil)
        let path = UncheckedBox<String?>(nil)
        StubURLProtocol.responder = { request in
            method.value = request.httpMethod
            path.value = request.url?.path
            return (200, Data(Self.homeFixtureJSON.utf8))
        }

        _ = try await makeService().fetchHome()

        XCTAssertEqual(method.value, "GET")
        XCTAssertEqual(path.value, "/api/home")
    }

    // MARK: - Decoding

    func test_fetchHome_on200_decodesTheContractPayload() async throws {
        StubURLProtocol.responder = { _ in (200, Data(Self.homeFixtureJSON.utf8)) }

        let response = try await makeService().fetchHome()

        XCTAssertEqual(response.customer.customerId, "cust-1002")
        XCTAssertEqual(response.accounts.count, 4)
        XCTAssertEqual(response.accounts.first?.type, .chequing)
        XCTAssertEqual(response.recentTransactions.count, 5)
        XCTAssertEqual(response.recentTransactions.first?.amount, -148.22)
    }

    // MARK: - Status-code mapping

    /// The mapping `HomeViewModel` depends on to clear a dead session — it
    /// silently breaks if `APIClient.get`'s 401 handling changes.
    func test_fetchHome_on401_mapsToUnauthorized() async {
        StubURLProtocol.responder = { _ in (401, Data(#"{"error":"Unauthorized"}"#.utf8)) }

        await assertFetchThrows(.unauthorized)
    }

    func test_fetchHome_on500_mapsToServerError() async {
        StubURLProtocol.responder = { _ in
            (500, Data(#"{"error":"Internal server error."}"#.utf8))
        }

        await assertFetchThrows(.server)
    }

    func test_fetchHome_on404_mapsToServerError() async {
        StubURLProtocol.responder = { _ in (404, Data(#"{"error":"Not found."}"#.utf8)) }

        await assertFetchThrows(.server)
    }

    /// A 200 whose body does not match the contract must surface as a coarse
    /// server error, not crash or decode into garbage.
    func test_fetchHome_onUndecodableSuccessBody_mapsToServerError() async {
        StubURLProtocol.responder = { _ in (200, Data(#"{"customer":{}}"#.utf8)) }

        await assertFetchThrows(.server)
    }

    // MARK: - Helpers

    private func makeService() -> LiveHomeService {
        LiveHomeService(
            apiClient: APIClient(session: URLSession(configuration: .stubbed)),
            token: Self.token
        )
    }

    private func assertFetchThrows(
        _ expected: HomeServiceError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await makeService().fetchHome()
            XCTFail("expected fetchHome to throw \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? HomeServiceError, expected, file: file, line: line)
        }
    }

    /// The `200` example from the published `/api/home` contract.
    private static let homeFixtureJSON = """
    {
      "customer": { "customerId": "cust-1002", "firstName": "Bankuser", "lastName": "One", "phoneNumber": "+1-647-555-0198", "authProvider": "Okta" },
      "accounts": [
        { "accountId": "acct-11", "name": "Everyday Chequing",   "type": "CHEQUING",   "maskedNumber": "3310", "balance": 1542.88,  "availableBalance": 1542.88,  "currencyCode": "USD" },
        { "accountId": "acct-12", "name": "Rainy Day Savings",   "type": "SAVINGS",    "maskedNumber": "7765", "balance": 6120.00,  "availableBalance": 6120.00,  "currencyCode": "USD" },
        { "accountId": "acct-13", "name": "Cashback Mastercard", "type": "CREDIT",     "maskedNumber": "4490", "balance": -243.10,  "availableBalance": 4756.90,  "currencyCode": "USD" },
        { "accountId": "acct-14", "name": "TFSA Investment",     "type": "INVESTMENT", "maskedNumber": "8821", "balance": 23410.55, "availableBalance": 23410.55, "currencyCode": "USD" }
      ],
      "recentTransactions": [
        { "transactionId": "txn-105", "description": "Toronto Hydro",       "amount": -148.22, "postedDate": "2024-05-20" },
        { "transactionId": "txn-104", "description": "Payroll - Acme Corp", "amount": 2750.00, "postedDate": "2024-05-17" },
        { "transactionId": "txn-103", "description": "Loblaws",             "amount": -86.43,  "postedDate": "2024-05-15" },
        { "transactionId": "txn-102", "description": "Tim Hortons",         "amount": -4.75,   "postedDate": "2024-05-14" },
        { "transactionId": "txn-101", "description": "Transfer to Savings", "amount": -500.00, "postedDate": "2024-05-10" }
      ]
    }
    """
}
