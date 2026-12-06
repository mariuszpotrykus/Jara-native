# JARA AI Native 0.1

Prototyp iOS 17+, SwiftUI. Bez serwera, konta API i płatnego AI. Kod źródłowy, nie gotowa IPA. Pierwszą kompilację wykonuje GitHub Actions. Nie zastępuje istniejącej PWA.

## Budowanie (Windows)
1. Rozpakuj ZIP. Utwórz **nowe publiczne repozytorium** `jara-native` w GitHub, bez README. Nie wgrywaj plików do dotychczasowego repozytorium PWA. Publiczne będą wyłącznie źródła, nie nagrania.
2. Zainstaluj Git for Windows (https://git-scm.com/download/win). Otwórz folder rozpakowanej paczki, kliknij prawym przyciskiem myszy i wybierz Git Bash Here. Wykonaj polecenia, podstawiając rzeczywisty adres nowego repozytorium:
```
git init -b main
git add .
git commit -m "JARA Native 0.1"
git remote add origin https://github.com/TWOJ_LOGIN/jara-native.git
git push -u origin main
```
Jeśli Git wymaga konfiguracji tożsamości, ustaw własną nazwę i adres e-mail (można użyć adresu noreply GitHub). Logowanie wykonaj w oficjalnym oknie GitHub. Nie umieszczaj hasła, tokenu ani danych rozmów w repozytorium. Alternatywnie użyj GitHub Desktop i opublikuj folder jako publiczne repozytorium; upewnij się, że `.github/workflows/build.yml` został przesłany.
3. GitHub → nowe repozytorium → Actions → Zbuduj JARA IPA. Jeśli nie uruchomi się automatycznie, wybierz Run workflow. Po udanym zadaniu otwórz jego stronę i w Artifacts pobierz JARA-Native-0.1. Rozpakuj pobrany ZIP, wewnątrz będzie niepodpisany plik IPA.
4. Zainstaluj SideStore zgodnie z https://docs.sidestore.io/docs/installation/prerequisites oraz https://docs.sidestore.io/docs/installation/install . Wymaga jednorazowego przygotowania PC, kabla i konta Apple, a później odświeżania podpisu co 7 dni. Nie przekazuj nikomu pliku parowania ani danych logowania. Po konfiguracji otwórz IPA w SideStore (My Apps → + → plik IPA). Zawsze korzystaj z oficjalnych źródeł. Jeśli kompilacja lub instalacja się nie powiedzie, zachowaj komunikat błędu.

## Test na iPhonie
- Wyraź zgodę na mikrofon. Nagraj 10 s przed blokadą i 30 s przy blokadzie. Odblokuj i zakończ. W Rozmowach odsłuchaj całość. Powtórz z trybem samolotowym. Sprawdź, czy nagranie istnieje po ponownym otwarciu aplikacji.
- Dodaj zadanie z terminem za 2 minuty, zezwól na powiadomienia i zablokuj ekran. Sprawdź powiadomienie. Odhaczenie zadania anuluje oczekujące powiadomienie; ponowne otwarcie zadania w 0.1 nie planuje go ponownie.
- W rozmowie możesz uruchomić eksperymentalną transkrypcję Apple; aplikacja wymusza tryb on-device i odmawia, gdy nie jest obsługiwany. Polski może być niedostępny. Nie ma jeszcze WhisperKit, automatycznego wykrywania zadań, synchronizacji ani ciągłej analizy AI w tle.
- Nagranie może być przerwane przez połączenie telefoniczne lub system. Nie zakładaj bezawaryjnego nagrywania przez wiele godzin.

## Prywatność
Zapis lokalny w sandboxie aplikacji, z ochroną plików iOS, bez zewnętrznych usług. Eksport jest ręczny poprzez systemowe Udostępnij. Kopie systemowe iCloud mogą obejmować dane, zależnie od konfiguracji telefonu. Testuj na niepoufnych rozmowach, nagrywaj za wiedzą rozmówców. Nie usuwaj aplikacji bez eksportu danych; nie wdrożono jeszcze kopii całej bazy ani migracji z PWA.

## Stan weryfikacji
Sprawdzono składnię Swift przez parser Linux; nie jest to kompilacja SDK iOS. Wymaga udanego uruchomienia workflow i testów na urządzeniu. Nie utworzono ani nie opublikowano repozytorium w imieniu użytkownika.
