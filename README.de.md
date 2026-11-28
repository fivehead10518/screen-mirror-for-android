# Android Screen Mirror 1.0.1

Zeigt den Bildschirm Ihres Android-Smartphones oder -Tablets in einem Fenster auf Ihrem Windows-PC an – per
WLAN oder USB. Sie können das Gerät mit Maus und Tastatur des PCs bedienen. Ein Klick auf das Symbol in der
Taskleiste genügt: Die App findet das Gerät selbst, auch nach einer neuen IP-Adresse.

## Voraussetzungen

- Windows 10 oder 11 (64 Bit, auch auf ARM)
- Android-Gerät mit eingeschaltetem USB-Debugging, im selben WLAN wie der PC – oder per USB-Kabel verbunden
- Keine Administratorrechte nötig, keine App auf dem Android-Gerät

Sprache: richtet sich automatisch nach der Anzeigesprache von Windows – Deutsch, wenn Windows auf Deutsch
eingestellt ist, sonst Englisch. Das gilt für die App und den Installer.

## Installation

1. `AndroidScreenMirror-<Version>.zip` von der
   [Releases-Seite](https://github.com/fivehead10518/Screen-Mirror-for-Android/releases/latest) herunterladen und
   entpacken.
2. `Setup.exe` doppelklicken. Windows fragt eventuell nach („Der Computer wurde durch Windows geschützt“ →
   *Weitere Informationen* → *Trotzdem ausführen*), weil das Programm nicht signiert ist.
3. Wählen, ob eine Desktop-Verknüpfung erstellt werden soll, und auf **Installieren** klicken.

Installiert wird nach `%LOCALAPPDATA%\Programs\AndroidScreenMirror`, mit einem Eintrag unter *Alle Apps* im
Startmenü und unter *Einstellungen → Apps* (zum Deinstallieren). Anheften an die Taskleiste: rechte Maustaste auf
den Eintrag im Startmenü → *An Taskleiste anheften*.

## Erster Start (nur einmal)

1. Auf dem Android-Gerät die **Entwickleroptionen** einschalten: *Einstellungen → Über das Telefon* (bzw.
   *Über das Tablet*) *→ 7-mal auf „Build-Nummer“ tippen*.
2. *Einstellungen → System → Entwickleroptionen →* **USB-Debugging** einschalten.
3. Gerät per USB-Kabel mit dem PC verbinden und die Abfrage auf dem Gerät erlauben.
4. Android Screen Mirror starten. Die App schaltet das Gerät in den WLAN-Modus – danach kann das Kabel ab.

Sind mehrere Android-Geräte erreichbar, fragt die App einmal, welches verwendet werden soll, und merkt sich die
Auswahl. Geräte mit *Kabellosem Debugging* (ab Android 11), die bereits mit diesem PC gekoppelt sind, werden
ebenfalls gefunden.

## Bedienung

- Das Fenster öffnet sich mittig im rechten Drittel des Hauptbildschirms, in fester Größe und genau im
  Seitenverhältnis des Geräts (ohne schwarze Balken). Der Fenstertitel ist der Name des Geräts.
- Die Titelleiste folgt dem hellen/dunklen Modus von Windows.
- Ein erneuter Klick auf das App-Symbol bei geöffnetem Fenster holt das Fenster nach vorne.
- Neue IP-Adresse des Geräts: wird automatisch gefunden. Nach einem Neustart des Geräts schaltet Android den
  WLAN-Modus ab – dann einmal das Kabel anschließen und die App erneut starten.

## Sicherheit und Datenschutz

- „USB-Debugging“ gibt verbundenen PCs weitreichenden Zugriff auf das Android-Gerät. Verbinden Sie es nur mit
  Ihrem eigenen PC; wenn Sie die App nicht mehr verwenden, schalten Sie USB-Debugging und die
  Entwickleroptionen wieder aus.
- Um das Gerät nach einem IP-Wechsel zu finden, prüft die App die Geräte im eigenen lokalen Netz (/24) auf den
  adb-Port 5555. Es werden keine Daten ins Internet gesendet; alles läuft lokal zwischen PC und Gerät.
- Gespeichert wird nur: Seriennummer und letzte IP-Adresse des gewählten Geräts in
  `%APPDATA%\AndroidScreenMirror\device.json`. Diese Datei löschen, um ein anderes Gerät zu verwenden.

## Deinstallieren

*Einstellungen → Apps → Installierte Apps → Android Screen Mirror → Deinstallieren*. Auf Wunsch werden die
Einstellungen mit gelöscht.

## Technik und Lizenzen

Die App nutzt [scrcpy](https://github.com/Genymobile/scrcpy) und die Android Debug Bridge (adb). Installer und
alle Dialoge verwenden den Windows-Aufgabendialog. Lizenzen der enthaltenen Komponenten: siehe
`THIRD-PARTY-NOTICES.txt`. „Android“ ist eine Marke der Google LLC; dieses Programm steht in keiner Verbindung zu
Google oder Microsoft.
