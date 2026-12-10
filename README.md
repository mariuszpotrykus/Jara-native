# JARA AI Native 0.6.6 — wybór terminu w kalendarzu

Aktualizacja pełna na bazie 0.6.2. Zachowany identyfikator aplikacji, konfiguracja macos-15, nagrywanie, transkrypcja i integracja ChatGPT.

## Nowości
- Zadania → Kalendarz: miesiąc z poniedziałkiem jako pierwszym dniem tygodnia, liczba zadań i kolor najwyższego priorytetu, wybór dnia, edycja i dodawanie zadania z wybraną datą, sekcja bez terminu, filtry statusu i priorytetu oraz wyszukiwarka. Kalendarz jest wewnętrzny, nie synchronizuje się z Apple Calendar.
- Zadania: szybki wybór Otwarte / Wykonane / Wszystkie, domyślnie ukryte wykonane; można je ponownie otworzyć. Usunięcie pojedynczego zadania lub wszystkich wykonanych wymaga potwierdzenia. Usuwane są również przypomnienia i nieużywane zdjęcia źródłowe. Opisy spotkań pozostają. Usunięcie zadania jest trwałe, a nowa analiza może ponownie je zaproponować.
- Czat: dymki po obu stronach, pole wiadomości na dole, przewijanie, odczyt głosowy odpowiedzi, historia lokalna, opcje kontekstu, komunikaty błędów i przywracanie pytania do edycji. Skrót z ekranu Słuchaj i dotychczasowe wejście Więcej → Porozmawiaj z Jarą. Do modelu wysyłane jest do 12 poprzednich wiadomości (maks. 6000 znaków każda); kontekst zadań i spotkań jest opcjonalny. Poprzednie wiadomości mogą zawierać wcześniej udostępnione dane. Wyczyść historię, aby nie przekazywać ich w następnych pytaniach. Historia nie jest historią aplikacji ChatGPT. Brak automatycznej zmiany zadań przez czat.

## Aktualizacja
1. GitHub Desktop: Fetch origin, Pull origin przed kopiowaniem.
2. Skopiuj wszystkie pliki wraz z .github do istniejącego repozytorium Jara-native.
3. Commit i Push origin; Actions → najnowsza kompilacja → Artifacts → IPA.
4. Zainstaluj przez Sideloadly z tym samym kontem i identyfikatorem. Nie odinstalowuj starej wersji; wykonaj kopię ważnych danych.

## Testy i ograniczenia
145 zaliczonych asercji testowych na Linux (14 nowych), kontrola składni Swift. Nie wykonano kompilacji Xcode, testów interfejsu iOS ani rzeczywistej komunikacji z kontem OpenAI. Mechanizm sieciowy 0.6.2 bez zmian; udane logowanie nie potwierdza działania zapytań. W razie błędu skorzystaj z ręcznego eksportu/importu. Model i uprawnienia konta mogą wymagać ponownego pobrania listy modeli.

Test na iPhonie: przejdź do kalendarza, dodaj zadanie na wybrany dzień i zmień jego datę; sprawdź ukrycie/ponowne otwarcie i usuwanie wykonanych zadań na danych próbnych; wyślij dwa nieszkodliwe pytania do czatu, zamknij i uruchom aplikację, sprawdź historię. Ochrona danych: lokalny zapis w istniejącym pliku stanu, nie przesyłaj poufnych treści bez uprawnień.

---

## Dokumentacja wcześniejszych wersji

# JARA AI Native 0.6.2 — obsługa SSE bez Content-Type

Poprawka na bazie kompletnej 0.6.1. Oficjalny DevKit Sign in with ChatGPT dopuszcza prawidłowy strumień SSE bez nagłówka Content-Type: https://github.com/openai/sign-in-with-chatgpt-devkit/blob/main/packages/local/src/responses.ts . Wersja 0.6.1 odrzucała takie odpowiedzi HTTP 200. Teraz brak nagłówka dopuszcza odczyt, ale nadal wymagane są poprawne zdarzenia i response.completed. Jawnie niezgodny typ pozostaje odrzucany. Rozszerzono bezpieczną diagnostykę. Bez zmiany logowania, modelu, identyfikatora aplikacji, danych ani rozliczeń. Brak automatycznej ponownej próby i płatnego fallbacku.

