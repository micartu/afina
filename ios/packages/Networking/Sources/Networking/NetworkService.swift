//
//  NetworkService.swift
//  App
//
//  Created by Oleh Kudinov on 01.10.18.
//

import CommonNetworking
import Foundation

/// @mockable
public protocol NetworkService {
    typealias CompletionHandler = (Result<Data?, NetworkError>) -> Void

    func request(endpoint: Requestable, completion: @escaping CompletionHandler) -> NetworkCancellable?
}

public protocol NetworkErrorLogger {
    func log(request: URLRequest)
    func log(responseData data: Data?, response: URLResponse?)
    func log(error: Error)
}

extension URLSessionTask: NetworkCancellable {}

// MARK: - Implementation

public final class DefaultNetworkService {
    let config: NetworkConfigurable
    let sessionManager: NetworkSessionManager
    let logger: NetworkErrorLogger

    public init(
        config: NetworkConfigurable,
        sessionManager: NetworkSessionManager = DefaultNetworkSessionManager(),
        logger: NetworkErrorLogger = DefaultNetworkErrorLogger()
    ) {
        self.sessionManager = sessionManager
        self.config = config
        self.logger = logger
    }

    private func request(request: URLRequest, completion: @escaping CompletionHandler) -> NetworkCancellable {
        let sessionDataTask = sessionManager.request(request) { data, response, requestError in
            let responseCode = (response as? HTTPURLResponse)?.statusCode ?? 200
            if let requestError = requestError {
                var error: NetworkError
                if let response = response as? HTTPURLResponse {
                    error = .error(
                        statusCode: response.statusCode,
                        data: data,
                        description: response.description
                    )
                } else {
                    error = self.resolve(error: requestError)
                }

                self.logger.log(error: error)
                completion(.failure(error))
            } else {
                guard (200 ... 399).contains(where: { $0 == responseCode }) else {
                    let error: NetworkError = .error(
                        statusCode: responseCode,
                        data: data,
                        description: response?.description
                    )
                    self.logger.log(error: error)
                    completion(.failure(error))
                    return
                }

                self.logger.log(responseData: data, response: response)
                completion(.success(data))
            }
        }

        logger.log(request: request)

        return sessionDataTask
    }

    private func resolve(error: Error) -> NetworkError {
        let code = URLError.Code(rawValue: (error as NSError).code)
        switch code {
        case .notConnectedToInternet: return .notConnected
        case .cancelled: return .cancelled
        default: return .generic(error)
        }
    }
}

extension DefaultNetworkService: NetworkService {
    public func request(endpoint: Requestable, completion: @escaping CompletionHandler) -> NetworkCancellable? {
        do {
            let urlRequest = try endpoint.urlRequest(with: config)
            return request(request: urlRequest, completion: completion)
        } catch {
            completion(.failure(.urlGeneration))
            return nil
        }
    }
}

/// a wrapper for cancellation a call
public struct NetworkCancelableRequest: NetworkCancellable {
    let request: NetworkCancellable

    public init(request: NetworkCancellable) {
        self.request = request
    }

    public func cancel() {
        request.cancel()
        NotificationCenter.default.post(
            name: Notification.Name.Task.DidCancel,
            object: self,
            userInfo: [Notification.Key.Task: request]
        )
    }
}

// MARK: - Default Network Session Manager

// Note: If authorization is needed NetworkSessionManager can be implemented by using,
// for example, Alamofire SessionManager with its RequestAdapter and RequestRetrier.
// And it can be incjected into NetworkService instead of default one.

public class DefaultNetworkSessionManager: NSObject {
    private var session: URLSession!
    override public init() {
        super.init()
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 30
        session = URLSession(
            configuration: cfg,
            delegate: self,
            delegateQueue: nil
        )
    }
}

