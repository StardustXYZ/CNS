# CNS – Chi Ni Sentimu: il percorso

Repository: https://github.com/StardustXYZ/CNS

Questo file è la mappa del progetto: cosa fare, in che ordine e cosa resta da decidere.
Niente codice qui: ogni passo diventa un branch a parte, provato e unito a `main` solo dopo l'ok.

---

## 1. Da dove prendiamo le uscite: Deezer

Scelta fatta: **Deezer** è la fonte principale; l'ascolto resta su **Spotify**.

### Perché non Spotify (verifica di novembre 2026)

Dall'11 febbraio 2026 le app nuove di Spotify richiedono che il proprietario abbia **Spotify Premium**
(se scade, l'app smette di funzionare). Inoltre: massimo 10 uscite per chiamata, campo che indica i featuring tolto,
limiti di chiamate non pubblicati, regole cambiate tre volte nel 2026.
Fonti: [guida di febbraio 2026](https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide),
[modifiche di luglio 2026](https://developer.spotify.com/documentation/web-api/references/changes/july-2026).

### Perché non Genius

È fatto per i testi: le canzoni di un artista si ordinano solo per titolo o popolarità, non per data;
non ha un elenco ufficiale degli album; contiene inediti, pezzi trapelati e traduzioni, che darebbero notifiche false.

### Cosa offre Deezer (provato l'11/11/2026 sulla discografia di Ava Max)

| Cosa | Risultato |
|---|---|
| Chiave, account, abbonamento | **Nessuno**: le chiamate funzionano senza niente |
| Ricerca dell'artista per nome | Funziona (`search/artist`) |
| Discografia di un artista (`artist/{id}/albums`) | Funziona: 114 uscite per Ava Max, a pagine (fino a 100 per pagina) |
| Tipo di uscita | `album`, `single`, `ep` (e `compile` per le raccolte): **gli EP sono distinti** |
| Featuring | Compaiono nella lista, es. "BURN (feat. Ava Max)" del 09/10/2026 |
| Dettagli di un'uscita (`album/{id}`) | Data, copertina in più misure, numero di tracce, durata, etichetta, codice UPC, artisti coinvolti con il ruolo |
| Ordine | **Non** in ordine di data: lo ordina CNS |
| Chiamate dal telefono | Deezer non permette la lettura diretta da una pagina web, ma risponde in modalità "JSONP": la ricerca dall'app si può fare così |
| Protezione contro i bot | Deezer usa una protezione (cookie di Akamai): **da provare dai server di GitHub** |
| Regole d'uso | Gratis per app **personali e non commerciali** (è il nostro caso); vietato salvare l'audio |

### Il prezzo da pagare: il link a Spotify

Senza l'API di Spotify non c'è il link esatto dell'uscita su Spotify
(ho provato song.link, che converte i link: l'accesso gratuito è stato chiuso).
Quindi:
- toccando la notifica si apre **Spotify sulla ricerca** "artista + titolo" (`open.spotify.com/search/...`, che su Android apre l'app): l'uscita è in cima;
- pulsanti della notifica: **"Apri su Spotify"** (la ricerca), **"Apri su Deezer"** (link esatto), **"Apri l'app"**;
- gli stessi pulsanti nella pagina dell'artista e in Recuperando.

Da provare nella Fase 1: che la ricerca su Spotify metta davvero l'uscita giusta al primo posto.

### Uscite annunciate (Fase 6)

Nessuna delle due fonti mostra di solito le uscite future. Candidati gratuiti, da provare sui tuoi artisti:
- **Deezer** stesso: verificare se i preordini compaiono con una data futura;
- **iTunes / Apple Music (ricerca pubblica)**: i preordini compaiono nello store con la data d'uscita;
- **MusicBrainz**: database aperto, ma le date future sono spesso mancanti o approssimative.

---

## 2. Cosa riprendiamo da CNV (senza toccare quella cartella)

| Da CNV | Per CNS |
|---|---|
| `phone/index.html`, `app.js`, `phone.css` | Pagine a hash, menu su una riga, scorrimento tra le pagine, ricerca che non chiude la tastiera, copia di sicurezza in JSON |
| `phone/sw.js` | Uso offline, cache dei dati separata da quella dell'app, file presi dal server a ogni aggiornamento; cache delle copertine come quella delle locandine |
| `phone/manifest.webmanifest`, `icons/` | Stessa struttura, con nome, colori e icona di CNS |
| `app/web/static/style.css` | Tema scuro con le variabili dei colori: l'accento passa da viola a verde |
| `.github/workflows/aggiorna-telefono.yml` | Due giri programmati, stato salvato senza sovrascriverlo per errore, pubblicazione su Pages, riattivazione contro la pausa dei 60 giorni, azioni con Node 24 |
| `.github/workflows/prova-siti.yml` + `app/check_sites.py` | Modello della prova di fattibilità per Deezer, con il riepilogo nella pagina del giro |
| `app/export_static.py` | Costruzione del sito statico con `data.json` |
| `app/services/tmdb.py` + `tests/` | Client asincrono con un "Protocol": i test usano un Deezer finto e non chiamano mai servizi veri |
| `app/services/titles.py` | Base per unire i doppioni (da ampliare: "Deluxe", "Remastered", "Explicit", "(Live)", "Sped Up", ecc.) |
| `app/push.py` | Solo come riferimento: in CNS le notifiche passano da ntfy |

---

## 3. Come è fatto CNS (in breve)

```
Telefono (PWA su GitHub Pages)  <-->  Database gratuito (liste, segnalibri, storico)
   |  cerca gli artisti su Deezer            ^
   |                                         |
GitHub Actions ogni poche ore  --------------+
   |  legge le liste, chiede a Deezer, confronta con le uscite già viste
   v
ntfy  ->  notifica sul telefono  ->  tocco  ->  Spotify si apre sulla ricerca dell'uscita
```

- **Controllo** in Python, come CNV (stesso modo di lavorare, stessi test).
- **App** in HTML/JS semplice, come la versione telefono di CNV.
- **Notifica ntfy**: titolo, tipo e copertina, con i pulsanti descritti sopra.
- Nessun segreto di Deezer da custodire: restano solo la chiave del database e l'argomento ntfy.

### Il database: Firebase (piano Spark, gratuito)

- **Firestore** contiene le liste, i segnalibri, le uscite già viste e lo storico delle Novità.
- **Accesso dall'app**: login con il tuo account Google (Firebase Authentication).
- **Regole di accesso**: solo il tuo account può leggere e scrivere. Tutti gli altri ricevono un rifiuto.
- **Accesso da GitHub**: un "account di servizio" di Firebase, la cui chiave è salvata solo nei segreti di GitHub e nel file `.env`.
- La configurazione web di Firebase (la `apiKey` che finisce nell'app) **non è un segreto**: è pubblica per scelta di Firebase. A proteggere i dati sono le regole di accesso.
- **Nessuna pausa** per inattività. I limiti gratuiti (50.000 letture e 20.000 scritture al giorno) sono molto più alti di quello che serve a un solo utente con pochi artisti.
- **Non usiamo** Cloud Storage e Cloud Functions, che richiedono il piano a pagamento. Le copertine si prendono direttamente da Deezer, e il controllo gira su GitHub.
- Copia di sicurezza: l'esportazione in JSON dall'app (Fase 7). Fino ad allora c'è un'esportazione manuale dalla console di Firebase.

---

## 4. Il percorso a fasi

Ogni casella è un branch a parte (git worktree), con test automatici e prova nel browser a 375 px prima dell'ok.

### Fase 0 – Account e verifiche (da fare tu, niente codice)
- [x] Creare il progetto Firebase gratuito (piano Spark), attivare Firestore e l'accesso con Google; creare l'account di servizio per GitHub. Fatto l'11/11/2026: progetto `cns-chi-ni-sindimu`, Firestore in modalità produzione, accesso Google con il dominio `stardustxyz.github.io`, app web "CNS telefono", chiave dell'account di servizio salvata fuori dal repository.
- [x] Rendere pubblico il repository `StardustXYZ/CNS` e attivare Pages con "GitHub Actions".
- [x] Installare ntfy sul telefono e iscriversi a un argomento con un nome lungo e casuale (provato con un messaggio dal browser).
- [x] Mettere i segreti su GitHub (Settings → Secrets): `FIREBASE_SERVICE_ACCOUNT` e `NTFY_TOPIC`. Sul PC vanno solo nel file `.env`.
- Il Premium di Spotify non serve più: puoi toglierlo quando vuoi.

### Fase 1 – Prova di fattibilità (il primo codice)
- [x] Workflow "Prova Deezer": dai server di GitHub, discografia completa dei tuoi 7 artisti; conteggio di chiamate, tempi ed eventuali blocchi della protezione contro i bot. Riepilogo nella pagina del giro. **Riuscita il 12/11/2026**: nessun blocco, tutti e 7 gli artisti letti (16 chiamate, circa 6 secondi dal PC).
- [x] Prova di una notifica ntfy con copertina e pulsanti. **Riuscita il 12/11/2026**: il tocco apre Spotify sulla ricerca giusta; tutti e tre i pulsanti funzionano.
- ~~Prova della ricerca di un artista dal telefono (JSONP)~~ → spostata nella Fase 3, dove si costruisce la ricerca (dal PC Deezer risponde in JSONP).
- Cose scoperte:
  - la ricerca per nome su Deezer non mette sempre l'artista giusto per primo (Amy Lee è il 5° risultato): si sceglie quello con il nome identico e più fan;
  - Android mostra al massimo 3 pulsanti e ntfy ne aggiunge 2 per una copertina allegata: la copertina va come **icona piccola** (impostazione `BIG_COVER` per tornare a quella grande con il solo pulsante di Spotify);
  - Deezer non mostra le uscite future (0 per tutti): le anteprime della Fase 6 avranno bisogno di un'altra fonte;
  - dal titolo si riconoscono pochi featuring (2 per Ava Max): nella Fase 3 si useranno gli artisti di ogni uscita;
  - la prova riparte da sola quando cambiano la prova, il client Deezer o la notifica, e manda una notifica di prova.

### Fase 2 – Scheletro (da CNV)
Divisa in tre branch, uno per funzione.

**2a – App e pubblicazione**
- [x] PWA vuota con le pagine Controllare, Recuperando, Novità, Impostazioni: menu su una riga, scorrimento tra le pagine, tema scuro verde e nero, service worker, manifest, icona (cuffie #008000 su nero, disegnate da `tools/crea_icone.py`).
- [x] Costruzione del sito (`app/build_site.py`) con la versione nel service worker, e workflow "Pubblica il sito" su GitHub Pages quando cambia l'app su `main`.
- [x] Test automatici della costruzione del sito.
- [x] Prova sul telefono dopo la pubblicazione: installazione sulla schermata Home e apertura senza connessione. **Riuscita il 12/11/2026** (prima Pages andava riattivato in Settings).

**2b – Firebase**
- [x] Regole di accesso (`firebase/firestore.rules`): solo il codice utente del proprietario legge e scrive; finché il codice non è inserito, nessuno entra. Provate con l'emulatore (5 prove, progetto finto `demo-cns`).
- [x] Login Google nell'app (Impostazioni): nome, email, codice utente da copiare, "Esci"; avviso nelle liste finché non si fa l'accesso. Il codice di Firebase viene salvato dal service worker per l'uso offline.
- [x] Lettura e scrittura da GitHub con l'account di servizio (`app/services/firestore.py`, API REST) e "Prova Firebase", che scrive l'ora del contatto in `stato/github`: l'app la mostra in Impostazioni.
- [x] Workflow "Test" a ogni push (Python e regole) e "Regole Firebase" per pubblicare le regole.
- ~~Codice utente nel segreto `OWNER_UID`~~ → superato dalla 3a: le regole sono diventate per utente (12/11/2026). La pubblicazione da GitHub è fallita perché l'account di servizio non ha il ruolo "Firebase Rules Admin": le regole si incollano a mano in Firebase → Firestore → Regole, oppure si dà quel ruolo all'account di servizio.

Ordine deciso il 12/11/2026: prima la **3a** (vedere e aggiungere gli artisti), poi la **2c** e la **2d**.

**2c – Controllo programmato**
- [x] Workflow "Controllo delle uscite" ogni 3 ore al minuto 17, riattivazione contro la pausa dei 60 giorni (da CNV), azioni con Node 24.
- [x] Per ora legge gli artisti di tutti gli utenti (`app/controllo.py`), li raggruppa per artista Deezer e segna il giro in `stato/github`. Il confronto con le uscite e le notifiche arrivano nella Fase 4.
- [x] Il registro del giro è pubblico: contiene solo numeri, mai nomi di artisti o codici utente (c'è un test apposta).
- [x] Nell'app, Impostazioni → "Ultimo controllo da GitHub", con un avviso se GitHub non controlla da più di 9 ore.
- [ ] Primo giro automatico verificato su GitHub.

**2d – Multiutenza (amici e familiari, come in CNV)**
- [x] Dati per utente: ogni account Google ha la sua cartella `utenti/{codice}` e vede solo quella (fatto nella 3a).
- [x] Il controllo raggruppa gli artisti: uno seguito da più persone viene chiesto a Deezer una volta sola (fatto nella 2c).
- [x] Lista degli ammessi (`config/ammessi`): l'amministratore è il codice utente scritto una volta a mano nella console (non si cambia dall'app); le email ammesse si aggiungono e tolgono in Impostazioni → "Persone ammesse", visibile solo all'amministratore. Le regole fanno entrare solo l'amministratore e le email verificate della lista (senza badare alle maiuscole); senza la lista non entra nessuno. 15 prove delle regole.
- [x] Chi non è ammesso vede "Il tuo account (…) non è tra le persone ammesse a CNS".
- [x] Il controllo su GitHub salta chi è stato tolto dalla lista (l'app salva l'email di ognuno nelle sue impostazioni).
- [x] Argomento ntfy per utente, salvato nelle sue impostazioni (fatto nella Fase 4).
- [x] Sul telefono: lista degli ammessi creata nella console (`config` → `ammessi` → campo `admin`, tipo string), regole incollate. **Riuscita il 13/11/2026.** Da ricordare: il codice utente va **incollato** con "Copia codice", non riscritto, perché "l" minuscola e "1" si confondono.
- [x] Messaggio corretto anche nel riquadro "Ultimo controllo da GitHub" per chi non è ammesso.
- [ ] Pubblicazione delle regole da GitHub: dare all'account di servizio il ruolo "Firebase Rules Admin" (console di Google Cloud → IAM), poi Actions → "Regole Firebase" → Run workflow. Il workflow resta da avviare a mano, per scegliere il momento giusto.

### Fase 3 – Artisti

**3a – Liste e aggiunta**
- [x] Ricerca dell'artista per nome su Deezer dal telefono (JSONP, funziona); in alternativa, link Deezer incollato. I risultati mostrano foto, fan e numero di uscite; prima il nome identico con più fan.
- [x] Aggiunta a Controllare o Recuperando, con foto, nome, link e fan; contatori nel menu.
- [x] Pagina dell'artista: lista (Controllare / Recuperando / Archivio), nota, "Apri su Deezer", "Togli dalle liste". L'Archivio è in fondo a Recuperando.
- [x] Regole per utente con controllo dei dati (nome, lista valida, codice Deezer numerico, nota fino a 500 caratteri): 7 prove sull'emulatore.
- [x] Sul telefono: regole pubblicate (incollate a mano nella console), accesso con Google, aggiunta dei tuoi artisti. **Riuscita il 13/11/2026.**

**3b – Discografia**
- [x] Pagina dell'artista: tutte le uscite da Deezer (tutte le pagine), con filtri per tipo (Album, EP, Singoli, Featuring, Raccolte) e ordine per data. In Recuperando parte dalla più vecchia, altrove dalla più recente.
- [x] Doppioni uniti (`web/discografia.js`): remix, Deluxe/Edition, explicit/clean, versioni acustiche, live e strumentali, "feat." di altri finiscono sotto l'originale come "+N versioni". Un album e il singolo con lo stesso nome restano separati; un EP e la sua versione deluxe sono la stessa uscita. Sui dati veri: Ava Max da 114 a 51 uscite, Lady Gaga da 82 a 50.
- [x] Pulsanti "Spotify" (ricerca artista + titolo) e "Deezer" (link esatto) su ogni uscita.
- [x] Copia della discografia sul telefono: si apre subito e anche offline; si chiede di nuovo a Deezer dopo 6 ore.
- [x] Sul telefono. **Riuscita il 13/11/2026.**
- Da ricordare per la Fase 4: il controllo su GitHub dovrà usare le stesse regole per i doppioni (in Python), così una versione nuova di un'uscita già vista non arriva come "uscita nuova".

### Fase 4 – Controllare (il cuore)
- [x] Nella pagina di un artista in Controllare, "Avvisi": i tipi da segnalare (tutti accesi di default, featuring compresi).
- [x] Controllo su GitHub ogni 3 ore (`app/controllo.py`): per ogni artista la discografia di Deezer confrontata con le uscite già viste (`visti/<codice Deezer>`, chiuso all'app). Un artista seguito da più persone si chiede a Deezer una volta sola.
- [x] **Prima volta silenziosa**: un artista mai controllato prima diventa "già visto" per intero, senza notifiche.
- [x] Non sono uscite nuove: le versioni di un'uscita già vista (remix, deluxe…: stesse regole dell'app, in `app/services/discografia.py`, con esempi condivisi tra Python e JavaScript in `tests/fixtures/doppioni.json`) e le uscite più vecchie di 30 giorni che Deezer aggiunge al catalogo in ritardo.
- [x] Notifiche solo per gli artisti in Controllare (in Recuperando l'uscita va in fondo alla coda), sull'argomento ntfy di ogni persona (Impostazioni, con "Manda una prova"). Fino a 3 uscite una notifica ciascuna; da 4 in su una sola che apre le Novità. Di notte senza suono.
- [x] Pagina "Novità": lo storico delle uscite notificate, con Spotify e Deezer, il contatore nel menu delle nuove e "Svuota le Novità". Senza argomento ntfy le uscite arrivano solo qui.
- [x] Regole di Firebase: Novità leggibili e cancellabili ma scritte solo da GitHub; argomento ntfy controllato (10 prove sull'emulatore). **Vanno incollate di nuovo nella console.**
- [x] Prova completa sull'emulatore con il Deezer vero: primo giro silenzioso (114 uscite di Ava Max ricordate), uscita nuova simulata → Novità e notifica all'argomento giusto, terzo giro senza ripetizioni.
- [ ] Sul telefono: regole incollate, argomento ntfy in Impostazioni con "Manda una prova", primo giro silenzioso su GitHub.

### Fase 5 – Recuperando (fatta prima della Fase 4, su tua scelta del 13/11/2026)
- [x] Lista "Recuperando": per ogni artista "12 di 51 · prossima: …" con la barra di avanzamento.
- [x] Pagina dell'artista: sezione "Segnalibro" con la prossima uscita (Spotify e Deezer), Ascoltato, Salta e "Annulla l'ultimo". Nella discografia ogni uscita mostra "✓ Ascoltato" / "Saltato" (con "annulla") oppure "Arrivato qui", che segna tutto fino a quella uscita.
- [x] Le uscite nuove finiscono in fondo alla coda (sono le più recenti); un nuovo remix di un'uscita già ascoltata non torna nella coda.
- [x] Cosa recuperare, per artista: Album, EP, Singoli, Featuring (di default) e Raccolte (escluse di default).
- [x] Fine della discografia: sposta in Controllare / tieni qui / archivia, più l'opzione "sposta in automatico in Controllare".
- [x] Logica in `web/segnalibro.js`, con 6 test. Il segnalibro è salvato su Firebase nel documento dell'artista (`fatte`), quindi vale su tutti i tuoi dispositivi.
- [x] Sul telefono: League of Legends fino a "Take Over" e Amy Lee fino a "Aftermath" con «Arrivato qui». **Riuscita il 13/11/2026.**

### Fase 6 – Anteprime
- [x] Prova di fattibilità dal PC (13/11/2026), con i tuoi artisti più 13 molto noti e due preordini veri (ENHYPEN 20/11, Justice 11/12):
  - **iTunes / Apple Music** (ricerca pubblica, senza chiavi): mostra i preordini con la data futura ed è aggiornato → **scelto** (decisione del 13/11/2026);
  - **Deezer**: non mostra le uscite future;
  - **MusicBrainz**: rifiuta quasi tutte le richieste anonime (errore 503); servirebbe mandargli un contatto.
- [x] Client iTunes (`app/services/itunes.py`): circa 20 chiamate al minuto come chiede Apple; l'artista giusto è quello con il nome uguale e più titoli in comune con Deezer (cinque "Justice" su iTunes). Se il nome su iTunes è più lungo ("League of Legends Music") vale solo con almeno 3 titoli in comune. Dal PC: tutti e 9 gli artisti abbinati giusti.
- [x] Prova da GitHub ("Prova iTunes"): **riuscita il 13/11/2026**, Apple risponde anche dai server di GitHub, tutti e 9 gli artisti letti.
- [x] Nel controllo ogni 3 ore (`app/anteprime.py`), per gli artisti in Controllare e i tipi scelti negli Avvisi: notifica "In arrivo: … esce il …" una volta sola; se la data cambia si aggiorna senza un'altra notifica; promemoria "Esce oggi" il giorno dell'uscita; quando poi l'uscita arriva su Deezer niente seconda notifica (resta nello storico delle Novità); una settimana dopo l'annuncio sparisce. L'abbinamento con iTunes si salva e, se non c'è, si riprova dopo 7 giorni.
- [x] Nell'app: "In arrivo" in cima a Novità e nella pagina dell'artista, con "esce il … (tra N giorni)", Apple Music e, il giorno dell'uscita, Spotify.
- [x] Regole di Firebase: anteprime scritte solo da GitHub (11 prove). **Vanno incollate di nuovo nella console.**
- [x] Prova sull'emulatore con Deezer e iTunes veri: ENHYPEN e Justice in Controllare → due notifiche "In arrivo" (20/11 e 11/12), nessuna ripetizione al secondo giro, sezione "In arrivo" nell'app.
- [x] Pubblicata il 13/11/2026, regole incollate; primo controllo vero su GitHub riuscito (avviato a mano alle 19:23).

### Fase 7 – Rifiniture
Scelti il 13/11/2026: punti 1, 2 e la pulizia; Telegram per ora no.
- [x] Copia di sicurezza ed esportazione in JSON (Impostazioni → "Copia di sicurezza", `web/copia.js`): artisti con note, segnalibri e avvisi, argomento ntfy, storico delle Novità e uscite in arrivo. "Ripristina" riporta artisti e argomento (gli artisti con lo stesso codice vengono sostituiti, gli altri restano); Novità e In arrivo restano nel file come promemoria, perché le scrive solo GitHub. Provata sull'emulatore: artista tolto e ripristinato con il segnalibro, file sbagliato rifiutato.
- [x] Layout per il PC (da 900 px in su): liste di artisti a griglia (2 colonne, 3 da 1280 px), Novità e discografia su più colonne, pagina dell'artista con l'artista a sinistra e la discografia a destra, Impostazioni su due colonne; frecce ← → della tastiera per cambiare pagina (non mentre si scrive). Sul telefono non cambia niente. Provato a 1280 e a 375 px.
- [ ] Telegram come seconda notifica (facoltativo, per ora no).
- [x] Pulizia delle cartelle di lavoro e dei branch già uniti: 13 cartelle e 13 branch tolti dal PC e da GitHub il 13/11/2026, dopo aver controllato che fossero tutti già in `main`.

### Fase 8 – App Android in Flutter (programma del 15/11/2026)
Come CNV: un'app Android vera accanto all'app web, che legge e scrive **gli stessi documenti** di Firebase (`utenti/{codice}/…`), così le due funzionano insieme durante la prova. Il controllo su GitHub, Deezer, iTunes e il progetto Firebase `cns-chi-ni-sindimu` restano come sono.

**Controlli fatti prima di scrivere il programma (15/11/2026):**
- Letta l'app Flutter di CNV (`CNVTrue/mobile`, solo in lettura): store `ChangeNotifier` + `InheritedNotifier`, servizi dietro interfacce per i test, account Google + email con conferma, lista degli ammessi, notifiche FCM con i telefoni in `utenti/{uid}/telefoni`, avviso di aggiornamento da GitHub Releases (`app-vX.Y.Z`), firma da `key.properties`, icone da `tools/crea_icone.py`. Lette anche le regole e l'invio FCM di CNV (`app/push.py`, con `firebase-admin`).
- **Deezer dall'app**: risponde normalmente a un client "Dart" come quello di Flutter (discografia a pagine, ricerca, 12 richieste di fila senza blocchi). In Flutter niente JSONP: chiamate HTTP dirette.
- **Strumenti sul PC**: Flutter 3.35.7 / Dart 3.9.2 (come CNV), Java 21, Android SDK con build-tools 36.1, chiave di debug presente.
- **Controllo ogni 3 ore**: parte da solo (5 giri programmati, tutti riusciti), ma GitHub ne salta molti (5 in un giorno e mezzo invece di circa 12). Da sistemare a parte (vedi sotto).

**Differenze da CNV di cui tenere conto:**
- In CNS il controllo parla con Firebase via REST (senza `firebase-admin`): l'invio FCM si farebbe con l'API HTTP v1 di FCM e la stessa chiave dell'account di servizio, senza librerie nuove.
- Le regole di CNS hanno più raccolte (`artisti`, `novita`, `anteprime`): per le notifiche native vanno aggiunte `telefoni` e la scelta delle notifiche nelle impostazioni.
- Discografia, doppioni e segnalibro vanno riscritti in Dart: si provano con **gli stessi esempi** di `tests/fixtures/doppioni.json`, già condivisi da Python e JavaScript, così le tre versioni restano uguali.
- La copia di sicurezza dell'app deve usare lo stesso formato `cns-copia` versione 1 dell'app web.

**Fasi proposte** (un branch e una cartella di lavoro per fase, unione con `git merge --ff-only`):
- [x] **8.0 Preparazione** — fatta il 15/11/2026: app Android registrata, `google-services.json` in `Desktop\cns-chiavi`, Email/password attivato (da provare nella 8.2). Nella 8.1 aggiungere a `.gitignore`: `google-services.json`, `key.properties`, `*.jks`, `*.keystore`. Programma originale (la fai tu, con la mia guida): app Android `it.stardustxyz.cns` nel progetto Firebase di CNS, impronta SHA-1 della chiave di debug, accesso con email e password attivato in Authentication, `google-services.json` in `Desktop\cns-chiavi` (mai in git). Facoltativo ma utile: ruolo "Firebase Rules Admin" all'account di servizio, così le regole nuove si pubblicano da GitHub invece che a mano.
- [x] **8.1 Scheletro** — fatta il 15/11/2026 (Nineteenth Commit, provata sul telefono): progetto `mobile/`, tema verde e nero (#008000 e #33A833 come il web), menu in basso con scorrimento tra le pagine, icona con le cuffie (classica, adattiva, a tema, bianca per le notifiche), schermata di avvio scura, testi di Flutter in italiano.
- [x] **8.2 Accesso e ammessi** — fatta il 15/11/2026 (provata sul telefono, anche con Google): Google + email e password con conferma dell'email, stessa lista `config/ammessi` dell'app web, pagina Ammessi per l'amministratore, uscita con conferma, messaggio per chi non è ammesso.
- [x] **8.3 Liste e ricerca** — fatta il 15/11/2026 (provata sul telefono): Controllare e Recuperando da Firestore, ricerca su Deezer (nome o link), aggiunta, contatori.
  - [x] *Nuovo* – **Importare artisti** in un colpo solo, in due modi:
    - dal link di un **profilo Deezer pubblico**, con gli artisti preferiti di quel profilo;
    - da un **elenco di nomi incollato**, uno per riga: ogni nome viene cercato su Deezer, con una pausa tra le ricerche, usando la stessa regola "nome uguale con più fan".

    Prima di salvare, una schermata mostra cosa è stato trovato. Lì puoi togliere gli artisti sbagliati e scegliere se metterli in Controllare o in Recuperando. Chi è già in una lista viene saltato. Se il profilo è privato, l'app lo dice chiaramente.
- [x] **8.4 Pagina dell'artista** — fatta il 15/11/2026, in due parti (provate sul telefono): lista, nota, avvisi, discografia con i doppioni uniti e la copia sul telefono, segnalibro (Ascoltato, Salta, Annulla, Arrivato qui, fine discografia), pulsanti Spotify e Deezer.
  - [x] *Nuovo* – **Lista delle canzoni** di ogni uscita: toccandola si apre l'elenco dei brani, con numero, titolo e durata, la durata totale e i dischi separati se sono più di uno.
  - [x] *Nuovo* – **Ordine libero**: non serve più seguire l'ordine della discografia.
    - Ogni uscita ha il suo "✓ Ascoltato", accanto ad "Arrivato qui".
    - Nella lista delle canzoni si può spuntare **una canzone alla volta**, a caso.
    - L'uscita conta come ascoltata quando sono spuntate tutte le sue canzoni, oppure quando la segni tu.
    - Le canzoni spuntate si salvano nel documento dell'artista, in un campo nuovo accanto a `fatte`. Le regole di Firestore non vanno cambiate.
    - Anche l'app web deve leggere questo campo, per non perdere le spunte.
  - [x] *Nuovo* – **"Ti potrebbero piacere"**: nella pagina dell'artista, una riga con gli artisti simili dati da Deezer, ognuno con il pulsante + per aggiungerlo. Chi è già in una lista non compare.
  - [x] *Nuovo* – **"Cosa ascolto adesso?"**: un pulsante in Recuperando che sceglie a caso un'uscita non ancora fatta tra tutti gli artisti in Recuperando. Mostra copertina, artista e titolo, con i pulsanti "Ascoltato", "Un'altra" e "Apri su Spotify". Si possono escludere i singoli, se vuoi solo album.
- [x] **8.5 Novità e In arrivo** — fatta il 15/11/2026 (provata sul telefono, widget compresi), con Spotify, Deezer e Apple Music, e il contatore delle nuove.
  - [x] *Nuovo* – **Widget Android** per la schermata principale, in due versioni:
    - "Ultime uscite", con le ultime 3 Novità;
    - "Prossimo da recuperare", con l'uscita successiva di un artista in Recuperando.

    Toccandolo si apre l'app nel punto giusto. Il widget mostra i dati salvati dall'app l'ultima volta che è stata aperta. Con le notifiche native della Fase 8.7 si aggiorna anche quando arriva una novità.
- [x] **8.6 Copia di sicurezza** — fatta il 15/11/2026 (provata sul telefono; file di prova in `tests/fixtures/copia_web.json` e `copia_app.json`) compatibile con quella dell'app web (un file fatto dal web si ripristina nell'app e viceversa).
- [x] **8.7 Notifiche native (FCM)** — fatta il 15/11/2026 (regole incollate nella console, telefono registrato; prova d'invio con il workflow "Prova notifiche"). ntfy resta per chi usa solo il web: permesso di Android 13, scelta salvata nell'account, telefoni in `utenti/{uid}/telefoni`, regole nuove, invio dal controllo di GitHub, notte senza suono con un canale silenzioso, tocco che apre l'uscita nell'app. Poi ntfy tolto o lasciato, secondo la decisione 1.
  - Lezione: dopo aver incollato le regole nella console bisogna premere **"Pubblica"**, altrimenti restano una bozza e i telefoni vengono rifiutati ("Firebase non ha salvato questo telefono (permission-denied)"). Ora l'app mostra l'errore vero.
- [x] **8.8 Versione firmata e pubblicazione** — fatta il 15/11/2026: chiave `cns-firma.jks` (impronta SHA-1 aggiunta in Firebase), versione 1.0.0 provata sul telefono; release `app-v1.0.0` da pubblicare su GitHub: chiave di firma, release su GitHub `app-vX.Y.Z` (non pre-release) con l'APK, avviso di aggiornamento nell'app, pagina Privacy, "Elimina l'account" (che cancella anche artisti, Novità, In arrivo e telefoni), README.
- [ ] **8.9 Prova con gli amici.**

**Decisioni prese il 15/11/2026:**
1. **Notifiche**: FCM semplice (notifica nativa affidabile; toccandola si apre l'app sull'uscita, con Spotify a un tocco). **ntfy resta come scelta** per chi usa solo l'app web; si decide se toglierlo solo dopo che FCM funziona.
2. **Pacchetto** `it.stardustxyz.cns`, nome sotto l'icona **CNS** (proposta, si può ancora cambiare prima della Fase 8.0).
3. **Menu in basso come il web**: Controllare · Recuperando · Novità · Impostazioni. La ricerca è il pulsante + nelle liste; account, ammessi, notifiche e copia stanno in Impostazioni.
4. **Chiave di firma nuova**: `cns-firma.jks`, in `Desktop\cns-chiavi` con `google-services.json` (mai in git).
5. **Email e password solo nell'app Android** (come CNV); l'app web resta con Google.
6. **Funzioni nuove** (segnate con *Nuovo* nelle fasi 8.3–8.5): importazione degli artisti, lista delle canzoni, ordine libero con spunta per canzone, "Ti potrebbero piacere", "Cosa ascolto adesso?" e widget Android. Si fanno **direttamente nell'app Flutter**, per non scriverle due volte. Nell'app web arriva solo quello che serve perché le due app restino d'accordo: la lettura delle canzoni spuntate.

   Deezer dà tutto gratis:
   - le canzoni e le durate da `album/{id}/tracks`;
   - gli artisti simili da `artist/{id}/related`;
   - gli artisti preferiti di un profilo pubblico da `user/{id}/artists`.

   Da provare all'inizio della fase in cui servono.

**A parte, non legato all'app** (fatto il 24/12/2026: secondo orario al minuto 47, a metà tra due giri): il controllo ogni 3 ore parte meno spesso del previsto. Si può aggiungere un secondo orario programmato sfasato (come i "due giri" di CNV), così se GitHub ne salta uno l'altro c'è.

### Fase 9 – Lettore MP3 (app a parte, più avanti)
Un'app separata da CNS (decisione del 18/11/2026: tutto in una sola app sarebbe disordinato), con lo
stesso progetto Firebase di CNS: stesso accesso e stessa lista delle persone ammesse. Obiettivo:
staccarsi da Spotify ascoltando i propri MP3.
- [ ] Importazione dei file scelti dal telefono, salvati nello spazio dell'app.
- [ ] Libreria per artista e album dai tag, con i featuring divisi ("feat.", "&", ",").
- [ ] Playlist e riproduzione in background con i comandi nella schermata di blocco.
- [ ] Per ogni artista, le canzoni della discografia Deezer non ancora scaricate.
- [ ] Più avanti, facoltativo: "che canzone mia è questa?", il riconoscimento dal microfono **solo dei
  propri MP3**, con un programma libero (Olaf), senza internet e senza abbonamenti. Non sostituisce
  Shazam per la musica nuova (vedi Fase 10).

### Fase 10 – Riconoscimento delle canzoni, uno "Shazam personale" (app a parte, più avanti)
Un'altra app separata, sempre con lo stesso progetto Firebase di CNS. Obiettivo: staccarsi da Shazam.
Per riconoscere **qualsiasi** canzone serve un archivio enorme di impronte: nessuno lo regala, quindi
si usa un servizio, a pagamento dopo la prova.

**Servizio: da scegliere** (ti informi prima tu; confronto del 18/11/2026, prezzi da ricontrollare):

| Servizio | Gratis | Dopo | Note |
|---|---|---|---|
| AudD | prime 300 richieste, in 14 giorni | 2–5 $ ogni 1000 richieste | Il più semplice: 5–10 secondi di audio → titolo e artista |
| ACRCloud | prova di 14 giorni | a consumo (prezzi dopo l'iscrizione) | Usato dalle aziende, più complicato |
| ShazamKit (Apple) | il riconoscimento non si paga a richiesta | account sviluppatore Apple, 99 $ all'anno | L'archivio di Shazam, anche su Android; il "gettone" scade e va rinnovato (lo può fare GitHub) |

Le "API Shazam gratis" non ufficiali sono scartate: violano le condizioni d'uso e possono smettere
di funzionare da un giorno all'altro.

- [ ] 10.0 Scelta del servizio e prova di fattibilità: riconosce bene dal microfono del telefono, anche con rumore?
- [ ] 10.1 L'app: ascolta qualche secondo, mostra titolo, artista e copertina, con Spotify, Deezer e Apple Music.
- [ ] 10.2 Cronologia delle canzoni riconosciute, nell'account.
- [ ] 10.3 "+ Aggiungi l'artista a CNS": scrive direttamente nelle liste di CNS (Controllare o Recuperando).
- La chiave del servizio **non va nell'APK** (si estrarrebbe): sta in un documento di Firebase leggibile
  solo dalle persone ammesse, oppure, con ShazamKit, il gettone lo rinnova GitHub.

### Fase 11 – App web in Flutter al posto di quella in JavaScript (da decidere, studio rimandato)
Idea del 16/11/2026: con Flutter anche per il web ci sarebbe **un programma solo**, e sul web arriverebbero
le funzioni che oggi ha solo l'app Android (canzoni, ordine libero, importazione, artisti simili,
scelta a caso). Prima va capito se conviene: c'è uno studio di fattibilità da fare.

**Controlli già fatti (16/11/2026):** Firebase, account con email, copia di sicurezza, link e avviso
di versione funzionano anche sul web; Flutter per il web è già installato sul PC.

**Cosa andrebbe adattato:**
- **Deezer dal browser**: Deezer non permette ai siti di leggerlo direttamente (manca l'intestazione
  CORS, verificato il 16/11/2026), per questo il web di oggi usa JSONP. In Flutter web va rifatto lo
  stesso trucco per ricerca, discografia, canzoni, simili e profili. I link brevi `link.deezer.com`
  dal browser non si aprono: sul web serve il link lungo.
- **Google** sul web con la finestra a comparsa (come oggi).
- **Notifiche**: FCM sul web va con Chrome e Android; su iPhone solo con il sito aggiunto alla Home
  (iOS 16.4+). Sul web resterebbe ntfy.
- **Widget e cartelle del telefono** non esistono sul web: niente widget, copie delle discografie nel browser.
- **Layout per il PC**: l'app Flutter è fatta per il telefono, va resa larga (griglie, due colonne) come il web di oggi.
- **Peso**: qualche MB e prima apertura più lenta del web di oggi, che è leggerissimo.
- **Pubblicazione**: GitHub Pages dovrebbe costruire la versione Flutter (workflow nuovo).

**Programma, se si decide di farla** (senza mai lasciare il web spento):
- [ ] 11.0 Studio di fattibilità: versione Flutter in un indirizzo a parte (`…/CNS/prova/`) con accesso,
  liste e Deezer via JSONP; quella di oggi resta dov'è.
- [ ] 11.1 Adattamenti: ntfy sul web, salvataggi nel browser, niente widget, layout largo per il PC.
- [ ] 11.2 Il cambio: quando fa tutto quello che fa la vecchia, va all'indirizzo principale e `web/`
  si toglie; i file di prova condivisi con Python restano.

### Fase 12 – "Compare in": le canzoni in dischi di altri (programma del 20/12/2026)
CNS legge da Deezer solo la discografia dell'artista. Le canzoni in raccolte, colonne sonore o album di
altri non ci sono: per Amy Lee mancano, tra le altre, "Sally's Song", "Broken" (Seether) e "Break In" (Halestorm).

**Prova del 20/12/2026** (script a parte, codice di CNS non toccato):
- con i soli brani più ascoltati di Deezer se ne recuperano poche: Amy Lee 1, Noemi 5, Sia 6, Muse 0;
- con i titoli presi da MusicBrainz e cercati su Deezer, per Amy Lee sono 12 con l'ID giusto e 3 sotto un'omonima;
- "Bring Me to Life" di Katherine Jenkins non si trova in automatico: Amy Lee ne è solo l'autrice;
- NARDI su MusicBrainz non è collegato a Deezer, e cercandolo per nome esce Mauro Nardi;
- confronto con i 72 brani di Amy Lee su Spotify: 59 trovati, 13 no. Di questi, 11 su Deezer ci sono con l'ID giusto
  (9 della colonna sonora "Blind", "777" di ZIS, "All About Anna" di Cellogram) ma non sono su MusicBrainz: serve anche la ricerca per nome su Deezer;
- la ricerca per nome dà anche brani con l'ID giusto ma probabilmente di un'omonima (5, in dischi di Sonny Rolfe e Mohammed Salem);
- servono alcuni minuti per artista, e MusicBrainz a volte risponde "occupato" (503): bisogna riprovare.

**Regole:**
- MusicBrainz si usa solo se ha il link alla pagina Deezer dell'artista, mai per nome; altrimenti solo Deezer.
- Una canzone entra da sola se su Deezer ha l'ID dell'artista e lo stesso titolo di una su MusicBrainz (non uno che comincia uguale).
- ID giusto ma assente da MusicBrainz: va in "Da confermare", raggruppata per disco (un solo "È suo" per tutta "Blind").
- Nella ricerca per nome si guardano tutti gli artisti del brano, non solo il principale.
- Stesso nome ma ID diverso: va in "Da confermare".
- Massimo una richiesta al secondo a MusicBrainz, con un nome dell'app riconoscibile e senza email personali.

**Come si cercano** (deciso il 20/12/2026; per Amy Lee da 39 canzoni a circa 70 su 72 di Spotify):
1. Discografia di Deezer, come oggi.
2. MusicBrainz → Deezer: i titoli di MusicBrainz cercati su Deezer, controllando l'ID. Se coincidono, la canzone entra da sola. **Si fa per primo.**
3. Ricerca per nome su Deezer, guardando tutti gli artisti del brano: quello che trova solo questo giro va in "Da confermare", raggruppato per disco.
4. Aggiunta a mano, per i pochi casi che nessuna fonte collega (es. "The Reckoning" live).
5. Più avanti, facoltativo: Spotify come quarto giro, solo per uso personale (Premium sempre attivo, massimo 5 persone oltre al proprietario). Non nella versione per gli store.

La ricerca completa parte quando si aggiunge un artista; poi un aggiornamento ogni una o due settimane, non ogni 3 ore.

**Passi:**
- [x] 12.1 Ricerca su GitHub (giro 2 per primo, poi il 3), separata dal controllo ogni 3 ore. Con i test. In un branch a parte.
- [x] 12.2 Salvataggio su Firebase (`app/giro_compare_in.py`, workflow "Compare in", una volta a notte):
  - `compare/{ID Deezer}`: un documento per artista, uguale per tutti, scritto solo da GitHub. Ogni canzone ha `chiave`, `stato` ("certa" o "confermare"), titolo, artisti, disco, data, copertina e link. L'app legge un documento per ogni artista aperto;
  - `config/compare_in`: quando ricercare ogni artista (14 giorni, 1 giorno dopo un errore). Prima i nuovi, poi i più vecchi;
  - scelte della persona nel suo artista, campo `compare`: `{chiave: {s, t}}` con `s` = "c" (è suo), "n" (non è suo), "a" (ascoltata). Una nuova ricerca non le tocca e si possono sempre cambiare o togliere;
  - letture in più: circa 50 al giorno a persona con 50 artisti, oltre alle 400 del controllo;
  - le regole vanno pubblicate a mano prima dell'app nuova (`docs/regole-compare-in.md`).
- [x] 12.3 (23/12/2026, `web/compare.js` e `web/apparizioni.js`, nell'app `compare_in.dart`; le prime 8 canzoni in vista, le altre da aprire) Sezione "Compare in" nella pagina dell'artista, app e sito: titolo, artista principale, disco, anno, spunta "Ascoltato".
- [x] 12.4 (23/12/2026: si conferma un disco intero, poi ogni canzone si può nascondere, rimettere o segnare da sola) "Da confermare": "È suo" / "Non è suo", con la scelta ricordata e modificabile: anche dopo si deve poter tornare indietro (chiesto da Vinz il 23/12/2026). Il campo `compare` va aggiunto anche alla copia di sicurezza (`web/copia.js` e `copia.dart`), altrimenti un ripristino perde le scelte.
- [x] 12.5 (24/12/2026, `web/apparizioni.js` e `web/compare.js`, nell'app `add_song.dart` e `compare_in.dart`) "Aggiungi una canzone" a mano, con il link di Deezer. La canzone sta nella scelta della persona, `compare.{chiave}.canzone`, con gli stessi campi di `compare/{ID Deezer}`: niente da cambiare nelle regole e la copia di sicurezza la tiene. Se poi la trova anche GitHub non è doppia. Se Deezer non indica l'artista in quella canzone, prima di aggiungerla si chiede.
- [x] 12.6 Canzoni che Deezer non ha (25/12/2026): in "Aggiungi una canzone", scheda "Scritta a mano" con titolo, di chi è il disco e link facoltativo, in app e sito. Si salva in `compare` come quelle aggiunte con il link, quindi le regole di Firebase non cambiano.
  - Scartato il riquadro con i dati di Spotify: la policy vieta di integrare i suoi contenuti con quelli di un altro servizio, e CNS usa Deezer.
  - Scartato il riquadro automatico con MusicBrainz: su 5 artisti provati più di metà dei titoli non mancava davvero (live, mix, titoli giapponesi che Deezer scrive in caratteri latini).
- [x] 12.8 Funzioni nuove (25/12/2026), in app e sito:
  - "Da ascoltare": dai tre puntini di un'uscita o da una Novità, "Ascolta più tardi"; la pagina si apre da Controllare e Recuperando. Campo `ascoltare` dell'artista, con titolo e copertina, così la lista si apre senza Deezer (`ascolto.dart`, `listen_later.dart`; `web/ascolto.js`, `web/dopo.js`).
  - Voto da 1 a 5 e nota per ogni uscita: campo `voti` dell'artista. I due campi stanno anche nella copia di sicurezza.
  - Riepilogo del venerdì (`app/riepilogo.py`): spento finché non si accende in Impostazioni (`utenti/{uid}`: `riepilogo`). Parte al primo giro da venerdì alle 9 a domenica sera, una volta sola.
  - Calendario delle uscite da Novità, e "Aggiungi al calendario" che apre Google Calendar senza chiedere permessi (`calendar_page.dart`, `web/calendario.js`).
  - La nota dell'artista sta in un file suo (`artist_note.dart`).
  - **Regole di Firebase cambiate** (`ascoltare`, `voti`, `riepilogo`): pubblicate il 25/12/2026.
- [x] 12.7 Avviso per le canzoni nuove sui dischi di altri (25/12/2026), spento finché non si accende in Impostazioni (`utenti/{uid}`: `dischi_altri`). Solo artisti in Controllare con i featuring accesi.
  - Il giro della notte (`giro_compare_in.py`) confronta la ricerca con quella di prima: le canzoni certe e uscite negli ultimi 60 giorni vanno in `compare_nuove/{artista}`. La prima ricerca di un artista non avvisa.
  - Il controllo di ogni 3 ore (`controllo.py`, `queue_songs`) le scrive in Novità, manda la notifica e svuota la coda. Se la notifica non riesce, riprova.
  - Ogni artista si cerca ogni due settimane: l'avviso può arrivare con quel ritardo.
- Omonimi con MusicBrainz (provato il 24/12/2026, scartato): su 6 artisti e 155 uscite di Deezer, 6 non risultano su MusicBrainz e solo una è davvero di un omonimo ("Je L'avoue" sotto Amy Lee); le altre 5 sono uscite sue recenti o rare. Di nessuna MusicBrainz dice che è di un altro. Resta "Non è suo".

---

## 5. Decisioni prese (11/11/2026)

1. ~~Database~~ → deciso: **Firebase** (vedi "Il database" più sotto).
2. ~~Nome~~ → deciso: **CNS – Chi Ni Sentimu**.
3. ~~Colori e icona~~ → deciso: verde **#008000** su nero; icona nera con le cuffie verdi.
   - #008000 si usa per l'icona, i pulsanti (con il testo bianco sopra si legge bene), il menu attivo e la barra del telefono.
   - Per i testi piccoli e i link sul nero, #008000 è troppo scuro (contrasto 3,3: per leggere bene serve almeno 4,5). Lì si usa lo stesso verde più chiaro, **#33A833** (contrasto 5,4).
   - È diverso dal verde di Spotify (#1DB954), così CNS non sembra un'app di Spotify.
4. **Notifiche**:
   - ~~frequenza~~ → deciso: **ogni 3 ore**, 8 giri al giorno, a minuti "strani" (es. :17) perché allo scoccare dell'ora GitHub è più carico e ritarda di più. Con 8 giri non serve il giro doppio di CNV: se uno salta, c'è il successivo;
   - ~~notte~~ → deciso: **dalle 23 alle 8 (ora italiana) le notifiche arrivano senza suono** (priorità bassa di ntfy); i controlli continuano anche di notte. Gli orari si potranno cambiare dalle Impostazioni;
   - ~~raggruppamento~~ → deciso: **fino a 3 uscite, una notifica per ognuna** (copertina e pulsanti); **da 4 in su, una notifica sola** ("5 uscite nuove: Ava Max, Lady Gaga…") che apre la pagina Novità.
5. ~~Featuring~~ → deciso: **segnalati di default** per ogni artista nuovo; si spengono artista per artista.

---

## 6. Regole fisse di lavoro

- Una funzione alla volta: un branch per funzione in una cartella separata (git worktree); merge in `main` solo dopo l'ok.
- Dopo ogni modifica: test automatici, poi prova nel browser a 375 px con screenshot; si dice cosa è stato provato e cosa no.
- Commit in italiano, numerati in inglese da "First Commit":
  riga 1 `<Ordinale> Commit`, riga 2 titolo generale, poi una riga per cambiamento con `+` aggiunte, `-` tolte, `~` modifiche.
- Il messaggio di commit si propone sempre prima; commit, merge e push solo dopo l'ok.
- Nessun riferimento all'AI nei commit e nel progetto.
- Segreti mai nel repository: solo `.env` (in `.gitignore`) e segreti di GitHub; controllo prima di ogni commit.
- Tutto il testo dell'app è in italiano.
