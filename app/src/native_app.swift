import Cocoa
import WebKit

class ClaraScriptHandler: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    let projectRoot: String

    init(projectRoot: String) {
        self.projectRoot = projectRoot
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let dict = message.body as? [String: Any],
              let action = dict["action"] as? String else { return }

        switch action {
        case "getTelemetry":
            handleGetTelemetry()
        case "getRoster":
            handleGetRoster()
        case "speak":
            if let text = dict["text"] as? String {
                speakAudio(text: text)
            }
        case "query":
            if let queryText = dict["text"] as? String {
                handleQuery(queryText: queryText)
            }
        default:
            print("[ClaraBridge] Unknown action: \(action)")
        }
    }

    private func handleGetTelemetry() {
        let statePath = (projectRoot as NSString).appendingPathComponent("core/mars_state.json")
        var payload = "{}"
        if let data = try? Data(contentsOf: URL(fileURLWithPath: statePath)),
           let str = String(data: data, encoding: .utf8) {
            payload = str
        }
        let js = "window.onTelemetryUpdate && window.onTelemetryUpdate(\(payload));"
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func handleGetRoster() {
        let rosterPath = (projectRoot as NSString).appendingPathComponent("docs/data/clara_roster.json")
        var payload = "[]"
        if let data = try? Data(contentsOf: URL(fileURLWithPath: rosterPath)),
           let str = String(data: data, encoding: .utf8) {
            payload = str
        }
        let js = "window.onRosterLoaded && window.onRosterLoaded(\(payload));"
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func speakAudio(text: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = [text]
        try? process.run()
    }

    private func handleQuery(queryText: String) {
        // Real query against the sovereign conductor gateway (core/clara_conductor.py).
        // No scripted reply: if the conductor is unreachable or refuses, the
        // operator sees the honest reason.
        DispatchQueue.global(qos: .userInitiated).async {
            var responseText = ""
            var metaLine = ""

            if let url = URL(string: "http://127.0.0.1:8788/api/chat") {
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.timeoutInterval = 420
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try? JSONSerialization.data(
                    withJSONObject: ["message": queryText, "seat": "C006"])

                let sem = DispatchSemaphore(value: 0)
                URLSession.shared.dataTask(with: request) { data, _, err in
                    defer { sem.signal() }
                    if let err = err {
                        responseText = "[FAIL-CLOSED] conductor unreachable — \(err.localizedDescription). No reply fabricated."
                        return
                    }
                    guard let data = data,
                          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        responseText = "[FAIL-CLOSED] malformed conductor response. No reply fabricated."
                        return
                    }
                    if (obj["ok"] as? Bool) == true, let answer = obj["answer"] as? String {
                        responseText = answer
                        metaLine = "\n[\(obj["conductor"] ?? "?") · \(obj["model"] ?? "?") · \(obj["latency_ms"] ?? 0) ms]"
                    } else {
                        responseText = "[FAIL-CLOSED] \(obj["error"] ?? "conductor refused the turn")"
                    }
                }.resume()
                _ = sem.wait(timeout: .now() + 420)
            } else {
                responseText = "[FAIL-CLOSED] conductor endpoint invalid. No reply fabricated."
            }

            let full = responseText + metaLine
            let escaped = full
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\"", with: "\\\"")
            let js = "window.onClaraMessage && window.onClaraMessage(\"\(escaped)\");"
            DispatchQueue.main.async {
                self.webView?.evaluateJavaScript(js, completionHandler: nil)
            }
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    var scriptHandler: ClaraScriptHandler!
    var projectRoot: String = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Resolve project root directory
        let bundlePath = Bundle.main.bundlePath
        let possibleRoot = (bundlePath as NSString).deletingLastPathComponent
        let grandParent = (possibleRoot as NSString).deletingLastPathComponent
        if FileManager.default.fileExists(atPath: (grandParent as NSString).appendingPathComponent("AGENTS.md")) {
            projectRoot = grandParent
        } else if FileManager.default.fileExists(atPath: "/Volumes/Untitled/Project_Clara/AGENTS.md") {
            projectRoot = "/Volumes/Untitled/Project_Clara"
        } else {
            projectRoot = FileManager.default.currentDirectoryPath
        }

        let rect = NSRect(x: 0, y: 0, width: 1240, height: 820)
        window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.title = "Project Clara — Enterprise Epistemic Studio"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .visible
        window.backgroundColor = NSColor(red: 0.03, green: 0.02, blue: 0.05, alpha: 1.0)
        window.isReleasedWhenClosed = false

        // WKWebView Configuration
        let config = WKWebViewConfiguration()
        let contentController = WKUserContentController()
        scriptHandler = ClaraScriptHandler(projectRoot: projectRoot)
        contentController.add(scriptHandler, name: "claraBridge")
        config.userContentController = contentController

        webView = WKWebView(frame: window.contentView!.bounds, configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.uiDelegate = self
        scriptHandler.webView = webView

        // Load UI
        var loaded = false
        if let resPath = Bundle.main.resourcePath {
            let htmlPath = (resPath as NSString).appendingPathComponent("index.html")
            if FileManager.default.fileExists(atPath: htmlPath) {
                webView.loadFileURL(URL(fileURLWithPath: htmlPath), allowingReadAccessTo: URL(fileURLWithPath: resPath))
                loaded = true
            }
        }
        if !loaded {
            let localSrc = (projectRoot as NSString).appendingPathComponent("app/src/index.html")
            if FileManager.default.fileExists(atPath: localSrc) {
                webView.loadFileURL(URL(fileURLWithPath: localSrc), allowingReadAccessTo: URL(fileURLWithPath: projectRoot))
            }
        }

        window.contentView!.addSubview(webView)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
