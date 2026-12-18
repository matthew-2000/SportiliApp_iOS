# Verifiche iOS

Eseguire i comandi dalla root iOS e scegliere i controlli pertinenti. Queste istruzioni descrivono i runner disponibili, non un esito aggiornato. I test nuovi vanno in `SportiliAppTests/`; i runner Python restano per regressioni mirate, fixture e confini SDK.

## Logica e XCTest

Da Xcode: Product → Test sullo schema `SportiliApp`. Da terminale, indicando un simulatore disponibile:

```sh
xcodebuild test -project SportiliApp.xcodeproj -scheme SportiliApp \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' CODE_SIGNING_ALLOWED=NO
```

| Modifica | Runner Python (`python3 Tests/<nome>`) |
| --- | --- |
| Scadenza, giorni residui e richiesta scheda | `run_model_tests.py` |
| Login, timeout/retry, refresh, cambio utente e osservatori | `run_lifecycle_tests.py` |
| Note per parte, scrittura unica, chiavi legacy e conservazione storico | `run_note_tests.py` |
| Input peso, bozza/pending/retry, campioni del grafico e parser timer | `run_s05_tests.py` |
| Immagini: reset, callback tardive, errore/retry e dati invalidi | `run_image_loader_tests.py` |
| Pesi multi-serie e compatibilità | `run_weight_session_tests.py` |

I runner compilano codice reale Foundation/ViewModel e, dove necessario, sostituiscono il confine SDK con doubles in memoria. Non verificano la rete del vero SDK né accedono al backend di produzione. Scadenza e richiesta usano l'istante effettivo di fine; la UI mostra giorni di calendario nell'ultima settimana e «Meno di un giorno rimanente» sotto un giorno.

## Anteprime e prove interattive

Con un Simulator già avviato:

```sh
python3 Tests/run_home_previews.py --simulator SIMULATOR_UDID --output /tmp/sportili-home
```

| Flusso | Runner | Controlli principali |
| --- | --- | --- |
| Scheda | `run_home_previews.py` | Attiva, in scadenza, terminata, richiesta, vuoto/errore, refresh con cache |
| Login | `run_login_previews.py` | Aiuto, errore, codice lungo e tastiera software |
| Giorno/esercizio | `run_exercise_previews.py`, `run_s04_previews.py` | Nomi lunghi, 1/2/3 parti, selezione, immagini/fullscreen, timer |
| Pesi/note/grafico | `run_s05_previews.py` | Virgola/punto, tastiera, pending/retry, bozza/scarto, 0/1/10/12 campioni |
| Avvisi/impostazioni | `run_alerts_settings_previews.py` | Priorità, vuoto/errore, testo lungo, versione, link/logout e relativi errori |

Usare `--help` per gli scenari e le opzioni del singolo runner: `--packages` riusa SourcePackages, `--derived-data` una build isolata, `--scenarios` limita le catture; `--keep-installed` permette prove manuali. Gli host usano copie temporanee e bundle distinti senza configurare Firebase, con dati/immagini locali. I runner iPhone separano Watch/widget nella copia: le estensioni richiedono le prove dedicate.

**Non attivare richiesta nuova scheda o retry Home:** nell'host Home quei callback restano di produzione. Il retry del modello è coperto dal runner lifecycle; gli altri callback vanno verificati nel relativo host. Login usa letture fake; link/logout negli scenari impostazioni sono gestiti localmente. Gli screenshot non sono asserzioni UI: controllare light/dark, Dynamic Type, scroll, tastiera realmente visibile e raggiungibilità delle azioni. Verificare che gli editor conservino bozza e dati per parte e che il grafico espliciti le ultime dieci registrazioni con intervalli variabili.

Se si usa `--keep-installed`, disinstallare al termine con `xcrun simctl uninstall SIMULATOR_UDID BUNDLE_ID`. Bundle: `com.sportili.local-home-preview`, `com.sportili.local-login-preview`, `com.sportili.local-exercise-preview`, `com.sportili.local-s04-preview`, `com.sportili.local-s05-preview`, `com.sportili.local-alerts-settings-preview`.

## Shell completa e test UI

`run_s11_qa.py` crea una copia con target XCTest tramite Ruby `xcodeproj` e dipendenze `S11Fixture`; il progetto originale resta invariato. Login, tab, giorno, esercizio e impostazioni mantengono il controllo di flusso reale; peso/note, retry, link e logout usano callback locali. Il timer ha il controllo Auth sostituito soltanto nella copia. **La richiesta nuova scheda non è simulata: non attivarla.**

```sh
python3 Tests/run_s11_qa.py --simulator SIMULATOR_UDID --output /tmp/sportili-qa \
  --packages /percorso/SourcePackages --derived-data /tmp/sportili-qa-build
```

`--build-only` conserva il `.xctestrun`; `--only-testing target/classe/metodo` limita i casi. `--keep-installed` permette controlli manuali: rimuovere poi `com.sportili.local-s11-preview` e `com.sportili.local-s11-uitests.xctrunner`. Test/screenshot/gerarchie non sostituiscono VoiceOver su dispositivo fisico, test backend, background o build completa delle estensioni.

## SDK reale e funzionalità native

Nel workspace completo, da `SportiliApp_Android/firebase-compatibility/`, con Simulator avviato:

```sh
IOS_SIMULATOR_UDID=SIMULATOR_UDID npm run test:ios-sdk
```

Il runner usa il vero SDK iOS con Auth/RTDB locali `demo-sportili-compat`, progetto temporaneo e bundle distinto rimosso alla fine. Copre login/retry, realtime, cambio utente e note senza perdita di storico/campi sconosciuti. Non usa dati di produzione e non dimostra compatibilità dei binari distribuiti.

- [Pesi multi-serie: formato e regressioni](WeightSessions.md).
- [Watch: protocollo, test di sincronizzazione/trasporto e SDK locale](WatchCompanion.md).
- [Recupero, notifiche, Live Activity, widget e provisioning](NativeSurfaces.md).
