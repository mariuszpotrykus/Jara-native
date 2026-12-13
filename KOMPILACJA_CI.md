# JARA 1.3.0 — tylko GitHub i Sideloadly

Nie trzeba zakładać nowych kont. Zaktualizuj repozytorium (w tym ukryty katalog `.github`). Commit i Push. Plik `codemagic.yaml` ze starszej paczki nie jest potrzebny; można go usunąć.

## Najpierw diagnostyka (gdy maszyna nie startuje)
Actions → **Diagnostyka JARA bez kompilacji iOS** → Run workflow → wybierz maszynę. Zadanie Linux sprawdza logikę niezależnie od macOS; zadanie macOS sprawdza wyłącznie przydzielenie maszyny oraz dostępność Xcode. Nie tworzy IPA. Jeśli macOS nie wystartuje i pojawi się błąd hostowanego runnera, nie jest to dowód błędu aplikacji.

## Właściwa kompilacja
Actions → **Zbuduj JARA IPA** → Run workflow → wybierz `macos-26-intel`, `macos-26`, `macos-15-intel` albo `macos-15`. Nowy push domyślnie wybiera `macos-26-intel`. Nie używaj Re-run na starym uruchomieniu, bo używa poprzedniej konfiguracji. W trybie awaryjnym `apple_only` pomija WhisperKit i zostawia rozpoznawanie Apple. Po udanej kompilacji pobierz IPA, podpisz i zainstaluj przez Sideloadly tak jak dotychczas. Nie odinstalowuj istniejącej aplikacji. Jeśli błąd jest w Xcode, pobierz artefakt `JARA-build-diagnostics`.

Dostępności runnera ani poprawnej kompilacji Xcode nie można zagwarantować na podstawie testów linuksowych. Paczka nie zawiera gotowej IPA.

Wersja bieżąca: 1.3.0. Diagnostyka obejmuje także ActiveAssistantLogic.swift i ProjectManagementLogic.swift. Bez zmian identyfikatora aplikacji.

## Opcjonalny widżet
Najpierw skompiluj standardową paczkę z `include_widget = false`. Gdy działa, osobno przetestuj `include_widget = true` (artefakt z końcówką `-Widget`). Rozszerzenie wymaga podpisania przez Sideloadly; na koncie używanym do sideloadingu może być niedostępne. Nie usuwaj działającej aplikacji w celu testowania widżetu. Skróty Siri/App Intents wymagają sprawdzenia po instalacji. W aplikacji Skróty można też użyć akcji Otwórz URL z `jara-personal://note`, `jara-personal://voice`, `jara-personal://today`, `jara-personal://tasks`, `jara-personal://meeting` lub `jara-personal://calendar`. Linki otwierają ekran, nie zapisują danych ani nie uruchamiają mikrofonu bez ręcznego polecenia.