Test na iPhonie: po aktualizacji wyłącz dołączanie zadań i spotkań, wyślij krótkie niepoufne pytanie. Jeśli błąd pozostaje, przekaż wyświetlony komunikat, bez tokenów lub danych spotkań. Nie potwierdzono, że brak nagłówka był jedyną przyczyną. Nie przeprowadzono kompilacji Xcode ani testu rzeczywistego konta.

# JARA AI Native 0.6.1 — poprawka odbioru ChatGPT

Aktualizacja pełna na bazie 0.6. Zachowuje identyfikator aplikacji, format danych i pęk kluczy. Nie odinstalowuj starej wersji; wykonaj kopię ważnych nagrań. Zmiana dotyczy odbioru SSE oraz diagnostyki HTTP, nie logowania. Nie wymaga nowego klucza API i nie wprowadza płatnej ścieżki awaryjnej.

## Test na iPhonie
1. Zainstaluj przez Sideloadly z tym samym kontem i identyfikatorem. W razie potrzeby pobierz modele z konta ponownie.
2. Więcej → Połącz ChatGPT → Wyślij próbne zapytanie. Oczekiwany tekst: JARA połączona.
3. W panelu Jara wyłącz dołączanie zadań i spotkań i zapytaj o prostą rzecz.
4. Gdy pojawi się błąd, zanotuj HTTP, format, kod i ID zapytania. Nie udostępniaj tokenów ani haseł.

## Weryfikacja
121 testów logiki na Swift/Linux (108 dotychczasowych + 13 nowych), kontrola składni Swift. Nie wykonano kompilacji Xcode ani testu na rzeczywistym koncie. Przyczyna błędu użytkownika nie jest jeszcze potwierdzona. Poprawka eliminuje potencjalne łączenie zdarzeń SSE przy odczycie linii, zachowuje puste separatory i rozróżnia błędy HTTP od błędów strumienia. Diagnostyka nie zapisuje treści odpowiedzi ani danych uwierzytelniających. Odpowiedź jest akceptowana tylko po response.completed.

---

# JARA AI Native 0.6 — eksperymentalne Sign in with ChatGPT

Kompletna aktualizacja na bazie 0.5. Identyfikator aplikacji i format bazy danych bez zmian. Nie odinstalowuj starej wersji; zachowaj kopię ważnych danych. Kompilacja przez GitHub Actions (macos-15); IPA instaluj tym samym kontem i ustawieniami w Sideloadly.

## Pierwszy test (bez danych firmowych)
1. Więcej → Połącz ChatGPT (eksperyment). Przed logowaniem sprawdź ustawienia użycia planu i kredytów w ChatGPT; aplikacja nie może samodzielnie zagwarantować, że serwer nie zużyje posiadanych kredytów. Nie kupuje kredytów i nie ma płatnego klucza API ani płatnego fallbacku.
2. Continue with ChatGPT → przejdź do logowania. Loguj się tylko w oficjalnym systemowym oknie OpenAI; nie wpisuj hasła do JARY. Wybierz konto i udziel zgody na wykorzystanie planu (nie tylko tożsamości).
3. Po powrocie do JARY sprawdź komunikat. Jeśli jest zgoda na plan, wybierz „Pobierz modele z konta”, wybierz dostępny model i „Wyślij próbne zapytanie”. Oczekiwany tekst: JARA połączona.
4. Jeśli test przejdzie, otwórz zapisaną transkrypcję → Analiza ChatGPT → Analizuj bezpośrednio w ChatGPT. Potwierdź udostępnienie tekstu. Wynik przechodzi przez istniejący importer, sprawdzanie identyfikatora, cytatów i duplikatów. Zatwierdź zadania i zapisz spotkanie. Analogicznie w Zadania → + → Zdjęcia, zrzuty lub tekst po lokalnym odczycie OCR. Oryginalny dźwięk i zdjęcia nie są wysyłane przez integrację 0.6.
5. Więcej → Porozmawiaj z Jarą: zadaj pytanie, opcjonalnie dołącz do 100 zadań i 10 opisów spotkań. Odpowiedź można odsłuchać. To pytania niezależne, bez automatycznych zmian danych, bez ciągłego czuwania i bez historii wieloturowej.
6. Jeżeli logowanie lub test nie zadziała, skopiuj komunikat statusu bez URL, kodu, tokenów, adresu e-mail i haseł. Nadal działa ręczny eksport/import z wersji 0.5. Nie próbuj wklejać tokenu z przeglądarki do aplikacji.

