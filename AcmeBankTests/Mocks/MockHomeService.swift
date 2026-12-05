import Foundation
@testable import AcmeBank

/// Configurable `HomeServiceProtocol` test double. Returns (or throws) a
/// canned `Result` and records how many times it was called, mirroring
/// `MockAuthService`'s shape.
final class MockHomeService: HomeServiceProtocol {
    var result: Result<HomeResponse, Error>

    private(set) var callCount = 0

    init(result: Result<HomeResponse, Error> = .failure(HomeServiceError.server)) {
        self.result = result
    }

    func fetchHome() async throws -> HomeResponse {
        callCount += 1
        return try result.get()
    }
}