extension DefaultNetworkSessionManager: NetworkSessionManager {
    public func request(
        _ request: URLRequest,
        completion: @escaping CompletionHandler
    ) -> NetworkCancellable {
        let task = session.dataTask(with: request, completionHandler: completion)
        task.resume()
        NotificationCenter.default.post(
            name: Notification.Name.Task.DidResume,
            object: self,
            userInfo: [Notification.Key.Task: task]
        )
        return NetworkCancelableRequest(request: task)
    }
}

extension DefaultNetworkSessionManager: URLSessionDelegate, URLSessionTaskDelegate, URLSessionDataDelegate {
    private func postCompleted(task: URLSessionTask) {
        NotificationCenter.default.post(
            name: Notification.Name.Task.DidComplete,
            object: self,
            userInfo: [Notification.Key.Task: task]
        )
    }

    public func urlSession(
        _: URLSession,
        task: URLSessionTask,
        didCompleteWithError _: Error?
    ) {
        postCompleted(task: task)
    }

    public func urlSession(
        _: URLSession,
        dataTask: URLSessionDataTask,
        didReceive _: Data
    ) {
        postCompleted(task: dataTask)
    }

    public func urlSession(
        _: URLSession,
        dataTask: URLSessionDataTask,
        didReceive _: URLResponse,
        completionHandler _: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        postCompleted(task: dataTask)
    }

    @available(iOS 10.0, *)
    public func urlSession(
        _: URLSession,
        task: URLSessionTask,
        didFinishCollecting _: URLSessionTaskMetrics
    ) {
        if task.error == nil {
            postCompleted(task: task)
        }
    }

    public func urlSession(
        _: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
            if let trust = challenge.protectionSpace.serverTrust {
                var error: CFError?
                let trusted = SecTrustEvaluateWithError(trust, &error)
                if trusted && error == nil {
                    let credential = URLCredential(trust: trust)
                    completionHandler(.useCredential, credential)
                } else {
                    postCompleted(task: task)
                    completionHandler(.cancelAuthenticationChallenge, nil)
                }
            }
        } else {
            postCompleted(task: task)
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
}

// MARK: - Logger

open class DefaultNetworkErrorLogger: NetworkErrorLogger {
    private let verbose: Bool

    public init(verbose: Bool = false) {
        self.verbose = verbose
    }

    open func log(request: URLRequest) {
        if verbose {
            print("-------------")
            print("request: \(request.url!)")
            print("headers: \(request.allHTTPHeaderFields!)")
            print("method: \(request.httpMethod!)")

            typealias Dict = [String: AnyObject]
            if let httpBody = request.httpBody,
               let result = ((try? JSONSerialization.jsonObject(
                   with: httpBody,
                   options: []
               ) as? Dict) as Dict??) {
                print("body: \(String(describing: result))")
            } else if let httpBody = request.httpBody, let resultString = String(data: httpBody, encoding: .utf8) {
                print("body: \(String(describing: resultString))")
            }
        }
    }

    open func log(responseData data: Data?, response _: URLResponse?) {
        if verbose {
            guard let data = data else { return }
            if let dataDict = try? JSONSerialization
                .jsonObject(with: data, options: []) as? [String: Any] {
                print("responseData: \(String(describing: dataDict))")
            }
        }
    }

    open func log(error: Error) {
        if verbose {
            print("\(error)")
        }
    }
}

// MARK: - NetworkError extension

public extension NetworkError {
    var isNotFoundError: Bool { return hasStatusCode(404) }

    func hasStatusCode(_ codeError: Int) -> Bool {
        switch self {
        case let .error(code, _, _):
            return code == codeError
        default: return false
        }
    }

    func getErrorDataDictionary() -> [String: Any]? {
        guard case let .error(_, data?, _) = self else {
            return nil
        }
        return parseErrorData(data)
    }
}

private extension NetworkError {
    func parseErrorData(_ data: Data) -> [String: Any]? {
        let json = try? JSONSerialization.jsonObject(with: data, options: [])
        if let dictionary = json as? [String: Any] {
            return dictionary
        }
        return nil
    }
}

func printIfDebug(_ string: String) {
    #if DEBUG
    print(string)
    #endif
}
