#!/usr/bin/env python3
"""App Store Connect API dla budowy do TestFlight (GitHub Actions, Mac w chmurze).

Użycie:
  python3 skrypty/asc.py zespol
      Pilnuje, żeby identyfikator aplikacji pl.pierwszeczytanki.app był zarejestrowany u Apple
      (przy pierwszym uruchomieniu go rejestruje), i wypisuje TEAM_ID=<zespół> do $GITHUB_ENV.
      Apple podaje zespół jako „seedId” identyfikatora.
  python3 skrypty/asc.py aplikacja
      Sprawdza, czy w App Store Connect jest rekord aplikacji (zakłada się go ręcznie w panelu;
      API go nie tworzy). Gdy go nie ma: kod wyjścia 2 i komunikat.

Środowisko: ASC_KEY_ID, ASC_ISSUER_ID i ASC_KEY_PATH (ścieżka do pliku AuthKey_<id>.p8).
Wymaga PyJWT z cryptography (workflow instaluje je w osobnym środowisku).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

BUNDLE = "pl.pierwszeczytanki.app"
NAZWA = "Pierwsze Czytanki"
API = "https://api.appstoreconnect.apple.com/v1"


def token() -> str:
    with open(os.environ["ASC_KEY_PATH"], encoding="utf-8") as f:
        klucz = f.read()
    teraz = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": teraz, "exp": teraz + 15 * 60, "aud": "appstoreconnect-v1"},
        klucz,
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def zapytanie(metoda: str, sciezka: str, dane: dict | None = None) -> dict:
    req = urllib.request.Request(
        API + sciezka,
        method=metoda,
        data=json.dumps(dane).encode() if dane is not None else None,
        headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        tresc = e.read().decode("utf-8", "replace")
        print(f"::error::App Store Connect API {metoda} {sciezka}: HTTP {e.code}\n{tresc}", file=sys.stderr)
        if e.code in (401, 403):
            print(
                "::error::Klucz API odrzucony albo bez uprawnień. Sprawdź sekrety ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 "
                "i rolę klucza (Admin) w App Store Connect → Użytkownicy i dostęp → Integracje.",
                file=sys.stderr,
            )
        sys.exit(1)


def zespol() -> None:
    r = zapytanie("GET", f"/bundleIds?filter[identifier]={BUNDLE}&limit=5")
    pasujace = [b for b in r.get("data", []) if b["attributes"].get("identifier") == BUNDLE]
    if pasujace:
        b = pasujace[0]
        print(f"Identyfikator {BUNDLE} już jest (id {b['id']}).", file=sys.stderr)
    else:
        b = zapytanie(
            "POST",
            "/bundleIds",
            {"data": {"type": "bundleIds", "attributes": {"identifier": BUNDLE, "name": NAZWA, "platform": "IOS"}}},
        )["data"]
        print(f"Zarejestrowano identyfikator {BUNDLE} (id {b['id']}).", file=sys.stderr)
    team = b["attributes"].get("seedId")
    if not team:
        print("::error::Apple nie podało zespołu (seedId) przy identyfikatorze aplikacji.", file=sys.stderr)
        sys.exit(1)
    print(f"TEAM_ID={team}")


def aplikacja() -> None:
    r = zapytanie("GET", f"/apps?filter[bundleId]={BUNDLE}&limit=5")
    if not r.get("data"):
        print(
            f"::error::W App Store Connect nie ma jeszcze aplikacji z identyfikatorem {BUNDLE}. "
            "Utwórz ją w panelu (Aplikacje → + → Nowa aplikacja) i uruchom budowę ponownie.",
            file=sys.stderr,
        )
        sys.exit(2)
    a = r["data"][0]
    print(f"Aplikacja w App Store Connect: {a['attributes'].get('name')} (id {a['id']}).", file=sys.stderr)


if __name__ == "__main__":
    {"zespol": zespol, "aplikacja": aplikacja}[sys.argv[1]]()
