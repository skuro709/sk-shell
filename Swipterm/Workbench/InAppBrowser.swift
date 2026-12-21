import Perception
import SwiftUI
import UIKit
import WebKit

struct BrowserURLItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

enum LinkOpener {
    // アプリ内ブラウザは呼び出し元の画面から直接出す。
    // ルートから出すと、設定シート表示中に提示が競合して開くまで待たされる。
    static func open(_ urlString: String, presentInApp: (BrowserURLItem) -> Void) {
        guard let url = URL(string: urlString) else { return }
        switch WorkbenchSettings.shared.browser {
        case .external:
            UIApplication.shared.open(url)
        case .inApp:
            presentInApp(BrowserURLItem(url: url))
        }
    }
}

@Perceptible
final class InAppBrowserController {
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var title = ""
    var currentURL: URL?

    @PerceptionIgnored weak var webView: WKWebView?

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func reload() { webView?.reload() }

    func sync(from webView: WKWebView) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading
        title = webView.title ?? ""
        currentURL = webView.url
    }
}

private struct WebViewRepresentable: UIViewRepresentable {
    let url: URL
    let controller: InAppBrowserController

    private static let sharedProcessPool = WKProcessPool()

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> WKWebView {
        // 通常のブラウジングなのでJavaScriptは有効（既定）のままにする
        let configuration = WKWebViewConfiguration()
        configuration.processPool = Self.sharedProcessPool
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        controller.webView = webView
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        controller.webView = webView
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let controller: InAppBrowserController

        init(controller: InAppBrowserController) {
            self.controller = controller
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            controller.sync(from: webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            controller.sync(from: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            controller.sync(from: webView)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            controller.sync(from: webView)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            // target="_blank" などは同じWebViewで開く
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}

struct InAppBrowserView: View {
    let url: URL

    @Environment(\.dismiss) private var dismiss
    @State private var controller = InAppBrowserController()

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            NavigationView {
                ZStack {
                    WebViewRepresentable(url: url, controller: controller)
                    if controller.isLoading {
                        ProgressView()
                            .padding(14)
                            .background(.regularMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle(controller.title.isEmpty
                        ? (controller.currentURL?.host ?? url.host ?? "")
                        : controller.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .accessibilityLabel(Text(verbatim: settings.text("閉じる", "Close")))
                        }
                        ToolbarItemGroup(placement: .bottomBar) {
                            Button {
                                controller.goBack()
                            } label: {
                                Image(systemName: "chevron.backward")
                            }
                            .disabled(!controller.canGoBack)
                            .accessibilityLabel(Text(verbatim: settings.text("戻る", "Back")))
                            Button {
                                controller.goForward()
                            } label: {
                                Image(systemName: "chevron.forward")
                            }
                            .disabled(!controller.canGoForward)
                            .accessibilityLabel(Text(verbatim: settings.text("進む", "Forward")))
                            Spacer()
                            if controller.isLoading {
                                ProgressView()
                            }
                            Button {
                                controller.reload()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .accessibilityLabel(Text(verbatim: settings.text("再読み込み", "Reload")))
                            Button {
                                UIApplication.shared.open(controller.currentURL ?? url)
                            } label: {
                                Image(systemName: "safari")
                            }
                            .accessibilityLabel(Text(verbatim: settings.text("Safariで開く", "Open in Safari")))
                        }
                    }
            }
            .navigationViewStyle(.stack)
        }
    }
}