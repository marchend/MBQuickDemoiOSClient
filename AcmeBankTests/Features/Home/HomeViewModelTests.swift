import XCTest
@testable import AcmeBank

/// Covers `HomeViewModel`'s fetch state machine and every formatting helper
/// (currency sign, date, initials). The fixture JSON below is the exact
/// sample payload pinned in the MBQUIC-4 ticket / the
/// `acme-mock-backend-home-v1` contract \u2014 captured, not invented \u2014 so
/// decoding assertions reflect the real wire shape, including the live
/// enum spellings (`CHEQUING`/`SAVINGS`/`CREDIT`/`INVESTMENT`).
@MainActor
final class HomeViewModelTests: XCTestCase {

    // MARK: - Decoding

    func test_decodesFourAccountsAndFiveTransactions() throws {
        let fixture = try Self.makeFixtureResponse()

        XCTAssertEqual(fixture.accounts.count, 4)
        XCTAssertEqual(fixture.recentTransactions.count, 5)
    }

    func test_load_success_publishesLoadedStateWithTheDecodedResponse() async throws {
        let fixture = try Self.makeFixtureResponse()
        let service = MockHomeService(result: .success(fixture))
        let sessionStore = SessionStore(session: Self.makeSession())
        let viewModel = HomeViewModel(homeService: service, sessionStore: sessionStore)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .loaded(fixture))
        XCTAssertEqual(service.callCount, 1)
    }

    // MARK: - Formatting

    func test_formatsNegativeCreditBalanceAsMinusSign() {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(viewModel.formattedBalance(-243.10), "\u{2212}$243.10")
    }

    func test_formatsCreditAvailableBalanceLine() {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(viewModel.formattedAvailable(4756.90), "$4,756.90 available")
    }

    func test_formatsTransactionDate() throws {
        let viewModel = Self.makeViewModel()
        let fixture = try Self.makeFixtureResponse()
        let transaction = try XCTUnwrap(
            fixture.recentTransactions.first { $0.transactionId == "txn-105" }
        )

        XCTAssertEqual(viewModel.formattedDate(transaction.postedDate), "May 20, 2024")
    }

    func test_formatsPositiveTransactionAmountWithPlusSign() {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(viewModel.formattedTransactionAmount(2750.00), "+$2,750.00")
    }

    func test_formatsNegativeTransactionAmountWithMinusSign() {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(viewModel.formattedTransactionAmount(-148.22), "\u{2212}$148.22")
    }

    func test_initialsFromFirstAndLastName() {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(viewModel.initials(firstName: "Bankuser", lastName: "One"), "BO")
    }

    func test_accountTypeLabel_mapsEachKnownType() {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(viewModel.accountTypeLabel(.chequing), "Chequing")
        XCTAssertEqual(viewModel.accountTypeLabel(.savings), "Savings")
        XCTAssertEqual(viewModel.accountTypeLabel(.credit), "Credit Card")
        XCTAssertEqual(viewModel.accountTypeLabel(.investment), "Investment")
    }

    // MARK: - Formatting consumed by `HomeView`

    func test_accountSubtitle_combinesTypeLabelAndMaskedNumber() throws {
        let viewModel = Self.makeViewModel()
        let account = try Self.fixtureAccount(id: "acct-11")

        XCTAssertEqual(
            viewModel.accountSubtitle(for: account),
            "Chequing \u{00B7} \u{2022}\u{2022}\u{2022}\u{2022} 3310"
        )
    }

    /// Only a credit card shows the available-balance line; every other
    /// account type shows its currency code, as in the mockup.
    func test_balanceFootnote_showsAvailableForCreditAndCurrencyOtherwise() throws {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(
            viewModel.balanceFootnote(for: try Self.fixtureAccount(id: "acct-13")),
            "$4,756.90 available"
        )
        XCTAssertEqual(
            viewModel.balanceFootnote(for: try Self.fixtureAccount(id: "acct-11")),
            "USD"
        )
    }

    func test_fullNameAndAuthenticationSummary() throws {
        let viewModel = Self.makeViewModel()
        let customer = try Self.makeFixtureResponse().customer

        XCTAssertEqual(viewModel.fullName(for: customer), "Bankuser One")
        XCTAssertEqual(
            viewModel.authenticationSummary(for: customer),
            "Authenticated via Okta \u{00B7} Customer cust-1002"
        )
    }

    func test_transactionInitial_isTheUppercasedFirstLetter() {
        let viewModel = Self.makeViewModel()

        XCTAssertEqual(viewModel.transactionInitial("Toronto Hydro"), "T")
        XCTAssertEqual(viewModel.transactionInitial(""), "")
    }

    // MARK: - 401 handling

    func test_unauthorizedResponseClearsSession() async {
        let service = MockHomeService(result: .failure(HomeServiceError.unauthorized))
        let sessionStore = SessionStore(session: Self.makeSession())
        let viewModel = HomeViewModel(homeService: service, sessionStore: sessionStore)

        await viewModel.load()

        XCTAssertNil(sessionStore.session, "a 401 must clear the session")
    }

    /// `HomeView` renders `state` directly, so a 401 must leave a terminal
    /// state behind rather than an indefinite `.loading` spinner.
    func test_unauthorizedResponseEndsInATerminalState() async {
        let service = MockHomeService(result: .failure(HomeServiceError.unauthorized))
        let sessionStore = SessionStore(session: Self.makeSession())
        let viewModel = HomeViewModel(homeService: service, sessionStore: sessionStore)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .error(HomeViewModel.expiredSessionMessage))
    }

    // MARK: - Error + Retry

    func test_errorThenRetryReloadsSuccessfully() async throws {
        let fixture = try Self.makeFixtureResponse()
        let service = MockHomeService(result: .failure(HomeServiceError.server))
        let sessionStore = SessionStore(session: Self.makeSession())
        let viewModel = HomeViewModel(homeService: service, sessionStore: sessionStore)

        await viewModel.load()
        XCTAssertEqual(viewModel.state, .error("Unable to load your accounts."))

        service.result = .success(fixture)
        await viewModel.retry()

        XCTAssertEqual(viewModel.state, .loaded(fixture))
        XCTAssertEqual(service.callCount, 2)
    }

    // MARK: - Helpers

    private static func makeViewModel() -> HomeViewModel {
        HomeViewModel(
            homeService: MockHomeService(),
            sessionStore: SessionStore(session: makeSession())
        )
    }

    private static func makeSession() -> Session {
        Session(token: "mock-token-cust-1002", customerId: "cust-1002", firstName: "Bankuser")
    }

    /// Decodes the ticket's captured sample `/api/home` 200 response using
    /// the same decoder `APIClient`/`HomeService` use in production
    /// (`JSONDecoder.mockBackend`), so this fixture exercises the real
    /// `yyyy-MM-dd` date-decoding strategy rather than inventing its own.
    private static func makeFixtureResponse() throws -> HomeResponse {
        try JSONDecoder.mockBackend.decode(HomeResponse.self, from: Data(fixtureJSON.utf8))
    }

    private static func fixtureAccount(
        id: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> Account {
        try XCTUnwrap(
            makeFixtureResponse().accounts.first { $0.accountId == id },
            "fixture has no account \(id)",
            file: file,
            line: line
        )
    }

    private static let fixtureJSON = """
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
