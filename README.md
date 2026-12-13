# JARA 1.3.0 – Zarządzanie projektami

Baza: pełna wersja 1.2.0. Identyfikator aplikacji bez zmian, build 21. Bez nowych kont i zależności.

- W projekcie: Kanban (Do zrobienia, W toku, Oczekuję, Zablokowane, Wykonane), przeciąganie i menu przenoszenia; blokady wynikają z zależności, a nie z ręcznie ustawianego statusu.
- W edytorze zapisanego zadania: „Checklisty, zależności i czas pracy”. Dodawanie, odhaczanie i usuwanie kroków. Checklista nie jest obowiązkową bramką zakończenia.
- Zależności między istniejącymi zadaniami, także z różnych projektów. Odrzucanie cykli. Usunięty poprzednik pozostaje blokadą aż do usunięcia zależności. Nie można zakończyć otwartego zablokowanego zadania. Ponowne otwarcie poprzednika blokuje otwarte zadania zależne, bez ponownego otwierania wykonanych.
- Licznik czasu: jeden aktywny naraz, zapis sesji, zatrzymanie po zakończeniu, oczekiwaniu lub blokadzie. Czas zegarowy obejmuje zamknięcie aplikacji. Brak ręcznej edycji sesji; usunięcie zadania usuwa jego historię czasu.
- Gantt: planowany start lub termin minus lead time; bez obu przyjęcie 30 minut przed terminem. Zadania bez terminu osobno. Bez automatycznego przesuwania harmonogramu.
- Raport projektu: ukończone, zaległe, czas pracy, blokady, następne działania według pilności. Plan dnia nie planuje zablokowanych obowiązków.
- Nowe wystąpienie zadania cyklicznego dziedziczy tekst checklisty, lecz nie odhaczenia, sesje ani zależności poprzedniego wystąpienia.

Weryfikacja: 377/377 lokalnych kontroli logiki (28 nowych), parsowanie Swift, YAML, integralność ZIP. Brak Xcode w środowisku testowym; nie zweryfikowano kompilacji, interfejsu SwiftUI, drag & drop ani działania na iPhonie. Nie zmieniano integracji ChatGPT. Instalacja nadal przez GitHub Actions i Sideloadly; nie odinstalowuj poprzedniej aplikacji przed wykonaniem kopii.

---

# JARA AI Native 1.2.0 — Aktywna asystentka

Pełna paczka źródłowa z 1.1.0, build 20, identyfikator `pl.jara.personal.native` bez zmian. iOS 17+. Bez nowych kont, usług, modeli i zależności.

## Nowości
- Centrum dowodzenia → Aktywna asystentka. Widok zagrożonych terminów, zaległych kontroli odpowiedzi, proponowanego planu pracy, zbieżnych godzin oraz przygotowania do najbliższych spotkań. Lokalny odczyt głosowy planu i agendy; bez ChatGPT.
- Zadania cykliczne: codziennie, pon.–pt., co tydzień, co miesiąc. Wybierz dzień/godzinę i cykl w edytorze zadania. Przy oznaczeniu jako wykonane tworzony jest następny przyszły termin; stare wystąpienie zachowuje datę wykonania. Nie tworzy się zaległych kopii ani duplikatu po ponownym otwarciu starego wystąpienia. Następne wystąpienie zachowuje tytuł, właściciela, projekt, priorytet i lead time, ale nie kopiuje notatek ani statusu oczekiwania. Zakończenie przed terminem nadal przesuwa na następny cykl. W krótkich miesiącach termin jest ostatnim dniem miesiąca, a później wraca do pierwotnego dnia. Zmiana daty może ustalić nowy dzień cyklu. Zatrzymanie cyklu: usuń powtarzanie z bieżącego otwartego wystąpienia. Dni robocze nie wykluczają świąt.
- Rytm dnia: opcjonalne poranne i popołudniowe lokalne powiadomienia o wybranej godzinie, codziennie lub pon.–pt. Domyślne godziny 08:00 i 15:30; oba przełączniki początkowo wyłączone. Treść powiadomień jest ogólna; raport oblicza się po otwarciu aplikacji. Wymaga zgody iOS; dostarczenie zależy od systemu, trybu skupienia i limitów lokalnych powiadomień. Nie jest to wykonywanie AI w tle.
- Plan dnia: od 08:00 (lub bieżącej godziny) do ustawionego końca pracy, domyślnie 16:00. Sortowanie wg pilności, zadania oczekujące oddzielnie. Lead time traktowany jako czas bloku; przy braku danych szacunek 30 min. Spotkanie rezerwuje 30 min, ponieważ baza nie przechowuje rzeczywistej długości. Zadania niemieszczące się w planie są osobno. Plan nie zmienia terminów i nie dodaje niczego do kalendarza Apple. Zbieżność wykrywa identyczny zapisany czas przyszłego terminu/spotkania, a nie wszystkie możliwe konflikty.
- Agenda: lista najbliższych spotkań z liczbą nieomówionych tematów i odczytem przygotowania na podstawie powiązanych danych.

