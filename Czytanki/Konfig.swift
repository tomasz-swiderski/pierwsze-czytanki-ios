import UIKit

enum Konfig {
    /// Domeny aplikacji. Muszą się zgadzać z WKAppBoundDomains w Info.plist (bez tego nie działa praca bez internetu).
    static let hosty: Set<String> = ["pierwsze-czytanki.pl", "www.pierwsze-czytanki.pl"]

    /// Adres startowy: `zrodlo=ios` włącza w aplikacji tryb App Store (IOSAPP), `app=1` każe Vercelowi podać aplikację, nie stronę www.
    static let start = URL(string: "https://pierwsze-czytanki.pl/?app=1&zrodlo=ios")!

    /// Tło aplikacji (#EAF7FF, jak w manifeście strony i w wersji z Google Play).
    static let tlo = UIColor(red: 0xEA / 255.0, green: 0xF7 / 255.0, blue: 0xFF / 255.0, alpha: 1)
    static let granat = UIColor(red: 0x1F / 255.0, green: 0x2A / 255.0, blue: 0x44 / 255.0, alpha: 1)
    static let akcent = UIColor(red: 0xCA / 255.0, green: 0x50 / 255.0, blue: 0x10 / 255.0, alpha: 1)

    static var wersja: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// Znacznik w User-Agent: po nim strona rozpoznaje aplikację z App Store także po przeładowaniu (IOSAPP w index.html).
    static var znacznikUA: String { "Mobile/15E148 CzytankiIOS/\(wersja) \(BramkaRodzica.znacznikUA)" }

    /// Czy adres otwieramy w oknie aplikacji. Tylko sama aplikacja (/ i /index.html na naszej domenie);
    /// regulamin, polityka, plakat, strony www, panel nauczyciela i wszystko spoza domeny idzie do okna Safari w aplikacji.
    static func wAplikacji(_ url: URL) -> Bool {
        guard let s = url.scheme?.lowercased(), s == "https",
              let host = url.host?.lowercased(), hosty.contains(host) else { return false }
        let p = url.path
        if p == "/index.html" { return true }
        // Sam adres "/" bez `app` to strona www (strona.html), a nie aplikacja.
        guard p.isEmpty || p == "/" else { return false }
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return q.contains { $0.name == "app" }
    }
}