## Ograniczenia i bezpieczeństwo
- Oficjalny wariant dla aplikacji osobistych/lokalnych wykorzystuje dynamiczną rejestrację i callback HTTP 127.0.0.1. Wersja 0.6 eksperymentalnie uruchamia ten wariant na iOS z ASWebAuthenticationSession i lokalnym listenerem; nie potwierdzono, czy iOS/Sideloadly pozwoli na całą ścieżkę. Standardowa integracja mobilna to osobna ścieżka rejestracji klienta i HTTPS Universal Links, nie została wdrożona. Jeśli iOS nie odbierze callbacku, po 180 sekundach próba zostanie anulowana. Nie zakładamy, że logowanie działa na telefonie przed testem.
- OAuth: losowe state, nonce, PKCE S256, wymiana kodu z właściwym client_id, sprawdzenie RS256/JWKS, issuer, audience, expiry i nonce, kontrola scope chatgpt.tokens.use.direct. Tokeny w Keychain, bez logów i bez synchronizacji z OneDrive. Jedno konto w tym prototypie; brak przełączania workspace/kont. Odświeżanie tokenu przed żądaniem i wylogowanie z próbą odwołania sesji; w razie niepowodzenia wylogowania zdalnego odłącz aplikację w ustawieniach ChatGPT.
- Publiczny endpoint Responses API, store=false, stream=true. Brak automatycznego zakupu kredytów, automatycznych powtórek zapytań lub płatnego fallbacku. Limity i dostępność zależą od przyznanych uprawnień, planu i wybranego modelu. Ręczne polecenia głosowe, nagrywanie i transkrypcja pozostają jak w 0.5. Chat nie ma automatycznego dostępu do historii i pamięci konta ChatGPT.
- Przesyłanie danych do OpenAI tylko po potwierdzeniu. Nagrania i obrazy pozostają w telefonie; przesyłany jest tekst oraz opcjonalnie wskazany kontekst zadań. Nie jest to pełny audyt bezpieczeństwa. Testuj wyłącznie na danych niepoufnych.

## Kontrola
108/108 testów logiki na Linuxie (93 z 0.5 i 15 nowych: callback, stan, uprawnienie, kodowanie, DER, żądanie, strumień i błąd limitu). Kontrola składni wszystkich Swift zaliczona. Nie wykonano kompilacji iOS, testu Security/Keychain, przeglądarki, faktycznego OAuth ani żądania OpenAI z kontem użytkownika. Nie ma gwarancji zgodności integracji z iOS. W CI nowe testy weryfikowane przed kompilacją IPA.

Dokumentacja: https://developers.openai.com/siwc/token-sharing-open-source/sign-in ; https://developers.openai.com/siwc/token-sharing-open-source/models-and-inference ; https://developers.openai.com/siwc/native-mobile ; https://developers.openai.com/siwc/token-sharing-open-source/profiles-and-sessions ; https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations .

---

## Dokumentacja 0.5 (zachowana)