## Testy
349 kontroli logiki PASS, w tym 30 nowych. Swift na Linux: kompilacja logiki i parsowanie kodu aplikacji i widżetu. Nie wykonano kompilacji Xcode, testów interfejsu na iPhonie, dostarczenia powiadomień, ani połączenia z ChatGPT. Przed aktualizacją zabezpiecz dane; nie odinstalowuj aplikacji. Zobacz KOMPILACJA_CI.md.

---

# JARA AI Native 1.1.0 — Wygoda codzienna i integracja z iPhonem

Pełna paczka źródłowa z 1.0.0. Identyfikator `pl.jara.personal.native` bez zmian, build 19, iOS 17+. Bez nowych kont, usług, modeli i zależności.

## Nowości
- Centrum dowodzenia → Szybka notatka / Notatka głosowa; także menu +. Nagranie wykorzystuje istniejący mechanizm zapisu i wznawiania. Po ręcznym zakończeniu lokalna transkrypcja wypełnia edytowalną notatkę, którą zatwierdzasz i opcjonalnie łączysz z zadaniem lub planem spotkania. Audio pozostaje w Rozmowach. Po przerwaniu można wznowić transkrypcję i utworzyć notatkę z dowolnej rozmowy. Nie ma stałego nasłuchiwania.
- Skróty App Intents: otwieranie pulpitu dnia, nowej notatki i notatki głosowej. Nie uruchamiają mikrofonu ani nie zapisują treści bez potwierdzenia. Rozpoznawanie polskich fraz przez Siri zależy od obsługi języka/systemu; skróty można uruchamiać ręcznie w aplikacji Skróty. Wymaga weryfikacji po podpisaniu IPA.
- Kalendarz Apple: wybór zadania z terminem albo przyszłego spotkania i systemowy edytor EKEventEditViewController. Użytkownik potwierdza zapis, wybiera kalendarz i może zmienić szczegóły. Zadanie dzienne jest całodniowe, termin godzinowy ma domyślną długość 15 minut, spotkanie 30 minut (edytowalne). Jest to eksport pojedynczych wydarzeń, nie synchronizacja; powtórzenie może utworzyć duplikat. Do kalendarza przekazywany jest tytuł oraz termin, nie transkrypcje.
- Więcej → Face ID / prywatność: opcjonalna blokada interfejsu po przejściu do tła, uwierzytelnienie przy użyciu Face ID lub kodu iPhone'a. Nie zatrzymuje sesji nagrania; niezapisane formularze mogą zostać zamknięte przy blokadzie. Powiadomienia i systemowe kopie danych podlegają ustawieniom iOS. To nie jest dodatkowe szyfrowanie ani gwarancja ochrony podglądu wszystkich ekranów systemowych.
- Więcej → Bezpieczeństwo danych: import TAR wytworzonego przez JARĘ. Sprawdza nagłówki, długość, zwykłe pliki, nazwy, duplikaty, indeks i obecność mediów. Rozpakowuje do osobnego katalogu; zamiana bazy dopiero po weryfikacji i ręcznym potwierdzeniu. Poprzedni katalog zachowany do oddzielnego eksportu i ręcznego usunięcia. Przy awarii między przeniesieniami przywraca katalog przy uruchomieniu. Import zastępuje bazę, nie scala; wcześniejsze snapshoty indeksu z importowanego archiwum nie są reaktywowane, a nowe tworzą się przy kolejnych zapisach. Kopie z aktywnym dziennikiem nagrania są odrzucane. Wymagane dodatkowe miejsce na rozpakowanie i ewentualny eksport. TAR nie jest szyfrowany; suma kontrolna nagłówka nie weryfikuje zawartości audio ani zdjęć. Weryfikuj przywrócone nagrania na urządzeniu. Nie importuj jedynej kopii rzeczywistych danych bez niezależnej kopii bezpieczeństwa.
- Opcjonalny widżet WidgetKit (mały i średni): bez App Groups, bez tytułów zadań i innych prywatnych danych. Średni zawiera skróty do dnia, notatek, głosu i zadań. W GitHub Actions wybierz `include_widget` tylko do osobnej próby. Domyślna kompilacja nie zawiera rozszerzenia, aby ograniczyć problemy z Sideloadly; nie potwierdzono możliwości podpisania rozszerzenia na używanym koncie.

