# Disaster Ready 1.2.2 (11) – TestFlight

Ny Rapporter-fane etter Kontakter med PDF-forhåndsvisning, lagring og utskrift av husstand, interne/eksterne kontakter, utstyr, lett pakkeliste, steder/råd/advarsler og dokumentkopier. Scenariovalget ligger øverst på Oversikt.

Dokumentkopier kan importeres fra PDF/bildefil eller bildevelger. Kameraskanning vises på støttede enheter. Kopiene krypteres lokalt med nøkkel i nøkkelringen. Bilder og personopplysninger tas med i rapporter etter uttrykkelig valg. Fra bygg 13 inkluderer komplette JSON-sikkerhetskopier alltid dokumentkopier. Eksporten er ukryptert og må oppbevares privat. Gjenoppretting legger til dokumentkopier uten å overskrive eksisterende kopier.

Offentlig mottak registreres av brukeren med adresse, kilde, kontrollert dato og opplyste tjenester. Adressen kan åpnes i Apple Kart. Egne rutebeskrivelser lagres lokalt. Opplysningene er ikke en sanntidsbekreftelse på åpning eller trygghet.

## Verifisert lokalt 25. november 2026

- 169 enhetstester består, inkludert eldre dataformater og dokumentbevaring ved import.
- UI-testene for scenariovalg, rapportforhåndsvisning og bildeimport/gjenåpning etter omstart består.
- PDF-sider med norsk og thai, lange tekster og sideskift er kontrollert visuelt.
- Simulatorens nøkkelring krever signert testutgave. Bruk CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- ved testing av nøkkelring/dokumentlagring; ingen testnøkkel brukes i appens produksjonskode.
- Original eksportert sikkerhetskopi er kontrollert uendret. Mac-appens data er ikke endret av lokale tester.

## Test på fysisk enhet

Prøv kameraskanning, fil- og bildeimport, lagring/gjenåpning etter omstart, dokumentvalg i rapport, eksport av PDF og utskrift til en fysisk skriver. Oppdater installasjonen gjennom TestFlight og bekreft at egne kontakter, planer, utstyr og avhukinger fortsatt finnes.

Dette bygget er til TestFlight-testing. App Store-publisering utføres separat.

## Opplasting

1.2.2 (11) ble arkivert og lastet opp til App Store Connect 25. november 2026. Xcode rapporterte ARCHIVE SUCCEEDED og EXPORT SUCCEEDED. Pakkekontrollen godkjente opplastingen. Apple har fullført behandlingen. Bygg 1.2.2 (11) står som Testing i den eksisterende Internal-gruppen (én tester). Norske «What to Test»-notater er lagret i App Store Connect.

## Bygg 12 – utstyrslister

Kjente gamle og nye varenavn gjenkjennes som samme vare, også på tvers av appens språk. Begge knappene som legger til anbefalt hjemmeutstyr bruker nå samme katalog og gjenbruker registrerte varer. Eksisterende doble registreringer vises samlet, mens originale ID-er, navn, mengder, notater, avhukinger og lagringssteder beholdes. Mengdene summeres ikke automatisk. Rapportene viser én vareoverskrift med de individuelle registreringene under. Hjemmelager og evakueringsutstyr holdes adskilt også i planens statusvisning. Den ekstra vannberegningen ligger i den utfellbare lagringsveiledningen.

175 enhetstester består. Skjermtest for å legge til forslag uten en ekstra vannpost består. Skjermtest for navneredigering inni en samlet gruppe består. En PDF med fiktive doble vannregistreringer er kontrollert visuelt.

Test i bygg 12: Oppdater fra bygg 11 og kontroller egne registreringer. Prøv å legge til anbefalt utstyr på nytt, åpne samlede registreringer, rediger en enkeltpost og kontroller mengder/avhukinger i rapportene.

Bygg 1.2.2 (12) er arkivert og lastet opp 26. november 2026. Apple har fullført behandlingen. Bygget står som Testing i Internal-gruppen, og norske testnotater er lagret.

## Bygg 13 – komplett sikkerhetskopi og samlet familieplan

Sikkerhetskopiformat 7 tar med alle registreringer med opprinnelige ID-er, utstyrsavhukinger, handlelistevalg for MÅ HA/BØR HA, alle scenarioplaner og familiekoder, dokumentkopier, husstandsprofil, betalingsberedskap, øvelser og innstillinger. Importert husstandsstatus beholder dato/tid og merkes som lagret kopi. Dokumenter legges til uten å slette eksisterende kopier. Mislykket import ruller tilbake endringene.

Dette er manuell deling via sikkerhetskopifil, for eksempel i iCloud Drive, ikke automatisk synkronisering. Alle mottakere trenger bygg 13 eller nyere for nytt format. Lag en ny sikkerhetskopi fra enheten med riktige opplysninger etter oppdatering; eldre sikkerhetskopier kan ikke inneholde valg som aldri ble eksportert. Filen inneholder personopplysninger, familiekoder og dokumenter ukryptert, og må oppbevares/deles privat.

