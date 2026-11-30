import Foundation

/// Messages the extension sends to the host app as `x-newdocument:` URLs.
/// The extension hands work to the app when it can't do it itself: showing an
/// alert (an extension can't safely run a modal window), or asking Finder over
/// Apple Events which folder is open (macOS won't let the sandboxed extension).
enum HostRequest {
    static let scheme = "x-newdocument"

    /// Create a document from `template` in Finder's front window.
    case create(template: URL)
    /// Show an error alert.
    case error(message: String, detail: String)

    var url: URL {
        var c = URLComponents()
        c.scheme = Self.scheme
        switch self {
        case .create(let template):
            c.host = "create"
            c.queryItems = [URLQueryItem(name: "template", value: template.path)]
        case .error(let message, let detail):
            c.host = "error"
            c.queryItems = [URLQueryItem(name: "message", value: message),
                            URLQueryItem(name: "detail", value: detail)]
        }
        return c.url!
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme,
              let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        func value(_ name: String) -> String? { c.queryItems?.first { $0.name == name }?.value }
        switch c.host {
        case "create":
            guard let path = value("template") else { return nil }
            self = .create(template: URL(fileURLWithPath: path))
        case "error":
            self = .error(message: value("message") ?? "Something went wrong.", detail: value("detail") ?? "")
        default:
            return nil
        }
    }
}
