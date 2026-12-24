# Store: privacy, sicurezza dei dati, account di prova

Risposte pronte da copiare nelle console di Google Play e App Store Connect.
Ricavate dal codice di CNS 1.1.0 (dicembre 2026): Firebase Auth, Firestore, Firebase Cloud
Messaging, Google Sign-In. Niente Analytics, niente Crashlytics, niente pubblicità.
Se aggiungi una di queste cose, le risposte cambiano.

## Prima di tutto

1. Pubblica le regole nuove (`firebase/firestore.rules`) nella console di Firebase.
2. Dopo il push su main le pagine sono online con il sito:
   - Privacy: `https://stardustxyz.github.io/CNS/privacy.html`
   - Eliminazione account: `https://stardustxyz.github.io/CNS/elimina-account.html`
3. Usa questi due indirizzi nelle console (Play: "Norme sulla privacy" e "Eliminazione dell'account";
   Apple: "Privacy Policy URL").

## Google Play: modulo "Sicurezza dei dati"

Domande generali

| Domanda | Risposta |
|---|---|
| L'app raccoglie o condivide dati utente dei tipi richiesti? | Sì |
| Tutti i dati raccolti sono criptati in transito? | Sì (Firebase usa sempre HTTPS) |
| Fornisci un modo per chiedere l'eliminazione dei dati? | Sì: nell'app, nell'app web e con la pagina `elimina-account.html` |
| Condividi dati con terze parti? | No. Google (Firebase) e GitHub lavorano per conto tuo: per Google sono "fornitori di servizi", non condivisione |

Tipi di dati raccolti. Tutti: raccolti, non condivisi, non trattati in modo temporaneo, obbligatori
(senza account CNS non si usa).

| Categoria → tipo | Cosa è in CNS | Scopo |
|---|---|---|
| Informazioni personali → Indirizzo email | email dell'account | Gestione dell'account, Funzionalità dell'app |
| Informazioni personali → Nome | nome, solo se entri con Google | Gestione dell'account |
| Informazioni personali → ID utente | l'ID dell'account Firebase | Gestione dell'account, Funzionalità dell'app |
| Attività nelle app → Altri contenuti generati dagli utenti | artisti seguiti, liste, note, segnalibro, canzoni spuntate, tipi di avviso | Funzionalità dell'app |
| ID dispositivo o altri ID → ID dispositivo o altri ID | il codice del telefono per le notifiche (token FCM) | Funzionalità dell'app (notifiche) |

Non spuntare: posizione, contatti, foto, file, cronologia di navigazione, diagnostica, dati
finanziari, salute. La copia di sicurezza è un file che la persona salva sul telefono: CNS non lo riceve.

## Apple: etichette della privacy (App Store Connect → Privacy dell'app)

- Dati usati per tracciarti: nessuno.
- Dati collegati alla tua identità, tutti con scopo "Funzionalità dell'app":
  - Informazioni di contatto → Indirizzo email; Nome
  - Identificatori → ID utente; ID dispositivo (il token delle notifiche: dichiararlo è la scelta prudente)
  - Contenuti dell'utente → Altri contenuti dell'utente (artisti, note, segnalibri)
- Dati non collegati alla tua identità: nessuno.

"Usate i dati per tracciare?": No. Niente IDFA, quindi niente richiesta App Tracking Transparency.

## Account di prova per i revisori

Apple (sempre) e Google (quando serve il login) vogliono un account per provare l'app.

1. Crea un account email e password dall'app, con un indirizzo che controlli. Con Gmail puoi usare
   un alias: `tuonome+cnsdemo@gmail.com` arriva nella tua stessa casella.
2. Apri il link di verifica arrivato per email (senza verifica Firestore non salva niente).
3. Aggiungi qualche artista in Controllare e in Recuperando, così il revisore vede l'app piena.
4. Scrivi email e password solo nelle console:
   - Play Console → Contenuti dell'app → Accesso alle app
   - App Store Connect → la versione → Informazioni per la revisione → Accesso
5. Non scriverle nel repository né nella scheda del Second Brain. Non eliminare quell'account.

## Versioni per gli store

- Android: `flutter build appbundle --release --dart-define=STORE=true`. Con `STORE=true` l'app non
  controlla e non scarica gli aggiornamenti da GitHub (Play lo vieta). L'APK da passare a mano resta
  `flutter build apk --release`, senza il flag.
- iPhone: il controllo degli aggiornamenti da GitHub è sempre spento.

## Limiti del piano gratuito di Firebase (Spark)

Valori della pagina prezzi di Firebase a dicembre 2026: ricontrollali su
`https://firebase.google.com/pricing` prima di aprire l'app a tutti.

| Servizio | Limite gratuito | Cosa usa CNS |
|---|---|---|
| Firestore: letture | 50.000 al giorno | "Compare in" rilegge tutti gli artisti una volta a notte; ogni giro (al massimo 16 al giorno) legge tutti gli artisti di tutti, più In arrivo e telefoni; un giro al giorno anche Novità e impostazioni; l'app legge le liste a ogni apertura |
| Firestore: scritture | 20.000 al giorno | Novità e "visti" scritti dal controllo, modifiche alle liste |
| Firestore: cancellazioni | 20.000 al giorno | Novità svuotate, eliminazione account, pulizia |
| Firestore: spazio | 1 GiB | pochi KB per account |
| Authentication | gratis | email di verifica con un limite giornaliero |
| Cloud Messaging | gratis | |

Stima: con 50 artisti a persona il controllo fa al massimo 800 letture al giorno per persona (16 giri, ma GitHub ne salta molti) e "Compare in"
altre 50, più le aperture dell'app. Il limite arriva intorno alle 60 persone attive. Prima di allora va deciso se
passare al piano Blaze (a consumo, serve una carta) o cambiare il controllo, per esempio leggendo
gli artisti una volta sola e tenendo una copia su GitHub tra un giro e l'altro.
Se un giorno si supera, Firestore smette di rispondere fino alle 9 del mattino (mezzanotte in
California): non si paga niente, perché il piano Spark non ha una carta collegata.