Familiens beredskapsplan samler alle lagrede scenarioer med møtesteder, evakueringssted, alternative oppholdssteder, ansvar og interne/eksterne kontakter. Personopplysninger og familiekoder i PDF krever egne valg. Lagreknappen har fast blå bakgrunn og hvit tekst i lys og mørk visning.

Verifisert 27. november: 179 enhetstester består, inkludert komplett eksport/import mellom separate databaser/nøkler, bevaring ved importfeil og eldre sikkerhetskopier. Tre iPad-skjermtester består: lagring i mørk/lys visning og åpning/forhåndsvisning av samlet familieplan. Skjermbilder og PDF-er på norsk, engelsk og thai er kontrollert visuelt. Original eksportert sikkerhetskopi og Mac-appens data er ikke endret.

Test i bygg 13: Lag en ny komplett sikkerhetskopi. Importer på en annen testenhet med samme bygg og kontroller kontakter, scenarioer, dokumenter, mengder, avhukinger og handlelistevalg. Kontroller samlet familieplan og lagreknappen. App Store-publisering utføres separat.

Bygg 1.2.2 (13) ble arkivert og lastet opp 27. november 2026. Xcode rapporterte ARCHIVE SUCCEEDED og EXPORT SUCCEEDED. Signeringsidentitet og fravær av private sikkerhetskopier/dokumenter i app-pakken er kontrollert. Apple har fullført behandlingen. Bygg 1.2.2 (13) står som Testing i den eksisterende Internal-gruppen. Norske testnotater er lagret i App Store Connect.

## Lokal undersøkelse av handlelisteimport 27. november – ikke lastet opp

MedAllInfo.json ble kontrollert skrivebeskyttet: format 7, sju handlelistevalg, 26 utstyrsposter hvor ingen var merket isPacked. En anonym testfil med de samme sju valgene ble importert via systemets filvelger på separat iPad-simulator. Import med allerede åpnet liste og avvikende lokalt valg, samt omstart, består både med bygg 13-koden og med lokal forbedring. Den meldte feilen er derfor ikke gjenskapt. Mottakerenhetens versjon og en eksport fra mottakeren etter import trengs for videre sammenligning.

Lokal forbedring: Handlelistevalg lagres direkte ved brukertrykk; innlasting på nytt ved visning eller import gir ingen tilbake-skriving gjennom onChange. 179 enhetstester og den nye faktiske filimport-/omstartstesten består. Denne endringen har ikke fått nytt byggnummer og er ikke publisert i TestFlight. UI-integrasjonstesten krever den anonymiserte Backup-check-QA.json i simulatorens lokale filområde; ingen brukeropplysninger eller dokumentkopier brukes.

## Bygg 14 – avhukinger etter import

MÅ HA/BØR HA viser handlelistevalgene direkte fra observerbar, varig lagring. Skjermen beholder ikke lenger en separat State-kopi med asynkron onChange-tilbakeskriving. Tidligere lagrede array-valg leses fortsatt, og lagring oppdaterer både gammel representasjon og den nye observerbare JSON-strengen. Backupformatet er fortsatt 7; eksisterende MedAllInfo.json kan importeres på nytt. Oppdateringen endrer ikke betydningen av avhukingene: handlelistevalg er forskjellig fra har/klart i utstyrslisten.

180 enhetstester består, inkludert bakoverkompatibilitet og importerte valg mot eldre lagring. Norsk skjermtest med anonymisert husstandsoppsett som i den meldte filen består: eksisterende avvikende valg, faktisk systemfilimport, alle sju valg (også kjæledyr og hygiene under BØR HA), samt omstart. Bygg 13 besto også den tidligere enklere importtesten; den opprinnelige mottakerfeilen er ikke gjenskapt. Brukerens skjermbilder bekrefter likevel manglende avhukinger på iPad med bygg 13. Bygg 14 fjerner mellomlagringen som kunne gi avvik mellom skjerm og importert lagring. Fysisk enhet må bekrefte resultatet. Brukerens originalfil er ikke endret.

Test: Oppdater mottakeren til bygg 14 og importer samme MedAllInfo.json på nytt. Kontroller de sju handlelistevalgene, gå mellom faner og start appen på nytt. Ingen nye avhukinger skal være nødvendige. Ved fortsatt avvik trengs en eksport fra mottakeren umiddelbart etter import, lagret under et annet navn enn originalen.

Bygg 1.2.2 (14) ble arkivert og lastet opp 27. november 2026. ARCHIVE SUCCEEDED og EXPORT SUCCEEDED. Signeringsidentitet og fravær av private filer i app-pakken er kontrollert. Apple har fullført behandlingen. Bygg 1.2.2 (14) står som Testing i den eksisterende Internal-gruppen, og norske testnotater er lagret.

