import UIKit

private func zaokraglona(_ rozmiar: CGFloat, _ waga: UIFont.Weight) -> UIFont {
    let f = UIFont.systemFont(ofSize: rozmiar, weight: waga)
    guard let d = f.fontDescriptor.withDesign(.rounded) else { return f }
    return UIFont(descriptor: d, size: rozmiar)
}

/// Ekran startowy w aplikacji: ten sam co systemowy ekran uruchomienia, widoczny do chwili wczytania Czytanek.
final class EkranStartu: UIView {
    private let krecik = UIActivityIndicatorView(style: .medium)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Konfig.tlo
        let sowa = UIImageView(image: UIImage(named: "SowaStart"))
        sowa.translatesAutoresizingMaskIntoConstraints = false
        krecik.translatesAutoresizingMaskIntoConstraints = false
        krecik.color = Konfig.granat
        krecik.hidesWhenStopped = true
        addSubview(sowa); addSubview(krecik)
        NSLayoutConstraint.activate([
            sowa.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            sowa.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            krecik.centerXAnchor.constraint(equalTo: centerXAnchor),
            krecik.topAnchor.constraint(equalTo: sowa.bottomAnchor, constant: 28),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) nie jest używany") }

    func pokaz() { alpha = 1; isHidden = false; krecik.startAnimating() }

    func ukryj() {
        guard !isHidden else { return }
        UIView.animate(withDuration: 0.25, animations: { self.alpha = 0 }) { _ in
            self.isHidden = true
            self.krecik.stopAnimating()
        }
    }
}

/// Ekran „brak internetu”, gdy Czytanki nie mają jeszcze kopii na urządzeniu (pierwsze uruchomienie bez sieci).
/// Po pierwszym wczytaniu aplikacja działa bez internetu z pamięci urządzenia, więc ten ekran widać rzadko.
final class EkranBrakuSieci: UIView {
    var ponow: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Konfig.tlo

        let sowa = UIImageView(image: UIImage(named: "SowaStart"))
        sowa.contentMode = .scaleAspectFit
        let tytul = UILabel()
        tytul.text = "Brak internetu"
        tytul.font = zaokraglona(28, .bold)
        tytul.textColor = Konfig.granat
        tytul.textAlignment = .center
        tytul.adjustsFontForContentSizeCategory = true

        let opis = UILabel()
        opis.text = "Za pierwszym razem Czytanki potrzebują internetu, żeby zapisać lekcje i nagrania na tym urządzeniu. Potem działają także bez sieci.\n\nWłącz Wi-Fi albo dane komórkowe i spróbuj jeszcze raz."
        opis.font = zaokraglona(18, .regular)
        opis.textColor = Konfig.granat
        opis.textAlignment = .center
        opis.numberOfLines = 0

        var cfg = UIButton.Configuration.filled()
        cfg.title = "Spróbuj ponownie"
        cfg.baseBackgroundColor = Konfig.akcent
        cfg.baseForegroundColor = .white
        cfg.cornerStyle = .capsule
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 28, bottom: 14, trailing: 28)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var b = a; b.font = zaokraglona(20, .bold); return b
        }
        let przycisk = UIButton(configuration: cfg)
        przycisk.accessibilityIdentifier = "ponow"
        przycisk.addAction(UIAction { [weak self] _ in self?.ponow?() }, for: .touchUpInside)

        let stos = UIStackView(arrangedSubviews: [sowa, tytul, opis, przycisk])
        stos.axis = .vertical
        stos.alignment = .center
        stos.spacing = 18
        stos.setCustomSpacing(28, after: opis)
        stos.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stos)
        let szer = stos.widthAnchor.constraint(equalToConstant: 460)
        szer.priority = .defaultHigh
        NSLayoutConstraint.activate([
            szer,
            sowa.widthAnchor.constraint(equalToConstant: 140),
            sowa.heightAnchor.constraint(equalToConstant: 140),
            stos.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            stos.centerXAnchor.constraint(equalTo: centerXAnchor),
            stos.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            stos.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 28),
            stos.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -28),
            opis.leadingAnchor.constraint(equalTo: stos.leadingAnchor),
            opis.trailingAnchor.constraint(equalTo: stos.trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) nie jest używany") }
}
