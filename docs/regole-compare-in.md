# Pubblicare le regole per "Compare in"

Le regole nuove aggiungono due cose a quelle di oggi: la lettura di `compare/{artista}` e il campo
`compare` negli artisti di ogni persona. Il resto non cambia, quindi l'app e il sito di oggi
continuano a funzionare anche dopo.

1. Apri `firebase/firestore.rules` del branch `compare-in` e copia tutto il testo.
2. Vai su https://console.firebase.google.com, progetto `cns-chi-ni-sindimu`, poi Firestore Database, scheda Regole.
3. Prima di cambiare, copia le regole che ci sono adesso in un file di testo: servono per tornare indietro.
4. Incolla il testo nuovo al posto di quello vecchio e premi Pubblica.
5. Apri il sito, entra, sposta un artista in un'altra lista e rimettilo dov'era: deve salvare senza errori.

Se qualcosa non va, incolla di nuovo le regole vecchie e pubblica.

Il giro "Compare in" su GitHub non passa dalle regole. Parte da solo ogni notte quando il branch è
unito in `main`; la prima volta conviene avviarlo a mano da Actions, "Compare in", Run workflow.
Dal registro si vedono solo i numeri.
