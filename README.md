Terenowa Gra

Aplikacja mobilna będąca grą terenową opartą na lokalizacji GPS. Użytkownicy rejestrują swoje aktywności, zdobywają i przejmują terytoria (komórki siatki heksagonalnej H3), zdobywają punkty za dystans oraz przejęte pola, dodają znajomych i rywalizują w rankingach.

Architektura projektu

Projekt składa się z trzech głównych komponentów:

Baza danych: PostgreSQL 16 z rozszerzeniem przestrzennym PostGIS 3.5 (uruchamiana w Dockerze).

Backend (REST API): Aplikacja Spring Boot (Java) udostępniająca API na porcie 8081.

Frontend (Aplikacja mobilna): Aplikacja Flutter (Android) komunikująca się z backendem pod adresem http://10.0.2.2:8081 (dla emulatora Android).

Wymagania wstępne

Docker Desktop (do uruchomienia bazy danych PostgreSQL + PostGIS)

Java (JDK 17+ / 21) oraz Maven (lub wrapper ./mvnw)

Flutter SDK oraz Android Studio (z skonfigurowanym emulatorem Android)

1. Uruchomienie bazy danych (PostgreSQL + PostGIS)

W katalogu głównym projektu (gdzie znajduje się plik compose.yaml) uruchom kontener:

docker compose up -d

Baza danych będzie dostępna pod adresem:

Host: 127.0.0.1

Port: 5433 (mapowany na port 5432 wewnątrz kontenera)

Baza: terenowa_gra

Inicjalizacja schematu bazy danych

Aby utworzyć tabele oraz rozszerzenie PostGIS, zaimportuj plik database_schema.sql:

Linux / macOS / Git Bash:

docker exec -i terenowa-gra-db psql -U terenowa_user -d terenowa_gra < database_schema.sql

Windows PowerShell:

Get-Content database_schema.sql | docker exec -i terenowa-gra-db psql -U terenowa_user -d terenowa_gra

2. Uruchomienie serwera (Backend – Spring Boot)

Przejdź do katalogu z backendem i uruchom aplikację za pomocą Mavena:

Linux / macOS:

cd backend
./mvnw spring-boot:run

Windows:

cd backend
mvnw.cmd spring-boot:run

Serwer uruchomi się domyślnie na porcie 8081.

Uruchomienie testów automatycznych (JUnit + Mockito)

./mvnw test

(W systemie Windows: mvnw.cmd test)

3. Uruchomienie aplikacji mobilnej (Frontend – Flutter)

Przejdź do katalogu z aplikacją Flutter, pobierz zależności i uruchom ją na emulatorze Android:

cd frontend
flutter pub get
flutter run

Uwaga dotycząca adresu serwera: Aplikacja w środowisku deweloperskim korzysta z adresu http://10.0.2.2:8081, który jest aliasem localhost komputera-gospodarza w emulatorze Android. W przypadku uruchamiania na fizycznym urządzeniu należy podmienić ten adres w serwisach sieciowych na lokalny adres IP komputera w sieci Wi-Fi.

Symulowanie lokalizacji na emulatorze

Aby przetestować rejestrowanie tras oraz przejmowanie terytoriów bez wychodzenia w teren, otwórz w emulatorze Android panel Extended Controls (...) → Location i ręcznie ustawiaj kolejne punkty GPS na mapie (lub wczytaj trasę w formacie GPX/KML).

Kluczowe funkcjonalności

Uwierzytelnianie i konto: Rejestracja, logowanie z JWT (accessToken + refreshToken) oraz automatycznym odświeżaniem sesji, weryfikacja adresu e-mail (kod 6-cyfrowy), reset hasła, edycja nazwy użytkownika, adresu e-mail, hasła oraz awatara.

Rejestracja aktywności GPS: Śledzenie trasy z obsługą utraty sygnału GPS (podział na niezależne odcinki segment_number — przerwy w sygnale nie są doliczane do dystansu w linii prostej) oraz lokalnym zapisem offline w przypadku braku dostępu do internetu.

System terytoriów (H3) i punktacja: Rozliczanie aktywności w oparciu o siatkę heksagonalną H3:

+10 pkt za przejęcie wolnej komórki,

+20 pkt za przejęcie komórki należącej do innego gracza,

+1 pkt za każdy pełny przebyty kilometr.

Społeczność: Wyszukiwanie graczy, wysyłanie/akceptacja/odrzucenie zaproszeń do znajomych, podgląd historii aktywności znajomych oraz ochrona prywatności profili osób spoza listy znajomych.

Rankingi i historia: Rankingi (wszyscy / znajomi, ogólny / tygodniowy) oraz historia przejętych i utraconych terytoriów z podglądem na mapie.
