# Betriebsübersicht

Betriebsübersicht im ESC-Menü: Felder, Tiere, Produktion, Lager, Finanzen.

Die Betriebsübersicht bringt deinen ganzen Hof auf eine Seite im ESC-Menü - Felder, Bodengesundheit, Lager, Tiere, Produktionen, offene Aufgaben und die Früchte der Karte.

ZUSAMMEN MIT AGRAR-ÖKONOMIE
Die Betriebsübersicht läuft auch allein. Ist zusätzlich die Mod Agrar-Ökonomie (Farm Economy) installiert, zeigt der Bereich Finanzen den Jahresvergleich: Betriebsvermögen, Einnahmen, Ausgaben und Ergebnis gegen das Vorjahr.

BEDIENUNG
ESC drücken und die Seite Betriebsübersicht öffnen - ihr Reiter sitzt zwischen Statistik und Einstellungen. Oben mit den Reitern den Bereich wechseln:
- AUFGABEN: was der Hof jetzt braucht, nach Dringlichkeit sortiert. Feldarbeiten stehen je Feld in der Reihenfolge, in der man sie wirklich macht - Stoppel häckseln, pflügen, grubbern, kalken, düngen, bestellen, und während des Wachstums Unkraut, walzen, düngen. Eine Zeile je Feld zeigt die ganze Folge und die Frucht, die gesät werden soll; ein Klick öffnet die einzelnen Schritte. Weitere Aufgaben: ernten, bestellen, walzen, kalken, düngen, Unkraut, Futter/Wasser/Stroh, volle Mist-, Gülle- und Milchlager, stehende oder volle Produktionen, volle Silos, beschädigte oder leere Maschinen, fehlende Anbaufläche und gute Preise. Erledigte Arbeit verschwindet von selbst; per Klick übernimmst du eine Aufgabe (dein Name steht bei allen Mitspielern).
- FELDER: empfohlene nächste Frucht je Feld mit Fruchtfolge-Bonus, Bodengesundheit und Trend; Felder, die gegen eine knappe Frucht helfen, sind markiert. Klick auf ein Feld zeigt die volle Rangliste und einen Weitblick über mehrere Saisons. Ein Klick auf eine Frucht darin legt sie als deine Wahl fest, ein weiterer gibt sie wieder frei.
- TIERE: je Stall, was verkauft werden sollte und warum - „Lohmann Hahn, 3 Monate: 6 x € 27 = € 162“, mit Grund wie überzähliger Hahn, Bestpreis, Leistung lässt nach, kein Platz. Masttiere und überzählige Männchen bleiben, solange ihr Wert schneller steigt, als ihr Futter kostet. Legehennen und Milchkühe bleiben, solange sie leisten, Zuchttiere, tragende Tiere und Nachzucht bleiben stehen, fehlende Tiere stehen als Nachkauf da. Ein Klick auf den Stall öffnet sein Tiermenü zum Kaufen und Verkaufen. Dazu Futterbedarf mit Reichweite und TMR-Zutaten.
- PRODUKTION: Rezepte mit Ein- und Ausgang; leere Eingänge werden markiert.
- LAGER: Bestand aller eigenen Lager mit Maximal-Füllstand, Monatsbedarf, Reichweite und Markttipps.
- FINANZEN (mit der Mod Agrar-Ökonomie): Betriebsvermögen, Konto, Kredit, Einnahmen, Ausgaben und Ergebnis, jeweils gegen denselben Zeitraum des Vorjahres.
- EINSTELLUNGEN: Bodengesundheit, Ertragswirkung und Presets, ein AN/AUS-Schalter für jede Frucht der geladenen Karte (AUS nimmt sie aus den Empfehlungen) und einer für jede freiwillige Feldarbeit - Walzen, Unkraut, Düngen, Kalken und Pflügen bleiben damit auf Wunsch aus dem Aufgabenzettel.

BODENGESUNDHEIT
Die Aussaat wird mit der Vorfrucht verglichen: gute Fruchtfolge sowie Leguminosen oder Gras heben die Bodengesundheit, Monokultur senkt sie, und der Ernteertrag folgt ihr.

MIT UND OHNE JAHRESZEITEN
Funktioniert mit und ohne jahreszeitliches Wachstum. Mit Jahreszeiten stehen Früchte, die im aktuellen Monat nicht gesät werden können, weiter unten mit dem Monat, ab dem sie säbar sind. Ohne Jahreszeiten ist jede Frucht jederzeit säbar, der Hinweis entfällt. Stellst du im laufenden Spielstand um, passt sich die Mod von selbst an.

Die Fruchtdaten kommen aus der geladenen Karte, eigene Kartenfrüchte sind also abgedeckt. Mehrspieler- und Dedicated-Server-fähig. Die ausführliche Anleitung steht in der Spielhilfe (ESC - Hilfe - Betriebsübersicht). Nur PC/Mac.

## Installation

Die ZIP aus den [Releases](../../releases) herunterladen und in den
Mods-Ordner legen:

    Dokumente\My Games\FarmingSimulator2025\mods

Auf einem Dedicated Server gehört sie in dessen Mods-Ordner.

## Stand

Version 1.4.0.4, gebaut gegen descVersion 117 (Patch 1.26).

## Beim Update von einer älteren Version

Kein neuer Spielstand nötig. Bodengesundheit, Vorfrucht, abgewählte Früchte,
eigene Saatfrüchte, übernommene Aufgaben, Feldkonto und alle Einstellungen
bleiben stehen - gespeichert wird unverändert in `fruchtfolgeAdvisor.xml` im
Ordner des Spielstands. Die alte ZIP wird einfach überschrieben.

Im Mehrspieler müssen Server und alle Mitspieler dieselbe Fassung haben.
Einstellungen und Fruchtauswahl ändert nur, wer selbst Server ist oder sich als
Admin angemeldet hat.

## Aufbau

Jede Datei in `scripts` hat eine Aufgabe, die Reihenfolge steht in der
`modDesc.xml`. Die Prüfstände in `tests` laufen ohne das Spiel und brauchen
Python mit `lupa`:

    py -I tests/test_animals.py
    py -I tests/test_events.py
    py -I tests/test_farms.py
    py -I tests/test_page.py
    py -I tests/test_savegame.py
    py -I tests/test_soil_and_ledger.py
    py -I tests/test_tasks.py

`py build.py` packt die ZIP.

## Discord

Fragen, Fehler und Ideen zur Mod am besten auf unserem Discord-Server
"Furchenpfuscher": https://discord.gg/vsAhgaf43w

## Lizenz

Alle Rechte vorbehalten, Einzelheiten in LICENSE.txt. Der Quelltext liegt
offen, damit man sieht, was die Mod tut - eine Freigabe zur
Weiterverwendung ist das nicht.
