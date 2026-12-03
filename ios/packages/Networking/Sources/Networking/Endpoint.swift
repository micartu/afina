//
//  Endpoint.swift
//  App
//
//  Created by Oleh Kudinov on 01.10.18.
//

@_exported import CommonNetworking
import Foundation

public enum HTTPMethodType: String {
    case get = "GET"
    case head = "HEAD"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

public enum BodyEncoding {
    case jsonSerializationData
    case stringEncodingAscii
    case xform
    case form(boundary: String)
    case utf8String
}

public class Endpoint<R>: ResponseRequestable {
    public typealias Response = R

    public let path: String
    public let isFullPath: Bool
    public let method: HTTPMethodType
    public let headerParameters: [String: String]
    public let queryParametersEncodable: Encodable?
    public let queryParameters: [String: Any]
    public let bodyParametersEncodable: Encodable?
    public let bodyParameters: [String: Any]
    public let rawBodyString: String?
    public let bodyEncoding: BodyEncoding
    public let responseDecoder: ResponseDecoder
    public var interceptChain: [((URLRequest) -> URLRequest?)] = []
    /// Caps how many times this particular request may refresh/recreate its
    /// token before it is failed. `nil` keeps the previous unbounded behaviour.
    public let maxRefreshRetries: Int?
    /// Reports how much of the request body has been sent, as a fraction from
    /// `0` to `1`. Called on the main thread. Mainly useful for large uploads
    /// (video, files) where the request body is the bulk of the work.
    public let progressHandler: ((Double) -> Void)?
    public let timeoutInterval: TimeInterval?

    public init(
        path: String,
        isFullPath: Bool = false,
        method: HTTPMethodType,
        headerParameters: [String: String] = Defaults.headers,
        queryParametersEncodable: Encodable? = nil,
        queryParameters: [String: Any] = [:],
        bodyParametersEncodable: Encodable? = nil,
        bodyParameters: [String: Any] = [:],
        rawBodyString: String? = nil,
        bodyEncoding: BodyEncoding = .jsonSerializationData,
        interceptRequest: ((URLRequest) -> URLRequest?)? = nil,
        maxRefreshRetries: Int? = nil,
        progressHandler: ((Double) -> Void)? = nil,
        responseDecoder: ResponseDecoder = JSONResponseDecoder(),
        timeoutInterval: TimeInterval? = nil
    ) {
        self.path = path
        self.isFullPath = isFullPath
        self.method = method
        self.headerParameters = headerParameters
        self.queryParametersEncodable = queryParametersEncodable
        self.queryParameters = queryParameters
        self.bodyParametersEncodable = bodyParametersEncodable
        self.bodyParameters = bodyParameters
        self.rawBodyString = rawBodyString
        self.bodyEncoding = bodyEncoding
        if let interceptRequest {
            self.interceptChain.append(interceptRequest)
        }
        self.maxRefreshRetries = maxRefreshRetries
        self.progressHandler = progressHandler
        self.responseDecoder = responseDecoder
        self.timeoutInterval = timeoutInterval
    }
}

public protocol Requestable {
    var path: String { get }
    var isFullPath: Bool { get }
    var method: HTTPMethodType { get }
    var headerParameters: [String: String] { get }
    var queryParametersEncodable: Encodable? { get }
    var queryParameters: [String: Any] { get }
    var bodyParametersEncodable: Encodable? { get }
    var bodyParameters: [String: Any] { get }
    var rawBodyString: String? { get }
    var bodyEncoding: BodyEncoding { get }
    var interceptChain: [((URLRequest) -> URLRequest?)] { get set }

    /// Optional per-request cap on token refresh/recreate attempts. When set,
    /// the auth layer stops retrying once it is reached and reports the failure
    /// instead of looping forever (e.g. a token that can never authorize the
    /// request). `nil` means no per-request limit.
    var maxRefreshRetries: Int? { get }

    /// Reports how much of the request body has been sent, as a fraction from
    /// `0` to `1`. Called on the main thread. `nil` means progress is not
    /// observed for this request.
    var progressHandler: ((Double) -> Void)? { get }

    var timeoutInterval: TimeInterval? { get }
    func urlRequest(with networkConfig: NetworkConfigurable) throws -> URLRequest
}

public protocol ResponseRequestable: Requestable {
    associatedtype Response

    var responseDecoder: ResponseDecoder { get }
}

enum RequestGenerationError: Error {
    case components
}

extension Requestable {
    /// By default a request has no per-request refresh limit.
    public var maxRefreshRetries: Int? { nil }

    /// By default a request reports no upload progress.
    public var progressHandler: ((Double) -> Void)? { nil }

    func url(with config: NetworkConfigurable) throws -> URL {
        let baseURL = config.baseURL.absoluteString.last != "/" ?
            config.baseURL.absoluteString + "/" : config.baseURL.absoluteString
        let endpoint = isFullPath ? path : baseURL.appending(path)

        let needQuery = !queryParameters.isEmpty

        var endpointComponents: URLComponents? {
            guard needQuery else {
                return URLComponents(string: endpoint)
            }

            guard let link = endpoint
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed), let url = URL(string: link)
            else {
                return nil
            }

            return URLComponents(url: url, resolvingAgainstBaseURL: true)
        }

