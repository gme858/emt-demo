/* Vokiečių kalba: anketa.tekstai.js vertimas */
KALBA.add('de', { ank: {
  title: 'Mitgliederfragebogen', open: 'Fragebogen öffnen', empty: 'nicht beantwortet',
  states: { draft: 'wird ausgefüllt', sent: 'wartet auf Prüfung', back: 'zur Korrektur zurückgegeben', ok: 'angenommen' }, notYet: 'Der Fragebogen wird ab der Phase „{name}“ ausgefüllt.', waiting: 'Zu prüfen: Fragebogen', fillsNow: 'Der Fragebogen wird noch ausgefüllt. Sie sehen die Antworten, sobald er eingereicht ist.',
  checked: 'Angenommen {date}', health: 'Gesundheitsdaten', healthHidden: 'Diesen Teil sehen nur Personen mit dem Recht „Gesundheit der Mitglieder“.', healthShow: 'Gesundheitsdaten anzeigen', healthLog: 'Das Öffnen wird protokolliert.', none: 'Dieses Mitglied hat den vollständigen Fragebogen im System nicht ausgefüllt.',
  accept: 'Fragebogen annehmen', acceptBack: 'Zurückgeben', comment: 'Anmerkung für die Bewerberin oder den Bewerber (bei Rückgabe Pflicht)',
  me: {
    any: 'Abschnitte: {n}. Füllen Sie sie in beliebiger Reihenfolge aus und unterbrechen Sie jederzeit: Die Antworten werden gespeichert.', ready1: 'Ausgefüllt: {n} von {all}', prep: 'Bitte bereithalten', partOk: 'Ausgefüllt, Änderung möglich', partBad: 'Eine Antwort muss korrigiert werden', partLeft: 'Noch offen: {n}', partNone: 'Noch nicht ausgefüllt', partFree: 'Freiwillig, bitte trotzdem ansehen', unsent: 'Die Änderungen am Fragebogen sind noch nicht eingereicht.',
    states: { draft: 'noch nicht eingereicht', sent: 'wird geprüft', back: 'muss korrigiert werden', ok: 'angenommen' }, about: 'Abschnitte mit Fragen: {n}. Sie müssen nicht alles auf einmal ausfüllen, die Antworten werden gespeichert.', fill: 'Fragebogen ausfüllen', change: 'Fragebogen ändern',
    step: 'Abschnitt {n} von {all}', next: 'Speichern und weiter', nextSent: 'Weiter', choose: 'Bitte auswählen', optional: 'optional',
    healthNote: 'Die Antworten in diesem Abschnitt sehen nur die medizinische Leitung, die Teamleitung und die Stellvertretung. Die für die Auswahl zuständige Person sieht sie nicht.', sentNote: 'Der Fragebogen ist bereits eingereicht. Änderungen gelten erst, wenn Sie im letzten Abschnitt „Fragebogen einreichen“ drücken.',
    last: 'Prüfen und einreichen', lack: 'Noch zu beantworten oder zu korrigieren:', ready: 'Alle Pflichtfragen sind beantwortet.', agree: 'Ich bestätige', send: 'Fragebogen einreichen', needAgree: 'Markieren Sie die Bestätigung, um den Fragebogen einzureichen.', sent: 'Fragebogen eingereicht',
  },
  set: {
    prep: 'Was vor dem Ausfüllen bereitliegen sollte (für Bewerber/innen sichtbar)', when: 'Wann die Frage erscheint', always: 'Immer', whenIs: 'Wenn „{q}“ mit „{v}“ beantwortet ist',
    title: 'Mitgliederfragebogen', text: 'Fragen, die Bewerber/innen auf ihrer Seite beantworten. Die Antworten in Gesundheitsabschnitten sehen nur Personen mit dem Recht „Gesundheit der Mitglieder“.', stage: 'Ab welcher Phase auszufüllen', off: 'Kein Fragebogen', consent: 'Bestätigung, die Bewerber/innen markieren', part: 'Name des Abschnitts', health: 'Gesundheitsdaten', questions: 'Fragen: {n}', addPart: 'Abschnitt hinzufügen', addQuestion: 'Frage hinzufügen',
    label: 'Frage', note: 'Erläuterung', type: 'Art der Antwort', types: { text: 'Kurzer Text', long: 'Langer Text', date: 'Datum', number: 'Zahl', select: 'Eine aus der Liste', multi: 'Mehrere aus der Liste' }, options: 'Mögliche Antworten, eine pro Zeile', must: 'Pflicht', map: 'Bei Aufnahme als Mitglied eingetragen als', noMap: 'Bleibt nur im Fragebogen', stageBusy: 'Ab dieser Phase wird der Mitgliederfragebogen ausgefüllt. Wählen Sie dafür zuerst eine andere Phase.',
  },
}, errors: {
  too_long: 'Die Antwort ist zu lang.', bad_date: 'Prüfen Sie das Datum.', bad_number: 'Geben Sie eine Zahl ein, zum Beispiel 180.', form_lack: 'Beantworten Sie alle Pflichtfragen.', no_form: 'Der Fragebogen wurde noch nicht eingereicht.', need_field: 'Beantworten Sie diese Frage.',
  bad_form: 'Geben Sie Namen für alle Abschnitte und Fragen ein und für Listen mindestens eine mögliche Antwort.', bad_map: 'Dasselbe Feld der Mitgliedskarte kann nur von einer Frage gefüllt werden.',
} });
