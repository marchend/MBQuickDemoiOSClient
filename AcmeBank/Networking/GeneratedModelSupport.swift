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
// as a small, generic shim living outside the generated tree. It exists
// solely so the generated files build: nothing in the app calls
// `encodeToJSON()`. `AuthService.login` DOES encode a generated type
// (`LoginRequest`) as an outgoing body, but `APIClient.post` does that
// through `JSONEncoder().encode(body)` -- i.e. via `Encodable`, not through
// the default implementation below -- so behaviour is identical whether this
// shim or the generator's own runtime file is in play.
//
// TEMPORARY, and not ours to keep: the real fix is for the codegen pipeline
// to export the openapi-generator Swift5 runtime support file
// (`JSONEncodableEncoding.swift` / `Extensions.swift`) alongside `Models/`
// in the contract bundle. When it does, DELETE this file in the same change
// -- a second declaration of `JSONEncodable` in the module (from that
// runtime file, or from a second contract bundle that ships its own) is a
// duplicate-declaration build break. Owner: whoever next regenerates the
// `acme-mock-backend-home-v1` bundle.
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
