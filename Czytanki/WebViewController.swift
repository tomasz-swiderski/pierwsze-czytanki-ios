import UIKit
import WebKit
import SafariServices
import Network

/// Okno aplikacji: Czytanki z pierwsze-czytanki.pl bez paska przeglądarki.
/// Natywne elementy paczki: ekran startu, ekran braku internetu z ponowieniem po powrocie sieci,
/// bramka rodzica przed każdym wyjściem z aplikacji (BramkaRodzica), okno Safari dla stron spoza aplikacji, okna systemowe dla alert/confirm,
/// lektor przy wyciszonym telefonie (AppDelegate), praca bez sieci (App-Bound Domains + service worker strony).
final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private(set) var webView: WKWebView!
    private let ekranStartu = EkranStartu()
    private let ekranBrakuSieci = EkranBrakuSieci()
    private let monitor = NWPathMonitor()
    private var siecJest = true
    private var ostatnieZewnetrzne: (url: URL, kiedy: Date)?

    #if DEBUG
    private lazy var test = TrybTestu.zArgumentow()
    #endif

    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    override func loadView() {
        let cfg = WKWebViewConfiguration()
        cfg.limitsNavigationsToAppBoundDomains = true
        cfg.applicationNameForUserAgent = Konfig.znacznikUA
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = true
        cfg.websiteDataStore = .default()
        #if DEBUG
        test?.przygotuj(cfg)
        #endif

        let w = WKWebView(frame: .zero, configuration: cfg)
        w.navigationDelegate = self
        w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = false
        w.allowsLinkPreview = false
        w.isOpaque = false
        w.backgroundColor = Konfig.tlo
        w.scrollView.backgroundColor = Konfig.tlo
        w.scrollView.contentInsetAdjustmentBehavior = .never
        #if DEBUG
        if #available(iOS 16.4, *) { w.isInspectable = true }
        #endif
        webView = w

        let v = UIView()
        v.backgroundColor = Konfig.tlo
        for sub in [w, ekranBrakuSieci, ekranStartu] as [UIView] {
            sub.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(sub)
            NSLayoutConstraint.activate([
                sub.topAnchor.constraint(equalTo: v.topAnchor),
                sub.bottomAnchor.constraint(equalTo: v.bottomAnchor),
                sub.leadingAnchor.constraint(equalTo: v.leadingAnchor),
                sub.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            ])
        }
        ekranBrakuSieci.isHidden = true
        ekranBrakuSieci.ponow = { [weak self] in self?.wczytaj() }
        view = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        monitor.pathUpdateHandler = { [weak self] sciezka in
            let teraz = sciezka.status == .satisfied
            DispatchQueue.main.async { self?.zmianaSieci(teraz) }
        }
        monitor.start(queue: DispatchQueue(label: "siec"))
        #if DEBUG
        test?.start(self)
        #endif
        wczytaj()
    }

    private func zmianaSieci(_ teraz: Bool) {
        let wrocila = teraz && !siecJest
        siecJest = teraz
        // Sieć wróciła, a na ekranie jest „brak internetu”: próbujemy sami, rodzic nie musi nic klikać.
        if wrocila && !ekranBrakuSieci.isHidden { wczytaj() }
    }

    func wczytaj() {
        ekranBrakuSieci.isHidden = true
        ekranStartu.pokaz()
        webView.load(URLRequest(url: Konfig.start))
    }

    private func pokazBrakSieci() {
        ekranStartu.ukryj()
        ekranBrakuSieci.isHidden = false
        #if DEBUG
        test?.zdarzenie("brak_sieci")
        #endif
    }

    // MARK: - Nawigacja

    func webView(_ webView: WKWebView, decidePolicyFor akcja: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = akcja.request.url, let schemat = url.scheme?.lowercased() else {
            decisionHandler(.cancel); return
        }
        if ["about", "blob", "data"].contains(schemat) { decisionHandler(.allow); return }
        if schemat != "http" && schemat != "https" {
            // mailto:, tel: i podobne wyprowadzają z aplikacji tak samo jak strona: najpierw bramka rodzica.
            otworzPozaAplikacja(url)
            decisionHandler(.cancel); return
        }
        // Ramki wewnątrz strony pilnuje sam WebKit (App-Bound Domains); decydujemy tylko o głównym oknie.
        if let ramka = akcja.targetFrame, !ramka.isMainFrame { decisionHandler(.allow); return }
        if Konfig.wAplikacji(url) { decisionHandler(.allow); return }
        otworzPozaAplikacja(url)
        decisionHandler(.cancel)
    }

    /// window.open(...) z aplikacji: adres aplikacji w tym samym oknie, reszta w oknie Safari.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for akcja: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = akcja.request.url {
            if Konfig.wAplikacji(url) { webView.load(akcja.request) } else { otworzPozaAplikacja(url) }
        }
        return nil
    }

    /// Jedyne wyjście z aplikacji: strona, mail i telefon otwierają się dopiero po dobrej odpowiedzi w bramce rodzica.
    func otworzPozaAplikacja(_ url: URL) {
        // Strona po window.open(...) bez okna próbuje jeszcze location.href = ten sam adres: otwieramy raz.
        if let o = ostatnieZewnetrzne, o.url == url, Date().timeIntervalSince(o.kiedy) < 2 { return }
        guard presentedViewController == nil else { return }
        ostatnieZewnetrzne = (url, Date())
        #if DEBUG
        test?.zdarzenie("bramka", url.absoluteString)
        #endif
        BramkaRodzica.zapytaj(nad: self) { [weak self] tak in self?.poBramce(tak, url) }
    }

    func poBramce(_ tak: Bool, _ url: URL) {
        ostatnieZewnetrzne = nil
        guard tak else { return }
        #if DEBUG
        test?.zdarzenie("poza_aplikacja", url.absoluteString)
        #endif
        guard let s = url.scheme?.lowercased(), s == "http" || s == "https" else { UIApplication.shared.open(url); return }
        let safari = SFSafariViewController(url: url)
        safari.dismissButtonStyle = .close
        safari.preferredControlTintColor = Konfig.akcent
        present(safari, animated: true)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ekranStartu.ukryj()
        #if DEBUG
        test?.wczytano()
        #endif
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        bladWczytania(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        bladWczytania(error)
    }

    private func bladWczytania(_ error: Error) {
        let e = error as NSError
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        if e.domain == "WebKitErrorDomain" && e.code == 102 { return } // przerwane przez nas (adres poza aplikacją)
        // Bez sieci service worker podaje kopię aplikacji i do tego miejsca nie dochodzimy.
        // Tutaj trafia tylko pierwsze uruchomienie bez internetu albo awaria serwera.
        pokazBrakSieci()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // System zamknął proces strony (np. brak pamięci): wczytujemy od nowa zamiast białego ekranu.
        if webView.url != nil { webView.reload() } else { wczytaj() }
    }

    // MARK: - Okna JavaScript (alert, confirm, prompt) jako okna systemowe

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage tekst: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: tekst, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        pokazOkno(a) { completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage tekst: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: tekst, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Anuluj", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        pokazOkno(a) { completionHandler(false) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt tekst: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: tekst, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: "Anuluj", style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
        pokazOkno(a) { completionHandler(nil) }
    }

    private func pokazOkno(_ a: UIAlertController, gdyNieMozna: () -> Void) {
        guard presentedViewController == nil, view.window != nil else { gdyNieMozna(); return }
        present(a, animated: true)
    }

    // MARK: - Mikrofon (nagrania głosek rodzica): pytamy tylko dla naszej domeny

    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(Konfig.hosty.contains(origin.host.lowercased()) && type == .microphone ? .prompt : .deny)
    }
}
