# Pierwsze Czytanki na iPhone'a i iPada

Powłoka aplikacji Pierwsze Czytanki (https://pierwsze-czytanki.pl) do App Store: okno WebKit z aplikacją ze strony,
ekran startu, ekran braku internetu, praca bez sieci (App-Bound Domains), strony spoza aplikacji w oknie Safari,
lektor także przy wyciszonym telefonie. Treść aplikacji jest na stronie, nie w tym repozytorium.

- `project.yml`: projekt Xcode (XcodeGen: `xcodegen generate`).
- `Czytanki/`: kod aplikacji, Info.plist, plik prywatności, ikona.
- `Czytanki/TrybTestu.swift`: test w symulatorze, tylko w budowie Debug (z atrapą bazy, bez zapisów w bazie aplikacji).
- `skrypty/test_symulator.sh` i `.github/workflows/ios-symulator.yml`: budowa i test w symulatorze iPhone'a i iPada.

© Tomasz Świderski (Feel it)
