// The iPhone app: shows the built study app from files inside it, so it works without internet.
import UIKit
import WebKit

let ground = "ground"

@main @objc(AppDelegate)
class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(_ app: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { true }
}

@objc(SceneDelegate)
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: scene)
    window.rootViewController = StudyController()
    window.makeKeyAndVisible()
    self.window = window
  }
}

/// Answers studio://local/... with the files in the app's www folder.
class AppFiles: NSObject, WKURLSchemeHandler {
  let types = ["html": "text/html", "js": "text/javascript", "css": "text/css", "json": "application/json", "svg": "image/svg+xml", "webp": "image/webp", "png": "image/png", "ico": "image/x-icon", "woff2": "font/woff2", "woff": "font/woff"]
  func webView(_ view: WKWebView, start task: WKURLSchemeTask) {
    guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
    let path = url.path.isEmpty || url.path == "/" ? "/index.html" : url.path
    let file = Bundle.main.bundleURL.appendingPathComponent("www" + path)
    let data = path.contains("..") ? nil : try? Data(contentsOf: file)
    let type = data == nil ? "text/plain" : types[file.pathExtension.lowercased()] ?? "application/octet-stream"
    let headers = ["Content-Type": type, "Content-Length": String(data?.count ?? 0), "Cache-Control": "no-cache"]
    task.didReceive(HTTPURLResponse(url: url, statusCode: data == nil ? 404 : 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
    task.didReceive(data ?? Data())
    task.didFinish()
  }
  func webView(_ view: WKWebView, stop task: WKURLSchemeTask) {}
}

/// Keeps the page from holding on to the screen forever.
class Messages: NSObject, WKScriptMessageHandler {
  weak var owner: StudyController?
  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { owner?.receive(message.body) }
}

class StudyController: UIViewController, WKNavigationDelegate, WKUIDelegate {
  private var page: WKWebView!
  private var darkClock = false
  private let tap = UIImpactFeedbackGenerator(style: .light)
  override var preferredStatusBarStyle: UIStatusBarStyle { darkClock ? .darkContent : .lightContent }

  override func viewDidLoad() {
    super.viewDidLoad()
    let messages = Messages(), settings = WKWebViewConfiguration()
    messages.owner = self
    settings.setURLSchemeHandler(AppFiles(), forURLScheme: "studio")
    settings.userContentController.add(messages, name: "phone")
    // The same small helpers the Android app offers.
    let helpers = """
    (() => { const send = m => webkit.messageHandlers.phone.postMessage(m);
    window.PhoneShell = { tick: () => send({ do: 'tick' }), bars: (lightTop, under) => send({ do: 'bars', lightTop, under }) };
    window.PhoneFiles = { save: (name, text) => send({ do: 'save', name, text }) }; })();
    """
    settings.userContentController.addUserScript(WKUserScript(source: helpers, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    page = WKWebView(frame: view.bounds, configuration: settings)
    page.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    page.navigationDelegate = self
    page.uiDelegate = self
    page.isOpaque = false
    page.backgroundColor = .clear
    page.allowsLinkPreview = false
    page.scrollView.contentInsetAdjustmentBehavior = .never
    page.scrollView.bounces = false
    view.addSubview(page)
    paint(UserDefaults.standard.string(forKey: ground) ?? "11,63,136")
    page.load(URLRequest(url: URL(string: "studio://local/")!))
  }

  private func paint(_ color: String) {
    let parts = color.filter { "0123456789.,".contains($0) }.split(separator: ",").compactMap { Double($0) }
    guard parts.count >= 3 else { return }
    view.backgroundColor = UIColor(red: parts[0] / 255, green: parts[1] / 255, blue: parts[2] / 255, alpha: 1)
    UserDefaults.standard.set(color, forKey: ground)
  }

  func receive(_ body: Any) {
    guard let message = body as? [String: Any], let job = message["do"] as? String else { return }
    if job == "tick" { tap.impactOccurred() }
    if job == "bars" {
      darkClock = message["lightTop"] as? Bool ?? false
      setNeedsStatusBarAppearanceUpdate()
      paint(message["under"] as? String ?? "")
    }
    if job == "save", let name = message["name"] as? String, let text = message["text"] as? String {
      let file = FileManager.default.temporaryDirectory.appendingPathComponent((name as NSString).lastPathComponent)
      guard (try? text.write(to: file, atomically: true, encoding: .utf8)) != nil else { return }
      let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
      sheet.popoverPresentationController?.sourceView = view
      sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
      present(sheet, animated: true)
    }
  }

  // Source links open in Safari; everything else stays inside the app.
  func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    guard let url = action.request.url, url.scheme != "studio" else { return decisionHandler(.allow) }
    if url.scheme == "https" { UIApplication.shared.open(url) }
    decisionHandler(["blob", "about"].contains(url.scheme ?? "") ? .allow : .cancel)
  }
  func webView(_ view: WKWebView, createWebViewWith settings: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
    if let url = action.request.url, url.scheme == "https" { UIApplication.shared.open(url) }
    return nil
  }
  // iPhones may clear a sleeping app's page to free memory.
  func webViewWebContentProcessDidTerminate(_ view: WKWebView) { view.reload() }
}
