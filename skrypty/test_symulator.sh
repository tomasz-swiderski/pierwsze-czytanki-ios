#!/bin/bash
# Test powłoki iOS w symulatorze (Mac w chmurze, GitHub Actions). Użycie:
#   skrypty/test_symulator.sh <ścieżka do Czytanki.app> <katalog wyników> "<nazwa urządzenia>" <przedrostek> <scenariusze...>
# Scenariusze: offline_pierwszy start pulpit dzwiek linki plik offline (opis w Czytanki/TrybTestu.swift).
# offline_pierwszy instaluje aplikację od nowa i blokuje domenę; offline blokuje domenę bez reinstalacji (kopia z service workera).
set -u
APP="$1"; OUT="$2"; NAZWA="$3"; PRE="$4"; shift 4
BUNDLE=pl.pierwszeczytanki.app
DOMENY="pierwsze-czytanki.pl www.pierwsze-czytanki.pl"
mkdir -p "$OUT"

RUNTIME=$(xcrun simctl list runtimes -j | python3 -c "import json,sys;r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']];print(sorted(r,key=lambda x:[int(p) for p in x['version'].split('.')])[-1]['identifier'])")
TYP=$(xcrun simctl list devicetypes -j | python3 -c "import json,sys;n=sys.argv[1];print([d['identifier'] for d in json.load(sys.stdin)['devicetypes'] if d['name']==n][0])" "$NAZWA")
DEV=$(xcrun simctl create "test-$PRE" "$TYP" "$RUNTIME")
echo "Urządzenie: $NAZWA ($RUNTIME) $DEV"
xcrun simctl boot "$DEV"
xcrun simctl bootstatus "$DEV" -b >/dev/null
# polski język i region jak u rodzica w Polsce
xcrun simctl spawn "$DEV" defaults write -g AppleLanguages -array pl-PL
xcrun simctl spawn "$DEV" defaults write -g AppleLocale -string pl_PL
xcrun simctl status_bar "$DEV" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true

zablokuj() {
  sudo cp /etc/hosts /tmp/hosts.kopia
  for d in $DOMENY; do printf "127.0.0.1 %s\n::1 %s\n" "$d" "$d" | sudo tee -a /etc/hosts >/dev/null; done
  sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true
  echo "  domena zablokowana"
}
odblokuj() {
  [ -f /tmp/hosts.kopia ] && sudo cp /tmp/hosts.kopia /etc/hosts
  sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true
  echo "  domena odblokowana"
}
zainstaluj() {
  xcrun simctl uninstall "$DEV" "$BUNDLE" 2>/dev/null || true
  xcrun simctl install "$DEV" "$APP"
}

scenariusz() {
  local S="$1"
  xcrun simctl terminate "$DEV" "$BUNDLE" 2>/dev/null || true
  local DATA; DATA=$(xcrun simctl get_app_container "$DEV" "$BUNDLE" data)
  local T="$DATA/Documents/test"
  rm -rf "$T"; mkdir -p "$T"
  echo "== $PRE $S"
  xcrun simctl launch "$DEV" "$BUNDLE" -czTest "$S" >/dev/null
  if [ "$S" = "start" ]; then sleep 0.6; xcrun simctl io "$DEV" screenshot --type=png "$OUT/$PRE-start-00-ekran_startu.png" >/dev/null 2>&1; fi
  local n=1 koniec=$((SECONDS + 150))
  while [ $SECONDS -lt $koniec ]; do
    if [ -f "$T/krok-$n.txt" ]; then
      local nazwa; nazwa=$(cat "$T/krok-$n.txt")
      sleep 1.2
      xcrun simctl io "$DEV" screenshot --type=png "$OUT/$PRE-$S-$(printf %02d $n)-$nazwa.png" >/dev/null 2>&1
      echo "  zrzut $n: $nazwa"
      touch "$T/zrzut-$n.txt"
      n=$((n + 1))
      # offline_pierwszy: po zrzucie ekranu braku sieci odblokowujemy domenę i dajemy znak aplikacji
      if [ "$S" = "offline_pierwszy" ] && [ "$nazwa" = "brak_sieci" ]; then odblokuj; touch "$T/siec.txt"; fi
    fi
    [ -f "$T/koniec.txt" ] && break
    sleep 0.3
  done
  [ -f "$T/koniec.txt" ] || echo "  UWAGA: scenariusz $S nie skończył się w czasie"
  cp "$T/raport.json" "$OUT/$PRE-$S.json" 2>/dev/null || echo "  UWAGA: brak raportu $S"
  xcrun simctl terminate "$DEV" "$BUNDLE" 2>/dev/null || true
}

for S in "$@"; do
  case "$S" in
    offline_pierwszy) zainstaluj; zablokuj; scenariusz "$S"; odblokuj ;;
    offline)          zablokuj; scenariusz "$S"; odblokuj ;;
    *)                xcrun simctl get_app_container "$DEV" "$BUNDLE" >/dev/null 2>&1 || zainstaluj; scenariusz "$S" ;;
  esac
done

xcrun simctl spawn "$DEV" log show --last 15m --style compact --predicate 'process == "Czytanki"' > "$OUT/$PRE-dziennik.txt" 2>/dev/null || true
xcrun simctl shutdown "$DEV" || true
xcrun simctl delete "$DEV" || true
