/* Vokiečių kalba: isvaizda.tekstai.js vertimas */
KALBA.add('de', {
  isv: {
    tab: 'Aussehen', title: 'Aussehen des Teams', note: 'Logo und Farben gelten für alle im Team und in allen Modulen.', off: 'Das Aussehen kann in dieser Umgebung noch nicht geändert werden.',
    logo: 'Logo', logoNote: 'Wird in der oberen Leiste und auf der Anmeldeseite angezeigt. PNG, SVG, JPG oder WebP bis 5 MB, leere Ränder werden abgeschnitten.', upload: 'Logo hochladen', replace: 'Anderes hochladen', remove: 'Entfernen', noLogo: 'Kein Logo', logoAlt: 'Hochgeladenes Logo',
    plate: 'Weißer Hintergrund hinter dem Logo', plateNote: 'Schalten Sie ihn aus, wenn das Logo hell und für dunklen Hintergrund gedacht ist.',
    colors: 'Farben', brand: 'Hauptfarbe', brandNote: 'Schaltflächen, Links, Markierungen.', bar: 'Farbe der Leiste', barNote: 'Obere Leiste und Anmeldeseite.', hex: 'Farbcode', neutral: 'Neutral', fromLogo: 'Aus dem Logo', use: 'Farbe {c} wählen',
    semantic: 'Warnfarben (Rot, Gelb, Grün) bleiben immer gleich.',
    shifted: 'Diese Farbe ist auf Weiß schwer lesbar, deshalb wird für Links und Linien ein dunklerer Ton verwendet. Schaltflächen behalten die genaue Farbe.', dangerous: 'Rote Schaltflächen ähneln Warnungen und Löschen-Schaltflächen. Erwägen Sie eine andere Hauptfarbe und nutzen Sie Rot für die Leiste.',
    preview: 'Vorschau', light: 'Helles Design', dark: 'Dunkles Design', sample: { title: 'Einsätze', main: 'Neuer Einsatz', other: 'Bearbeiten', name: 'Übung „Sturm“', text: '14. September, 24 Personen', link: 'Einsatz öffnen', good: 'Gültig', soon: 'Läuft ab', bad: '2 fehlen', chosen: 'Gewählter Tag' },
    save: 'Für das ganze Team speichern', reset: 'Neutral zurücksetzen', undo: 'Änderungen verwerfen', unsaved: 'Es gibt nicht gespeicherte Änderungen.', saved: 'Aussehen des Teams geändert.',
    badFile: 'Diese Datei konnte nicht geöffnet werden. Laden Sie ein Bild als PNG, SVG, JPG oder WebP hoch.', bigFile: 'Die Datei ist zu groß. Erlaubt sind bis zu 5 MB.', badHex: 'Der Farbcode muss so aussehen: #1f7fbf.', parts: { colors: 'Farben', logo: 'Logo' },
    theme: 'Helles oder dunkles Design', themeNote: 'Gilt nur für Sie, auf allen Ihren Geräten.', themes: { light: ['Hell', 'Am angenehmsten bei Tag und im Freien.'], dark: ['Dunkel', 'Blendet nachts weniger.'], auto: ['Wie das Gerät', 'Folgt der Einstellung von Telefon oder Computer.'] },
  },
  ask: { look: ['Aussehen des Teams wirklich ändern?', 'Das neue Logo und die Farben sehen sofort alle im Team.', 'Ja, ändern'], lookOff: ['Wirklich auf neutral zurücksetzen?', 'Farben und Logo des Teams werden für alle entfernt. Das Logo müsste später neu hochgeladen werden.', 'Ja, zurücksetzen'] },
  log: { look: 'Aussehen des Teams geändert ({parts})' },
  errors: { bad_look: 'Logo oder Farbe ist nicht geeignet. Wählen Sie etwas anderes.' },
});