# JARA AI Native 0.5 — zadania ze zdjęć

Aktualizacja kompletna, na bazie 0.4.1. Zachowano identyfikator `pl.jara.personal.native`, nagrania, transkrypcję, spotkania, integrację ChatGPT, priorytety, sortowanie i filtry. Przed aktualizacją zabezpiecz ważne dane; podpisuj tym samym kontem i identyfikatorem.

## Nowość 0.5: zadania ze zdjęć, zrzutów i tekstu
1. Zadania → + → Zdjęcia, zrzuty lub tekst.
2. Zrób zdjęcie albo wybierz do 8 zdjęć z galerii. Możesz także wkleić tekst.
3. Apple Vision lokalnie odczytuje tekst; aplikacja proponuje proste zadania. Ustaw datę wiadomości, jeżeli terminy są względne. W razie potrzeby popraw tekst i użyj „Wygeneruj zadania lokalnie”.
4. Zaznacz właściwe propozycje, popraw tytuły, terminy i priorytety. Niepewne zadania pozostają odznaczone. Lokalny mechanizm nie jest modelem językowym i może pominąć zadanie albo błędnie ustalić jego kontekst. Złożony mail przekaż do ChatGPT.
5. Opcjonalnie skopiuj tekst i instrukcję do ChatGPT, a następnie wklej odpowiedź w sekcji 3. Format JARA_AI_PHOTO_RESULT_V1, odrębny od analizy spotkania. Identyfikator zmienia się po edycji źródła lub daty. Lista dotychczasowych zadań jest opcjonalna.
6. Zapisz. Zatwierdzone zadania mają źródło Zdjęcie lub Tekst; można je filtrować i wyszukiwać również po treści źródła. Dotknij zadania → Otwórz zdjęcia i tekst, by wrócić do źródła.

Zdjęcia są zapisywane lokalnie jako JPEG o boku do 2600 px (nie pełne oryginały), raz na zatwierdzoną partię. Usunięcie ostatniego powiązanego zadania usuwa pliki zdjęć. Bez osobnego modelu AI i bez płatnego API. Wysyłka tekstu do ChatGPT wymaga internetu, Twojej zgody i uprawnień do udostępniania treści. Brak automatycznej komunikacji zwrotnej bez API. Nie ma jeszcze rozszerzenia udostępniania z galerii do Jary ani importu PDF.

## Kontrola wersji 0.5
- 93 testy logiki Swift (74 dotychczasowe i 19 nowych), wykonane na Linuxie; wszystkie zaliczone.
- Kontrola składni wszystkich plików Swift: zaliczona. Nie wykonano kompilacji iOS ani testu aparatu, galerii, OCR, powiadomień lub UI na fizycznym iPhonie. Wymaga kompilacji GitHub Actions i testu użytkownika. Języki OCR wybierane według obsługi na danym urządzeniu, z preferencją polskiego i angielskiego.
- Instalacja: GitHub Desktop → Fetch/Pull origin przed kopiowaniem → zastąp pliki repozytorium → Commit to main `JARA Native 0.5` → Push origin → Actions → Artifacts `JARA-Native-0.5` → rozpakuj IPA → Sideloadly. Nie odinstalowuj starej wersji.

---

## Dokumentacja funkcji 0.4.1 (zachowane)


Aktualizacja istniejącej 0.3. Zachowano identyfikator `pl.jara.personal.native`, katalog Documents/Jara, plik state.json, transkrypcję Apple/Whisper oraz mechanizm nagrywania. Nowe pole `meetings` jest opcjonalne, więc poprzedni stan danych jest odczytywany bez migracji destrukcyjnej. Przed aktualizacją zabezpiecz ważne nagrania; nie usuwaj aplikacji.

