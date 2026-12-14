import AppKit
import WebKit

// Keep Google sign-in entirely inside the profile's WebKit data store.
@MainActor final class GeminiWeb: NSObject, WKNavigationDelegate, NSWindowDelegate {
  static let usage = URL(string: "https://gemini.google.com/usage")!
  private let browser: WKWebView
  private var window: NSWindow?
  private var completion: ((Report) -> Void)?
  private var timeout: DispatchWorkItem?
  private var generation = 0
  private var query: String {
    (try? String(
      contentsOf: Bundle.main.url(forResource: "usage", withExtension: "js")!, encoding: .utf8))
      ?? ""
  }
  init(store: UUID) {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = WKWebsiteDataStore(forIdentifier: store)
    browser = WKWebView(frame: NSRect(x: 0, y: 0, width: 820, height: 620), configuration: config)
    super.init()
    browser.navigationDelegate = self
  }
  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    if action.targetFrame?.isMainFrame == false {
      decisionHandler(.allow)
      return
    }
    guard let url = action.request.url, url.scheme == "https", let host = url.host,
      ["gemini.google.com", "accounts.google.com", "myaccount.google.com", "consent.google.com"]
        .contains(host)
    else {
      decisionHandler(.cancel)
      return
    }
    decisionHandler(.allow)
  }
  func show(_ title: String, refresh: @escaping () -> Void) {
    if window == nil {
      let w = NSWindow(
        contentRect: browser.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered,
        defer: false)
      w.isReleasedWhenClosed = false
      let bar = NSStackView(views: [
        NSTextField(labelWithString: "이 항목에 사용할 Google 계정 하나로 로그인한 뒤 확인하세요."), NSView(),
        NSButton(title: "사용량 확인", target: self, action: #selector(confirm)),
      ])
      let stack = NSStackView(views: [bar, browser])
      stack.orientation = .vertical
      stack.alignment = .width
      stack.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
      w.contentView = stack
      w.setContentSize(NSSize(width: 820, height: 660))
      w.minSize = NSSize(width: 580, height: 400)
      w.center()
      w.delegate = self
      window = w
    }
    onConfirm = refresh
    window?.title = title + " · Gemini App"
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
    browser.load(URLRequest(url: Self.usage))
  }
  var onConfirm: (() -> Void)?
  @objc private func confirm() {
    window?.orderOut(nil)
    onConfirm?()
  }
  func read(_ done: @escaping (Report) -> Void) {
    if window?.isVisible == true {
      done(Report(msg: "Google 계정 확인 중"))
      return
    }
    generation += 1
    let token = generation
    completion = done
    let timer = DispatchWorkItem { [weak self] in
      guard let self, self.generation == token else { return }
      self.finish(Report(msg: "Gemini App 조회 지연 · 다시 확인하세요"))
    }
    timeout = timer
    DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: timer)
    browser.load(URLRequest(url: Self.usage, cachePolicy: .reloadIgnoringLocalCacheData))
  }
  func finish(_ result: Report) {
    timeout?.cancel()
    let callback = completion
    completion = nil
    callback?(result)
  }
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    guard completion != nil else { return }
    guard webView.url?.scheme == "https", webView.url?.host == "gemini.google.com" else {
      finish(Report(msg: "Gemini App 로그인 필요"))
      return
    }
    let token = generation
    webView.callAsyncJavaScript(query, arguments: [:], in: nil, in: .defaultClient) {
      [weak self] result in
      guard let self, token == self.generation, self.completion != nil else { return }
      guard let raw = try? result.get() as? String,
        let rows = try? JSONDecoder().decode([Limit].self, from: Data(raw.utf8)), rows.count == 2,
        rows.contains(where: { $0.pct != nil })
      else {
        self.finish(Report(msg: "Gemini App 사용량을 확인할 수 없습니다 · 웹에서 확인하세요"))
        return
      }
      self.finish(Report(rows: rows, at: Date().timeIntervalSince1970))
    }
  }
  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    if (error as NSError).code != NSURLErrorCancelled {
      finish(Report(msg: "Gemini App 연결 실패 · 새로고침하세요"))
    }
  }
}
