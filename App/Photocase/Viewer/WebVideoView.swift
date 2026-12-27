import SwiftUI
import WebKit

/// The page in which a WebM plays. It runs no script of its own, keeps nothing, and can load nothing but the one file,
/// which it gets under a name of the app's own and as a video, whatever the file is and is called.
@MainActor final class WebVideoView: PlatformView, WKNavigationDelegate {
    private static func page(from begin: Double) -> String {
        """
        <!doctype html><meta name="viewport" content="width=device-width">
        <meta http-equiv="Content-Security-Policy"
          content="default-src 'none'; media-src \(OneFile.scheme):; style-src 'unsafe-inline'">
        <style>html, body { margin: 0; height: 100%; overflow: hidden; background: transparent }
        video { width: 100%; height: 100%; object-fit: fill; display: block }</style>
        <video src="\(OneFile.scheme)://file/video#t=\(begin)" muted playsinline preload="auto" disablepictureinpicture
          x-webkit-airplay="deny" disableremoteplayback></video>
        """
    }

    private let web: WKWebView
    private var isOpen = false
    /// The engine has ended by itself.
    var hasEnded: () -> Void = {}
    /// Over once the last page that was closed is gone. Until then it has a sound of its own.
    private(set) static var closing: Task<Void, Never>?

    /// - Parameter begin: Where the video begins, in seconds.
    init(_ file: URL, from begin: Double) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsAirPlayForMediaPlayback = false
        configuration.setURLSchemeHandler(OneFile(file), forURLScheme: OneFile.scheme)
        #if os(iOS)
            configuration.allowsInlineMediaPlayback = true
            configuration.allowsPictureInPictureMediaPlayback = false
        #endif
        web = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: .zero)
        #if os(iOS)
            web.isOpaque = false
            web.backgroundColor = .clear
            web.scrollView.isScrollEnabled = false
            web.scrollView.contentInsetAdjustmentBehavior = .never
            isUserInteractionEnabled = false
        #else
            web.underPageBackgroundColor = .clear
        #endif
        web.navigationDelegate = self
        addSubview(web)
        web.loadHTMLString(Self.page(from: begin), baseURL: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    #if os(macOS)
        override var isFlipped: Bool { true }
        /// The fingers and the pointer are for the stage.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func layout() {
            super.layout()
            web.frame = bounds
        }
    #else
        /// How large the page is laid out. It is drawn larger without being laid out again, which takes too long to
        /// follow the fingers.
        private var pageSize = CGSize.zero

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.width > 0, bounds.height > 0 else { return }
            if pageSize == .zero || abs(pageSize.width / pageSize.height - bounds.width / bounds.height) > 0.01 {
                pageSize = bounds.size
                web.bounds.size = pageSize
            }
            web.center = CGPoint(x: bounds.midX, y: bounds.midY)
            web.transform = CGAffineTransform(
                scaleX: bounds.width / pageSize.width, y: bounds.height / pageSize.height)
        }
    #endif

    /// Asks the video, which is `v`, for some numbers.
    func ask(_ numbers: String) async -> [Double]? {
        let script = "(() => { const v = document.querySelector('video'); return v ? \(numbers) : null })()"
        return try? await web.evaluateJavaScript(script, in: nil, contentWorld: .defaultClient) as? [Double]
    }

    func tell(_ words: String) {
        let script = "(() => { const v = document.querySelector('video'); if (v) { \(words) } })(); 0"
        web.evaluateJavaScript(script, in: nil, in: .defaultClient) { _ in }
    }

    func close() {
        hasEnded = {}
        web.navigationDelegate = nil
        // The engine takes the video off the lock screen only after it has lost its sound, and only while it is there.
        Self.closing = Task { [web] in
            _ = try? await web.evaluateJavaScript(
                "document.querySelectorAll('video').forEach(v => { v.muted = true; v.pause(); v.src = ''; v.load() }); 0",
                in: nil, contentWorld: .defaultClient)
            try? await Task.sleep(for: .seconds(1))
            web.removeFromSuperview()
        }
    }

    // MARK: Going nowhere else

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        defer { isOpen = true }
        return !isOpen && action.request.url?.absoluteString == "about:blank" ? .allow : .cancel
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { hasEnded() }
}

/// Gives the page the one file, as a video, whole or in parts.
private final class OneFile: NSObject, WKURLSchemeHandler {
    static let scheme = "photocase-video"

    private let url: URL
    private var file: FileHandle?
    private var running: [ObjectIdentifier: Task<Void, Never>] = [:]

    init(_ url: URL) { self.url = url }

    func webView(_ webView: WKWebView, start request: any WKURLSchemeTask) {
        let name = ObjectIdentifier(request)
        running[name] = Task {
            defer { running[name] = nil }
            do {
                try await answer(request)
                if !Task.isCancelled { request.didFinish() }
            } catch {
                if !Task.isCancelled { request.didFailWithError(error) }
            }
        }
    }

    func webView(_ webView: WKWebView, stop request: any WKURLSchemeTask) {
        running.removeValue(forKey: ObjectIdentifier(request))?.cancel()
    }

    private func answer(_ request: any WKURLSchemeTask) async throws {
        let file = try file ?? FileHandle(forReadingFrom: url)
        self.file = file
        let size = Int(try file.seekToEnd())
        let range = request.request.value(forHTTPHeaderField: "Range").flatMap { Self.range($0, of: size) }
        var headers = [
            "Content-Type": "video/webm", "Accept-Ranges": "bytes", "X-Content-Type-Options": "nosniff",
            "Content-Length": "\(range?.count ?? size)",
        ]
        if let range { headers["Content-Range"] = "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(size)" }
        guard let address = request.request.url,
            let response = HTTPURLResponse(
                url: address, statusCode: range == nil ? 200 : 206, httpVersion: "HTTP/1.1", headerFields: headers)
        else { throw URLError(.badURL) }
        if Task.isCancelled { return }
        request.didReceive(response)
        var (next, end) = (range?.lowerBound ?? 0, range?.upperBound ?? size)
        while next < end {
            let part = try await Self.read(file, from: next, min(end - next, 1 << 20))
            // The engine must not hear of a request again that it has given up.
            if Task.isCancelled { return }
            if part.isEmpty { end = next }
            request.didReceive(part)
            next += part.count
        }
    }

    @concurrent private static func read(_ file: FileHandle, from start: Int, _ count: Int) async throws -> Data {
        var part = Data(count: count)
        let read = part.withUnsafeMutableBytes { pread(file.fileDescriptor, $0.baseAddress, count, off_t(start)) }
        guard read >= 0 else { throw URLError(.cannotOpenFile) }
        return part.prefix(read)
    }

    /// Such as `bytes=100-199`, `bytes=100-`, or `bytes=-100`.
    private static func range(_ text: String, of size: Int) -> Range<Int>? {
        let ends = text.dropFirst("bytes=".count).split(separator: "-", omittingEmptySubsequences: false)
        guard text.hasPrefix("bytes="), ends.count == 2, size > 0 else { return nil }
        guard let first = Int(ends[0]) else {
            return Int(ends[1]).map { max(0, size - $0)..<size }
        }
        let last = min(Int(ends[1]) ?? size - 1, size - 1)
        return first <= last ? first..<(last + 1) : nil
    }
}
