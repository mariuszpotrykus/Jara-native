# JARA AI Native 0.3 — aktualizacja 0.2

Natywna aplikacja iOS 17+, bez płatnego API. Zachowany bundle ID `pl.jara.personal.native`, katalog Documents/Jara, plik state.json oraz format dotychczasowych nagrań. Zmiany w formacie danych są opcjonalne i zgodne z 0.2. Przed aktualizacją wyeksportuj ważne nagrania (Rozmowy → Eksportuj nagranie); nie usuwaj starej aplikacji.

## Aktualizacja (Windows)
1. W GitHub Desktop wybierz Jara-native i wykonaj Fetch/Pull origin (uwzględnij zmianę workflow na macos-15-intel).
2. Repository → Show in Explorer. Skopiuj zawartość ZIP do katalogu repozytorium, zastępując pliki. Zachowaj `.git` i uwzględnij `.github`.
3. Commit to main: `JARA Native 0.3` → Push origin.
4. https://github.com/mariuszpotrykus/Jara-native/actions → najnowsza kompilacja → Artifacts → JARA-Native-0.3. Rozpakuj ZIP.
5. Sideloadly: ten sam Apple ID i ustawienia identyfikatora jak w 0.2. Wybierz iPhone (Wi-Fi jeżeli sparowany, w przeciwnym razie USB), przeciągnij IPA i Start. Nie odinstalowuj 0.2. Aktualizacja danych zależy od zgodności podpisu/identyfikatora.

## Test na iPhonie
- Więcej → Silnik: Apple (domyślny) lub Whisper Tiny. Model Whisper musi zostać pobrany przy pierwszym użyciu; nie jest zawarty w IPA. Pierwsze uruchomienie może wymagać internetu i wolnego miejsca. Nie używa płatnego API do analizy.
- Rozmowy → otwórz wcześniejsze nagranie → Transkrybuj. Stary tekst jest zastępowany dopiero po ukończeniu nowego przetwarzania. Nagranie źródłowe nie jest modyfikowane.
- Długość fragmentu: 25 s (30 min = 72). Po każdym zakończonym fragmencie stan zapisywany atomowo. Błąd rozpoznania: do trzech prób; następnie komunikat i opcja wznowienia. Apple ma limit czasu 90 s na próbę. Fragmenty zgłoszone przez Apple jako brak mowy mogą być puste. Granice fragmentów mogą przecinać słowa; sprawdź tekst i sugestie.
- Analizuj na aktywnym ekranie. Wstrzymaj analizę i wróć do rozmowy → Wznów transkrypcję. Nie gwarantujemy pracy AI przy blokadzie; zapisany postęp nie wymaga ponownego liczenia wcześniejszych części. Zmiana silnika dotyczy pozostałych części. Przetwarzanie Whispera może potrwać i przy wstrzymaniu kończy bieżącą operację.
- Po zakończeniu pojawiają się propozycje zadań, które zatwierdzasz. Polecenia głosowe oraz „Pokaż zadania” / „Co mam dzisiaj do zrobienia?” odczytują listę (do 15 pozycji). Więcej → Odpowiedzi głosowe pozwala wyłączyć dźwięk.
- Apple i Whisper to silniki mowy, a nie LLM. Analiza zadań jest nadal regułowa. Nie identyfikuje wiarygodnie rozmówców; terminy odnoszą się do daty rozpoczęcia nagrania. Nie nagrywaj poufnych rozmów bez uprawnień i wiedzy rozmówców.

## Weryfikacja
- 22 testy Swift wykonane w Linux: parser (12), podział/wznowienie/migracja (10). Kontrola składni wszystkich plików Swift.
- Nie wykonano kompilacji Xcode, pobrania zależności WhisperKit 0.9.0 ani testu na fizycznym iPhonie. W środowisku przygotowania nie ma SDK iOS ani sieci do GitHuba. Integracja WhisperKit eksperymentalna. Link: https://github.com/argmaxinc/WhisperKit .
- W razie błędu rozwiązywania zależności lub kompilacji WhisperKit: Actions → Zbuduj JARA IPA → Run workflow → apple_only = true. Powstanie awaryjny IPA z dzieleniem nagrań, zapisem postępu i odpowiedziami głosowymi, bez Whispera. W Więcej będzie to jasno oznaczone. Prześlij log błędu pełnej kompilacji.
- GitHub Actions zachowuje macos-15-intel, wybrany po problemach z kolejką wersji 0.2. Nie gwarantuje to dostępności maszyny.
