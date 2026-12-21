import Foundation
import XCTest

/// Mocks every LRCLIB call. Tests queue canned responses by path; any request with no queued
/// response fails the test and gets a network error, so no real network is ever used.
final class StubURLProtocol: URLProtocol {
    enum Reply {
        case http(status: Int, body: Data, headers: [String: String] = [:])
        case failure(URLError.Code)
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var queued: [String: [Reply]] = [:]
    nonisolated(unsafe) private static var log: [URLRequest] = []

    static func reset() {
        lock.withLock {
            queued = [:]
            log = []
        }
    }

    /// Queue a reply for a path such as `/api/get`. Replies for one path are used in order.
    static func enqueue(_ path: String, _ reply: Reply) {
        lock.withLock { queued[path, default: []].append(reply) }
    }

    static func enqueue(_ path: String, status: Int, fixture: String? = nil, json: String? = nil,
                        headers: [String: String] = [:]) {
        let body = fixture.map(lrclibFixture) ?? Data((json ?? "").utf8)
        enqueue(path, .http(status: status, body: body, headers: headers))
    }

    static var requests: [URLRequest] { lock.withLock { log } }

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let path = request.url?.path ?? ""
        let reply: Reply? = Self.lock.withLock {
            Self.log.append(request)
            guard var list = Self.queued[path], !list.isEmpty else { return nil }
            let first = list.removeFirst()
            Self.queued[path] = list
            return first
        }
        switch reply {
        case nil:
            XCTFail("Unexpected network request: \(request.url?.absoluteString ?? "?")")
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .http(let status, let body, let headers):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

func lrclibFixture(_ name: String) -> Data {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/lrclib/\(name).json")
    return (try? Data(contentsOf: url)) ?? Data()
}
