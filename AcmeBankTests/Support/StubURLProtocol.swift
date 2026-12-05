import Foundation

/// Answers every request from a canned `(statusCode, body)` pair so the
/// networking stack can be exercised without a server.
///
/// Shared by `AuthServiceTests` and `HomeServiceTests`: both drive their
/// service through the real `APIClient` path (nothing else is faked), which
/// is what makes the status-code mapping and the outgoing request's shape
/// testable at all.
///
/// Install it with `URLSessionConfiguration.stubbed`, set `responder` in the
/// test, and clear it in `tearDown`.
final class StubURLProtocol: URLProtocol {
    /// Called for each request; returns the `(statusCode, body)` to answer
    /// with. Inspect the `URLRequest` here to assert on headers/body.
    static var responder: ((URLRequest) -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard
            let responder = StubURLProtocol.responder,
            let url = request.url
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        let (statusCode, body) = responder(request)
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension URLSessionConfiguration {
    /// An ephemeral configuration whose only protocol is `StubURLProtocol`,
    /// so no request can escape to a real network.
    static var stubbed: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return configuration
    }
}

extension URLRequest {
    /// `URLProtocol` strips `httpBody` for stream-backed requests, so fall
    /// back to draining `httpBodyStream`.
    var bodyData: Data? {
        if let httpBody {
            return httpBody
        }
        guard let stream = httpBodyStream else { return nil }

        stream.open()
        defer { stream.close() }

        var data = Data()
        let bufferSize = 1024
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

/// Mutable capture box for values written from a stub's closure.
final class UncheckedBox<Value> {
    var value: Value

    init(_ value: Value) {
        self.value = value
    }
}
