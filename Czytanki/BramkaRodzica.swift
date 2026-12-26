import UIKit

/// Bramka rodzica (App Store, kategoria „Dla dzieci”, wytyczna 1.3): zanim otworzy się cokolwiek poza aplikacją,
/// dorosły rozwiązuje losowe zadanie. Pyta sama aplikacja, za każdym razem, i nie ma ustawienia, które to wyłącza.
/// Wejścia do Strefy rodzica i systemowego „Udostępnij” pilnuje takie samo zadanie w aplikacji na stronie.
@MainActor
enum BramkaRodzica {
    /// Znacznik w User-Agent: strona widzi, że o wyjście pyta aplikacja, i nie pyta drugi raz.
    nonisolated static let znacznikUA = "BramkaRodzica/1"

    struct Zadanie: Equatable {
        let a: Int
        let b: Int
        var wynik: Int { a * b }
        var tekst: String { "\(a) × \(b)" }

        static func losowe() -> Zadanie { Zadanie(a: Int.random(in: 13...19), b: Int.random(in: 6...9)) }

        func pasuje(_ odpowiedz: String?) -> Bool {
            Int((odpowiedz ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) == wynik
        }
    }

    /// Pokazuje zadanie. `gotowe(true)` tylko po dobrej odpowiedzi; zła odpowiedź daje nowe zadanie, „Anuluj” zostawia w aplikacji.
    static func zapytaj(nad vc: UIViewController, poBledzie: Bool = false, gotowe: @escaping (Bool) -> Void) {
        let zadanie = Zadanie.losowe()
        #if DEBUG
        ostatnieZadanie = zadanie
        #endif
        let wstep = poBledzie ? "To nie ten wynik. Spróbuj jeszcze raz." : "Za chwilę otworzy się strona poza aplikacją."
        let okno = UIAlertController(title: "Dla rodzica", message: "\(wstep)\n\nIle to \(zadanie.tekst)?", preferredStyle: .alert)
        okno.addTextField { pole in
            pole.keyboardType = .numberPad
            pole.textAlignment = .center
            pole.placeholder = "Wynik"
            pole.accessibilityLabel = "Wynik"
        }
        okno.addAction(UIAlertAction(title: "Anuluj", style: .cancel) { _ in gotowe(false) })
        let dalej = UIAlertAction(title: "Dalej", style: .default) { [weak vc, weak okno] _ in
            odpowiedz(okno?.textFields?.first?.text, na: zadanie, nad: vc, gotowe: gotowe)
        }
        okno.addAction(dalej)
        okno.preferredAction = dalej
        vc.present(okno, animated: true)
    }

    private static func odpowiedz(_ tekst: String?, na zadanie: Zadanie, nad vc: UIViewController?, gotowe: @escaping (Bool) -> Void) {
        if zadanie.pasuje(tekst) { gotowe(true); return }
        guard let vc else { gotowe(false); return }
        zapytaj(nad: vc, poBledzie: true, gotowe: gotowe)
    }

    #if DEBUG
    /// Tylko test w symulatorze: zadanie, które jest teraz na ekranie.
    static var ostatnieZadanie: Zadanie?

    /// Tylko test w symulatorze: zamyka okno i przekazuje odpowiedź tą samą drogą co przycisk „Dalej”.
    static func odpowiedzWTescie(_ tekst: String, nad vc: UIViewController, gotowe: @escaping (Bool) -> Void) {
        guard let zadanie = ostatnieZadanie, vc.presentedViewController is UIAlertController else { return }
        vc.dismiss(animated: false) { odpowiedz(tekst, na: zadanie, nad: vc, gotowe: gotowe) }
    }
    #endif
}
