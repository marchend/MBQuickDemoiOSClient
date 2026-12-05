import Foundation
import SwiftUI

/// Drives `HomeView`. Owns the `/api/home` fetch state machine and
/// every formatting decision (currency sign, date string, initials,
/// account-type label, tile colour) so the view can stay a thin, purely
/// declarative projection of `state` \u2014 none of this logic lives in SwiftUI
/// view code.
@MainActor
final class HomeViewModel: ObservableObject {
    /// The `/api/home` request lifecycle. `HomeResponse` is the generated
    /// contract type from `Generated/acme-mock-backend-home-v1` \u2014 decoded
    /// straight off the wire, with no hand-written DTO in between.
    enum State: Equatable {
        case loading
        case loaded(HomeResponse)
        case error(String)
    }

    @Published private(set) var state: State = .loading

    private let homeService: HomeServiceProtocol
    private let sessionStore: SessionStore

    init(homeService: HomeServiceProtocol, sessionStore: SessionStore) {
        self.homeService = homeService
        self.sessionStore = sessionStore
    }

    /// Triggers the initial fetch. Intended for `HomeView`'s `.task`.
    func load() async {
        state = .loading
        await fetch()
    }

    /// Re-issues the fetch after an error, without resetting to `.loading`
    /// first \u2014 the Retry button stays visible (alongside the error message)
    /// until the new attempt resolves, matching how `LoginViewModel` keeps
    /// its form interactive while a request is in flight.
    func retry() async {
        await fetch()
    }

    private func fetch() async {
        do {
            let response = try await homeService.fetchHome()
            state = .loaded(response)
        } catch HomeServiceError.unauthorized {
            // The session is no longer valid server-side. Clearing it here
            // is the only navigation this view model performs: `RootView`'s
            // existing session-driven routing (established by the Login
            // Screen story) falls back to `LoginView` on its own once
            // `sessionStore.session` becomes nil.
            //
            // A terminal state is still published first: `HomeView` observes
            // `state`, and leaving it on `.loading` would show a spinner for
            // the frame between the 401 and `RootView` swapping in the login
            // screen (and forever, if routing ever stops being automatic).
            state = .error(Self.expiredSessionMessage)
            sessionStore.signOut()
        } catch {
            state = .error("Unable to load your accounts.")
        }
    }

    // MARK: - Messages

    /// Shown (briefly) when the server rejects the session token. The sign-out
    /// that accompanies it is what actually returns the user to `LoginView`.
    static let expiredSessionMessage = "Your session has expired. Please sign in again."

    // MARK: - Formatting

    private static let currencyFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "en_US")
        return formatter
    }()

    /// Wire dates (`Transaction.postedDate`) decode as `Date` via
    /// `JSONDecoder.mockBackend`'s `yyyy-MM-dd` formatted strategy; this is
    /// the matching DISPLAY formatter (`MMM d, yyyy`). Both use UTC and
    /// `en_US_POSIX` so a date like `"2024-05-20"` always reads back as
    /// "May 20, 2024", regardless of the device's local time zone.
    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "MMM d, yyyy"
        return formatter
    }()

    private static func currencyMagnitude(_ amount: Double) -> String {
        Self.currencyFormatter.string(from: NSNumber(value: abs(amount))) ?? "\(abs(amount))"
    }

    /// An account balance, bold currency with no leading sign for positive
    /// amounts and `\u{2212}` (NOT a hyphen-minus) for negative amounts, e.g.
    /// `$1,542.88` or `\u{2212}$243.10`.
    func formattedBalance(_ amount: Double) -> String {
        let sign = amount < 0 ? "\u{2212}" : ""
        return sign + Self.currencyMagnitude(amount)
    }

    /// The grey line under a `CREDIT` account's balance, e.g.
    /// `$4,756.90 available`.
    func formattedAvailable(_ amount: Double) -> String {
        "\(Self.currencyMagnitude(amount)) available"
    }

    /// A transaction amount, bold currency, always sign-prefixed: `+` for
    /// positive amounts, `\u{2212}` for negative \u2014 unlike account balances,
    /// which never show a leading `+`.
    func formattedTransactionAmount(_ amount: Double) -> String {
        let sign = amount < 0 ? "\u{2212}" : "+"
        return sign + Self.currencyMagnitude(amount)
    }

    /// `Transaction.postedDate` formatted for display, e.g. "May 20, 2024".
    func formattedDate(_ date: Date) -> String {
        Self.displayDateFormatter.string(from: date)
    }

    /// The customer's display name for the signed-in card, e.g.
    /// "Bankuser One".
    func fullName(for customer: Customer) -> String {
        "\(customer.firstName) \(customer.lastName)"
    }

    /// The signed-in card's verification line, e.g.
    /// "Authenticated via Okta · Customer cust-1002".
    func authenticationSummary(for customer: Customer) -> String {
        "Authenticated via \(customer.authProvider) \u{00B7} Customer \(customer.customerId)"
    }

    /// The grey line under an account's name, e.g.
    /// "Chequing · •••• 3310".
    func accountSubtitle(for account: Account) -> String {
        "\(accountTypeLabel(account.type)) \u{00B7} \u{2022}\u{2022}\u{2022}\u{2022} \(account.maskedNumber)"
    }

    /// The small grey line under an account's balance: the available balance
    /// for a credit card (where it differs from the amount owed), and the
    /// currency code for every other account type.
    func balanceFootnote(for account: Account) -> String {
        switch account.type {
        case .credit:
            return formattedAvailable(account.availableBalance)
        case .chequing, .savings, .investment:
            return account.currencyCode
        }
    }

    /// The letter shown in a transaction row's avatar circle, e.g.
    /// "Toronto Hydro" -> "T".
    func transactionInitial(_ description: String) -> String {
        description.first.map { String($0).uppercased() } ?? ""
    }

    /// First letter of `firstName` + first letter of `lastName`, uppercased,
    /// e.g. "Bankuser" + "One" -> "BO".
    func initials(firstName: String, lastName: String) -> String {
        let first = firstName.first.map(String.init) ?? ""
        let last = lastName.first.map(String.init) ?? ""
        return (first + last).uppercased()
    }

    /// Display label for an account type, e.g. `CHEQUING` -> "Chequing",
    /// `CREDIT` -> "Credit Card".
    func accountTypeLabel(_ type: Account.ModelType) -> String {
        switch type {
        case .chequing: return "Chequing"
        case .savings: return "Savings"
        case .credit: return "Credit Card"
        case .investment: return "Investment"
        }
    }

    /// Icon tile colour for an account row, per the mockup's fixed palette.
    func tileColor(for type: Account.ModelType) -> Color {
        switch type {
        case .chequing: return Color(red: 0x16 / 255.0, green: 0x22 / 255.0, blue: 0x3C / 255.0)
        case .savings: return Color(red: 0x1F / 255.0, green: 0x2D / 255.0, blue: 0x4A / 255.0)
        case .credit: return Color(red: 0x3B / 255.0, green: 0x40 / 255.0, blue: 0x4D / 255.0)
        case .investment: return Color(red: 0x2B / 255.0, green: 0x4A / 255.0, blue: 0x57 / 255.0)
        }
    }
}
