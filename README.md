# SportiliApp iOS

App Swift/SwiftUI per schede di allenamento, esercizi, note, pesi e avvisi, con companion Apple Watch e widget. Accesso tramite codice; backend Firebase condiviso con Android. Non contiene l'admin Android.

## Avvio

Aprire `SportiliApp.xcodeproj` in Xcode, selezionare lo schema `SportiliApp` e un dispositivo o simulatore compatibile. Le dipendenze Swift Package Manager sono definite nel progetto: risolverle senza aggiornarle per attività non correlate. Per cartelle sincronizzate serve Xcode 16+; deployment target, versioni e firma sono definiti nel progetto. Per Watch e provisioning vedere le guide dedicate sotto.

## Mappa del codice

| Area | Punto di ingresso |
| --- | --- |
| Avvio e tema | `SportiliApp/SportiliAppApp.swift` |
| Accesso con codice | `SportiliApp/LoginView.swift` |
| Navigazione e scheda | `SportiliApp/User/ContentView.swift`, `HomeView.swift`, `DayView.swift` |
| Caricamento scheda | `SportiliApp/Model/Scheda.swift`, `SchedaViewModel.swift` |
| Esercizio e dati Firebase | `SportiliApp/User/EsercizioView.swift`, `SportiliApp/Model/ExerciseDetailViewModel.swift` |
| Editor, progressi e timer UI | `PhoneFeatures/` |
| Avvisi e impostazioni | `SportiliApp/User/AlertsView.swift`, `SettingsView.swift`, `SportiliApp/Model/AlertsViewModel.swift` |
| Bridge iPhone/Watch e superfici native | `PhoneCompanion/`, `CompanionShared/`, `SurfaceShared/` |
| Companion ed estensioni | `SportiliWatch/`, `SportiliWidgets/` |

## Guide da leggere quando pertinenti

- [Test e fixture locali](Tests/README.md): scegliere il controllo relativo alla modifica.
- [Pesi multi-serie e compatibilità legacy](Tests/WeightSessions.md).
- [Protocollo Watch, sincronizzazione, test e limiti](Tests/WatchCompanion.md).
- [Timer persistente, notifiche, Live Activity, widget e provisioning](Tests/NativeSurfaces.md).

Nel workspace completo, la suite condivisa è in `../SportiliApp_Android/firebase-compatibility/`. Prima di cambiare contratti Firebase, controllare lettori/scrittori Android e admin e le versioni già installate. Una prova con fixture locali non dimostra il funzionamento del backend o la distribuzione negli store.