## Bygg 15 – personbilder og lesbar fødselsdatobryter

Fødselsdatobryteren har eksplisitt blå på-farge også i mørk visning. Bryter/datovelger lagrer kontaktendringen umiddelbart og beholder forrige verdi ved lagringsfeil. Husstandsmedlemmer kan ha et valgfritt personbilde fra bildevelgeren; bildet kan byttes/fjernes, tilpasses til JPEG med maks 1024 piksler og 1 MB og lagres med kontakten. Personbilder er ikke automatisk lagt i utskriftsrapporter.

Bildeimport til dokumentkopier ber om kompatibel bilderepresentasjon, tillater første bildeelement i flerbildefiler og tilpasser bilder før PDF-grensen kontrolleres. Bilder opptil 64 MB kan leses; PDF-er/kopier må fortsatt være under 12 MB, 30 sider og bibliotekets eksisterende grenser. Feilmeldingen forklarer bildegrensen og nedlasting av iCloud-original ved behov. Den konkrete originalfilen som feilet på brukerens telefon var ikke tilgjengelig; fysisk enhet må bekrefte at akkurat det bildet nå kan velges.

Backupformat 8 tar med personbilder. Format 1–7 kan fortsatt importeres. Alle mottakere må oppdatere til bygg 15 eller nyere før import av en ny format 8-kopi. Kontaktens ID, fødselsdato og øvrige opplysninger kopieres med bildet. Komplette sikkerhetskopier er fortsatt ukrypterte og må oppbevares/deles privat.

Verifisert 28. november: 183 enhetstester består. Tester dekker flerbildefiler, bilde over tidligere 12 MB-inngangsgrense, portabel JPEG, ugyldige bilder, eldre kontaktbackup uten bilde og komplett eksport/import mellom separate databaser med personbilde. iPhone-skjermtest for dokumentbilde/gjenåpning består. Skjermtest av personbilde og fødselsdato på samme kontakt-ID består etter omstart. Mørkt skjermbilde er visuelt kontrollert. Kun fiktive testbilder brukes; originale brukerdata og sikkerhetskopier er ikke endret.

Test på fysisk enhet: Kontakter → Husstandsmedlemmer → Legg til personbilde. Prøv bildet som tidligere ga feil, både her og i Dokumentkopier. Kontroller mørk bryter, endre fødselsdato og start appen på nytt. Eksporter en NY komplett backup og importer på en annen testenhet med bygg 15 for å kontrollere personbildet. Ikke overskriv den tidligere originalkopien ved testing.

Bygg 1.2.2 (15) ble arkivert og lastet opp 28. november 2026. ARCHIVE SUCCEEDED og EXPORT SUCCEEDED. Signeringsidentitet og fravær av private sikkerhetskopier/dokumenter i app-pakken er kontrollert. Apple har fullført behandlingen. Bygg 1.2.2 (15) står som Testing i den eksisterende Internal-gruppen. Norske testnotater er lagret i App Store Connect.

## Bygg 16 – personbilder i husstandsrapporter

Personbildet står ved siden av riktig medlems navn og opplysninger i Husstand og roller, Interne kontakter og medlemsoversikten i Familieplan. Bildet tilpasses uten beskjæring. Personer uten bilde skrives fortsatt ut med tekst. «Ta med personopplysninger og personbilder» må være slått på; ellers utelates både opplysninger og bilder. Rapportene kan forhåndsvises, lagres som PDF og skrives ut gjennom eksisterende rapportflyt.

184 enhetstester består, inkludert kobling mellom bilde og riktig medlem når eksterne kontakter er blandet inn, personvern og lange merknader over flere sider. PDF-er på norsk, engelsk og thai, rapport uten bilder/personopplysninger og tre sider med lang merknad er rendret og kontrollert visuelt. Ingen blanke mellomliggende sider eller avkuttede bilder. Tom rolleoverskrift utelates. Kontaktbilder, originale opplysninger og backupformat 8 er uendret.

Test: Rapporter → Husstand og roller eller Interne kontakter → slå på «Ta med personopplysninger og personbilder» → Forhåndsvis PDF. Kontroller riktig bilde ved hver person, lagring/utskrift og at bilder ikke blir med når personopplysninger er slått av. Personbilder må først være lagt inn på husstandsmedlemmet under Kontakter. Eksisterende bilder fra bygg 15 brukes direkte.

Bygg 1.2.2 (16) ble arkivert og lastet opp 28. november 2026. ARCHIVE SUCCEEDED og EXPORT SUCCEEDED. Endelig arkiv er disaster-ready-1.2.2-16-final.xcarchive. Signeringsidentitet og fravær av private filer i app-pakken er kontrollert. Apple har fullført behandlingen. Bygg 1.2.2 (16) står som Testing i den eksisterende Internal-gruppen, og norske testnotater er lagret i App Store Connect.
