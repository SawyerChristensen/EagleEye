//
//  StubURLProtocol.swift
//  EagleEyeTests
//
//  A `URLProtocol` that answers requests from an in-test closure instead of the
//  network, so a whole service graph (`CongressService`, `CensusGeocoder`, and
//  the delegation-enrichment services) can be driven end-to-end from fixtures.
//
//  Install it by handing `StubURLProtocol.makeSession()` to every service's
//  injectable `session`, set `StubURLProtocol.handler` just before the call
//  under test, and clear it in a `defer`. Suites that use it must be
//  `.serialized` — `handler` is process-wide.
//

import Foundation

final class StubURLProtocol: URLProtocol {
    /// Serves the next request: return `(statusCode, body)`, or `throw` to
    /// simulate a transport failure. `nil` leaves the stub inert so it never
    /// intercepts a session it wasn't installed on.
    static var handler: (@Sendable (URLRequest) throws -> (Int, Data))?

    /// A session whose every request is routed through `handler`.
    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { handler != nil }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        do {
            let (statusCode, body) = try handler(request)
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://stub.invalid")!,
                statusCode: statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