## Nowa zakładka Zadania (0.4.1)
- Wyszukiwanie tekstowe bez rozróżniania wielkości liter i polskich znaków, również w powiązanym tytule i kontekście spotkania, terminie, priorytecie, statusie i źródle zadania. Wszystkie wpisane słowa muszą pasować.
- Sortowanie w obu kierunkach według priorytetu, terminu, kolejności utworzenia i nazwy. Zadania bez terminu są na końcu przy sortowaniu terminów. Dla starszych zadań bez daty utworzenia używana jest zapisana kolejność listy, bez wymyślania daty. Wybrany sposób sortowania jest zapamiętywany.
- Filtry łączone: status (wszystkie, otwarte, wykonane), termin (dowolny, zaległe, dzisiaj, jutro, najbliższe 7 dni włącznie z dzisiaj, przyszłe, bez terminu, z terminem), priorytet oraz źródło (ręczne, głosowe, spotkanie, nieznane). Liczniki pokazują wszystkie otwarte, pilne i zaległe; lista podaje liczbę widocznych zadań. Filtry można wyczyścić.
- Cztery priorytety: niski, normalny, wysoki, pilny. Wybierz trzy kropki przy zadaniu, aby szybko zmienić priorytet, lub stuknij tytuł, aby edytować zadanie, termin i stan wykonania. Priorytet dostępny także przy tworzeniu i zatwierdzaniu zadań głosowych i z ChatGPT. Istniejące zadania nie są zmieniane przez import spotkania.
- Nowe zadania mają opcjonalny priorytet, datę utworzenia i źródło. Stare zachowują dane; domyślny priorytet normalny, źródło nieznane (chyba że powiązano je ze spotkaniem). Termin obejmujący tylko dzień staje się zaległy następnego dnia. Zmiana tytułu, terminu lub statusu aktualizuje przypomnienia systemowe; ponowne otwarcie zadania z przyszłym terminem przywraca przypomnienie. Priorytet nie zmienia terminu powiadomienia.
- Format JARA_AI_RESULT_V1 zachowano: nowe opcjonalne pole `priority` przyjmuje `low`, `normal`, `high`, `urgent`. Brak pola oznacza normalny priorytet (lub zapisany priorytet już istniejącego zadania).
- Testy logiki nie zastępują kompilacji i testów SwiftUI oraz powiadomień na iPhonie. Weryfikacja obejmuje osiem trybów sortowania, kombinacje filtrów, wyszukiwanie, zgodność starszych danych oraz import i utrwalanie priorytetu. 