## Testy
319 kontroli logiki PASS (32 nowe). Swift na Linux: logika, parsowanie kodu aplikacji i widżetu. Nie wykonano kompilacji Xcode, testów iOS, autoryzacji kalendarza, Face ID, Siri, widżetu, rzeczywistego importu na iPhonie ani integracji ChatGPT. Testy archiwum nie potwierdzają odtwarzalności plików audio. Najpierw testuj na danych przykładowych: eksport, edycja, import, porównanie i osobny eksport poprzednich danych. Zobacz KOMPILACJA_CI.md.

---

# JARA AI Native 0.9.0 — Pamięć długoterminowa

Pełna paczka źródłowa z 0.8.0. Identyfikator `pl.jara.personal.native`, build 17. Bez nowych kont, modeli i zależności. Dane pozostają w dotychczasowym formacie Stored.

## Nowości
- Centrum dowodzenia → Pamięć JARY (także Więcej i menu czatu). Wspólna wyszukiwarka lokalna dla zadań, notatek, odbytych spotkań, transkrypcji, planowanych spotkań i projektów. Obejmuje również zachowane zadania wykonane, notatki i projekty archiwalne. Usunięte rekordy nie są odzyskiwane.
- Wyszukiwanie słów i prostych odmian polskich (bez znaków diakrytycznych, heurystyka prefiksów), filtry typu źródła i osób zapisanych w danych, ranking dopasowania i daty. Maks. 60 wyników. Cała transkrypcja jest przeszukiwana, nie tylko początek; wyświetla się dopasowany fragment. Nie jest to wyszukiwanie semantyczne ani rozpoznawanie tożsamości. Wydajność dużych baz na iPhonie wymaga sprawdzenia.
- Szczegóły źródła z przejściem do oryginału, powiązania w obu kierunkach z istniejących identyfikatorów oraz wspólnego projektu. Nie wymyśla relacji między osobami i zadaniami. Zapisane analizy spotkań należy traktować jako analizy, nie niezależnie zweryfikowane fakty.
- Zapytaj Jarę na podstawie źródeł: maks. 12 wyników do wyboru, domyślnie nic nie jest zaznaczone. Po potwierdzeniu do ChatGPT trafia tylko pytanie oraz tytuły, rodzaje, daty i wybrane fragmenty (do 900 znaków na fragment), nie audio ani cała baza. Odpowiedź ma instrukcję odróżniania historycznych decyzji, aktualnych statusów i sprzecznych zapisów; lista [S1], [S2] prowadzi do faktycznie przesłanych źródeł. Trafność twierdzeń AI nie jest automatycznie weryfikowana. Odpowiedź jest widoczna podczas sesji, nie jest jeszcze zapisywana w historii czatu. Integracja wymaga działającego połączenia ChatGPT i dostępnych limitów.
- Wyszukiwarka nie zmienia zadań ani notatek bez ręcznej edycji. Zachowane poprzednie funkcje w kodzie; brak nowej migracji.

