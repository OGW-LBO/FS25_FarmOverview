# Betriebsübersicht

Betriebsübersicht im ESC-Menü: Felder, Tiere, Produktion, Lager, Finanzen.

Die Betriebsübersicht bringt deinen ganzen Hof auf eine Seite im ESC-Menü - Felder, Bodengesundheit, Lager, Tiere, Produktionen, offene Aufgaben und die Früchte der Karte.

ZUSAMMEN MIT AGRAR-ÖKONOMIE
Die Betriebsübersicht läuft auch allein. Ist zusätzlich die Mod Agrar-Ökonomie (Farm Economy) installiert, zeigt der Bereich Finanzen den Jahresvergleich (Betriebsvermögen, Einnahmen, Ausgaben und Ergebnis gegen das Vorjahr), und die ganze Übersicht steht auch auf deren Hof-PC (Strg+K). Wer sie nur dort haben will, stellt in den Einstellungen „Übersicht nur im Hof-PC“ an; im ESC-Menü bleiben dann nur die Einstellungen.

BEDIENUNG
ESC drücken und die Seite Betriebsübersicht öffnen (der erste Reiter). Oben mit den Reitern den Bereich wechseln:
- AUFGABEN: was der Hof jetzt braucht, nach Dringlichkeit sortiert. Feldarbeiten stehen je Feld in der Reihenfolge, in der man sie wirklich macht - Stoppel häckseln, pflügen, grubbern, kalken, düngen, bestellen, und während des Wachstums Unkraut, walzen, düngen. Eine Zeile je Feld zeigt die ganze Folge und die Frucht, die gesät werden soll; ein Klick öffnet die einzelnen Schritte. Weitere Aufgaben: ernten, bestellen, walzen, kalken, düngen, Unkraut, Futter/Wasser/Stroh, volle Mist-, Gülle- und Milchlager, stehende oder volle Produktionen, volle Silos, beschädigte oder leere Maschinen, fehlende Anbaufläche und gute Preise. Erledigte Arbeit verschwindet von selbst; per Klick übernimmst du eine Aufgabe (dein Name steht bei allen Mitspielern).
- FELDER: empfohlene nächste Frucht je Feld mit Fruchtfolge-Bonus, Bodengesundheit und Trend; Felder, die gegen eine knappe Frucht helfen, sind markiert. Klick auf ein Feld zeigt die volle Rangliste und einen Weitblick über mehrere Saisons.
- TIERE: je Stall, was verkauft werden sollte und warum - „7 von 8 verkaufen, überzähliger Hahn“, Bestpreis, Leistung lässt nach, kein Platz. Legehennen und Milchkühe bleiben, solange sie leisten, Zuchttiere, tragende Tiere und Nachzucht bleiben stehen, fehlende Tiere stehen als Nachkauf da. Ein Klick auf den Stall öffnet sein Tiermenü zum Kaufen und Verkaufen. Dazu Futterbedarf mit Reichweite und TMR-Zutaten.
- PRODUKTION: Rezepte mit Ein- und Ausgang; leere Eingänge werden markiert.
- LAGER: Bestand aller eigenen Lager mit Maximal-Füllstand, Monatsbedarf, Reichweite und Markttipps.
- FINANZEN (mit der Mod Agrar-Ökonomie): Betriebsvermögen, Konto, Kredit, Einnahmen, Ausgaben und Ergebnis, jeweils gegen denselben Zeitraum des Vorjahres.
- EINSTELLUNGEN: Bodengesundheit, Ertragswirkung und Presets, ein AN/AUS-Schalter für jede Frucht der geladenen Karte (AUS nimmt sie aus den Empfehlungen) und einer für jede freiwillige Feldarbeit - Walzen, Unkraut, Düngen, Kalken und Pflügen bleiben damit auf Wunsch aus dem Aufgabenzettel.

BODENGESUNDHEIT
Die Aussaat wird mit der Vorfrucht verglichen: gute Fruchtfolge sowie Leguminosen oder Gras heben die Bodengesundheit, Monokultur senkt sie, und der Ernteertrag folgt ihr.

Die Fruchtdaten kommen aus der geladenen Karte, eigene Kartenfrüchte sind also abgedeckt. Mehrspieler- und Dedicated-Server-fähig. Die ausführliche Anleitung steht in der Spielhilfe (ESC - Hilfe - Betriebsübersicht). Nur PC/Mac.

## Installation

Die ZIP aus den [Releases](../../releases) herunterladen und in den
Mods-Ordner legen:

    Dokumente\My Games\FarmingSimulator2025\mods

Auf einem Dedicated Server gehoert sie in dessen Mods-Ordner.

## Stand

Version 1.3.1.2, gebaut gegen descVersion 115.

## Beim Update von 1.2.0.0

Kein neuer Spielstand noetig. Bodengesundheit, Vorfrucht, abgewaehlte
Fruechte, uebernommene Aufgaben und alle Einstellungen bleiben stehen -
gespeichert wird unveraendert in `fruchtfolgeAdvisor.xml` im Ordner des
Spielstands. Die alte ZIP wird einfach ueberschrieben, sie heisst gleich,
und eine andere Spielversion braucht es nicht.

Im Mehrspieler muessen Server und alle Mitspieler dieselbe Fassung haben,
derzeit 1.3.1.2: seit 1.3.0.3 laufen zusaetzliche Nachrichten zwischen ihnen
(`TopCropEvent` verteilt die Saatfruechte, `PlanCropEvent` meldet dem Server
eine selbst gewaehlte Frucht).

Zwei Sachen sehen danach anders aus. Die Einstellungen und die
Fruchtauswahl kann nur noch aendern, wer selbst Server ist oder sich als
Admin angemeldet hat. Und die Saatfrucht-Empfehlungen werden beim ersten
Start einmal neu ermittelt - sie stehen nicht im Spielstand.

## Discord

Fragen, Fehler und Ideen zur Mod am besten auf unserem Discord-Server
"Furchenpfuscher": https://discord.gg/vsAhgaf43w

## Lizenz

Alle Rechte vorbehalten, Einzelheiten in LICENSE.txt. Der Quelltext liegt
offen, damit man sieht, was die Mod tut - eine Freigabe zur
Weiterverwendung ist das nicht.
