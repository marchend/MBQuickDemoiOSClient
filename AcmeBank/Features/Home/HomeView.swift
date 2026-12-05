import SwiftUI

/// The Landing Screen (MBQUIC-4): a white brand bar with a bottom divider,
/// the "Welcome back" header, the signed-in customer card, the accounts
/// list, recent transactions, and a bottom Log out bar.
///
/// Deliberately thin: every string, sign, colour and label comes from
/// `HomeViewModel`, so this file is a purely declarative projection of
/// `viewModel.state` (`.loading` -> centred `ProgressView`, `.error` ->
/// message + `Retry`, `.loaded` -> the screen below).
struct HomeView: View {
    /// Owned rather than observed: `RootView`'s body can be re-evaluated by
    /// unrelated environment changes, and an `@ObservedObject` would be
    /// replaced by a freshly-constructed view model stuck in `.loading`
    /// (`.task` does not re-run for an unchanged view identity). `@StateObject`
    /// keeps the instance that actually performed the fetch.
    @StateObject private var viewModel: HomeViewModel

    @EnvironmentObject private var sessionStore: SessionStore

    init(viewModel: @autoclosure @escaping () -> HomeViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        VStack(spacing: 0) {
            brandBar

            switch viewModel.state {
            case .loading:
                loadingState
            case .loaded(let response):
                content(for: response)
            case .error(let message):
                errorState(message)
            }

            logOutBar
        }
        .background(Color.acmeBackground.ignoresSafeArea())
        .task { await viewModel.load() }
    }

    // MARK: - Brand bar

    private var brandBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HexagonShape()
                    .fill(Color.acmeNavy)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Text("A")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    )

                Text("Acme Bank")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.acmeNavy)

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()
        }
        .background(Color.white)
    }

    // MARK: - Fetch states

    private var loadingState: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(Color.acmeNavy)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 20) {
            Text(message)
                .font(.system(size: 16))
                .foregroundStyle(Color.acmeNavy)
                .multilineTextAlignment(.center)

            Button {
                Task { await viewModel.retry() }
            } label: {
                Text("Retry")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 36)
                    .padding(.vertical, 14)
                    .background(Color.acmeNavy)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Loaded content

    private func content(for response: HomeResponse) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                welcomeHeader(response.customer)

                signedInCard(response.customer)

                sectionHeader("Accounts")
                accountsCard(response.accounts)

                sectionHeader("Recent Transactions")
                transactionsCard(response.recentTransactions)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    private func welcomeHeader(_ customer: Customer) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Welcome back,")
                .font(.system(size: 15))
                .foregroundStyle(Color.acmeMutedText)

            Text(customer.firstName)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Color.acmeNavy)
        }
        .padding(.top, 20)
        .padding(.bottom, 20)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(Color.acmeNavy)
            .padding(.top, 26)
            .padding(.bottom, 12)
    }

    // MARK: - Signed-in card

    private func signedInCard(_ customer: Customer) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("SIGNED IN")
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(Color.white.opacity(0.55))

            HStack(spacing: 14) {
                Circle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Text(
                            viewModel.initials(
                                firstName: customer.firstName,
                                lastName: customer.lastName
                            )
                        )
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.fullName(for: customer))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)

                    Text(customer.phoneNumber)
                        .font(.system(size: 15))
                        .foregroundStyle(Color.white.opacity(0.6))
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.acmeVerified)

                Text(viewModel.authenticationSummary(for: customer))
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white.opacity(0.85))

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.acmeNavy)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - Accounts

    private func accountsCard(_ accounts: [Account]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(accounts.enumerated()), id: \.element.accountId) { index, account in
                if index > 0 {
                    Divider()
                }
                accountRow(account)
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func accountRow(_ account: Account) -> some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12)
                .fill(viewModel.tileColor(for: account.type))
                .frame(width: 48, height: 48)
                .overlay(
                    Image(systemName: "creditcard")
                        .font(.system(size: 18))
                        .foregroundStyle(.white)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(account.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.acmeNavy)

                Text(viewModel.accountSubtitle(for: account))
                    .font(.system(size: 13))
                    .foregroundStyle(Color.acmeMutedText)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 3) {
                Text(viewModel.formattedBalance(account.balance))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.acmeNavy)

                Text(viewModel.balanceFootnote(for: account))
                    .font(.system(size: 13))
                    .foregroundStyle(Color.acmeMutedText)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: - Recent transactions

    private func transactionsCard(_ transactions: [Transaction]) -> some View {
        VStack(spacing: 0) {
            ForEach(
                Array(transactions.enumerated()),
                id: \.element.transactionId
            ) { index, transaction in
                if index > 0 {
                    Divider()
                }
                transactionRow(transaction)
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func transactionRow(_ transaction: Transaction) -> some View {
        HStack(spacing: 14) {
            Circle()
                .fill(Color.acmeBackground)
                .frame(width: 44, height: 44)
                .overlay(
                    Text(viewModel.transactionInitial(transaction.description))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.acmeMutedText)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(transaction.description)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.acmeNavy)

                Text(viewModel.formattedDate(transaction.postedDate))
                    .font(.system(size: 13))
                    .foregroundStyle(Color.acmeMutedText)
            }

            Spacer(minLength: 12)

            Text(viewModel.formattedTransactionAmount(transaction.amount))
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.acmeNavy)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: - Log out

    private var logOutBar: some View {
        VStack(spacing: 0) {
            Divider()

            Button {
                sessionStore.signOut()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 20))

                    Text("Log out")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(Color.acmeNavy)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
        .background(Color.white)
    }
}

#Preview {
    HomeView(
        viewModel: HomeViewModel(
            homeService: LiveHomeService(token: "preview-token"),
            sessionStore: SessionStore()
        )
    )
    .environmentObject(SessionStore())
}