## Testy i ograniczenia
248 kontroli logiki PASS (26 nowych), parsowanie Swift na Linux, konfiguracja YAML i integralność ZIP. Nie wykonano kompilacji Xcode, rzeczywistych testów iOS, benchmarków dużych baz ani komunikacji z ChatGPT. Testy nie potwierdzają rzeczywistej jakości odpowiedzi AI i rozpoznawania mówców. Przykładowy test urządzenia: utwórz zadanie, notatkę powiązaną z nim, projekt i spotkanie; zakończ zadanie, zarchiwizuj notatkę; wyszukaj hasło z odmianą, odfiltruj osobę, otwórz źródła i sprawdź relacje. Zaznacz tylko niepoufne fragmenty przed pytaniem AI, porównaj odpowiedź z oryginałem. Sprawdź zapis po restarcie i dotychczasowe nagrywanie.

Instalacja: najpierw kopia danych z działającej aplikacji, nie odinstalowuj starej wersji; GitHub Desktop Fetch/Pull, podmiana plików wraz z `.github`, Commit/Push, GitHub Actions → Run workflow → IPA → Sideloadly z dotychczasowym identyfikatorem i kontem. Nie potrzeba dodatkowej rejestracji.

---

# JARA AI Native 0.8.0 — Inteligentne spotkania

Pełna paczka źródłowa z 0.7.0. Identyfikator `pl.jara.personal.native`, build 16, dotychczasowe sposoby kompilacji i instalacji. Bez nowych kont i zależności.

## Nowości
- Rozmowa → Uczestnicy i agenda: dodawanie imion, odsłuch oznaczonych czasem próbek, ręczne przypisywanie mówcy, edycja i podział wypowiedzi, filtr nieoznaczonych. Nowa transkrypcja Apple korzysta ze znaczników czasu słów i tworzy krótkie fragmenty do ok. 5,5 s; Whisper i starsze checkpointy używają fragmentów do 25 s, które można ręcznie dzielić. Tekst bez checkpointu wymaga ponownej transkrypcji. Ponowna transkrypcja usuwa wcześniejsze etykiety, nie nagranie. Oryginalny tekst pozostaje osobny od edytowanego dialogu.
- Eksperymentalne grupowanie akustyczne: porównanie cech widma krótkich próbek 0,8–8 s, lokalnie, bez dodatkowego modelu. Jest to heurystyka podobieństwa, a nie zweryfikowana diaryzacja. Może mylić osoby, dzielić głos jednej osoby na kilka grup lub nie znaleźć grup. Nie rozpoznaje tożsamości, nie zapisuje wzorców biometrycznych, nie przypisuje nazw automatycznie. Próbki dłuższe, ciche lub pojedyncze mogą pozostać bez grupy. Grupę można przypisać do osoby po odsłuchu i potwierdzeniu, bez nadpisywania wcześniej oznaczonych wypowiedzi. Limit 2500 fragmentów w jednej analizie. Wymaga testów z rzeczywistymi głosami.
- Powiązanie nagrania z planowanym spotkaniem. Tematy agendy i ręcznie oznaczone wypowiedzi można osobno, opcjonalnie dołączyć do eksportu tekstu do ChatGPT. Audio i cechy akustyczne nie są przekazywane w tym eksporcie. Zachowany ręczny eksport/import JSON V1 oraz zgodność starszych odpowiedzi bez pola agenda.
- Analiza agendy proponuje stan, ustalenie i cytat. Brak cytatu w oryginalnym tekście powoduje stan Nieustalone. Nawet przy znalezionym cytacie użytkownik weryfikuje wniosek. Tylko potwierdzony stan Omówiono odhacza oryginalną notatkę. Raport pozostaje przy odbytym spotkaniu. Nie tworzy automatycznie nowych terminów dla nieomówionych tematów.
- Edycja osoby odpowiedzialnej w podglądzie proponowanych zadań, wybór uczestnika, zachowanie zatwierdzania i wykrywania duplikatów. Nowe zadania dziedziczą projekt powiązanego spotkania, jeśli został ustawiony. Istniejące nie są nadpisywane.

