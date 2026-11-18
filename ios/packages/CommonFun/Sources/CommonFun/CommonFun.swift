#if os(iOS) || os(xrOS)
import UIKit
#else
import AppKit
#endif
@_exported import LocaFun
import zlib

public func delay(_ delay: Double, closure: @escaping (() -> Void)) {
    let when = DispatchTime.now() + delay
    DispatchQueue.main.asyncAfter(deadline: when, execute: closure)
}

public func runOnMainThread(_ closure: @escaping () -> Void) {
    if Thread.isMainThread {
        closure()
    } else {
        DispatchQueue.main.async {
            closure()
        }
    }
}

public func clamped<T>(_ value: T, minValue: T, maxValue: T) -> T where T: Comparable {
    return min(max(value, minValue), maxValue)
}

private func blankUSDateFormatter() -> DateFormatter {
    let df = DateFormatter()
    df.locale = Locale(identifier: "en_US_POSIX")
    return df
}

public func setRfc3339DateFormatter(_ df: DateFormatter) {
    df.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
}

public func rfc3339DateFormatter() -> DateFormatter {
    let df = blankUSDateFormatter()
    setRfc3339DateFormatter(df)
    return df
}

public func dateFormatter() -> DateFormatter {
    let df = blankUSDateFormatter()
    df.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZZZZZ"
    return df
}

public func convertIntToCurrency(_ di: Int) -> String {
    return String(format: "%.2f", Double(di) / 100.0)
}

public func extractSKU(_ path: String?) -> String? {
    guard let path = path else {
        return nil
    }
    let pp = path.lowercased().split(separator: "/").map { String($0) }
    if !pp.isEmpty {
        if let ind = pp.firstIndex(of: Const.ids.shop) {
            if ind + 2 < pp.count {
                return pp[ind + 2]
            }
        }
    }
    return nil
}

public struct ParsedURL: Equatable {
    public let items: [String]
    public let fragment: String?
    public let query: [String: String]

    public init(items: [String], fragment: String?, query: [String: String]) {
        self.items = items
        self.fragment = fragment
        self.query = query
    }

    public func value(for key: String) -> String? {
        query[key]
    }

    /// restores the original URL based on member of ParsedURL
    public func asURL(host: String) -> URL? {
        var comps = URLComponents()

        if let url = URL(string: host), url.scheme != nil {
            comps = URLComponents(url: url, resolvingAgainstBaseURL: false) ?? comps
        } else {
            comps.scheme = "https"
            comps.host = host
        }

        var path = comps.path
        if !items.isEmpty {
            let itemsPath = items.joined(separator: "/")
            if path.hasSuffix("/") {
                path += itemsPath
            } else {
                path += "/" + itemsPath
            }
        }
        comps.path = path.isEmpty ? "/" : path
        comps.queryItems = query.isEmpty ? nil : query.map { URLQueryItem(name: $0.key, value: $0.value) }
        comps.fragment = fragment

        return comps.url
    }
}

#if os(iOS) || os(xrOS)
public func safeAreaInsetsFallback() -> (top: CGFloat, bottom: CGFloat) {
    if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
       let window = windowScene.windows.first(where: { $0.isKeyWindow }) {
        return (window.safeAreaInsets.top, window.safeAreaInsets.bottom)
    }
    return (0, 0)
}
#endif

public func resolveURL(_ url: URL) -> ParsedURL {
    let comps = URLComponents(url: url, resolvingAgainstBaseURL: true)
    let pathItems = comps?
        .path
        .split(separator: "/")
        .compactMap { $0.isEmpty ? nil : String($0) }
        ?? []
    let fragment = url.fragment
    let queryDict: [String: String] = (comps?.queryItems ?? []).reduce(into: [:]) { result, item in
        if let value = item.value, result[item.name] == nil {
            result[item.name] = value
        }
    }
    return ParsedURL(items: pathItems, fragment: fragment, query: queryDict)
}

public func crc(_ data: Data) -> Int32 {
    var bytes = [UInt8](data)
    let crc = crc32(uLong(0), &bytes, uInt(bytes.count))
    return Int32(bitPattern: UInt32(crc))
}

public func validEmail(_ email: String) -> Bool {
    let emailRegEx = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
    let emailPred = NSPredicate(format: "SELF MATCHES %@", emailRegEx)
    return emailPred.evaluate(with: email)
}

public var localizedBorkLogo: String {
    Language.ui?.toolbarLogoName ?? Const.borkLogo
}