        guard var urlComponents = endpointComponents else {
            throw RequestGenerationError.components
        }

        var urlQueryItems = urlComponents.queryItems ?? []

        let queryParameters = try queryParametersEncodable?.toDictionary() ?? self.queryParameters

        for queryParameter in queryParameters {
            urlQueryItems.append(URLQueryItem(name: queryParameter.key, value: "\(queryParameter.value)"))
        }
        for queryParameter in config.queryParameters {
            urlQueryItems.append(URLQueryItem(name: queryParameter.key, value: queryParameter.value))
        }
        urlComponents.queryItems = !urlQueryItems.isEmpty ? urlQueryItems : nil
        guard let url = urlComponents.url else {
            throw RequestGenerationError.components
        }
        return url
    }

    public func urlRequest(with config: NetworkConfigurable) throws -> URLRequest {
        let url = try self.url(with: config)
        var urlRequest = URLRequest(url: url)
        var allHeaders = config.headers
        func updateHeadersWith(_ hdr: [String: String]) {
            hdr.forEach { allHeaders.updateValue($1, forKey: $0) }
        }
        if let hdr = config.additionalHeaders {
            updateHeadersWith(hdr)
        }
        updateHeadersWith(headerParameters)

        let bodyParameters = try bodyParametersEncodable?.toDictionary() ?? self.bodyParameters
        let encodedBody = !bodyParameters.isEmpty
            ? encodeBody(bodyParameters: bodyParameters, bodyEncoding: bodyEncoding)
            : nil

        let finalBody = mergeBody(encodedBody: encodedBody, rawBodyString: rawBodyString)
        urlRequest.httpBody = finalBody

        urlRequest.httpMethod = method.rawValue
        urlRequest.allHTTPHeaderFields = allHeaders
        if let timeoutInterval {
            // The per-request timeout overrides the session's default
            // (`DefaultNetworkSessionManager` hardcodes 30s); large uploads need it.
            urlRequest.timeoutInterval = timeoutInterval
        }

        var finalRequest: URLRequest = urlRequest
        for interceptor in interceptChain {
            if let new = interceptor(finalRequest) {
                finalRequest = new
            }
        }

        return finalRequest
    }

    private func mergeBody(encodedBody: Data?, rawBodyString: String?) -> Data? {
        let rawData = rawBodyString?.data(using: .utf8)

        switch (encodedBody, rawData) {
        case (nil, nil):
            return nil

        case let (.some(body), nil):
            return body

        case let (nil, .some(raw)):
            return raw

        case let (.some(body), .some(raw)):
            var merged = Data()
            merged.append(body)

            if !body.isEmpty, !raw.isEmpty {
                merged.append("&".data(using: .utf8)!)
            }

            merged.append(raw)
            return merged
        }
    }

    private func encodeBody(bodyParameters: [String: Any], bodyEncoding: BodyEncoding) -> Data? {
        switch bodyEncoding {
        case .jsonSerializationData:
            return try? JSONSerialization.data(withJSONObject: bodyParameters)
        case .xform:
            return bodyParameters.xglueParameters.data(using: .utf8)
        case .stringEncodingAscii:
            return bodyParameters.queryString.data(using: String.Encoding.ascii, allowLossyConversion: true)
        case .utf8String:
            return bodyParameters.glueParameters.data(using: .utf8)
        case let .form(boundary):
            return bodyParameters.form(withBoundary: boundary).data(using: .utf8)
        }
    }
}

private extension Dictionary {
    func form(withBoundary boundary: String) -> String {
        map { paramName, param in
            let valueString: String

            // Safely serialize nested collections to JSON strings
            if let dict = param as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: dict),
               let str = String(data: data, encoding: .utf8) {
                valueString = str
            } else if let array = param as? [Any],
                      let data = try? JSONSerialization.data(withJSONObject: array),
                      let str = String(data: data, encoding: .utf8) {
                valueString = str
            } else {
                valueString = "\(param)"
            }

            return "--\(boundary)\r\n" +
            "Content-Disposition: form-data; name=\"\(paramName)\"\r\n" +
            "\r\n" +
            "\(valueString)\r\n"
        }.joined() + "--\(boundary)--\r\n"
    }

    var glueParameters: String {
        map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
    }

    func percentEscapeString(_ string: String) -> String {
        var characterSet = CharacterSet.alphanumerics
        characterSet.insert(charactersIn: "-._* ")
        return string
            .addingPercentEncoding(withAllowedCharacters: characterSet)!
            .replacingOccurrences(of: " ", with: "+")
            .replacingOccurrences(of: " ", with: "+", options: [], range: nil)
    }

    var xglueParameters: String {
        map { "\($0.key)=" + percentEscapeString("\($0.value)") }
            .joined(separator: "&")
    }

    var queryString: String {
        glueParameters
            .addingPercentEncoding(withAllowedCharacters: NSCharacterSet.urlQueryAllowed) ?? ""
    }
}

private extension Encodable {
    func toDictionary() throws -> [String: Any]? {
        let data = try JSONEncoder().encode(self)
        let josnData = try JSONSerialization.jsonObject(with: data)
        return josnData as? [String: Any]
    }
}