## Testy i ograniczenia
222 kontrole logiki PASS (24 nowe), składnia wszystkich plików Swift sprawdzona na Linux. Testy akustyczne sprawdzają syntetyczny sygnał i matematykę grupowania, NIE skuteczność odróżniania realnych mówców. Nie wykonano kompilacji Xcode, testów interfejsu iOS, odsłuchu na urządzeniu, transkrypcji z Apple Speech lub Whisper, rzeczywistej analizy ChatGPT ani testów nagrywania. Nie ma jeszcze pełnej diaryzacji ani automatycznego rozpoznawania nazwanych osób pomiędzy spotkaniami.

Test na iPhonie: nagraj za zgodą 2–3 osoby, wykonaj transkrypcję Apple; porównaj próbki z tekstem, przetestuj podział i grupowanie, popraw wszystkie błędne etykiety. Zapisz i uruchom aplikację ponownie. Zaplanuj spotkanie z dwoma tematami, powiąż nagranie i włącz eksport agendy oraz rozmówców. Zweryfikuj cytaty i zaznacz jeden temat jako omówiony, drugi pozostaw bez potwierdzenia. Zapisz i sprawdź oryginalne notatki oraz projekt. Sprawdź eksport bez dołączania agendy i imion, a także starsze pliki danych. Nie przekazuj poufnych treści bez uprawnień.

Instalacja: najpierw kopia danych z działającej aplikacji, nie odinstalowuj starej wersji; GitHub Desktop Fetch/Pull, podmiana plików wraz z `.github`, Commit/Push, GitHub Actions → Run workflow → IPA → Sideloadly z dotychczasowym identyfikatorem i kontem. Dostępność maszyn GitHub i działanie Xcode pozostają niepotwierdzone.

---

# JARA AI Native 0.7.0 — Centrum dowodzenia

Pełna aktualizacja na bazie archiwum 0.6.7. Identyfikator aplikacji `pl.jara.personal.native`, zapis lokalny i dotychczasowe mechanizmy nagrywania, odzyskiwania oraz transkrypcji zachowane. Numer kompilacji 15. Nie potrzeba nowych kont ani usług.

