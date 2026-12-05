# MBQuickDemoiOSClient

Acme Bank's iOS client — a SwiftUI app built with [XcodeGen](https://github.com/yonaskolb/XcodeGen).

## Getting started

1. Install XcodeGen (`brew install xcodegen`) if you don't have it.
2. Generate the Xcode project: `xcodegen generate`.
3. Open `AcmeBank.xcodeproj` and run the `AcmeBank` scheme on a simulator.

The app talks to the [Mock Backend](../acme-mock-backend) over plain HTTP.
Start it locally (default `http://localhost:3000`) before signing in —
demo credentials: `bankuser.one@acmebank.com` / `Password123`.

## Configuration

- `API_BASE_URL` — the Mock Backend's base URL. Read at runtime from the
  app's `Info.plist` (never hardcoded in Swift). Supplied via
  `Config/Base.xcconfig`, which defaults to `http://localhost:3000` — this
  is not a secret, so it's committed as-is and there's no local/gitignored
  override needed. Point it at a different host by editing that file (or
  overriding the `API_BASE_URL` build setting) if your Mock Backend runs
  elsewhere.

## Project layout

- `AcmeBank/App` — `@main` entry point, root view, in-memory session store.
- `AcmeBank/Networking` — `APIClient` (URLSession/async-await), `AuthService`,
  and `HomeService` (`GET /api/home`).
- `AcmeBank/DesignSystem` — shared colours and vector shapes (hexagon logo,
  Okta mark) — navy/white/grey, plus the single green accent on the Landing
  Screen's "Authenticated via Okta" badge; no image assets.
- `AcmeBank/Features/Login` — the login screen (`LoginView` + `LoginViewModel`).
- `AcmeBank/Features/Home` — the Landing Screen (`HomeView` +
  `HomeViewModel`): brand bar, welcome header, signed-in customer card,
  accounts, recent transactions, and the Log out bar, driven by the view
  model's fetch state machine (`.loading` → centred `ProgressView`,
  `.error` → message + `Retry`). `RootView` shows it to any signed-in user.
- `Generated/acme-mock-backend-home-v1` — openapi-generator models for the
  `/api/home` contract (`HomeResponse`, `Customer`, `Account`, `Transaction`).
  Decoded directly off the wire — never hand-rolled — via
  `JSONDecoder.mockBackend` (`AcmeBank/Networking/APIClient.swift`), which
  parses `postedDate`'s bare `yyyy-MM-dd` wire format into the generated
  `Transaction.postedDate: Date` field.
- `AcmeBankTests` — XCTest unit tests (no XCUITest yet):
  `LoginViewModelTests` (error mapping, loading state, re-entrancy guard,
  session hand-off) against a stubbed `AuthServiceProtocol`;
  `AuthServiceTests` and `HomeServiceTests` (outgoing request shape —
  including `/api/home`'s `Authorization: Bearer` header — plus 401/404/500
  mapping and payload decode through the real `APIClient` path, with the
  shared `Support/StubURLProtocol` in place of the network);
  `SessionStoreTests`; `HomeViewModelTests` (decode + formatting + 401 +
  retry) against a stubbed `HomeServiceProtocol`.

Real Okta/OIDC auth and Keychain-backed session persistence remain out of
scope. The Landing Screen (data layer + SwiftUI screen) ships here, so a
successful login lands straight on `HomeView`; the signed-in placeholder it
replaced is gone.

## Troubleshooting

**Symptom:** Xcode fails to build with an error like `Build input file
cannot be found: .../AcmeBank/App/SignedInPlaceholderView.swift` (or a
similar phantom-file reference) after pulling new commits, even though no
such file exists in the repo.

**Cause:** `AcmeBank.xcodeproj` is generated locally by XcodeGen from
`project.yml` and is gitignored (not checked into source control). A
locally cached `.xcodeproj` (or stale DerivedData) can still reference
files from a previous checkout state — e.g. an early placeholder view that
was later renamed or removed — that no longer exist on disk.

**Fix:**

1. Close Xcode.
2. Delete the local project: `rm -rf AcmeBank.xcodeproj`.
3. Delete DerivedData for the project:
   `rm -rf ~/Library/Developer/Xcode/DerivedData/AcmeBank-*`.
4. Re-run `xcodegen generate` to regenerate the project from `project.yml`.
5. Reopen `AcmeBank.xcodeproj` and rebuild.
