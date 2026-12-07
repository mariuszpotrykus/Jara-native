# JARA AI Native 0.2

Aktualizacja istniejącej natywnej aplikacji iOS 17+, SwiftUI. Bez płatnego API. Nadal ten sam identyfikator aplikacji `pl.jara.personal.native`. Modele danych mają wyłącznie nowe pola opcjonalne, aby odczytywać dane 0.1. Zachowaj kopie nagrań przed aktualizacją; instaluj aktualizację na istniejącą aplikację z tym samym kontem i identyfikatorem, nie usuwaj starej aplikacji.

## Aktualizacja przez GitHub Desktop (Windows)
1. Rozpakuj ZIP. Otwórz istniejące repozytorium Jara-native w GitHub Desktop -> Repository -> Show in Explorer.
2. Skopiuj **zawartość** rozpakowanej paczki do katalogu repozytorium, ze zgodą na zastąpienie plików. Nie usuwaj katalogu `.git`. Upewnij się, że także `.github/workflows/build.yml` został zaktualizowany.
3. GitHub Desktop: wpisz `JARA Native 0.2` jako Summary, Commit to main, Push origin.
4. GitHub -> Actions -> najnowszy przebieg -> po zielonym wyniku pobierz artefakt `JARA-Native-0.2`, rozpakuj ZIP i zainstaluj IPA tą samą metodą co 0.1. Nie zmieniaj identyfikatora aplikacji w instalatorze. Zachowanie danych zależy od sposobu podpisywania i instalowania.

## Nowości
- Polecenie głosowe na ekranie Słuchaj lub ikona mikrofonu w Zadaniach. Kliknij, powiedz komendę, kliknij Zakończ i analizuj. Apple Speech wymusza transkrypcję na urządzeniu (pl-PL); wymaga dostępności lokalnego rozpoznawania i uprawnień.
- Polecenia: `Dodaj zadanie wycenić obudowy jutro o 10`, `Przypomnij mi za godzinę zadzwonić do Firmao`, `Pokaż zadania`, `Co mam dzisiaj do zrobienia?`, `Pokaż rozmowy`.
- Zakończ i analizuj: zapis rozmowy, transkrypcja, propozycje zadań. Możesz także tylko zapisać nagranie i później w Rozmowach użyć Wykryj zadania, także dla starych transkrypcji. Polecenia głosowe także są zapisywane lokalnie w historii nagrań.
- Propozycje wymagają zatwierdzenia; tytuł, dzień i godzina są edytowalne. Przypomnienia tylko dla przyszłych dat z godziną i po udzieleniu zgody na powiadomienia. Dzień bez godziny nie ustawia przypomnienia. Zadania z identycznym tytułem (po uproszczeniu znaków) i terminem są pomijane.
- Filtr dzisiejszych zadań na ekranie Zadania, przełączany ikoną kalendarza.

## Ograniczenia i testy
Parser wykorzystuje reguły językowe, nie model LLM; może mylić rozmówców, intencje, nazwy, daty i formy gramatyczne. Nie obsługuje wszystkich dat kalendarzowych, swobodnych komend ani rozpoznawania hasła w tle. Długie nagrania mogą nie zostać przetworzone przez Apple Speech; oryginał pozostaje zapisany. Nagrywanie wyłącznie za wiedzą rozmówców. Przerwania systemowe mogą zakończyć sesję. Brak wbudowanego Whispera w tej wersji.
Testy parsera: `swiftc Jara/TaskParser.swift Tests/main.swift -o /tmp/jara-tests && /tmp/jara-tests`. CI uruchamia testy przed kompilacją IPA. Kontrola składni Swift i testy parsera wykonane w Linux; kompilacja pełnej aplikacji oraz testy na iPhonie wymagają GitHub Actions i urządzenia.