## Nowości
- Zakładka Dzisiaj: podsumowanie otwartych, pilnych i oczekujących zadań, najważniejsze własne sprawy według dotychczasowej pilności, kontrola odpowiedzi, nadchodzące spotkania z liczbą nieomówionych tematów, skróty do nagrywania, czatu, notatek i projektów. Przycisk odczytu odprawy dnia korzysta z lokalnej syntezy mowy i nie wymaga AI; jest wyłączony podczas nagrania lub przetwarzania. Sugestie są regułowe, nie generowane przez ChatGPT.
- Zadania: pole osoby/dostawcy, niezależny status oczekiwania, data od kiedy oczekujesz, opcjonalny termin kontroli odpowiedzi. Oczekujące sprawy pozostają otwarte, ale nie zajmują listy zadań do podjęcia na pulpicie. Po otrzymaniu odpowiedzi przesuń wiersz w widoku Oczekuję na i wybierz Odpowiedź lub wyłącz oczekiwanie w edytorze. Nie oznacza to automatycznie wykonania zadania.
- Przypomnienia lokalne: osobne powiadomienia o terminie zadania (jak wcześniej) i terminie kontroli odpowiedzi. Przesunięcie terminu aktualizuje powiadomienia, zakończenie lub usunięcie zadania usuwa oczekujące powiadomienia. Jeśli termin kontroli minął, sprawa jest oznaczona na pulpicie zamiast ustawiania powiadomienia w przeszłości. Powiadomienia zależą od zgody i systemu iOS; nie zastępują kontroli listy.
- Projekty: utworzenie, zmiana nazwy/opisu, archiwizacja bez usuwania danych, postęp obliczany z liczby wykonanych i wszystkich przypisanych zadań. Ręczne powiązanie zadań, notatek, planowanych i przeanalizowanych spotkań. Jedno zadanie/notatka/spotkanie może mieć jeden projekt. Można tworzyć zadania, notatki i planowane spotkania bezpośrednio w projekcie. Ponowna analiza spotkania zachowuje jego projekt. Przypisanie nie zmienia automatycznie projektu powiązanych elementów.
- Opcjonalny kontekst czatu obejmuje nowe metadane zadań. Czat nadal nie wykonuje sam poleceń, komunikacja z ChatGPT pozostaje eksperymentalna. Nowe pola są opcjonalne w JSON, starsze dane nie wymagają ręcznej migracji.

## Instalacja i testy
1. Wyeksportuj kopię danych ze starej działającej wersji, jeżeli jest taka możliwość. Nie usuwaj aplikacji z iPhone'a.
2. GitHub Desktop: Fetch/Pull origin. Skopiuj wszystkie pliki wraz z ukrytym katalogiem `.github` do istniejącego repozytorium. Commit i Push origin.
3. GitHub Actions → Zbuduj JARA IPA → Run workflow (w razie problemów wybierz inne macOS). Możesz najpierw uruchomić osobną diagnostykę bez kompilacji. Pobierz artefakt IPA i zainstaluj przez Sideloadly z dotychczasowym identyfikatorem i kontem.
4. Test na iPhonie: dodaj projekt i przypisz zadanie, notatkę, planowane i odbyte spotkanie; sprawdź postęp po zakończeniu zadania. Ustaw kontrolę odpowiedzi za kilka minut, potwierdź wyświetlenie powiadomienia po zablokowaniu telefonu. Zmień termin i zweryfikuj, że stary nie wywołuje powiadomienia. Sprawdź odebranie odpowiedzi, ponowne otwarcie i usunięcie zadania. Sprawdź nagrywanie i odzyskiwanie danych według instrukcji 0.6.7. Sprawdź działanie po ponownym uruchomieniu aplikacji.

198 wierszy PASS w testach logiki (21 nowych względem 0.6.7) oraz kontrola składni wszystkich plików Swift na Linux. Nie wykonano kompilacji Xcode, testów interfejsu SwiftUI, dostarczenia powiadomień na urządzeniu, prób nagrywania ani integracji ChatGPT. Nie zmieniano środowisk GitHub; ich dostępność nadal może blokować kompilację. Automatyczna diaryzacja, Siri i automatyczne przypomnienia o planowanych spotkaniach nie są częścią tego wydania. Kopia danych nadal nie jest szyfrowana i import archiwum pozostaje do wdrożenia.

---

## Wcześniejsza dokumentacja (historyczna)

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

