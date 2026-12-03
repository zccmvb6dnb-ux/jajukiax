# RTR Monitor

Malá apka pre macOS na sledovanie domáceho GPON routra **Huawei EchoLife HG8245W5**: stav pripojenia, rýchlosť, rozhrania a pripojené zariadenia.

> **Stav:** návrh a klikateľný prototyp. Samotná apka zatiaľ nie je vygenerovaná.
> Všetky údaje v repozitári sú ukážkové a anonymizované (sériové číslo, verzie firmvéru, ID ONT, MAC adresy a prihlasovacie údaje sú nahradené zástupnými hodnotami).

## Návrh

### Menu bar
- V lište je len ikona routra so stavovou bodkou:
  - **zelená**: router je dostupný,
  - **červená**: router je nedostupný.
- Rýchlosť sa v lište štandardne neukazuje. V nastaveniach sa dá zapnúť.

### Popover (po kliknutí na ikonu)
- stav routra a čas poslednej aktualizácie
- aktuálna rýchlosť ↓ / ↑ (len čísla, bez grafu)
- dlaždice rozhraní: WAN, LAN1–4, Wi‑Fi 2,4 GHz, Wi‑Fi 5 GHz, optika
- zoznam pripojených zariadení (názov, IP, port alebo pásmo) a posledné pripojené zariadenie
- tlačidlá **Otvoriť okno**, **Admin rozhranie** (otvorí web routra v prehliadači) a **Ukončiť**

### Hlavné okno
| Sekcia | Obsah |
|---|---|
| Prehľad | karty ↓ / ↑ / špička / počet zariadení, graf prenosu cez WAN, tabuľka rozhraní, udalosti |
| Zariadenia | DHCP a LAN klienti: názov, IP, MAC, port alebo pásmo, stav, DHCP lease, online od; vyhľadávanie |
| Rozhrania | karta pre každý port (linka, ↓ / ↑, prenesené dáta), detaily WAN |
| Optika a systém | Rx/Tx výkon v dBm, teplota, napätie, stav registrácie ONT, CPU a pamäť, verzie |
| Nastavenia | adresa routra, používateľ, heslo (uložené v Kľúčenke macOS), interval obnovy, čo ukazovať v lište, spustenie po prihlásení, upozornenia |

V hlavičke okna je tlačidlo **Admin rozhranie**, v bočnom paneli vľavo dole je text „© 2026 LUKY.EU“.

## Ako apka získa dáta
- Prihlási sa do webového rozhrania routra: najprv si vypýta token z `/asp/GetRandCount.asp`, potom pošle prihlásenie na `/login.cgi`. Heslo ide v Base64, na niektorých firmvéroch je potrebná varianta so SHA256.
- Číta stavové stránky routra (ethinfo, wlaninfo, waninfo, zoznam LAN zariadení a DHCP, opticinfo, deviceinfo) a z nich vyberá dáta v JavaScripte.
- Rýchlosť počíta ako rozdiel počítadiel bajtov delený časom, štandardne každých 5 s. Ak router nedá počítadlá WAN, použije súčet LAN a Wi‑Fi.

### Obmedzenia routra
- Nedáva prenos po jednotlivých zariadeniach. Rýchlosť je vidieť len po portoch a Wi‑Fi pásmach.
- Často povolí len jedno prihlásenie admina naraz. Apka a prehliadač sa preto môžu navzájom odhlasovať.
- Po troch zlých heslách na zhruba minútu zablokuje prihlásenie.

## Technické možnosti (zatiaľ nerozhodnuté)
- **A) Natívna SwiftUI apka** (MenuBarExtra): najmenšia a najúspornejšia, na zostavenie treba Xcode.
- **B) Python** (len štandardná knižnica) s lokálnym panelom v prehliadači, spúšťaný cez `.app`: funguje hneď, bez Xcode.

## Prototyp
V priečinku [`design/`](design/) sú zdrojové súbory klikateľného prototypu vytvoreného v Claude Design:
- `Main.dc.html`: lišta a popover,
- `Window.dc.html`: hlavné okno.

Mimo editora Claude Design sa tieto súbory nespustia samostatne, pretože potrebujú jeho runtime (`support.js`).
