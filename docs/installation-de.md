# Installation unter macOS

Für Version 0.12 liegt ein Erfahrungsbericht über einen erfolgreichen N26-Umsatzabruf mit MoneyMoney 3.0.2 vor. Die neuen Freigabedialoge in 0.13 wurden bislang nur in einer simulierten Umgebung getestet. Vor einer Übertragung der bisherigen Umsätze die eigene Einrichtung prüfen. Für den ersten Test empfiehlt sich ein eigener macOS-Benutzer mit leerer MoneyMoney-Datenbank und einem Sandbox-Zugang.

## Vorbereitung und Sicherung

1. Im bisherigen MoneyMoney **Werkzeuge → Datenbank sichern** wählen. Über **Hilfe → Datenbank im Finder zeigen** den Ordner öffnen. MoneyMoney beenden und den gesamten Ordner MoneyMoney einschließlich Database, Statements und Extensions verschlüsselt sichern. Wiederherstellung prüfen und das Datenbankpasswort getrennt aufbewahren.
2. In der [Anwendungsverwaltung von Enable Banking](https://enablebanking.com/cp/applications) die bestehende Anwendung auswählen. Sofern die Bearbeitung möglich ist, unter **Allowed redirect URLs** folgende Adresse als zusätzlichen Eintrag ohne abschließenden Schrägstrich eintragen. Schlüssel, GiroCrab-Adresse und bestehende Freigaben unverändert lassen.

   `https://localhost/moneymoney-enablebanking/callback`

   Wenn sich der Eintrag nicht ergänzen lässt, eine separate Anwendung verwenden. Es ist kein lokaler Server nötig. Während der Freigabe darf auf localhost an Port 443 kein HTTPS-Dienst laufen, der die Rückleitung empfangen könnte. Zertifikatswarnungen niemals umgehen.
3. Für eine neue Anwendung die passende Umgebung auswählen und Anwendungs-ID und privaten RSA-Schlüssel sicher aufbewahren. In der Sandbox **Mock ASPSP** für Deutschland mit erfundenen Daten für ein EUR-Girokonto verwenden. Für den Echtbetrieb AIS-Zugriff, Aktivierung und Verknüpfung des eigenen N26-Kontos kontrollieren. Weitere Freigaben können GiroCrab beeinflussen oder ein gemeinsames Abruflimit belasten.
4. Falls Prüfsummen vorliegen, im Downloadordner mit `shasum -a 256 -c SHA256SUMS` prüfen. Herkunft gesondert kontrollieren. ZIP entpacken und den Lua-Code prüfen.

## Installation und Verbindungstest

1. In MoneyMoney über **Hilfe → Datenbank im Finder zeigen** den Unterordner **Extensions** öffnen. Nur `EnableBanking.lua` dorthin kopieren. Keine Schlüssel oder Konfigurationsdateien ablegen.
2. Unter **MoneyMoney → Einstellungen → Erweiterungen** die Option **Digitale Signatur von Extensions überprüfen** nur dann deaktivieren, wenn das Risiko unsignierter Erweiterungen akzeptabel ist. Das betrifft auch andere Erweiterungen. Fehlt diese Möglichkeit, den MoneyMoney-Support fragen. Keine Schutzmechanismen von macOS umgehen.
3. **Konto → Konto hinzufügen** wählen und **Enable Banking** suchen. Das bisherige N26-Konto unverändert lassen. Als Benutzername die Application ID im UUID-Format eingeben.
4. Als Passwort dient der private Anwendungsschlüssel. Im Terminal den Beispielpfad durch den eigenen PEM-Pfad ersetzen. Der Befehl erzeugt eine einzeilige Base64-Darstellung von PKCS#8-DER in der Zwischenablage. Die Originaldatei bleibt unverändert. Zuvor Zwischenablage-Manager und die geräteübergreifende Zwischenablage deaktivieren.

   ```sh
   set -o pipefail
   openssl pkcs8 -topk8 -nocrypt -in "/Pfad/zur/Anwendung.pem" -outform DER | openssl base64 -A | pbcopy
   ```

   Normalerweise erscheint keine Ausgabe im Terminal, da `pbcopy` den Schlüssel in die Zwischenablage schreibt. Bei einer Fehlermeldung von OpenSSL abbrechen. Sonst einmal in das **Passwortfeld** einfügen. Dann sofort `pbcopy < /dev/null` ausführen. Bereits gespeicherte Kopien werden dadurch nicht zurückgerufen. Niemals N26-Passwort oder PIN verwenden. Das Speichern der Zugangsdaten in der verschlüsselten Datenbank ist optional. Bei gekürzter Eingabe abbrechen. Den Schlüssel niemals in den Quelltext eintragen.
5. Nach erfolgreicher Anwendungsprüfung sollte MoneyMoney **QR-Code** und **Browser link** zur Auswahl anzeigen. Bank und Umgebung prüfen. Für einen reinen Verbindungstest hier abbrechen. Die Bankfreigabe wurde noch nicht angefordert. Bei gültiger gespeicherter Sitzung entfällt die Auswahl.

## Erste Freigabe und Erneuerung

1. Verfahren auswählen und fortfahren. MoneyMoney kann sich die Auswahl merken. Prüfen, ob die Adresse mit `https://auth.enablebanking.com/ais/start?` beginnt.
   - **QR-Code** erspart das Abtippen. Nur mit einem vertrauenswürdigen Gerät scannen, von dem sich die vollständige Rückleitungsadresse sicher auf den Mac übertragen lässt.
   - **Browser link** zeigt die Adresse als Text. Wenn möglich, nur die URL in ein privates Browserfenster auf dem Mac kopieren. Lässt sich der Text nicht markieren, im Feld **Full redirect URL** einfach **QR** eingeben. MoneyMoney zeigt denselben Link als QR-Code an. Mit **LINK** im QR-Dialog geht es zurück zum freien Textfeld. Beim Wechsel bleibt die Anfrage erhalten. Den Link nur einmal öffnen.
2. Bank, Anbieter und Leserechte prüfen und bei der Bank bestätigen. Am Ende kann der Browser melden, dass die Verbindung zu localhost fehlgeschlagen ist. Die **vollständige Adresse einschließlich aller Parameter** aus der Adresszeile in **Full redirect URL** einfügen. Der Code allein genügt nicht. Die Adresse nicht über einen Cloud-Dienst versenden. Zwischenablage leeren und privates Fenster schließen.
3. Nur das passende EUR-Girokonto auswählen. IBAN, Gutschriften, Belastungen und Buchungstage vergleichen. Beim Hinweis XPCD liefert N26 einen erwarteten Saldo, der Vormerkungen enthalten kann. Importiert werden nur gebuchte Umsätze. Vor einer Zusammenführung nach Abrechnung offener Vormerkungen den Saldo erneut prüfen. Bei einem späteren Abruf auf doppelte Umsätze achten.
4. Vor einer Zusammenführung die Migrationsanleitung im Projekt und [MoneyMoneys Anleitung](https://moneymoney.app/help/dual-account/) lesen. MoneyMoney 3.0.2 überspringt bei der Übertragung identische Umsätze. Manuell zugewiesene Kategorien können deshalb im neuen Konto fehlen. Mit einer wiederherstellbaren Kopie üben. Bei Abweichungen abbrechen und beide Konten behalten.

Solange die gespeicherte Sitzung gültig ist, entfällt die Freigabe beim Abruf. Bei erneuter Aufforderung auf den Grund achten. Eine fehlende lokal gespeicherte Sitzung bedeutet nicht zwingend, dass die Bankfreigabe abgelaufen ist oder widerrufen wurde. Bei häufiger Wiederholung abbrechen und prüfen, ob eine andere Banking-App ebenfalls neue Freigaben anfordert. Den bestehenden Zugang behalten. Die Protokolle von MoneyMoney können Sitzungskennungen, Kontodaten und Umsätze enthalten. Bei Rückfragen nur den angezeigten Grund und die Versionsnummern weitergeben.

## Aktualisieren und deaktivieren

Vorher sichern. Nur die geprüfte Lua-Datei ersetzen und einmal im Vordergrund aktualisieren. Zum Deaktivieren die Datei aus Extensions herausnehmen und die Signaturprüfung nach Möglichkeit wieder einschalten. Eine Bankfreigabe bleibt dabei bestehen.
