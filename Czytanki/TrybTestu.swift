#if DEBUG
import UIKit
import WebKit
import AVFoundation
import SafariServices

/// Test w symulatorze (tylko budowa Debug; w paczce do App Store tego kodu nie ma).
/// Uruchomienie: `xcrun simctl launch <urządzenie> pl.pierwszeczytanki.app -czTest <scenariusz>`.
/// Rozmowa ze skryptem skrypty/test_symulator.sh przez pliki w Documents/test aplikacji:
/// aplikacja zapisuje krok-N.txt (ekran gotowy do zrzutu) i czeka na zrzut-N.txt; na końcu raport.json i koniec.txt.
/// Baza Supabase jest w teście atrapą (fetch podmieniony na stronie), więc test nic nie zapisuje w produkcyjnej bazie.
@MainActor
final class TrybTestu {
    let scenariusz: String
    private weak var vc: WebViewController?
    private let katalog: URL
    private var zdarzenia: [[String: String]] = []
    private var wyniki: [String: Any] = [:]
    private var wczytan = 0
    private var brakSieci = false
    private var krok = 0

    static func zArgumentow() -> TrybTestu? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-czTest"), i + 1 < a.count else { return nil }
        return TrybTestu(a[i + 1])
    }

    private init(_ s: String) {
        scenariusz = s
        katalog = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("test", isDirectory: true)
        try? FileManager.default.createDirectory(at: katalog, withIntermediateDirectories: true)
    }

    // MARK: - Przygotowanie strony

    private static let dzieci = #"[{"id":1,"name":"Zosia","av":"🦊","stars":120,"lesson":{"last":"2026-12-11","streak":3,"mig":1},"ust":{"etap":"1","czyt":4,"level":1,"lek_kl":"1","czyt_poz":"1"}}]"#

    /// Atrapa Supabase: lista dzieci, pusty postęp, reszta pusta odpowiedź (jak rozwoj/podrecznik/narzedzia/zrzuty.py).
    private static let atrapaBazy = """
    (()=>{const SB="https://rocitegljvkvvhhzknyl.supabase.co",K=\(dzieci),F=window.fetch.bind(window);
      window.__czSB=0;
      window.fetch=function(u,o){const s=typeof u==="string"?u:(u&&u.url)||String(u);
        if(s.indexOf(SB)===0){window.__czSB++;const fn=s.split("?")[0].split("/").pop();let b="";
          if(fn==="cz_lista")b=JSON.stringify(K.map(k=>Object.assign({},k,{moje:true,wolne:false})));
          else if(fn.indexOf("cz_postep")===0)b="[]";
          return Promise.resolve(new Response(b,{status:200,headers:{"Content-Type":"application/json"}}))}
        return F(u,o)};
      try{navigator.sendBeacon=function(){return true}}catch(e){}
    })();
    """

    /// Dziecko testowe w pamięci strony (jak INIT w zrzuty.py, bez wyłączania dźwięku).
    private static let dziecko = """
    (()=>{const ls=window.localStorage;if(ls.getItem('__init'))return;ls.setItem('__init','1');
      ls.setItem('grupa','TEST-IOS');ls.setItem('tour','1');ls.setItem('wiz_1','1');ls.setItem('wiz_2','1');
      ls.setItem('intro_dzien','2099-01-01');ls.setItem('polec_ost','0');
      ls.setItem('rodz_TEST-IOS',JSON.stringify({k:'f'.repeat(48),f:true,m:[1],c:true,j:true}));
      ls.setItem('dzieci',JSON.stringify({list:\(dzieci),cur:1}));})();
    """

    func przygotuj(_ cfg: WKWebViewConfiguration) {
        let ucc = cfg.userContentController
        ucc.addUserScript(WKUserScript(source: Self.atrapaBazy, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if scenariusz != "start" && scenariusz != "offline_pierwszy" {
            ucc.addUserScript(WKUserScript(source: Self.dziecko, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
    }

    // MARK: - Zdarzenia z okna aplikacji

    func start(_ vc: WebViewController) {
        self.vc = vc
        zdarzenie("start", scenariusz)
        Task { await przebieg() }
    }

    func wczytano() { wczytan += 1; zdarzenie("wczytano", vc?.webView.url?.absoluteString ?? "") }

    func zdarzenie(_ typ: String, _ dane: String = "") {
        if typ == "brak_sieci" { brakSieci = true }
        zdarzenia.append(["typ": typ, "dane": dane, "t": String(format: "%.1f", ProcessInfo.processInfo.systemUptime)])
    }

    // MARK: - Scenariusze

    private func przebieg() async {
        // czekamy na wczytanie aplikacji albo ekran braku sieci
        _ = await czekaj(do: 30) { self.wczytan > 0 || self.brakSieci }
        await pauza(4)
        await raport("po_starcie")

        switch scenariusz {
        case "start":
            await zrzut("pierwszy_ekran")

        case "offline_pierwszy":
            await zrzut("brak_sieci")
            // skrypt odblokowuje domenę i zapisuje siec.txt; wtedy „Spróbuj ponownie”
            if await czekaj(do: 60, { FileManager.default.fileExists(atPath: self.katalog.appendingPathComponent("siec.txt").path) }) {
                let przed = wczytan
                vc?.wczytaj()
                wyniki["ponowienie_wczytalo"] = await czekaj(do: 30) { self.wczytan > przed }
                await pauza(4)
                await raport("po_ponowieniu")
                await zrzut("po_ponowieniu")
            }

        case "offline":
            await zrzut("bez_sieci_z_pamieci")

        case "pulpit":
            await js("if(document.querySelector('#kidlist .kid[data-id=\"1\"]')&&document.querySelector('#kidlist .kid[data-id=\"1\"]').offsetParent)document.querySelector('#kidlist .kid[data-id=\"1\"]').click()")
            await pauza(1.5)
            await js("document.querySelectorAll('.congrats,.stick').forEach(x=>x.hidden=true);show('home')")
            await pauza(2)
            await raport("pulpit")
            await zrzut("pulpit")
            await js("(document.querySelector('#home .tile')||{click(){}}).click()")
            await pauza(3)
            await raport("dzial")
            await zrzut("dzial")

        case "dzwiek":
            let s = AVAudioSession.sharedInstance()
            wyniki["sesja_kategoria"] = s.category.rawValue
            wyniki["sesja_tryb"] = s.mode.rawValue
            wyniki["odtwarzanie_bez_dotyku"] = await jsAsync("""
            const a=new Audio('/litery/01.mp3');
            try{await a.play();await new Promise(r=>setTimeout(r,2500));
              return JSON.stringify({ok:true,czas:a.currentTime,pauza:a.paused,blad:a.error&&a.error.code})}
            catch(e){return JSON.stringify({ok:false,blad:String(e)})}
            """)
            wyniki["glosy_pl"] = await jsAsync("""
            const g=()=>speechSynthesis.getVoices().filter(v=>(v.lang||'').toLowerCase().startsWith('pl')).map(v=>v.name+' '+v.lang);
            let w=g();for(let i=0;i<20&&!w.length;i++){await new Promise(r=>setTimeout(r,250));w=g()}
            return JSON.stringify(w)
            """)
            wyniki["sesja_kategoria_po"] = AVAudioSession.sharedInstance().category.rawValue

        case "linki":
            let regulamin = URL(string: "https://pierwsze-czytanki.pl/regulamin/")!
            var reguly: [String: Bool] = [:]
            for a in ["https://pierwsze-czytanki.pl/?app=1&zrodlo=ios", "https://pierwsze-czytanki.pl/index.html",
                      "https://pierwsze-czytanki.pl/", "https://pierwsze-czytanki.pl/regulamin/",
                      "https://pierwsze-czytanki.pl/nauczyciel/", "https://example.com/?app=1"] {
                reguly[a] = Konfig.wAplikacji(URL(string: a)!)
            }
            wyniki["w_aplikacji"] = reguly
            // bramka rodzica: strona otwiera się dopiero po dobrej odpowiedzi, „Anuluj” i zła odpowiedź zostawiają w aplikacji
            await js("gzOpenTeraz('/regulamin/')")
            await pauza(3)
            wyniki["bramka_przed_strona"] = vc?.presentedViewController is UIAlertController
            await zrzut("bramka_rodzica")
            vc?.dismiss(animated: false)
            vc?.poBramce(false, regulamin)
            await pauza(1)
            wyniki["po_anuluj_bez_safari"] = vc?.presentedViewController == nil
            await js("gzOpenTeraz('/regulamin/')")
            await pauza(3)
            let pierwsze = BramkaRodzica.ostatnieZadanie
            odpowiedz("1", regulamin)
            await pauza(2)
            wyniki["po_zlej_nowa_bramka"] = vc?.presentedViewController is UIAlertController
            await zrzut("bramka_po_zlej_odpowiedzi")
            wyniki["zadania"] = [pierwsze?.tekst ?? "brak", BramkaRodzica.ostatnieZadanie?.tekst ?? "brak"]
            odpowiedz(String(BramkaRodzica.ostatnieZadanie?.wynik ?? 0), regulamin)
            await pauza(3)
            wyniki["okno_safari"] = vc?.presentedViewController is SFSafariViewController
            await zrzut("regulamin_w_oknie_safari")
            vc?.dismiss(animated: false)
            await pauza(1)
            let obca = URL(string: "https://example.com/")!
            await js("location.href='https://example.com/'")
            await pauza(3)
            wyniki["bramka_obca_domena"] = vc?.presentedViewController is UIAlertController
            odpowiedz(String(BramkaRodzica.ostatnieZadanie?.wynik ?? 0), obca)
            await pauza(3)
            wyniki["okno_safari_obca_domena"] = vc?.presentedViewController is SFSafariViewController
            wyniki["adres_aplikacji_po"] = vc?.webView.url?.absoluteString ?? ""
            vc?.dismiss(animated: false)

        case "plik":
            // przycisk wyboru nagrania głosu (Strefa rodzica): jakie okno pokaże system
            await js("document.getElementById('recIn').click()")
            await pauza(2.5)
            await zrzut("wybor_nagrania")

        default:
            zdarzenie("nieznany_scenariusz", scenariusz)
        }
        zapiszRaport()
        try? "1".write(to: katalog.appendingPathComponent("koniec.txt"), atomically: true, encoding: .utf8)
    }

    // MARK: - Pomocnicze

    private func odpowiedz(_ tekst: String, _ url: URL) {
        guard let vc = self.vc else { return }
        BramkaRodzica.odpowiedzWTescie(tekst, nad: vc) { [weak vc] tak in vc?.poBramce(tak, url) }
    }

    private static let stanStrony = """
    (()=>{const w=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT);let t=[],n;
      while(n=w.nextNode()){const e=n.parentElement;if(!e||e.closest('script,style,template,svg'))continue;
        if(document.documentElement.classList.contains('iosapp')&&e.closest('.iosnie'))continue;t.push(n.textContent)}
      const z=(t.join(' ').match(/Android|Google Play|Play Store|Chrome/gi)||[]);
      const ekr=document.querySelector('.app > section.screen:not([hidden])');
      return JSON.stringify({adres:location.href,ua:navigator.userAgent,
        iosapp:(typeof IOSAPP!=='undefined')&&IOSAPP===true,klasa_iosapp:document.documentElement.classList.contains('iosapp'),
        appv:(typeof APPV!=='undefined')?APPV:null,zakazane_slowa:z,share:typeof navigator.share==='function',
        sw_api:'serviceWorker' in navigator,sw_kontroluje:!!(navigator.serviceWorker&&navigator.serviceWorker.controller),
        ekran:ekr?ekr.id:null,zapytania_do_atrapy_bazy:window.__czSB||0,szer:innerWidth,wys:innerHeight,
        bezpieczne_gora:getComputedStyle(document.documentElement).getPropertyValue('--sat')||null})})()
    """

    private func raport(_ nazwa: String) async {
        guard let w = vc?.webView else { return }
        do {
            let r = try await w.evaluateJavaScript(Self.stanStrony)
            wyniki[nazwa] = (r as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? String(describing: r)
        } catch {
            wyniki[nazwa] = "blad: \(error.localizedDescription)"
        }
    }

    private func js(_ kod: String) async {
        guard let w = vc?.webView else { return }
        do { _ = try await w.evaluateJavaScript(kod + ";0") } catch { zdarzenie("blad_js", "\(kod.prefix(60)): \(error.localizedDescription)") }
    }

    private func jsAsync(_ kod: String) async -> Any {
        guard let w = vc?.webView else { return "brak okna" }
        do {
            let r = try await w.callAsyncJavaScript(kod, arguments: [:], in: nil, contentWorld: .page)
            if let s = r as? String, let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) { return o }
            return String(describing: r)
        } catch { return "blad: \(error.localizedDescription)" }
    }

    private func zrzut(_ nazwa: String) async {
        krok += 1
        let n = krok
        try? nazwa.write(to: katalog.appendingPathComponent("krok-\(n).txt"), atomically: true, encoding: .utf8)
        let ok = await czekaj(do: 45) { FileManager.default.fileExists(atPath: self.katalog.appendingPathComponent("zrzut-\(n).txt").path) }
        if !ok { zdarzenie("brak_zrzutu", nazwa) }
    }

    private func pauza(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

    private func czekaj(do sekund: Double, _ warunek: @escaping () -> Bool) async -> Bool {
        let koniec = Date().addingTimeInterval(sekund)
        while Date() < koniec {
            if warunek() { return true }
            await pauza(0.3)
        }
        return warunek()
    }

    private func zapiszRaport() {
        let r: [String: Any] = ["scenariusz": scenariusz, "zdarzenia": zdarzenia, "wyniki": wyniki,
                                "urzadzenie": UIDevice.current.model, "system": UIDevice.current.systemVersion]
        if let d = try? JSONSerialization.data(withJSONObject: r, options: [.prettyPrinted, .sortedKeys]) {
            try? d.write(to: katalog.appendingPathComponent("raport.json"))
        }
    }
}
#endif
