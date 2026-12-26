/* Vokiečių kalba: pradzia.tekstai.js vertimas. Daugiskaita: [1 Kiste, 2 Kisten]. */
KALBA.add('de', {
  sit: {
    edit: 'Bearbeiten', done: 'Fertig', editTitle: 'Was angezeigt wird und in welcher Reihenfolge', editNote: 'Sie ändern nur Ihre eigene Seite. Für andere ändert sich nichts.', up: 'Nach oben: {name}', down: 'Nach unten: {name}', reset: 'Ursprüngliche Reihenfolge wiederherstellen',
    open: 'Modul öffnen', openMission: 'Einsatz öffnen', openBadge: 'Ausweis öffnen', others: 'Weitere Anwendungen', allHidden: 'Alle Module sind ausgeblendet. Mit „Bearbeiten“ blenden Sie sie wieder ein.',
    views: { sit: 'Lage', mis: 'Einsatz', day: 'Tag' }, viewsAria: 'Ansicht der Startseite', tripsAria: 'Welcher Einsatz oder welche Übung angezeigt wird', tripsQ: '{n} laufen. Angezeigt wird:', firstQ: 'Was sich nach der Anmeldung öffnet',
    mine: 'Meine Informationen', old: 'Die neuesten Daten konnten nicht geladen werden, angezeigt werden frühere.',
    cannot: 'Heute könnten wir noch nicht aufbrechen', can: 'Heute könnten wir aufbrechen', canWhy: 'Laut System sind genug Personen da und die Kisten geprüft.', partly: 'In den für Sie sichtbaren Modulen gibt es keine Hindernisse', away: '{stage}', awayWhy: '„{name}“ läuft bereits.', today: 'Was heute wichtig ist',
    dashed: 'Gestrichelt ist markiert, was noch fehlt.', hiddenToo: 'Ausgeblendete Module: {list}.',
    each: 'Ein Symbol steht für {n}.',
    people: ['{n} Person', '{n} Personen'], boxesOf: ['{n} Kiste', '{n} Kisten'],
    path: {
      stages: { pranesimas: ['Meldung', 'Können wir aufbrechen'], mobilizacija: ['Mobilisierung', 'Was vor der Abreise noch fehlt'], vykimas: ['Anreise', 'Was unterwegs wichtig ist'], atvykimas: ['Ankunft', 'Was bei der Ankunft wichtig ist'], veikla: ['Arbeit', 'Was bei der Arbeit wichtig ist'], perdavimas: ['Übergabe', 'Was bei der Übergabe wichtig ist'], grizimas: ['Rückreise', 'Was auf der Rückreise wichtig ist'], po: ['Nach dem Einsatz', 'Was zu Hause wichtig ist'] },
      none: 'Zurzeit keine Einsätze', noneText: 'Bei einem Einsatz oder einer Übung sehen Sie hier den Weg von der Meldung bis zur Rückkehr.', all: 'Alle Einsätze', aria: 'Phasen des Einsatzes',
      now: 'Aktuelle Phase', nowFrom: 'Aktuelle Phase, begonnen am {date}', past: 'Phase abgeschlossen', next: 'Phase noch nicht begonnen', go: 'Abreise {date}', noGo: 'Abreisezeit noch nicht festgelegt.',
      left: ['Noch {n} Tag', 'Noch {n} Tage'], today: 'Abreise heute', late: 'Abreise verspätet', of: '{n} von {all}', stageOf: 'Phase {n} von {all}', open: 'Öffnen', openOf: 'Öffnen: {name}',
      hidden: 'Die Module dieser Phase sind ausgeblendet oder für Sie nicht sichtbar.', side: 'Unabhängig vom Einsatz', noSide: 'Hier wird nichts angezeigt.',
      answered: 'Mitglieder, die geantwortet haben, ob sie mitkommen können.', notice: 'Meldung eingegangen am {date}', docs: 'Erledigte Aufgaben zu Reisedokumenten.', noDocs: 'Die Aufgabenliste zu Reisedokumenten ist noch leer.', arrival: 'Erledigte Aufgaben nach der Ankunft.', noArrival: 'Die Aufgabenliste für die Ankunft ist noch leer.',
      legs: 'Zurückgelegte Reiseetappen.', noLegs: 'Noch kein Reiseplan eingetragen.', cargo: 'Vor Ort empfangene Einsatzkisten.', noCargo: 'Dem Einsatz sind noch keine Kisten zugeordnet.', ok: 'Ausgewählte Personen mit gültigen Dokumenten für den Einsatz.', noPicks: 'Noch keine Personen ausgewählt.',
      work: 'Klinik, Außeneinsätze und Tagesaufgaben auf der Einsatzseite.', hand: 'Übergabe von Patienten und Arbeiten an örtliche Dienste.', back: 'Heimreise und Betreuung der Personen.', check: 'Gleichen Sie zurückkehrende Kisten und Fehlmengen ab.', leave: 'Entscheiden Sie, was vor Ort bleibt und was zurückkommt.', report: 'Berichte und Lehren.', costs: 'Ausgaben und Einkäufe des Einsatzes.',
    },
    day: {
      wait: ['Heute wartet {n} Aufgabe', 'Heute warten {n} Aufgaben'], allDone: 'Für heute ist alles erledigt', nothing: 'Heute keine Aufgaben', note: 'Wählen Sie einen Tag. Ein Quadrat steht für eine Aufgabe, ein rotes für eine überfällige.', lateN: ['{n} überfällig', '{n} überfällig'], aria: 'Die nächsten 14 Tage',
      today: 'Heute', tomorrow: 'Morgen', goTag: 'Abreise', cargoTag: 'Fracht', limitTag: '72 Std.', rotTag: 'Rotation', talkTag: 'Gespräch', group: '{time} beginnt {name}', groupTag: 'Ausbildung', talk: 'Gespräch {time}: {name}', talkMe: 'Sie führen das Gespräch', remote: 'online', count: ['{n} Aufgabe', '{n} Aufgaben'], free: 'Keine Aufgaben', left: ['Noch {n} Aufgabe', 'Noch {n} Aufgaben'], done: 'Alle Aufgaben erledigt',
      soon: 'Die nächsten Tage', soonNone: 'In den nächsten Tagen gibt es keine Fristen.', undated: 'Ohne Frist', undatedN: ['{n} Einsatzaufgabe hat keine Frist', '{n} Einsatzaufgaben haben keine Frist'], late: ['{n} Tag überfällig', '{n} Tage überfällig'], over: ['Vor {n} Tag abgelaufen', 'Vor {n} Tagen abgelaufen'], me: 'Ihre Aufgabe',
      goPeople: 'Abreise {time}', goCargo: 'Abfahrt der Fracht {time}', from: 'Rotation {no} beginnt', to: 'Rotation {no} endet', limit: 'Die 72-Stunden-Frist endet ({time})',
      docs: ['{n} Mitgliedsdokument läuft ab', '{n} Mitgliedsdokumente laufen ab'], docsLate: ['{n} Mitgliedsdokument ist abgelaufen', '{n} Mitgliedsdokumente sind abgelaufen'],
      lots: ['{n} Artikelcharge läuft ab', '{n} Artikelchargen laufen ab'], lotsLate: ['{n} Artikelcharge ist abgelaufen', '{n} Artikelchargen sind abgelaufen'],
      own: 'Ihr Dokument läuft ab: {name}', ownLate: 'Ihr Dokument ist abgelaufen: {name}', need: 'Reichen Sie ein Dokument ein: {name}',
    },
    kom: {
      none: 'Noch keine Mitglieder', noneWhy: 'Fügen Sie Teammitglieder im Modul Personal hinzu.', noComp: 'Zusammensetzung nicht festgelegt', noCompWhy: 'Geben Sie an, wie viele Personen in welchen Funktionen benötigt werden.',
      lack: ['Es fehlt {n} Person', 'Es fehlen {n} Personen'], lackWhy: 'Es fehlen noch: {list}.', unfit: ['{n} kann nicht mitkommen', '{n} können nicht mitkommen'], unfitWhy: 'Bei einigen ausgewählten Personen lassen die Dokumente den Einsatz nicht zu.',
      soon: 'Dokumente laufen ab', soonWhy: 'Es sind genug Personen da, aber bei einigen Mitgliedern laufen bald Dokumente ab.', fine: 'Genug Personen', fineWhy: 'Alle Stellen sind besetzt, die Dokumente sind gültig.',
      posts: 'Stellen sind bereits besetzt', could: 'Stellen haben ein einsatzfähiges Mitglied', silentN: ['Mitglied hat noch nicht geantwortet, ob es mitkommen kann', 'Mitglieder haben noch nicht geantwortet, ob sie mitkommen können'],
      unfitN: ['ausgewählte Person mit ungeeigneten Dokumenten', 'ausgewählte Personen mit ungeeigneten Dokumenten'], soonN: ['Mitglied mit bald ablaufenden Dokumenten', 'Mitglieder mit bald ablaufenden Dokumenten'], okN: 'Mitglieder könnten laut Dokumenten sofort mitkommen',
    },
    inv: {
      none: 'Noch keine Kisten', noneWhy: 'Fügen Sie Kisten und Artikel im Modul Inventar hinzu.', check: ['{n} Kiste nicht geprüft', '{n} Kisten nicht geprüft'], checkWhy: 'Geprüfte Kisten: {done} von {all}.',
      expired: 'Es gibt abgelaufene Artikel', expiredWhy: 'Die Kisten sind geprüft, aber einige Artikel müssen ersetzt werden.', short: 'Es fehlen Artikel', shortWhy: 'Die Kisten sind geprüft, aber in einigen sind weniger Artikel als vorgesehen.', soon: 'Artikel laufen bald ab', soonWhy: 'Die Kisten sind geprüft und voll, aber einige Artikel laufen bald ab.', fine: 'Die Kisten sind bereit', fineWhy: 'Alle Kisten sind geprüft und voll.',
      checked: 'Kisten geprüft', expiredN: ['Artikelcharge ist abgelaufen', 'Artikelchargen sind abgelaufen'], soonN: ['Charge läuft innerhalb von {warn} Tagen ab', 'Chargen laufen innerhalb von {warn} Tagen ab'],
      shortN: ['Stelle mit weniger Artikeln als in der Kiste vorgesehen', 'Stellen mit weniger Artikeln als in der Kiste vorgesehen'], shipsN: ['Sendung in Vorbereitung oder unterwegs', 'Sendungen in Vorbereitung oder unterwegs'], hidden: 'Kontrollierte Artikel sind hier nicht mitgezählt, weil Sie sie nicht sehen dürfen.',
    },
    mis: {
      none: 'Keine Einsätze', noneWhy: 'Bei einem Einsatz oder einer Übung sehen Sie hier den Verlauf.', left: ['Noch {n} Aufgabe', 'Noch {n} Aufgaben'], why: '{kind} „{name}“, Phase „{stage}“.', late: 'Abreise verspätet', going: 'Aufgaben erledigt', noTasks: 'Noch keine Aufgabenliste',
      days: ['Tag bis zur Abreise', 'Tage bis zur Abreise'], todayGo: 'Heute', todayGoN: 'geplante Abreise', lateN: ['Tag seit der geplanten Abreise', 'Tage seit der geplanten Abreise'], noDate: 'Abreisezeit noch nicht festgelegt', tasks: 'Aufgaben zu Reise und Ankunft erledigt', stage: 'Phase des Einsatzes', activeN: ['offener Einsatz oder offene Übung insgesamt', 'offene Einsätze und Übungen insgesamt'],
    },
    atr: {
      none: 'Keine Bewerbungen', noneWhy: 'Zurzeit ist niemand im Auswahlverfahren.', wait: ['{n} Dokument wartet', '{n} Dokumente warten'], waitWhy: 'Eingereichte Dokumente von Bewerber/innen müssen geprüft werden.', fine: 'Nichts wartet', fineWhy: 'Alle eingereichten Dokumente sind geprüft.',
      sentN: ['Dokument wartet auf Prüfung', 'Dokumente warten auf Prüfung'], peopleN: ['Bewerbung wartet auf Ihre Antwort', 'Bewerbungen warten auf Ihre Antwort'], activeN: ['Bewerbung im Auswahlverfahren', 'Bewerbungen im Auswahlverfahren'],
    },
    proj: {
      none: 'Noch kein Plan', noneWhy: 'Tragen Sie den Budgetplan im Modul Projekte ein.', over: 'Betrag überschritten', overWhy: 'Für {year} ist mehr geplant oder aufgeschlüsselt als bewilligt.', fine: '{p} % eingekauft', fineWhy: 'Plan für {year}: {plan}.',
      bought: 'des Planbetrags {year} bereits eingekauft', askN: ['Artikel mit laufender Preisanfrage', 'Artikel mit laufender Preisanfrage'], buyN: ['Einkauf begonnen', 'Einkäufe begonnen'], doneN: ['Artikel beschafft', 'Artikel beschafft'],
    },
    man: {
      cannot: 'Sie können nicht mitkommen', cannotWhy: 'Nicht geeignet für den Einsatz: {list}. Neue Dokumente trägt das Team des Moduls Personal ein.', renew: 'Erneuern Sie Ihre Dokumente', renewWhy: 'Zu erneuern: {list}. Neue Dokumente trägt das Team des Moduls Personal ein.', poll: 'Ihre Antwort wird erwartet', pollWhy: 'Das Team fragt, ob Sie mitkommen können.', soon: 'Dokumente laufen ab', fine: 'Alles in Ordnung', fineWhy: 'Ihre Dokumente sind gültig.',
      badN: ['Dokument muss jetzt geklärt werden', 'Dokumente müssen jetzt geklärt werden'], soonN: ['Dokument läuft bald ab', 'Dokumente laufen bald ab'], pollN: ['Umfrage wartet auf Antwort', 'Umfragen warten auf Antwort'], okN: 'Dokumente sind gültig',
      kinds: { pasas: 'Reisepass', skiepai: 'Impfungen', licencija: 'medizinische Zulassung', sveikata: 'Gesundheitszeugnis', vaikai: 'Erlaubnis für die Arbeit mit Kindern', vairuotojo: 'Führerschein', kontaktai: 'Kontakte', cv: 'Lebenslauf' },
    },
  },
});
