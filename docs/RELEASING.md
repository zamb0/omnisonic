# Pubblicare una release

Il lavoro si unisce in `dev`, `dev` si porta in `main` e un tag `vX.Y.Z` su
`main` fa partire [`build.yml`](../.github/workflows/build.yml), che compila
Android e Linux e pubblica la GitHub Release.

Queste regole valgono per ogni release, senza eccezioni.

## Preparazione (una volta sola)

La firma Android deve essere definitiva: senza i secret la CI firma con una
chiave di debug, e un'app installata non può aggiornarsi a un APK firmato con
una chiave diversa.

1. Creare il keystore fuori dal repository:

   ```bash
   keytool -genkeypair -v -keystore ~/omnisonic-release.jks -alias omnisonic -keyalg RSA -keysize 4096 -validity 10000
   ```

2. Conservare file e password in un posto sicuro, con una copia. Se si perdono,
   le app già installate da GitHub non si possono più aggiornare. Non vanno mai
   committati.
3. Impostare in GitHub (Settings > Secrets and variables > Actions) i secret
   `ANDROID_KEYSTORE_BASE64` (il file in base64), `ANDROID_KEYSTORE_PASSWORD`,
   `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD`.

## Passi

1. **Unire le PR in `dev`**, secondo [BRANCHING.md](BRANCHING.md). Su queste PR la
   CI esegue solo analyze e test. Se una PR può rompere la compilazione (codice
   nativo, dipendenze, versione di Flutter), avviare a mano il workflow Build
   sul suo branch. I titoli delle PR finiscono nelle note di release: devono
   essere chiari.
2. **Aggiornare `version` in `pubspec.yaml`**, per esempio `0.0.5+2`. La parte
   prima del `+` è uguale al tag senza `v`; il numero dopo il `+` cresce a ogni
   release, perché Android lo usa per riconoscere un aggiornamento.
3. **Controllare in locale.** La CI non confronta le immagini golden: solo qui
   si vede se sono cambiate. Devono passare tutti:

   ```bash
   flutter pub get --enforce-lockfile
   flutter analyze
   flutter test
   ```

4. **Provare l'aggiornamento su un dispositivo**, installando la nuova versione
   sopra la precedente. È essenziale se è cambiato lo schema del database
   (`schemaVersion` aumentato e ramo `onUpgrade` presente).
5. **Portare `dev` in `main` con una PR e un merge commit**, solo dopo che la
   CI ha compilato Android e Linux su quella PR. Il merge pubblica subito sito e
   web app, prima del tag.
6. **Creare il tag su `main`**, solo quando tutto il resto è a posto:

   ```bash
   git fetch origin
   git tag -a v0.0.5 origin/main -m "v0.0.5"
   git push origin v0.0.5
   ```

7. **Verificare la release.** Devono esserci 4 APK e il pacchetto Linux con la
   versione giusta nel nome. Nel job Android il passo `Set up release keystore`
   deve risultare eseguito, non `skipped`. Infine installare l'APK pubblicato.

## Regole

- **Mai spostare o riusare un tag pubblicato.** Un errore si corregge con una
  versione nuova.
- **Nessun ritorno indietro.** Android non installa sopra un'app una versione
  con numero di build più basso: anche per annullare una modifica serve una
  release nuova.
- **`pubspec.lock` si committa insieme a `pubspec.yaml`** e deve superare
  `flutter pub get --enforce-lockfile`.
- **L'ID dell'app, `me.zambo.omnisonic`, non si cambia.** Un ID diverso è
  un'altra app, senza i dati di quella installata.
- **Stessa versione di Flutter in locale e in CI.** `FLUTTER_VERSION` va
  aggiornato insieme in `build.yml`, `checks.yml` e `pages.yml`.
- **Dopo la release `dev` contiene tutto `main`**, correzioni urgenti comprese.
