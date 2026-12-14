# Våra antaganden

Då uppgiften har gjorts under tidspress och till en början med ett för stort scope så har vi gjort en del antaganden och kompromisser av funktioner i skript.
Nedan förklarar vi vad som kunde gjorts annorlunda om arbetet var gjort till en riktig kund.

## Nätverk och anslutning

Labbmiljön använder den interna virtuella switchen `MaxPP-Switch`. Miljön har därmed ingen anslutning till internet eller kundens externa nätverk.

Nätverksadress `192.168.1.0/24`, gateway `192.168.1.1`, domännamn `maxpp.local` och de fasta IP-adresserna är endast anpassade för labben. De bör självklart ersättas med kundens egna adressplan och DNS-konfiguration.

## Säkerhet och lösenord

Samtliga labbanvändare och administratörskonton använder lösenordet `Linux4Ever`. Lösenordet används även för DSRM och Windows-unattended-filerna. Detta är gjort för att automatiseringen ska vara enkel och förutsägbar i labben.

Lösenordet ska inte användas i en kundmiljö. Vid en verklig driftsättning ska unika och säkra lösenord användas, och lösenord ska inte sparas i klara textfiler. Vi kunde altså ha spenderat mer tid på att förstå hur lösenord bör hanteras i kod, kanske bakom krypterade/låsta skript.

Med mer tid och kunskap hade det varit bättre om kunden kunde skriva in sitt eget lösenord under setup.

## Funktioner

Alla funktioner och inställningar har konfigurerats automatiskt med PowerShell och PowerShell Direct. Filservern används som labbserver för den centrala filstrukturen och har inga återställningslösningar eller högtillgänglighet konfigurerade.

För att uttöka flexibiliteten på skripen hade det varit bra om fler variabler kom från kunden input i terminalen som t.ex. vilket OS index vill de använda vid skapendet av diskarna. Hur mycket resurser ska användas vid skapandet av VM:arna (Mängd RAM, antal proccessor kärnor, osv.). Eller kanske ha två alternativ för inställningar, en som är helt default från vår sida eller custom från deras sida.

Att bara köra ett separat skript eller köra om en viss del av installationen hade varit ett ännu bättre alternativ än att man måste köra igenom hela skript kedjan från `VMconf.ps1`.

## Idempotens och felhantering

Skripten har väldigt få delar för felhantering och är därmed otroligt känsliga för att ingenting är förinstallerat och att allt bara flyter på. Att implemntera fler `try` och `catch` block för att testa om filer redan finns eller inställningar redan är gjorda hade varit ett MÅSTE om detta hade lämnats till riktig kund.

## Användare och behörigheter

Labbmiljön använder en förenklad Active Directory-struktur med organisationsenheten `Stockholm`, fyra säkerhetsgrupper och användarna från `employees.csv`. Här hade även ytterligare felahntering och loggning behövts så att användaren av skripten vet om csv filen är skriven i rätt förmat. Support för fler avdelningar (obegränsat antal?) och möjlighet att lägga till och ta bort rader/kollumner för att passa kundens behov hade säkert varit möjligt att implementera.

## Policy och administration

Endast en bas-GPO med två inställningar har skapats: automatisk låsning efter fem minuter och visning av kända filändelser. Kundmiljön behöver troligen fler policyer för säkerhet, uppdateringar, lösenord och mjukvaruadministration.

## Loggning

Miljön innehåller inte konfigurerad extern loggning, övervakning, backup eller återställningstest. Dessa funktioner är kanske inte nödvändiga för labbens genomförande, men bör läggas till i en driftsatt kundmiljö då de är otroligt viktiga och hade gjort felsökande, felhantering och använding av våra skript lättare och säkrare. Kunden hade haft mer kontroll och överseende av vad som faktiskt gjorts och ändrats.
