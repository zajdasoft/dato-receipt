# Parkoviště: Dato Receipt

Věci, které jsme odložili a je potřeba je ještě domyslet. Nejnovější jsou nahoře.

## Pole a ovládací prvky

- **Výběr se šipkou, přepínač a zaškrtávátko** jsou zatím jen odvozené z pole G (zkušební formulář „Nový dodavatel“ na stránce Workbench). Navrhnout je doopravdy, se všemi stavy.
- **Animace stavů pole** (přechod z klidu do psaní) a chování na velkém písmu (Dynamic Type) zatím nikdo neviděl.

## Kontrola účtenky

- **IČO chybí → z jaké země je účtenka?** Po klepnutí na „IČO tu není“ se appka zeptá na zemi. Návrh odpovědi vezme z polohy při skenování a z měny na účtence („Je účtenka ze Slovenska? podle polohy a měny €“). U české účtenky se IČO vědomě přeskočí, u zahraniční se kontrolní body přepíšou: „Identifikace prodejce“, „DIČ / VAT“ a DPH podle dané země.
- **Ověření v registrech.** V první verzi nebude. Později po zemích: ARES (CZ), slovenský registr (RPO), VIES pro DIČ v EU. Rámeček musí vždy říct, odkud data má. Zelené „sedí“ smí ukázat jen tehdy, když se potkají dva nezávislé zdroje: jméno nebo adresa z registru nalezené v textu hlavičky. Bez signálu ukáže „Porovnám, až bude signál“.
- **Rodné číslo nikdy neopustí telefon.** DIČ fyzické osoby je CZ + rodné číslo. Ověřuje se jen lokálně a vyhledává se jen podle IČO.
- **A4 faktury: odběratel a dodavatel.** Na dokladu jsou dvě IČO. Zatím se dodavatel vybere jedním klepnutím. Popiskům „Dodavatel“ a „Odběratel“ nelze věřit.
- **Ruční posun rámečku.** Když appka kontrolní bod nenajde (třeba vybledlá termoúčtenka), uživatel posune rámeček po proužku účtenky prstem.

## Firmy uživatele

- **Víc vlastních IČO** (dnes 2, s Driádou 3). Seznam firem v Nastavení. Podle odběratele na A4 faktuře appka odhadne firmu, u účtenky bez odběratele se zeptá. Na firmu se naváže úložiště nebo složka. Patří k víc úložištím a k Dato serveru.

## Skenery

- **Diagnózy při hledání skeneru** jsou zatím jen náčrt: vlastní Wi-Fi, neodpovídá, není vidět, zakázaná místní síť. Texty a podrobnosti dořešit, případně přidat další (skener je vybitý).

## Popis nákupu

- **Dodavatel podle GPS** a adresář dodavatelů (V2). Do adresáře se chodí jen při skenování, když se zadává nový dodavatel.

## Vzhled

- **Výběr krajiny v Nastavení.** Výchozí jsou hory a les, po připojení k Dato serveru se volba sdílí.
- **Logo Receiptu v appce** (kruh a wordmark „Dato Receipt“). Čeká na rozhodnutí, jestli je Receipt samostatná appka, nebo funkce Data.
