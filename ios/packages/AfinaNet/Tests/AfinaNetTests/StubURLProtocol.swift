//
//  StubURLProtocol.swift
//  AfinaNetTests
//
//  Intercepts `URLSession` traffic so the services can be exercised end to end
//  without the API service and Keycloak running.
//

import CommonNetworking
import Foundation

final class StubURLProtocol: URLProtocol {
    struct Stub {
        var statusCode: Int = 200
        var body: Data = Data()
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handlers: [(URLRequest) -> Stub] = []
    nonisolated(unsafe) private static var recordedRequests: [URLRequest] = []

    static func reset() {
        lock.lock()
        handlers = []
        recordedRequests = []
        lock.unlock()
    }

    static func register(_ handler: @escaping (URLRequest) -> Stub) {
        lock.lock()
        handlers.append(handler)
        lock.unlock()
    }

    static func register(
        statusCode: Int = 200,
        body: Data
    ) {
        register { _ in Stub(statusCode: statusCode, body: body) }
    }

    static func register(json: String, statusCode: Int = 200) {
        register(statusCode: statusCode, body: Data(json.utf8))
    }

    static var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    // MARK: URLProtocol

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let request = request
        Self.lock.lock()
        Self.recordedRequests.append(request)
        let handlers = Self.handlers
        Self.lock.unlock()

        // the very first handler answers, so a single test can stub several calls in order
        guard let handler = handlers.first else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        let stub = handler(request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.com")!,
            statusCode: stub.statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// the request body of a `URLSession` request is moved into a stream
    static func body(of request: URLRequest) -> String? {
        if let body = request.httpBody {
            return String(data: body, encoding: .utf8)
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let size = 4096
        var buffer = [UInt8](repeating: 0, count: size)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: size)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - session manager

/// Bridges the stubbed `URLProtocol` into the package transport.
final class StubNetworkSessionManager: NetworkSessionManager {
    func request(
        _ request: URLRequest,
        progress: ProgressHandler?,
        completion: @escaping NetworkSessionManager.CompletionHandler
    ) -> NetworkCancellable {
        let task = StubURLProtocol.makeSession().dataTask(with: request) { data, response, error in
            completion(data, response, error)
        }
        task.resume()
        return task
    }
}