## 0.6.7 — bezpieczeństwo i odzyskiwanie (13.12.2026)
- Dwie rotacyjne kopie poprzedniego poprawnego indeksu JSON. Przy uszkodzeniu indeksu próba przywrócenia poprawnej kopii; uszkodzony plik zostaje zachowany. Gdy odzyskanie się nie powiedzie, zapis jest blokowany, a eksport dostępny.
- Dziennik nagrania zapisuje identyfikator sesji, pliki, kolejność i przerwy. Po nieoczekiwanym zamknięciu odzyskane fragmenty są widoczne w Rozmowach. Nie gwarantuje odzyskania niezamkniętego kontenera audio ani dźwięku z okresu przerwania. Po wymuszonym zamknięciu aplikacji nagrywanie nie uruchamia się samoczynnie; użytkownik uruchamia je ponownie.
- Więcej → Bezpieczeństwo danych: eksport lokalnych plików JSON, M4A i JPG do archiwum TAR, strumieniowo. Zapisz/udostępnij do Plików albo na komputer. Bez tokenów Keychain i modeli. Kopia nie jest szyfrowana i może zawierać dane poufne. Import zewnętrznej kopii w aplikacji nie jest jeszcze dostępny. Kopie indeksu nie przywracają usuniętych plików audio/zdjęć.
- Osobny workflow diagnostyczny GitHub, bez nowego konta. Zachowano warianty macOS i Apple-only.
- Identyfikator aplikacji bez zmian. Testy logiki i parsowanie Swift wykonano na Linux; Xcode, instalacja, odtwarzanie odzyskanych nagrań oraz eksport w iOS wymagają sprawdzenia na urządzeniu.

## 1.0.0 – Osobista asystentka (baza 0.9.0)

- Dzisiaj → Osobista asystentka: polecenia lokalne lub opcjonalna propozycja ChatGPT. Głosowe polecenie nagrane w RecordView po transkrypcji trafia do ekranu propozycji. W trybie lokalnym istniejące zadanie wybieramy z listy albo podajemy jego dokładny tytuł. Jedno polecenie na raz. Niejednoznaczne dopasowanie nie zmienia danych.
- Dodanie zadania, zmiana terminu, zakończenie, ponowne otwarcie, oczekiwanie/kontrola odpowiedzi, otrzymanie odpowiedzi, notatka samodzielna lub powiązana z zadaniem. AI otrzymuje tekst polecenia, datę/strefę i tytuł wybranego zadania po potwierdzeniu wysyłki. Proponuje jeden ograniczony JSON; nie ma dostępu do funkcji zapisu. Zmiany wymagają potwierdzenia, a przestarzałe propozycje są odrzucane. Nie ma poleceń trwałego usuwania danych.
- Raport dzienny/ostatnich 7 dni kalendarzowych, udostępnianie tekstu i odczyt głosowy; od teraz przy zamknięciu zadania zapisywana jest data ukończenia. Dawne zadania bez tej daty nie są przypisywane do okresu. Usunięte zadania nie są liczone. Nie jest to pełny dziennik zdarzeń.
- Przygotowanie do spotkań: otwarte tematy agendy, zadania i ostatnie decyzje powiązanego projektu, odczyt głosowy. Polecenia lokalne: „Raport tygodniowy”, „Przygotuj mnie do jutrzejszego spotkania”.
- Powiadomienie o najpóźniejszym rozpoczęciu zadania (termin minus lead time) przy zapisie/edycji zadania, jeżeli chwila jest w przyszłości i zadanie nie oczekuje na odpowiedź. Ustawienia iOS oraz limit oczekujących powiadomień mają zastosowanie. Istniejące nieedytowane zadania nie są automatycznie ponownie planowane przy aktualizacji.
- Przykład: „Przesuń Wycenić procesory na piątek do 12:00” (dokładny tytuł); „Zanotuj: czekam na ofertę” (wybierz zadanie, jeśli ma to być aktualizacja).
- 287 zaliczonych kontroli logiki (39 nowych); parsowanie wszystkich plików Swift. Brak Xcode/iPhone w środowisku testowym; nie potwierdzono kompilacji, obsługi mikrofonu, rzeczywistych powiadomień, integracji ChatGPT ani jakości rozpoznawania mówców. Nie jest to podpisane IPA. Brak nowych usług, zależności i kont. Integracja ChatGPT pozostaje eksperymentalna. Nie ma stałego nasłuchiwania w tle, autonomicznego wykonywania poleceń ani automatycznego cyklicznego raportowania.
