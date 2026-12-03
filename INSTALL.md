# Inštalácia RTR Monitor

Požiadavky: macOS 13 Ventura alebo novší, Mac s Apple Silicon alebo Intel. Nič sa nekompiluje, stiahneš hotovú apku.

## 1. Stiahnutie

Stiahni **[RTR-Monitor.zip](https://github.com/zccmvb6dnb-ux/jajukiax/releases/latest/download/RTR-Monitor.zip)** (vždy najnovšia verzia). Všetky verzie sú na stránke [Releases](https://github.com/zccmvb6dnb-ux/jajukiax/releases).

## 2. Presun do Aplikácií

1. Dvakrát klikni na stiahnutý `RTR-Monitor.zip`. Rozbalí sa `RTR Monitor.app`.
2. Presuň `RTR Monitor.app` do priečinka **Aplikácie** (Applications).

## 3. Prvé spustenie

Apka nie je podpísaná certifikátom Apple Developer, preto ju macOS pri prvom spustení zablokuje. Treba ju jednorazovo povoliť:

1. Dvakrát klikni na **RTR Monitor** v Aplikáciách. Zobrazí sa hláška, že Apple nemohol overiť apku. Klikni na **Hotovo**.
2. Otvor **Systémové nastavenia → Súkromie a bezpečnosť**.
3. Úplne dole pri hláške „RTR Monitor bol zablokovaný…“ klikni na **Otvoriť aj tak** a potvrď heslom alebo Touch ID.
4. V ďalšom okne znova klikni na **Otvoriť aj tak**.

Namiesto krokov 1 až 4 môžeš v Termináli spustiť jeden príkaz a potom apku normálne otvoriť:

```bash
xattr -dr com.apple.quarantine "/Applications/RTR Monitor.app"
```

## 4. Povolenia

- **Lokálna sieť:** macOS sa spýta, či môže RTR Monitor pristupovať k zariadeniam v lokálnej sieti. Klikni na **Povoliť**, inak sa apka k routru nepripojí. Ak si to omylom zamietol, zapni to v Systémových nastaveniach → Súkromie a bezpečnosť → Lokálna sieť.
- **Upozornenia:** povoľ ich, ak chceš správy o novom zariadení v sieti alebo o výpadku routra.

## 5. Nastavenie

Pri prvom spustení sa otvorí okno s nastaveniami:

| Pole | Hodnota |
|---|---|
| Adresa routra | `192.168.100.1` (predvolená adresa HG8245W5) |
| Používateľ, heslo | rovnaké ako pri prihlásení do webového rozhrania routra |
| Kódovanie hesla | **Base64**; ak prihlásenie nefunguje, skús **SHA256 + Base64** |

Klikni na **Uložiť a pripojiť**. Heslo sa uloží do Kľúčenky macOS, nikam inam sa neodosiela.

Odporúčam zapnúť **Spustiť po prihlásení do Macu**. Funguje, len keď je apka v priečinku Aplikácie.

## Používanie

- V lište hore je ikona routra s bodkou: **zelená** = router odpovedá, **červená** = router je nedostupný.
- Klik na ikonu otvorí prehľad: rýchlosť ↓/↑, stav portov, pripojené zariadenia a tlačidlá **Otvoriť okno**, **Admin rozhranie** a **Ukončiť**.
- Hlavné okno má sekcie Prehľad (s grafom), Zariadenia, Rozhrania, Optika a systém a Nastavenia.

## Riešenie problémov

- **Prihlásenie zlyhalo:** skontroluj meno, heslo a kódovanie hesla. Po troch zlých pokusoch router na zhruba minútu zablokuje prihlásenie, apka potom chvíľu počká.
- **Apka a prehliadač sa navzájom odhlasujú:** HG8245 často povolí len jedno prihlásenie admina naraz. Keď pracuješ vo webovom rozhraní routra, môžeš RTR Monitor dočasne ukončiť.
- **Niektoré údaje chýbajú** (iný firmvér má iné stránky): v Nastaveniach → Rozšírené klikni na **Exportovať diagnostiku…**. Súbor obsahuje surové stránky routra, podľa ktorých sa dá čítanie dát doladiť. Pozor, obsahuje MAC a IP adresy tvojej siete, preto ho nezverejňuj.
- **Rýchlosť ukazuje „súčet LAN a Wi‑Fi“:** router nesprístupnil počítadlá WAN, preto apka sčíta prenos cez porty a Wi‑Fi.

## Aktualizácia a odinštalovanie

- **Aktualizácia:** stiahni nový `RTR-Monitor.zip` a prepíš ním apku v Aplikáciách. Pri prvom spustení môže macOS jednorazovo vypýtať prístup ku Kľúčenke. Klikni na **Vždy povoliť**.
- **Odinštalovanie:** ukonči apku (ikona v lište → Ukončiť) a presuň ju do Koša. Uložené heslo nájdeš v apke Prístup ku Kľúčenke pod názvom `eu.luky.rtrmonitor`.
