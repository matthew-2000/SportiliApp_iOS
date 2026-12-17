# Tab Progressi e storico allenamenti

Tutto è calcolato sul telefono: nessun nuovo campo o servizio su Firebase.

- **Esercizi e record**: da `users/{code}/weightSessions` (peso più alto di ogni registrazione per serie)
  e da `users/{code}/exerciseData/{key}/weightLogs` (pesi singoli), uniti per chiave esercizio.
  Il nome mostrato viene dalla scheda (`ExerciseNameCache`), altrimenti dalla chiave (`panca_piana` → "Panca piana").
  "Nuovo record": l'ultima registrazione che supera tutte le precedenti, negli ultimi 30 giorni.
- **Riepilogo del mese**: giorni con almeno un peso salvato o un allenamento concluso; settimane di fila
  (lunedì-domenica) contando anche la settimana scorsa se quella in corso è ancora vuota.
- **Storico allenamenti**: solo su questo dispositivo, in `UserDefaults["workoutHistory.v1"]`, al massimo 300,
  filtrato per codice utente. Una voce nasce quando si termina (o si sostituisce) un allenamento in corso con
  almeno una spunta.

Formato JSON di una voce (da riusare uguale su Android, es. in DataStore/SharedPreferences):

```json
{"id": "UUID", "owner": "CODICE", "dayName": "Giorno A", "startedAt": 787000000.0,
 "endedAt": 787003000.0, "exercisesDone": 3, "exercisesTotal": 3, "setsDone": 10}
```

Le date sono quelle di `JSONEncoder` predefinito di Swift (secondi dal 1° gennaio 2001); su Android
conviene convertirle o usare millisecondi Unix in un formato proprio, visto che lo storico non si sincronizza.

Test della logica: `python3 Tests/run_weight_session_tests.py` (include `ProgressOverviewTests.swift`).
Screenshot: `Tests/run_exercise_previews.py --workout` (scenari `10-progress` … `13-progress-all`).
