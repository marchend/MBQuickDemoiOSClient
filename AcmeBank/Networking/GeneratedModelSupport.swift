import Foundation

// MARK: - `JSONEncodable` runtime shim
//
// The generated contract types under
// `Generated/acme-mock-backend-home-v1/OpenAPIClient/Classes/OpenAPIs/Models/`
// (`HomeResponse`, `Customer`, `Account`, `Transaction`, plus the login
// payload types bundled in the same contract) each declare conformance to
// `JSONEncodable`:
//
//     public struct Account: Codable, JSONEncodable, Hashable { ... }
//
// but none of them implement `encodeToJSON()` themselves, and the committed
// contract bundle only exports `Models/*.swift` (see
// `Generated/acme-mock-backend-home-v1/.contractgen.json`) \u2014 it does not
// include the openapi-generator Swift5 client's runtime support file that
// normally defines this protocol. Without it, the generated models do not
// compile.
//
// `Generated/` is agent-immutable, so the protocol is supplied here instead,
// as a small, generic shim living outside the generated tree. This app only
// ever DECODES these contract types (it never re-encodes them as outgoing
// request bodies), so the default implementation below is never exercised
// by production code \u2014 it exists solely so the generated files build.
public protocol JSONEncodable {
    func encodeToJSON() -> Any
}

public extension JSONEncodable where Self: Encodable {
    func encodeToJSON() -> Any {
        guard
            let data = try? JSONEncoder().encode(self),
            let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else {
            return NSNull()
        }
        return json
    }
}