## Jak korzystać
1. Nagraj rozmowę i zakończ z transkrypcją (działający mechanizm 0.3). Przy dłuższych nagraniach pozostaw ekran odblokowany podczas transkrypcji. Wznawianie postępu pozostaje dostępne.
2. Rozmowy → wybierz spotkanie → Przekaż tekst do analizy do ChatGPT. Jeżeli masz starszą ukończoną transkrypcję, możesz od razu użyć jej do eksportu. Niepełna transkrypcja z zapisanym postępem nie jest eksportowana jako pełna rozmowa.
3. Opcjonalnie włącz „Dołącz zapisane zadania” (domyślnie wyłączone ze względu na prywatność). Następnie udostępnij tekst. Jeśli ChatGPT nie jest widoczny w systemowym menu, kliknij Kopiuj tekst i instrukcję, otwórz ChatGPT i wklej wiadomość. Nie ma połączenia API ani automatycznego wysyłania bez zgody użytkownika.
4. ChatGPT otrzymuje pełny tekst, datę, identyfikator i instrukcję JARA_AI_EXPORT_V1. Zwraca JSON JARA_AI_RESULT_V1. Skopiuj cały blok JSON (akceptowany jest także blok Markdown ```json). Przy bardzo długiej transkrypcji mogą wystąpić limity wiadomości ChatGPT; można wkleić instrukcję i tekst w pliku TXT do tego samego czatu, ale zachowaj identyfikator i poproś o jedną końcową analizę. W aplikacji nie ma automatycznego dzielenia eksportu na wiadomości.
5. Wróć do tego samego nagrania → Wklej ze schowka → Sprawdź analizę. Walidacja sprawdza format, identyfikator nagrania, strukturę, daty oraz tytuły i kontekst zadań. Niepełny JSON jest odrzucany. Nie jest to weryfikacja prawdziwości wszystkich ustaleń.
6. Porównaj propozycje z istniejącymi zadaniami (również wykonanymi). Zadania Mariusza z odnalezionym cytatem są domyślnie zaznaczone; cudze, niepewne i duplikaty nie tworzą się automatycznie. Możesz edytować tytuł i termin, odznaczyć propozycję lub odłączyć błędnie dopasowane zadanie. Powiązanie istniejącego zadania nie zmienia jego tytułu, terminu ani stanu. Przy ponownym imporcie nie twórz niepotrzebnych kopii.
7. Zapisz spotkanie i zatwierdzone zadania. Zapis danych jest atomowy; przypomnienia systemowe dla nowych zadań są planowane po zapisie, tylko przy przyszłym terminie z godziną i po udzieleniu uprawnień. Dzień bez godziny nie ustawia przypomnienia. Spotkania zapisują się także wtedy, gdy nie ma żadnych zadań. Ponowny import tego samego nagrania zastępuje jego opis; zapisane wcześniej zadania pozostają.
8. Zakładka Spotkania: najnowsze na górze; data nagrania, tytuł, opis, decyzje, notatki i zadania (także niezatwierdzone). Wyszukiwarka obejmuje tytuł, datę, opis, decyzje, notatki i treść zadań. Szczegóły pokazują aktualny stan powiązanego zadania oraz link do nagrania.

Zwykłe rozmowy nie uruchamiają już starego parsera zadań. Krótkie polecenia głosowe, głosowe odpowiedzi, powiadomienia i ręczne dodawanie zadań nadal działają jak wcześniej. Nie dodano dodatkowego dużego modelu AI. Dane spotkań pozostają lokalne; tekst wysyłasz do ChatGPT świadomie. Nagrywaj za wiedzą rozmówców; nie przesyłaj poufnych danych bez uprawnień. Daty względne mają być interpretowane według daty nagrania (eksport podaje aktualną strefę urządzenia).

## Aktualizacja przez GitHub Desktop i Sideloadly
1. W Jara-native zrób Fetch origin i Pull origin **przed skopiowaniem plików**, żeby uniknąć konfliktu build.yml. Jeśli masz lokalne zmiany, zabezpiecz je przed zastąpieniem.
2. Repository → Show in Explorer. Rozpakuj ZIP i skopiuj jego zawartość do repozytorium, zastępując pliki. Zachowaj `.git`; skopiuj również `.github`.
3. Commit to main: `JARA Native 0.5` → Push origin.
4. https://github.com/mariuszpotrykus/Jara-native/actions → zielona kompilacja → Artifacts → JARA-Native-0.5. Rozpakuj pobrany ZIP.
5. Sideloadly: użyj tego samego Apple ID i ustawień identyfikatora jak poprzednio; wybierz telefon (Wi-Fi jeżeli wykrywa, w przeciwnym razie USB), przeciągnij IPA i Start. Nie odinstalowuj 0.3.

## Weryfikacja i ograniczenia
- 74 testy Swift wykonane w Linux (48 z 0.4, 26 nowych), w tym import JSON, walidacja terminów, powiązanie z istniejącym zadaniem, odrzucenie pojedynczego słowa, cytaty, zapis/odczyt, ponowny import, sortowanie, wyszukiwanie i zgodność starszych danych. Wszystkie pliki Swift przeszły kontrolę składni.
- Nie wykonano kompilacji Xcode, testów interfejsu na fizycznym iPhonie ani rzeczywistej wymiany z ChatGPT. Menu udostępniania zależy od aplikacji iOS; kopiowanie/wklejanie jest podstawowym wariantem awaryjnym. Nie testowano jakości analizy rzeczywistych rozmów przez ChatGPT.
- Zachowano WhisperKit 0.9.0 i maszynę `macos-15`. Jeśli pełna kompilacja nie przejdzie przez WhisperKit, istnieje dotychczasowy wariant awaryjny Actions → Zbuduj JARA IPA → Run workflow → apple_only = true. Wariant ten ma wyłącznie Apple Speech, ale zachowuje moduł spotkań.
- Nie ma synchronizacji OneDrive ani automatycznego importu odpowiedzi z ChatGPT. Nie jest też możliwa analiza bez internetu w ChatGPT. Nie jest wymagana osobna subskrypcja API, jednak limity konta ChatGPT obowiązują.

## 0.6.4 — notatki osobiste
Notatki lokalne w Więcej, powiązania z zadaniami i planowanymi spotkaniami, historia zadania, agenda z oznaczaniem omówionych tematów, wyszukiwanie, przypinanie i archiwum. Globalne szybkie dodawanie na głównych ekranach. Plan spotkań widoczny w kalendarzu. Opcjonalny kontekst notatek w czacie. Dyktowanie przez klawiaturę iOS. Brak automatycznej diaryzacji, analizy zdjęć jako notatek, przypomnień spotkań i automatycznego porównania agendy z transkrypcją. Testy logiki i parsowanie Swift wykonane na Linux; kompilacja iOS wymaga GitHub Actions.

## 0.6.5 — ciągłość nagrywania i lead time
- Sesja logiczna pozostaje otwarta do ręcznego zakończenia. Przerwania audio zamykają bieżący fragment, nie spotkanie. Wznowienie po końcu przerwania, zmianie trasy audio, resecie usług lub powrocie aplikacji; kontrola co 2 sekundy, gdy iOS pozwala wykonywać kod. Po zakończeniu fragmenty są łączone; przy błędzie pozostają osobno. Po awarii istniejący mechanizm indeksuje zachowane pliki M4A. Nie gwarantuje odzyskania niezakończonego pliku ani wznowienia po wymuszonym zamknięciu aplikacji. Brakujący dźwięk podczas odebrania mikrofonu nie jest odtwarzany.
- Lead time w godzinach zegarowych (0–720), bez kalendarza dni roboczych. Priorytet bazowy jest dolną granicą; automatyczna pilność zależy od terminu minus lead time. Krytyczne i zaległe są na szczycie sortowania; filtr Pilny obejmuje również te stany. Termin bez godziny oznacza koniec dnia. Odświeżanie co 30 sekund podczas działania aplikacji.
- Testy: 155 kontroli logiki i parsowanie Swift; kompilacja Xcode i testy mikrofonu na iOS niewykonane. Testować blokadę, powiadomienia, rozmowę telefoniczną, zmianę Bluetooth, wielokrotne przerwania, ręczne zakończenie podczas przerwy, eksport i transkrypcję po wznowieniu.

### Korekta workflow 0.6.5
Poprawiono nazwę IPA i dodano logi diagnostyczne GitHub Actions (JARA-build-diagnostics). Kod aplikacji bez zmian.


## 0.6.5 FIX ARM64
- GitHub Actions: `macos-15` (Apple Silicon) zamiast `macos-15-intel`.
- Zachowano logi diagnostyczne i dodano informacje o srodowisku.
- Kod aplikacji i numer wersji pozostaja bez zmian.

## 0.6.6 — wygodny termin zadania
- W edytorze: kalendarz graficzny, osobne pole godziny, podgląd pozostałego czasu w dniach/godzinach/minutach. Nadal można zachować zadanie bez terminu albo z terminem całodniowym.
- Opcjonalny czas wykonania: wpisanie godzin bez klikania steppera, skróty 1/3/7 dni. Dotychczasowy format danych i algorytm priorytetów zachowane.
- Baza 0.6.5 FIX ARM64; środowisko macos-15 i diagnostyka bez zmian.
