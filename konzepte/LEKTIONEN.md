<!-- Kopie der Projektdatei konzepte/review-lektionen/LEKTIONEN.md für den Upstream-Review-Job; bereinigt, Quelle sind die Projektdateien. -->
# Review-Lektionen (Prüfliste aus echten Review-Befunden)

Freigegeben am 07.10.2026. Grundlage: 741 Befunde in 125 PRs (Upstream we-promise/sure 101 PRs,
Fork gfr-free/sure 81 PRs); Quellen CodeRabbit, Codex, Claude-Review, Maintainer.
Rohliste (741 Zeilen) liegt außerhalb dieses Repos.

## Wie diese Datei benutzt wird
- **Seit 16.10.2026:** Der vollständige Review-Ablauf steht in REVIEW-PROMPT.md (gleicher Ordner); diese Datei
  ist dessen Prüfliste (Schritt 3 und 6). Neue Lektionen weiter hier eintragen.
- **Review (Pflicht, vor jedem PR):** /code-review und /security-review bekommen diese Datei als
  Zusatzauftrag. Jede Lektion, die zum Diff passt, wird im Thread mit einem Satz beantwortet
  (z. B. „L2: Wege Web/API/Import geprüft, je ein Test“). Nicht passende weglassen.
- **Beim Bauen (nur bei Rechte-, Sperr- oder Import-Logik):** vorher die Wege-Tabelle aus L2 anlegen;
  sie steht später in der Fork-PR-Beschreibung.
- **Rückkopplung (automatisch, Owner 07.10.):** Wer einen Review-Befund behebt (PR-Thread, Fork-PR-Job,
  05:27-Job), ordnet ihn einer Lektion zu. Neue Fehlerart → neue Lektion anhängen. Bekannte Art, die trotz
  Prüffrage durchgerutscht ist → Beispiel ergänzen und die Prüffrage schärfen. Ohne Rückfrage, Eintrag mit Datum.

## Lektionen (Häufigkeit = Befunde in der Auswertung)

**L1 Datenrandfälle bei jedem neuen Feld (211).**
Normalisierung auf beiden Seiten (Groß/Klein, alle Leerzeichenarten, UUID, Locale)? nil, leer und
„bewusst geleert“ unterschieden? Re-Import/Update mit fehlendem oder ungültigem Wert überschreibt nichts
(nur vorhandene Keys anwenden, Ungültiges ablehnen)? Export/Import-Roundtrip und Readback-Zählung
enthalten das Feld? Dedup behält die reichere Zeile? Geld als Decimal, Vorzeichen, Währung (Konto vs. Familie)? Vorbelegte Geldfelder mit JPY (0 Nachkommastellen): speichert unverändertes Absenden denselben Wert (upstream 4184)?
Beispiele: 3513, 3516, 3008, 3098; Fork 59, 60, 66, 68.

**L2 Alle Wege mit derselben Wirkung (55 + 40).**
Mit grep alle Einstiege aufzählen: Web-Actions (auch revert, cancel, destroy, apply_template, bulk),
Schwester- und verschachtelte Controller, API v1, Mobile/Doorkeeper, OIDC/SSO, /sidekiq, Assistant-Functions,
Importer/Exporter aller Typen, Rule-Import, Preflight/Vorschau, Jobs, Insights/Generatoren, Backfill-Tasks,
ActiveStorage-Downloads, Turbo/JSON-Formate, Turbo-Broadcasts auf Familien-Streams (L24). Je Weg: geprüft ja/nein, ein Test.
Rechte: family, accessible_by/writable_by (Kontofreigaben, read-only), Rolle (Gast), Feature-Flag (ai_enabled).
Nebenwirkungen zählen mit: legt ein erlaubter Vorgang Kategorien, Tags, Konten oder Händler an, gilt dieselbe Prüfung.
Familienweite Berechnungen (Insights, Assistant, Berichte) mit viewer scopen, sonst sehen Mitglieder fremde Konten.
Globale geteilte Objekte (ProviderMerchant, Security) nie durch eine Familien-Aktion ändern.
Gleiche Fehlermeldung für „gibt es nicht“ und „kein Recht“.
Beispiele: 4005, 4000, 3998, 2890, 3242, 3263, 3034, 3397; Fork 15, 23, 35, 38, 56, 64, 66.

**L3 Security bei sensiblen Daten (72).**
Neue sensible Spalte: encrypts + Backfill bestehender Klartextwerte + Redaction + Privacy-Mode.
Keine PII/IBAN in DebugLogEntry, Logs oder Fehlermeldungen; Redaction-Muster um neue Keys erweitern.
Audit: bei Impersonation true_user als Akteur, Audit-Schreiben atomar mit der Aktion. Zustandsänderung nie per GET. Kein innerHTML.
Externe URLs: nur https für Tokens, SSRF-Guard mit allen nicht-öffentlichen Bereichen.
Beispiele: 3513, 3515, 3833, 3189, 3246, 3008, 3032; Fork 56.

**L4 Race und Unique-Kollision (52).**
find-or-create und Check-then-write: Lock, Recheck oder atomares Update. RecordNotUnique abfangen,
und zwar in einem Savepoint (requires_new), sonst bricht die PG-Transaktion ab; nie 500.
Seiteneffekt und Audit atomar. Client-Reorder: Saves serialisieren, Fehler zurückrollen.
Beispiele: 3340, 3824, 3034, 3264; Fork 33, 42, 54, 71.

**L5 Migrationen (42).**
Aktuelle Migrationsversion (nicht 7.2). Unique-Index: vorher Duplikate bereinigen oder Preflight.
CONCURRENTLY mit if_not_exists und concurrent Rollback. CHECK-Constraint mit NOT VALID + validate.
Kein Datenverlust (Status-Mapping vor Spalten-Drop), Backfill deckt alle Subtypen ab.
Nichts Unbezogenes mitschicken (keine fremden Migrationen aus alten Branches).
Beispiele: 3340, 3242, 3342, 3790, 3827, 4017; Fork 15, 19, 20, 74.

**L6 UI-Zustand (55).**
Fehler-Re-Render (Formularwerte bleiben), turbo_stream-Update, bfcache/Prefetch, Tastatur, Touch
(touchcancel), Modifier-Klicks, ARIA-Namen einzeln durchspielen.
Beispiele: 3103, 3361, 3378, 3132, 3754; Fork 21, 46.

**L7 Tests, die wirklich prüfen (47).**
Neuen Test einmal ohne den Fix laufen lassen: er muss rot sein. Keine Abhängigkeit von Uhrzeit,
Zeitzone oder Mitternacht (travel_to). Settings/ENV zurücksetzen. Starke Assertions, Query-Count-Test bei N+1-Fixes.
Beispiele: 3103, 3242, 3020, 2821, 3830; Fork 35, 48.

**L8 Fehlerbehandlung (45).**
Ungültige Eingaben (fehlender Param, UUID, Enum, Ziffern mit führender Null) → Validierungsfehler statt 500.
DebugLogEntry.capture statt nur Rails.logger. Keine rohen DB-Fehler beim User. rescue weder zu eng noch zu breit.
Enqueue nach Commit, Fehler dort abfangen. Retries nur für vorübergehende Fehler, dauerhafte sauber beenden.
Beispiele: 3020, 3361, 3811, 2828, 3340; Fork 15, 19, 56, 72.

**L9 Cache-Keys (in L1 gezählt).**
Key enthält alles, was das Ergebnis ändert: Löschungen, Status, FX-Kurse, Namen, viewer;
updated_at mit Sekundenbruchteilen. Beispiele: 3058; Fork 31, 46, 47, 67, 81.

**L10 Eine Größe, ein Rechenweg.**
Wird derselbe Wert an zwei Stellen berechnet (Ansicht vs. Modell, Budget vs. Steuer), gleicher Scope,
gleiche Währung, gleiche Methode (z. B. next_due_date statt Cache-Hinweis). Fork 15, 53, 64, 66.

**L11 i18n (40).** Neue Keys in allen vorhandenen Locales (mindestens en + de), keine hartcodierten Strings in
Views, JS oder gespeicherten Notizen, keine Vergleiche auf übersetzte Texte, YAML-Fallen (on/off quoten,
doppelte Keys, doppelte Labels). Beispiele: 2890, 3264, 3754, 3034, 2945; Fork 15, 22.

**L12 Design-System (28, meist Maintainer).** Vor jedem handgebauten Element app/components/DS/ prüfen
(Disclosure, Tooltip, Pill, Button, Alert, RadioCard). Nur Tokens, keine Palette/Hex. Beispiele: 3008, 3020, 3034, 3811, 4017.

**L13 Scope und PR-Hygiene (19).** Branch frisch von upstream main, keine fremden Änderungen, PR-Text
und UI-Hinweistexte stimmen mit dem Code überein (kein Hinweis auf eine Funktion, die nicht verdrahtet ist; IBAN-Serie 5×), keine falschen Angaben zum Stacking. Beispiele: 3518, 3221, 3511, 3719.

**L14 Performance (15).** Kein Query pro Zeile (pluck/find_by in Schleifen), Memoisierung,
Index für neue Lookups und DISTINCT. Beispiele: 3020, 3397, 3573, 4018.

**L15 API-Doku und Vertrag (11).** rswag mit allen Statuscodes (401/403), openapi neu erzeugt, Beschreibungen
stimmen, neue Enum-Werte oder null-IDs in v1 sind ein Breaking Change. Beispiele: 2890, 3008; Fork 64, 65.

## Lektionen aus fremden Upstream-PRs (07.10.2026)
Grundlage: 1.758 PRs anderer Autoren, 3.358 Befunde (Maintainer seit 07.04., Bots seit 07.07.).
Häufigste Lektionen dort: L1 (465), L13 (299), L7 (276), L6 (232), L8 (225), L11 (212). Rohdaten liegen außerhalb dieses Repos.

**L16 Provider-Sync-Semantik (78 + viele unter L1/L8).**
Was passiert bei Teilantwort, fehlender Seite 2, Retry nach Timeout (nicht-idempotente POSTs), leerer oder
wechselnder externer ID, pending→posted, Rate-Limit, Token-Rotation? Wird ein Teilfehler als Erfolg gemeldet?
Kein HTTP-Call innerhalb einer DB-Transaktion oder eines with_lock. Formatwechsel von Secrets darf Bestandsnutzer
nicht still brechen. Neue Provider über Provider-Generator und Provider::HttpTransport. Beispiele: 3669, 2747, 3094, 1425, 1888.

**L17 Duplikat und Reproduktion auf main (57 + 42 Schließungen).**
Vor Arbeitsbeginn: offener oder neuerer PR zum selben Thema? Ist der Fehler auf aktuellem main noch reproduzierbar
und der Fall überhaupt erreichbar? Beispiele: 1478, 1931, 1968, 2710, 2711.

**L18 Konfiguration und Self-Hoster (47).**
Neue ENV-Variable oder geänderter Default: .env.example, Hosting-Doku, Upgrade-Hinweis. Möglichst wenige neue
ENV-Variablen. Externe Drittanbieter-Calls nur per Opt-in. Fallback entfernen bricht Bestandsinstallationen.
Beispiele: 894, 1832, 1816.

**L19 Produktpassung vor großen Features (23 + ca. 13 Schließungen).**
Neues Konzept, neuer Provider, neues Setting: vorher Zustimmung der Maintainer (Issue/Discussion). Generisch statt
anbieter- oder händlerspezifisch. Kann ein vorhandenes Konzept es abdecken (Splits, Goals, Regeln, Preview-Flag,
OpenAI-kompatible URL, External AI/MCP)? Beispiele: 1672, 1968, 1485, 858, 3889, 3960.

**L20 PR-Erwartungen der Maintainer (Stichwortzählung).**
Beschreibung und Testplan aktuell zum Diff (57 PRs), Vorher/Nachher-Screenshots mit Demo-Daten (21), Branch
aktuell und konfliktfrei (103), CI grün (65), jeder Bot- und Review-Thread beantwortet oder aufgelöst, bevor
Review angefordert wird (29), höchstens wenige Commits bzw. squashen (18), große PRs aufteilen (ca. 66 „changes requested“).

**L21 Wiederverwenden statt duplizieren, dünne Controller (ca. 44).**
Gibt es schon Helper, Generator, Transport, Api::V1::BaseController-Helfer (UUID, Pagination), DS-Baustein?
Logik ins Model oder Query-Objekt, kein Roh-SQL im Controller. Kein neues Pre-1.0-Gem, lieber vendoren.
Beispiele: 1720, 1722, 1635, 3386, 3473, 2619.

**L22 Ursache statt Symptom (Einzelfälle, hohes Gewicht).**
Behebe ich die Ursache oder verdecke ich sie mit einem defensiven Guard? Passt das Modell zur Domäne?
Aggregator-Bugs beim Anbieter melden statt app-seitig umgehen. Beispiele: 2957, 2982.

**L24 Broadcasts und andere Wege ohne Betrachter (neu 07.10.).**
Turbo-Broadcasts (`broadcast_*_to family`, `Turbo::StreamsChannel.broadcast_*`) laufen an Controller-Rechten
vorbei: Jede angemeldete Person der Familie abonniert den Familien-Stream (Layout `_htmldoc.html.erb`),
auch Gäste und Mitglieder ohne Kontofreigabe. Das HTML landet im Browser, auch wenn das Ziel-Element
auf der Seite fehlt. Beim Rendern ist `Current.user` nil, also filtert kein Partial nach Rechten.
Prüffragen: Was steht im gesendeten Partial (Geheimnisse, Formularwerte, Admin-Bereiche, Namen und Salden
nicht geteilter Konten)? Wer abonniert den Stream, und darf jede dieser Personen alles darin sehen?
Admin-only Partials (Einstellungen) nie auf den Familien-Stream; Konto-Inhalte nur auf Konto-Streams oder
gefiltert. Gespeicherte Geheimnisse nie zurück ins Formular rendern (`value: nil`, Hinweis „gespeichert“).
Test: `capture_broadcasts(Turbo::StreamsChannel.send(:stream_name_from, family))` und prüfen, dass weder
Geheimnis noch fremder Kontoname enthalten ist.
Beispiele: Sync-Ereignisse, die ein Einstellungs-Panel oder Kontokarten an den Familien-Stream senden;
Provider-Panels, die gespeicherte Zugangsdaten ins Admin-Formular rendern (verwandt mit upstream issue 3630).

**L25 Rechte-Filter als Local dürfen nicht „fail-open“ sein (neu 08.10., Review upstream PR 4048).**
Bekommt ein Partial oder eine Komponente einen Rechte-Filter als Local (z. B. `visible_accounts:`),
darf der Default nicht „alles“ sein (`visible_accounts: item.accounts`). Sonst öffnet jeder Render ohne
diesen Local (Broadcast, Controller-Antwort nach Setup/Link, neue Seite) die Lücke wieder, ohne dass ein
Test rot wird. Prüffragen: Was zeigt das Partial, wenn der Local fehlt? Gibt es einen Test, der alle
Render-Stellen auflistet (grep nach `partial: "x/y"` und `render x`) und für jede den Filter verlangt?
Besser: Default leer bzw. „nur Zählwerte“, oder Pflicht-Local ohne Default.
Beispiel: upstream PR 4048 (Provider-Karten), aktuell nur durch admin-only Render-Stellen und den
Broadcast-Rückbau in upstream PR 4046 abgesichert.

**L26 Explizite Reihenfolge (neu 13.10., Bugfix-Rückblick).**
Hat jede Query oder Association, deren Reihenfolge sichtbar ist oder für eine Zuordnung zählt (Bulk-Index,
Formularzeilen, Auswahllisten), ein ORDER BY mit eindeutigem Tiebreaker (z. B. `name, id`)? Ohne ORDER BY
liefert Postgres beliebig, was erst in Produktion auffällt. Beispiele: upstream 2402, 2429.

**L27 Heuristiken ohne Mensch: Detektoren und Auto-Matcher (neu 13.10.).**
Welche Kontotypen (Investment, Krypto, Kredit, manuell, NULL) und Eintragsarten (Trade, Valuation, Dividende)
speisen den Detektor (wiederkehrend, Transfer-Matching, Händlererkennung)? Ist das Falsch-Positiv-Verhalten
samt Bestandsdaten bewusst entschieden, und gibt es je ausgeschlossenem Typ einen Test? Toleranzen (Betrag,
Währung, Datum) eng und begründet. Beispiele: upstream 3565 (Dividenden als Rechnungen), 3309 (10 % Toleranz).

**L28 Bedeutung aus Vorzeichen oder Menge (neu 13.10.).**
Leitet eine Abfrage Bedeutung allein aus Vorzeichen, Menge oder Kontotyp ab (qty < 0 = Verkauf, negativ auf
Kreditkarte = Zahlung)? Dann bei jedem neuen Typ oder Label prüfen, ob er fälschlich mitgezählt wird
(Depotübertrag, Erstattung, Gutschrift, Gebühr). Besser explizites kind/Label. Beispiele: upstream 3192, 3062.

**L29 Verwaiste Verweise beim Löschen (neu 13.10.).**
Welche Datensätze verweisen auf das zu löschende Objekt (Transfer, RejectedTransfer, Statement-Links,
Split-Kinder)? Werden sie per dependent/before_destroy mitentfernt, oder vertragen Leser und Importer das
Fehlen? Test: Objekt löschen, danach Liste, Import und Sync laufen lassen. Beispiele: upstream 1795;
Fork 80 (Barren-Spezifikation mit fremden Trades).

**L30 Handgepflegte Listen und Allowlists (neu 13.10.).**
Muss ein neuer Provider, Typ oder ein neues Institut in eine handgepflegte Liste (Nightly-Sync, Cleanup,
Export, Institut-Allowlist für Sonderformate)? Lieber per Reflection ableiten und mit einem Test absichern,
der alle Provider gegen die Liste prüft; bei Format-Allowlists zusätzlich eine Plausibilitätsprüfung
(z. B. cost_basis gegen Kurs × Menge), die unbekannte Fälle meldet. Beispiele: upstream 2334, 2986, 3619.

**L31 Zeitbezug: Gültig-ab-Werte und Reihenfolge von Ereignissen (neu 13.10.).**
Werte mit Gültigkeitszeitraum (Steuersätze je Jahr, Aktionspreise, Kurse): Bearbeiten legt einen neuen
Zeitraum an statt den geerbten zu ändern, Auswahl nach Buchungs-/Nutzungsdatum, Test am Stichtag (31.12./01.01.).
Abgeleitete Zahlen: gleiches Ergebnis, egal ob das manuelle Ereignis vor oder nach dem Sync der Quelle kommt
(Test für beide Reihenfolgen). Beispiele: upstream 3219; Fork 66 (Steuerprofil), Fork 79 (LLM-Preise ab 2027).

**L32 Hinweis auch in den Insights? (neu 13.10., Owner-Vorgabe).**
Zeigt eine Änderung einen neuen Warn- oder Problemhinweis an einer Stelle, die man erst öffnen muss (Konto-Reiter,
Detailseite, Einstellungen), prüfen: Gehört derselbe Zustand als Insight-Generator in den Insights-Feed? Ja, wenn
der Zustand die Finanzen betrifft und der Nutzer handeln muss (Datenfehler, Schwelle gerissen, Frist). Dann:
Generator mit `produces`, Eintrag in `Insight::TYPES` und `GeneratorRegistry`, Icon/Aktion/Kennzahl im
`InsightsHelper`, Texte (types, actions, titles, templates) in allen Sprachen, nur Konten aus
`accessible_by_all_active_members`, Test für Erzeugen, Nicht-Erzeugen und Rechte. Nein (kurz begründen), wenn der
Hinweis nur Bedienung betrifft. Im PR und im Thread mit einem Satz beantworten. Beispiel: Fork 105 (negative Bestände).

**L33 Eingabeprüfung: falsch, leer, negativ, Komma (neu 17.10., Owner-Vorgabe).**
Für jedes neue oder geänderte Eingabefeld auf jedem Weg (Formular, API v1, Import, Regel, Assistent/MCP,
Einstellungen) vier Fälle prüfen und testen: (1) Falscheingabe (Text statt Zahl, ungültiges Datum/Enum/UUID,
Sonderzeichen, überlang) → Validierungsfehler statt 500 und nie stilles 0/nil; (2) leer ("", Leerzeichen,
Param fehlt) → bewusster Default, Pflichtfeld abgelehnt, Bestandswert nicht still gelöscht; (3) negativ
(-5, Unicode-Minus, "(5)") → erlaubt oder abgelehnt mit Begründung, Vorzeichenkonvention eingehalten, bei Mengen,
Preisen, Prozenten, Laufzeiten abgelehnt; (4) Komma und Dezimalstellen ("1,5" vs. "1.5" je Locale, "1.234,56",
"1,2345678", "0,005") → Parsen nur über den gemeinsamen Money/Number-Helper (kein `to_f`/`to_d` auf Rohtext),
Rundung nach Währung mit benanntem Modus, gespeichert = angezeigt, unverändertes Absenden ändert nichts.
Prüffragen: Welche Stelle parst die Eingabe, und ist es für Web, API und Import dieselbe? Gibt es je Fall einen
Test mit der konkreten Eingabe? Was zeigt das Formular nach dem Fehler (Wert bleibt stehen, L6)?
Beispiele: upstream 4184 (JPY-Rundung beim unveränderten Absenden); L1-Nachträge zu führenden Nullen und UUIDs.

**L34 Funktioniert die Funktion überhaupt? (neu 21.10., Owner-Vorgabe).**
Wer eine Funktion bearbeitet (Daten, Cache, Rechte, Markup dahinter), prüft vorher auf aktuellem main und
nachher auf dem Branch, ob sie für den Nutzer sichtbar funktioniert: im echten Browser oder per Systemtest,
der das Endergebnis prüft (gezeichnetes Diagramm, angezeigter Wert), nicht nur, dass Markup oder ein Frame
geladen wurde. Ist sie auf main schon kaputt, gehört das in den Thread und in den PR (eigenes Issue/eigener
Fix oder bestehenden PR nennen), statt nur die Daten dahinter zu ändern. Prüffragen: Habe ich die Funktion
auf main mit eigenen Augen oder einem Systemtest auf das Endergebnis gesehen? Würde einer meiner Tests rot,
wenn die Anzeige leer bleibt? Screenshot vorher/nachher zeigt die Funktion, nicht nur das Umfeld?
Beispiel: Sidebar-Sparklines waren seit upstream 355 (26.11.2025) leer, weil time_series_chart_controller
Container unter 50×50 px überspringt (Sidebar 32×12/32×20). Unsere upstream PRs 3997, 4207 und 4338 haben
Cache, Frames und Kontoauswahl der Sparklines geändert, ohne das zu bemerken; der Maintainer fand es auf 4338
(Fix upstream 4361). Unsere Tests prüften nur `[complete]` und `data-controller`, nie ein gezeichnetes `svg path`.

**Erweiterungen bestehender Lektionen:**
- L6: Stimulus disconnect() räumt Listener, Timer und Body-Styles auf; fetch mit Timeout; data-targets statt
  querySelector; Turbo.visit statt window.location; Bedienelemente nicht nur per Hover sichtbar (Tastatur).
- L7: Tests nach `private` werden in Minitest nie ausgeführt (3215, 3474); bei N+1-Fixes Query-Count-Test.
- L5: schema.rb nur mit eigenen Änderungen (kein Rauschen anderer Rails/PG-Versionen); NOT NULL nur mit Default oder Backfill.
- L3: SSRF und Open Redirect bei Nutzer- oder Provider-URLs; keine ungepinnten Downloads in CI; Finanzdaten an
  externe KI nur mit ausdrücklicher Freigabe.
- L8: Rails.logger → DebugLogEntry.capture ist der häufigste Einzelbefund in Provider-PRs (23).
- L4: bare `return` im transaction-Block committet; pluck dann update_all ist TOCTOU.
- Hinweis: Die meisten Maintainer-Zurückweisungen sind Prozessgründe (veraltet, Duplikat, nicht abgesprochen,
  offene Bot-Threads, kein Rebase), nicht Code. L17, L19, L20 deshalb vor dem Öffnen eines Upstream-PRs prüfen.

**L35 Währungs- und Zahlenformat-Neutralität (neu 03.11., Maintainer-Reviews fremder PRs).**
Beträge, Beispiele und Formate gelten für jede Währung und jedes Locale, nicht nur für USD/EUR. Prüffragen:
Passt ein Platzhalter- oder Beispielbetrag (Hinweistext, Formular) auch zu JPY, INR oder einer Währung mit
anderer Größenordnung, oder ist er besser neutral? Kommen Nachkommastellen aus der Währung (minor unit), nicht
aus dem Locale? Passen Gruppierung, Tausender- und Dezimaltrenner zusammen (indische 3-2-2-Gruppierung mit
Währungstrennern)? Gibt es die verwendeten Locales überhaupt in config/locales? Texte ohne „dollar“.
Beispiele: upstream PR 3020 (Hinweis „dollar amounts“), 4580 (Platzhalter 25000), 4669 (INR-Gruppierung), 4679
(iOS-Widget teilt durch Locale-Nachkommastellen).

**L36 Gemeinsamer Baustein nur teilweise eingeführt (neu 25.11., Owner-Vorgabe).**
Ändert ein PR das Verhalten eines Eingabe-Bausteins (z. B. `money_field` mit Komma und Rechenausdruck, upstream
PR 3502), bleiben Felder, die den Baustein noch nicht nutzen, beim alten Verhalten. So verhielten sich Ausgabe
und Überweisung im selben Dialog verschieden; in Chromium wurde „12,50“ in einem `number_field` als 1250 gesendet.
Prüffrage: Per grep alle Felder derselben Art suchen, die den Baustein (noch) nicht nutzen
(`number_field` mit amount/fee/balance/price/share/value, auch in Templates und JS-Fallbacks), und mit umstellen
oder als Folge-PR notieren. JS, das solche Felder liest (Summen, Vergleiche), muss den Parser des Bausteins nutzen
(`evaluateAmountExpression`), nicht `parseFloat`. Beispiel: Fork-PR „Use the shared money field for every amount input“.

## Nachträge
(Neue Befunde hier mit Datum, PR und zugeordneter Lektion anhängen.)
- 07.10. (Broadcast-Prüfung Provider-Panels): neue Lektion L24 (L23 ist schon im Passkey-Nachtrag vergeben);
  L2 ergänzt: Broadcasts/Streams zählen als eigener Weg in der Wege-Tabelle.
- 07.10. (Prüfung aller offenen PRs, 75 neue Befunde, Liste in befunde-2026-10-07.md):
  - L1 geschärft: Jede neue Spalte oder neuer Aktionswert MUSS in Family::DataExporter, Family::DataImporter
    und, bei Regeln, im CSV-RuleImport/Template stehen; IDs (Kategorie, Händler, Tag) im Export als Namen,
    beim Import neu auflösen; Roundtrip-Test in eine fremde Familie. Durchgerutscht in 3020, 4013, 4018,
    3510, Fork 40, 80.
  - L2 geschärft: Familienweite Insights, Push und Sparklines nur über Konten, die jedes aktive Mitglied sehen
    darf (Muster AccountReleaseGenerator); Cache/ETag mit viewer. Durchgerutscht in 3573, 3997, Fork 64, 15.
    API v1 update/destroy/trades/valuations brauchen writable_by wie create (4000, Fork 35, 37).
    Assistant-Funktionen zählen als Weg (4005: Kategorien/Tags per Chat für Gäste).
  - L5: Migration[7.2] steht noch in 3242, 3261, 3340, 3378, 3498, 3510/3511: vor jedem Push grep auf
    "Migration\[7" im Diff.
  - L11: neue Keys nur in en in 3264, 3361, 3378, 3502, 3573, 3098, 3340, 3777, 3518: vor jedem Push
    für jede neue en-Datei-Zeile die de-Datei prüfen.
- 07.10. (PR 4005, behoben in 2a1939e): L2 geschärft: Eine Prüfung beim Auslösen (publish, apply) gilt nur,
  wenn das Objekt bis zum Job nicht mehr änderbar ist. Verschachtelte Schritt-Controller (upload, mappings,
  rows, configuration) sperren nach dem Auslösen oder prüfen im Job erneut. Durchgerutscht in 4005
  (Gast stellt Zuordnung nach dem Publish auf „neu anlegen“, Job legt Kategorien an).
- 07.10. (Fork 72, behoben in d0ba832): L6 geschärft: Hintergrund-Jobs senden nie `broadcast_refresh` an die
  Familie (voller Morph löscht offene Formulare und schließt Drawer, auch beim Auslöser selbst), sondern den
  Sync-Toast (Muster Family::SyncCompleteEvent) oder gezielte Replaces. L2: Kategorisier-Assistent
  (create, assign_entry) als eigener Weg für manuelle Änderungen vergessen; grep auf `bulk_update!` gehört
  zur Wege-Liste. L14: Paar-Abfragen (Regel × Regel) durch einmal geladene ID-Mengen ersetzen, Regeln ohne
  Wirkung auf das Ergebnis gar nicht erst abfragen; Query-Count-Test (L7) dazu.
- 07.10. upstream PR 3264 (3 Befunde behoben, Commit 0ead755):
  - L7 geschärft (neue Art): Ein neuer Test darf einen bestehenden Bug nicht als „Erfolg“ festschreiben.
    Bei Tests für Sicherheitswege (Passwort, MFA, Schlüssel) auch den Negativfall testen (falsches/leeres
    aktuelles Passwort, Bestätigung abweichend). Falle: `has_secure_password validations: false` schaltet
    auch password_challenge- und Bestätigungsprüfung ab; hier wurde das Passwort ohne das alte geändert.
  - L1: has_secure_password ignoriert ein leeres Passwort, `update` meldet trotzdem Erfolg; leeres
    Passwort ablehnen, bevor Audit/„Erfolg“ geschrieben wird.
  - L11: Key creation_failed nur in en; in alle api_keys-Locales mit create-Abschnitt nachgetragen.
- 07.10. (PR 3221, Backfill-Liste ohne Fio/Monobank/Coinspot, L3/L5 durchgerutscht): Prüffrage geschärft:
  Jede Liste, die „alle Modelle mit X“ aufzählt (Backfill-Manifest, Export, Redaction), braucht einen Test,
  der über ALLE Modelle iteriert (eager_load + descendants), nicht nur über die schon gelisteten. Versions-
  oder Cache-Nummern, die bei Listenänderung steigen müssen, per Digest-Test erzwingen.
- 07.10. upstream PR 3020 (1 Befund behoben, Commit 81bae74):
  - L1 (bekannte Art, durchgerutscht): IDs stecken nicht nur in einfachen Aktionswerten, sondern auch in
    JSON-Werten (split_transaction: category_id/merchant_id/tag_ids je Zeile). Prüffrage geschärft: jeden
    JSON-/Array-Wert einer neuen Aktion auf verschachtelte IDs durchsuchen. Im Export verschachtelte Werte
    als Objekt statt JSON-String schreiben: der CSV-RuleImport entfernt \" in Strings und zerstört sonst
    Namen mit Anführungszeichen. Alte Exporte mit Roh-IDs über die Import-Zuordnungen (mapped_id) auflösen,
    fremde IDs verwerfen statt den ganzen Import scheitern zu lassen. Roundtrip-Test auch mit Sonderzeichen.
- 07.10. (upstream PR 3189, behoben in d452f1558): L2 + L3 geschärft: Wer ein bestehendes Feld neu verschlüsselt
  (oder die Verschlüsselung erst aktiv schaltet), prüft alle Lookups auf dieses Feld mit einer Klartext-Altzeile
  (Login Web/API/SSO-Link/OIDC, Passwort-Reset, Einladungen, MCP, Jobs), je ein Test, der ohne Fix rot ist.
  extend_queries greift nicht bei `encrypts ... downcase: true` plus `normalizes` (User#email). Rückfall-Suche nur
  exakt (Index) und nur für wohlgeformte Werte, damit Ciphertext nie als Eingabe trifft.
- 07.10. PR 3573 (behoben, Commit d437ec4):
  - L2: Insight-Generator nahm alle verbundenen Konten der Familie; jetzt nur Konten, die jedes aktive Mitglied
    sehen darf (Muster AccountReleaseGenerator). Rest-Lücke bleibt bei allen Insights: ein bereits erzeugtes
    Insight bleibt bis zum nächsten Nachtlauf sichtbar, wenn eine Freigabe entzogen wird; IdleCashGenerator
    hat dieselbe Lücke (eigenes Thema).
  - L10 (neue Prüffrage): Wer Valuation-Wegpunkte als Wahrheit liest, prüft, ob der Rechner sie auch so behandelt.
    Der opening_anchor verbundener Konten ist ein Platzhalter (create_and_sync, Brücke im ReverseCalculator),
    kein gemeldeter Saldo.
  - L10: Ein Zahlwert, der nur in facts steht (days_open), veraltet im Text, weil der Body nur bei
    metadata-Änderung neu geschrieben wird; solche Werte nur in der Kennzahl zeigen, nicht im Fließtext.
  - L11: de-Keys ergänzt.
- 07.10. Fork PR 64 (4 Befunde behoben, Commit d0b33d4):
  - L2 (bekannte Art, durchgerutscht): AccountShortfallGenerator nahm alle Konten der Familie; jetzt nur Konten,
    die jedes aktive Mitglied sehen darf. Prüffrage geschärft: Wenn ein Generator einen anderen unterdrückt
    (CashFlowWarning tritt zurück), muss die Unterdrückung dieselbe Kontomenge nehmen, sonst warnt keiner.
    Insight-Links prüfen den Viewer, Broadcast-Renders (ohne Current.user) aber nicht kaputtmachen.
  - L10 (neue Prüffrage): RecurringTransaction.accessible_by verlangt BEIDE Enden einer Umbuchung. Für Salden
    eines sichtbaren Kontos falsch: die Umbuchung zählt trotzdem, wird nur anonymisiert (restricted, ohne Namen,
    Link, IDs). Sonst zeigen Viewer-Ansicht und Familien-Insight verschiedene Salden.
  - L2: Neuer API-Endpunkt einer Preview-Funktion braucht require_preview_features_for_api (jetzt im BaseController).
  - L15: 403 (Scope/Preview) in rswag, nullable IDs dokumentiert, openapi neu erzeugt.
- 07.10. (upstream PR 4000, Commit 7a66fc6): Beide 4000-Befunde aus befunde-2026-10-07.md behoben (L2).
  API update/destroy für Buchungen sowie Trades/Bewertungen create/update/destroy prüfen jetzt Freigaben über
  einen gemeinsamen Helfer `accounts_with_permission(:read|:annotate|:write)` im Api::V1::BaseController.
  L2 geschärft: Annotate-Regeln als Erlaubt-Liste (notes, category_id, merchant_id, tag_ids), nie als Sperrliste,
  sonst rutscht jedes neue Feld durch; Rechte-Stufe je Action explizit, Default = schreiben. Lesewege
  (index/show) desselben Controllers mitprüfen: Trades/Bewertungen waren auch beim Lesen nur familienweit.
  L7: Tests decken read_only UND read_write ab (dort unterscheiden sich annotatable_by und writable_by)
  und prüfen den 404-Text, nicht nur den Status.
- 07.10. (Fork 35, Commit 3159115): Befund aus befunde-2026-10-07.md behoben (L2, high). API update/destroy für
  Buchungen prüfen Freigaben (update: read_write nur Erlaubt-Liste notes/category_id/merchant_id/tag_ids/
  user_modified, sonst 403; destroy nur owner/full_control). L2 geschärft: Der Pre-Push-Review fand auf demselben
  Weg auch fremde category/merchant/tag-IDs offen (Web-Bulk geschützt, API create/update nicht) → bei jedem Fix
  „fremde IDs“ UND „Freigabe-Recht“ gemeinsam je Weg (Web, Bulk, API, Assistant) abhaken.
  L13: Gleicher Fix steckt in upstream PR 4000 (gemeinsamer Helfer) → vor dem Fix nach Parallel-PRs suchen.
- 07.10. upstream PR 3518 (4 Befunde behoben, Thread „Befunde PR 3518“):
  - L2 geschärft: Hintergrund-Jobs/Syncs ohne User handeln im Namen des Konto-Besitzers; Ziele nur über
    writable_by(owner).visible wie der passende Dialog. Konto ohne Besitzer → nichts automatisch anlegen.
  - Neue Fehlerart (L2/L10): Ablehnen/Lösen eines automatisch erzeugten Objekts muss sich die Ablehnung
    merken, sonst legt der nächste Sync es neu an (FK-Cascade löschte den RejectedTransfer mit). Merken nur bei
    Nutzeraktionen (reject/unlink), nicht bei System-destroy (Konto löschen/mergen). Test: Ablehnen → Sync → nichts neu.
  - L4: Sync-Batches arbeiten mit veralteten Objekten; vor dem Schreiben lock! + Recheck. jsonb-Flags atomar
    mergen (`extra || ?::jsonb`), nicht aus dem In-Memory-Stand überschreiben. Kein `return` im transaction-Block.
  - L14: Erst billig vorfiltern (SQL + vorab geladene IBAN-Menge), dann teure Kandidaten-Query; preload statt
    includes, wenn zugleich joins (sonst EagerLoadPolymorphicError).
  - L11: Gespeicherte Namen über I18n.with_locale(family.locale) und in ALLEN Locales der Geschwister-Keys
    (hier 19), nicht nur en+de. CRLF-Locale-Dateien binär bearbeiten, sonst Ganzdatei-Diff.
- 07.10. (upstream PR 4000, CodeRabbit nach 7a66fc6, behoben in Folge-Commit): `user_modified` stand in der
  Annotate-Erlaubt-Liste; read_write konnte damit allein den Sync-Schutz setzen (L2). Prüffrage geschärft:
  Flags mit Nebenwirkung (Sync-Schutz, Sperren, Lock) gehören nie in eine Annotate-Liste, auch wenn das Web
  sie beim Annotieren nebenbei setzt.
- 07.10. (PR 3221, Nachtrag 2): Fix war lokal grün, Upstream-CI rot, weil die CI den Merge mit main testet und
    main (upstream PR 3827) inzwischen Monobank masked_pan/iban gelöscht hatte. L13 geschärft: Bei Listen/Manifesten
    und bei Branches, die hinter main liegen, vor dem Push `git merge-tree` reicht nicht; main probeweise mergen
    und die betroffenen Tests auf dem Merge-Stand laufen lassen.
- 07.10. Fork 84 (Passwortänderung drosseln, vor dem PR behoben in 3b51536): L7 geschärft: Tests gegen
  Rack::Attack-Zählfenster (fest je Minute) brauchen freeze_time, sonst rot an der Minutengrenze. L3: Sitzungs-
  oder Token-IDs als Drossel-Schlüssel nur gehasht (SHA256) in den Cache. L13: Kommentar „Formular sendet POST“
  war falsch, Rack::MethodOverride läuft vor Rack::Attack (per `bin/rails middleware` prüfen).
- 07.10. upstream PR 3511 (Thread „Befunde PR 3511“, Commits 84e7755, cc295bb, c3cc63f):
  - L1 geschärft: Ein früheres Review (CodeRabbit/Codex, 11.09.) hatte „leere Neulieferung löscht gespeicherten
    Wert“ verlangt, das neue Review das Gegenteil. Regel: Provider-Daten, die eine spätere Lieferung nur
    weglässt (Bank liefert beim Buchen weniger als bei „pending“), nie löschen; nur ein vorhandener neuer Wert
    ersetzt. Wenn ein Bot „stale value“ fordert, prüfen, ob „fehlt“ wirklich „entfernt“ heißt.
  - L5: Dieselbe Migration in Geschwister-Branches immer mit identischem Dateinamen UND Inhalt (3511, 3513,
    3514, 3517 trugen 20260911120000 statt 20260910120000 und eine ältere Fassung der Uniqueness-Migration);
    beim Angleichen per diff gegen den Basis-Branch prüfen. [7.2] → [8.1] in allen IBAN-Migrationen, auch 3510.
  - L13: Fremde Fixes (hier DS::ExpandToggle auf dem Dashboard, angeregt von einem Bot) nicht in einen
    Feature-PR committen, sondern eigener PR; bei offenem Upstream-PR per Revert-Commit entfernen, nicht per Force-Push.
- 07.10. Fork PR 86 (Insights: idle cash + entzogene Freigabe, Pre-PR-Review behoben):
  - L2 (neue Prüffrage): Sichtbarkeit, die sich nachträglich ändern kann (Freigabe entzogen, Mitglied neu,
    Konto verschoben/gelöscht), beim Lesen filtern statt per Callback Zeilen umschreiben. Callbacks verpassen
    delete_all/insert_all und Konto-Löschung und überschreiben Nutzerzustand (acknowledged kam beim
    Unshare/Reshare als ungelesen zurück). Den Filter in den Standard-Scope (`visible`) legen und die übrigen
    Wege einzeln abhaken: Badge, Mark-read per update_all, find per ID (acknowledge/unacknowledge), Assistant
    include_acknowledged, Push-Zustellung, Job-Expiry (nach Status, nicht nach dem gefilterten Scope).
  - L14: JSON-ID gegen Primärschlüssel nie per `id::text` vergleichen (kein Index), sondern auf uuid casten,
    mit CASE + Regex gegen fehlerhafte Werte.
  - Offen, eigenes Thema: CashFlowWarning, SubscriptionAudit, SpendingAnomaly, MaintainedGoalDepleted
    rechnen über alle Familienkonten (auch private).
    Erledigt in Fork PR 89 (07.10.): alle Summen-Generatoren (auch SavingsRate, NetWorth, Budget) über
    Konten, die jedes aktive Mitglied sehen darf. L2-Prüffrage geschärft: Generatoren laufen im Job ohne
    Current.user; IncomeStatement/BalanceSheet/Budget fallen dann auf ALLE Konten zurück, also Konto-Scope
    immer explizit übergeben. Persönliche Budgets gehören nicht in den Familien-Feed.
- 07.10. Fork-Branch „Abmelden nach Passwortänderung“ (Commit b43d5fa, eigenes /code-review vor dem PR):
  - L4 (bekannte Art, beim Bauen durchgerutscht): Token-Widerruf lief zuerst in after_update_commit, also
    nach dem Freigeben der User-Zeilensperre. Ein gleichzeitiger /api/v1/auth/refresh (sperrt dieselbe Zeile
    per with_active_lock!) konnte dazwischen ein neues Token ausstellen, das das update_all nicht mehr sah.
    Prüffrage geschärft: Widerruf oder Sperre, die gegen einen parallelen Ausstell-Weg wirken soll, läuft in
    derselben Transaktion bzw. unter derselben Sperre wie der Ausstell-Weg (hier after_update statt
    after_update_commit).
- 07.10. upstream PR 3034 (2 Befunde behoben, Commit 323f384):
  - L2 (bekannte Art, durchgerutscht): Ein familienweiter Schalter (auto_match_transfers_disabled) war für
    Mitglieder und Gäste offen und löschte beim Ausschalten alle offenen Vorschläge, auch zwischen fremden
    privaten Konten. Prüffrage geschärft: Jede Action, die ein Family-Feld schreibt oder familienweit löscht,
    braucht require_admin! plus Test für Mitglied UND Gast; die View zeigt das Bedienelement dann nur lesend.
  - L9 geschärft (neue Art): Hängt die Zählung einer Buchung von einer anderen Tabelle ab (hier offener
    Transfer statt kind), ändert ein Schreiben dort entries_cache_version nicht. Für jede neue
    Ausschlussbedingung in Berichts-/Summen-SQL fragen: Welche Schreibwege ändern sie, und bumpen sie
    den Cache-Key? Lösung hier: Transfer-Callbacks setzen updated_at beider Bein-Entries
    (update_all, nicht bei destroyed_by_association). Zusätzlich: Ändert sich das SQL hinter einem Cache,
    bekommt JEDER Key mit diesem SQL eine neue Version (auch unversionierte wie family_stats), sonst
    liefert er nach dem Deploy alte Werte. Test mit echtem MemoryStore, der ohne Fix rot ist.
- 07.10. Fork 87 (Passwortregeln bei Änderung/Reset, vor dem PR behoben): L11 geschärft: neue Fehler-Keys in
  allen Locales anlegen, für die es die gleiche Aussage schon gibt (hier die Admin-Texte password_missing_* in
  ca, fr, pl, pt-PT, ru, tr, uk), nicht nur en + de. Achtung: `i18n-tasks normalize` ohne -p schreibt alle
  Locale-Dateien um; nur gezielt einsetzen und den Diff vor dem Commit prüfen.
- 07.10. upstream PR 3510 (Commit 8266281, Thread „Befunde PR 3511“): L1 durchgerutscht trotz Vorbild zwei Zeilen
  darunter (website_url mit key?-Schutz). Prüffrage geschärft: Jedes neue Feld im DataImporter mit
  `if data.key?(...)` zuweisen, sobald der Datensatz per Name/Mapping auf einen bestehenden trifft; Test „Datei ohne
  Key behält Wert“ UND „explizites null löscht“.
- 07.10. upstream PR 3340 (Commit 0468689, Thread „Befunde PR 3340“): L5 und L11 durchgerutscht. L5 geschärft:
  Bei Migration[7.x] in einem offenen PR Version auf die aktuelle heben UND Zeitstempel hinter die neueste
  main-Migration legen (main vorher mergen, schema.rb-Version mitziehen); Wiederholung auf einer DB mit altem
  Zeitstempel muss ein No-op sein (up mit valid_index_exists?-Guard prüfen). L11 geschärft: neuen Key in jede
  Locale-Datei setzen, die den Geschwister-Key schon übersetzt, mit i18n-Test nach Muster
  test_bills_notices_heading_exists_for_each_bills_locale (fallback: false), der ohne die Übersetzung rot ist.
  - L4 (CodeRabbit auf Fork 88, behoben in 0d42eb0): Es gibt zwei Refresh-Wege. Der eigene /api/v1/auth/refresh
    sperrt den User, Doorkeepers /oauth/token sperrt nur das alte Token. Ein Refresh, der das alte Token schon
    gesperrt hatte, konnte ein neues Token committen, das der Widerruf in der Transaktion nicht sah. Lösung: zweiter
    Widerruf in after_update_commit. Prüffrage geschärft: Bei einem Widerruf ALLE Ausstell-Wege mit ihrer Sperre
    aufzählen (auch Gem-interne wie Doorkeeper-Grant-Flows). Wo ein Weg die eigene Sperre nicht nimmt, nach dem
    Commit noch einmal widerrufen.
- 07.10. upstream PR 3190 (3 Befunde, Commit f643530):
  - L3 geschärft (Timing/Enumeration): Ein eigener Login-Helper neben `authenticate_by` muss auf JEDEM Weg genau
    einen bcrypt-Digest kosten: Treffer mit Passwort, unbekannte E-Mail UND SSO-only-User (password_digest nil,
    dort hasht Rails' authenticate nicht). Leeres Passwort auf allen Wegen ohne Hash ablehnen, Nicht-String-Passwort
    per to_s statt 500. Test: `BCrypt::Password.expects(:create).once` je Weg, ohne Fix rot.
  - L2 (bekannte Art, durchgerutscht): Der Timing-Fix galt nur für Web-Login und OIDC; API-Login (/api/v1/auth/login)
    hatte die gleiche Lücke über find_by_email + authenticate. Alle Login-Wege auf denselben Helper legen.
  - L2: Ein Lookup-Fix (find_by_email für Klartext-Altzeilen) muss auch reine Existenz-Prüfungen (`exists?`) erfassen,
    hier die OIDC-Link-Seite. Prüffrage: grep nach `exists?(email`/`find_by(email` im ganzen app/.
  - L7/Befund-Prüfung: Der Eindeutigkeits-Befund (Duplikat per JIT) war falsch: der Uniqueness-Validator wird von
    extend_queries erweitert, find_by mit normalizes nicht. Befunde erst per Test nachstellen, bevor Code entsteht;
    nicht reproduzierbare Befunde bekommen nur einen Regressionstest.
- 07.10. upstream PR 3261 (2 Befunde behoben, Commit 8afd5c8, Thread „Befunde PR 3261“):
  - L2 (bekannte Art, durchgerutscht): Der PR kürzte die TTL von Doorkeeper-Tokens, aber /api/v1/auth/refresh
    stellte für JEDES Refresh-Token ein neues 30-Tage-Token aus, auch für Drittanbieter-/MCP-Apps. Prüffrage
    geschärft: Wer eine Lebensdauer, Sperre oder einen Widerruf für Tokens ändert, zählt alle Ausstell- UND
    Verlängerungswege auf (/oauth/token, eigene Refresh-Endpunkte, issue_token!, SSO-Exchange) und prüft je Weg,
    ob er die neue Regel umgeht. Eigene Endpunkte mit fester Laufzeit nur für die eigene App (Anwendung UND
    Geräte-Bindung prüfen), je Bedingung ein Test, der allein ohne diese Bedingung rot ist.
  - L13: Kommentar „Doorkeeper wendet beim Refresh access_token_expires_in an“ war falsch; der Refresh-Grant
    übernimmt expires_in des alten Tokens (RefreshTokenRequest#create_access_token). Annahmen über Gem-Verhalten
    im Gem-Quelltext prüfen, bevor sie in Kommentare oder PR-Texte gehen.
  - L5: Migration[7.2] → [8.1] (siehe grep-Regel oben).
- 07.10. upstream PR 3361 (1 Befund behoben, Commit bf159b2, Thread „Befunde PR 3361“):
  - L11 (bekannte Art, durchgerutscht): `create_rule`, `create_rule_title`, `create_rule_subtitle` nur in
    transactions/en.yml, obwohl de.yml existiert; der neue Drawer-Abschnitt erschien deutschen Nutzern englisch.
    Die en+de-Prüffrage oben reicht; sie war beim Bau nicht gelaufen. Regressionstest-Muster: Ansicht mit
    `locale: "de"` rendern und den deutschen Text per assert_select prüfen (rot ohne de-Key, weil die Fallback-
    Kette en liefert und kein Fehler entsteht).
- 07.10. upstream PR 3378 (2 Befunde behoben, Commits eb4ec6a, 0d07523, Thread „Befunde PR 3378“):
  - L5 (bekannte Art, durchgerutscht): neue Migration noch mit `Migration[7.2]`. Prüffrage bleibt: vor dem PR
    `grep -L "Migration\[8.1\]"` über die Migrationen des Diffs.
  - L11 geschärft: Neue Keys nicht nur in en+de, sondern in jeder Locale, die den Nachbar-Key schon übersetzt
    (hier 15 bzw. 18 Sprachen), mit Test, der über alle Locales mit Nachbar-Key iteriert. Neu: Begriffe aus der
    jeweiligen Locale übernehmen (z. B. household_title statt wörtlich „Familie“, merchant_label der Locale), sonst
    zeigt dieselbe Seite zwei Wörter für dasselbe. Beim Ersetzen per Skript nur die neuen Zeilen treffen
    (hier hätte ein globales Ersetzen eine bestehende pt-BR-Zeile geändert).
- 07.10. Fork-PR „Reserve Sure client names in OAuth dynamic registration“ (Thread „Fälschbarer App-Name Sure Mobile“, 3 Befunde aus /code-review vor dem PR behoben):
  - L1 geschärft (Normalisierung): Ein Namensabgleich über zusammengeklebte Wörter (`words.join.include?("suremobile")`)
    traf auch „Measure Mobile“. Prüffrage: Bei Sperr- oder Erkennungslisten auf Namen immer Falsch-Positive mit
    Wort-Enden/-Anfängen testen (Measure, Surefire) und unsichtbare Zeichen (\p{Cf}, z. B. U+200B) vor dem Zerlegen entfernen.
  - L2 (bekannte Art): Der Seed legte die Mobile-App weiter mit eigener Suche an, nicht über die gehärtete Methode.
    Prüffrage: Seeds und Rake-Tasks gehören in die Wege-Tabelle.
  - L11 (bekannte Art, durchgerutscht): Neuer Key zuerst nur en+de, Nachbar-Key gab es aber auch in ru, ca, pl, tr, uk.
- 07.10. Fork-PR „Passkey nur mit MFA-Code“ (6 Befunde aus /code-review vor dem PR behoben, Thread „Passkey ohne Bestätigung“):
  - L7 (bekannte Art): Geänderter Endpunkt wurde auch von Test-Helfern in anderen Dateien aufgerufen
    (mfa_controller_test, passkey_sessions_controller_test); 21 Fehler in der vollen Suite. Prüffrage geschärft:
    Wer einen Endpunkt strenger macht, sucht mit grep über test/ nach allen Aufrufern des Pfad-Helpers.
  - Neu L23 Einmal-Nachweise erst direkt vor der Wirkung verbrauchen: Ein TOTP- oder Backup-Code, der vor einer
    Browser-Zeremonie (WebAuthn-Dialog) geprüft wird, ist bei Abbruch verloren. Prüfen dort, wo gespeichert wird.
  - L8 (bekannte Art): verify_otp? faltet „schon benutzt“ in „ungültig“; für Nutzer verify_otp nutzen und
    :replayed eigens melden (Muster MfaController#create).
  - L3 erweitert: Ratenlimit für Code-Prüfungen hinter Login je Nutzer (Rails rate_limit by: Current.user.id),
    nicht je Session-Cookie; mehrere Sessions vervielfachen sonst das Rate-Budget.
  - L13 (bekannte Art): Platzhalter nannte nur den Authenticator-Code, der Server nimmt auch Backup-Codes.
  - L1 (Formular): Feld im form-Scope (webauthn_credential[code]) muss zum gelesenen Param passen.
- 07.10.2026, upstream PR 4017 (Maintainer-Kommentar, keine Bugs), behoben in 8e7b030:
  - L14 (bekannte Art, Prüffrage geschärft): Datumsfortschreibung in einer Schleife (`terms += 1 while …`)
    statt direkt aus der Monatsdifferenz gerechnet; Laufzeit wächst mit dem Alter des Kontos.
    Prüffrage: „Läuft eine Schleife über Zeit (Tage, Monate, Laufzeiten), die sich direkt ausrechnen lässt?“
  - L1/L7 (bekannte Art): Summen über Konten ohne Test mit zweiter Währung; Test mit EUR-Konten in einer
    USD-Familie ergänzt, rot ohne Umrechnung. Prüffrage: „Gibt es zu jeder neuen Summe über Konten einen
    Test mit einem Konto in Fremdwährung?“
- 07.10. upstream PR 4003 (Maintainer-Hinweis behoben, Commit 1c5bb97, Thread „jjmata-Hinweis PR 4003“):
  - L4 erweitert (Zeitfenster Anzeige → Klick): „Alle als gelesen markieren“ setzte das Wasserzeichen auf die
    Klickzeit und erfasste so Buchungen, die ein Sync nach dem Laden der Seite angelegt hatte. Prüffrage: Wirkt eine
    Sammelaktion auf „alles, was der Nutzer gesehen hat“, muss die Seite ihren Ladezeitpunkt (oder die gezeigten IDs)
    mitschicken; der Server begrenzt darauf, deckelt auf jetzt und setzt nichts zurück.
  - L4 (bekannte Art, durchgerutscht, CodeRabbit auf Fork #74): Das „nie zurücksetzen“ verglich mit dem Wert im
    Speicher (`[as_of, read_before].max` + update_column). Zwei Tabs gleichzeitig konnten ihn trotzdem zurücksetzen.
    Prüffrage: Monotone Werte (Wasserzeichen, Zähler) immer in SQL begrenzen (GREATEST/LEAST im UPDATE), nie mit dem
    geladenen Attribut vergleichen. Fix: Commit nach 1c5bb97.
- 07.10. Prüfung aller offenen PRs gegen L16–L22 (37 Code-Befunde, siehe befunde-2026-10-07-neu.md):
  - L18 geschärft (häufigste neue Art, 10 Befunde): Ändert ein PR Verhalten für BESTEHENDE Installationen
    (Default entfernt, Tokens widerrufen, Rechte enger, Migration bricht bei Altdaten ab, Auth eingeschaltet),
    braucht er einen Upgrade-Hinweis mit konkretem Weg (Befehl/SQL) in docs/hosting und PR-Text. Prüffrage:
    „Was sieht ein Self-Hoster, der nur `docker compose pull && up` macht, und woher weiß er, was zu tun ist?“
    Beispiele: upstream 3221/3190 (SECRET_KEY_BASE), 3261 (OAuth-Widerruf), 3340 (Migration bricht bei Duplikaten
    ab statt zu bereinigen), 3794/3994 (Rechte), Fork #22 (WEBUI_AUTH).
  - L18 erweitert: CSP-/Host-Listen nicht nur aus ENV bauen, wenn die Einstellung auch in der UI geändert werden
    kann (upstream 3246: PLAID_ENV vs. Provider-Einstellung, PostHog-Survey ohne Key).
  - L2 erweitert (Step-up-Schutz): Wer eine Aktion mit einem zweiten Faktor absichert, prüft jeden Weg, der den
    Faktor selbst ändert (abschalten, neu einrichten). Fork #90: Passkey braucht MFA-Code, aber `mfa#disable`
    braucht nur die Session. Prüffrage: „Kann ein Angreifer mit nur einer Session den Schutz zuerst abschalten?“
  - L2 erweitert (Sitzungen nach Passwortwechsel): Aufräumen ins Modell, nicht in einen Controller (Fork #88).
  - L21 geschärft: Bevor eine Logik kopiert wird („Mirrors …“), nach bestehendem Helfer suchen (Setting.brand_fetch_icon_url,
    find_or_create_with_name, Transfer.kind_for_account, search_params). Kopien weichen in den Befunden schon
    beim Anlegen ab (3776, 3843, 3719, 3020, 4003, 4013, Fork #54, #87).
  - L22 geschärft: Wenn ein PR viele Abfragen einzeln flickt (3034: ~12 Stellen) oder nur die Anzeige korrigiert
    (3719: kind wird vom Sync überschrieben), fehlt eine zentrale Stelle. Prüffrage: „Gibt es eine Stelle, die
    falsch schreibt, statt vieler, die falsch lesen?“
  - L16 erweitert: Teilergebnis (Paginierungs-Deckel, fehlgeschlagener Upload) nie als Erfolg melden und nie ohne
    DebugLogEntry; sonst schaltet der nächste Sync auf inkrementell und der Rest fehlt für immer (3777, Fork #15).
  - Prozess (L17/L19/L20): upstream #3814 ist Duplikat von #2041; 7 PRs mit CHANGES_REQUESTED brauchen Re-Review;
    20 PRs ohne Maintainer-Zustimmung. Vor neuen Upstream-PRs immer L17/L19 prüfen.
- 07.10. upstream PR 3190, zweite Runde (L18, Commit 9973fc9): Der PR entfernt den mitgelieferten SECRET_KEY_BASE-Default
  und rät „openssl rand -hex 64“. Bestehende Installationen, die dem folgen, verlieren alles, was unter den daraus
  abgeleiteten Schlüsseln verschlüsselt ist. Prüffrage L18 geschärft: Ändert ein PR einen Default, eine Pflicht-ENV oder
  einen Schlüssel, steht in Doku UND an der Fehlermeldung/im Compose-Kommentar ein Upgrade-Hinweis für bestehende
  Installationen (alten Wert behalten, Rotation nur über `previous`). Gilt für Geschwister-PRs mit denselben Commits mit
  (hier upstream PR 3221).
- 07.10. (PR 3221, L18 behoben): Entfernter Standardwert (SECRET_KEY_BASE) ohne Upgrade-Hinweis. Behoben per
  Doku-Commit (Compose-Kommentare + docker.md-Abschnitt „Upgrading …“). Prüffrage: Ändert der PR einen Default,
  den bestehende Installationen nutzen, steht der Upgrade-Weg dort, wo der Betreiber die Fehlermeldung sieht.
- 07.10. upstream PR 3242 (Thread „Befunde PR 3242“, Commits 728eec9, 890f20a):
  - L5: Migration[7.2] → [8.1] (Befund aus der Prüfung vom 07.10.); vor jedem Push grep auf "Migration\[7" im Diff.
  - L7 geschärft: Eine neue Sitzungs-/Token-Ablaufregel (hier 30 Tage Inaktivität) bricht fremde Tests, die nach
    `sign_in` per `travel_to` weit springen (loan_payoff_chart_test von main: Login-Umleitung, CI rot). Bei
    Ablauf-/TTL-Logik `grep -rn travel_to test/system test/controllers` und solche Tests im Zeitsprung anmelden
    lassen; nach Merge von main die Systemtests lokal laufen lassen, nicht nur Unit-Tests.
  - L21 (Lektionen-Prüfung, Datei befunde-2026-10-07-neu.md): ReadsController#filter_params war eine Handkopie von
    TransactionsController#search_params und schon auseinandergelaufen (amount_operator-Bereinigung fehlte). Behoben
    in eefef46 mit Transaction::Search.clean_filters für beide. Prüffrage bleibt: Kommentar „Mirrors X“ heißt teilen, nicht kopieren.
- 07.10. upstream PR 3261, Runde 2 (L18-Befund behoben, Commit 038008c):
  - L18 (bekannte Art, durchgerutscht): Eine Migration, die bestehende Tokens widerruft, und eine kürzere
    Token-Laufzeit brauchen einen Upgrade-Hinweis in der Hosting-Doku (hier docs/hosting/mcp.md + ai.md),
    inklusive „nicht per Rollback umkehrbar“, wenn down IrreversibleMigration wirft.
  - L13 (neue Prüffrage): Ändert ein PR eine Laufzeit oder ein Protokollverhalten, die Discovery-Metadaten
    mitprüfen (hier grant_types_supported und Registrierungsantwort ohne refresh_token): Clients richten sich
    nach den Metadaten, nicht nach dem tatsächlichen Verhalten des Token-Endpunkts.
  - L2/L3 (neue Art): Doorkeeper widerruft das alte Refresh-Token erst bei der ersten Nutzung des neuen
    Access-Tokens über Doorkeeper::OAuth::Token.authenticate. Eigene Token-Prüfungen mit AccessToken.by_token
    (MCP, API v1) überspringen das; dort revoke_previous_refresh_token! aufrufen. Prüffrage: Ersetzt eigener
    Code einen Gem-Helfer, welche Nebenwirkungen des Helfers fallen dann weg?
- 07.10. upstream PR 3340 (Commit e7db276, Thread „Befunde PR 3340“, Befund aus befunde-2026-10-07-neu.md): L18
  durchgerutscht. Prüffrage geschärft: Ein Unique-Index für einen Zustand, den der behobene Bug selbst erzeugt,
  darf beim Upgrade nicht mit IrreversibleMigration abbrechen (Docker-Entrypoint startet dann nicht). Duplikate in
  der Migration bereinigen (Regel, welcher Eintrag bleibt, mit Owner-Entscheidung, gelöschte IDs per `say`
  protokollieren) und die Bereinigung als eigene Methode testen (CONCURRENTLY läuft nicht in der Test-Transaktion).
- 07.10. upstream PR 3020 (L21 behoben, Commit f3c245e):
  - L21: SplitsController#build_splits war eine Kopie der ID-Prüfung aus Rule::ActionExecutor::SplitTransaction
    („mirrors …“-Kommentar) und wich beim Händler-Scope schon ab. Jetzt eine gemeinsame Klasse
    Entry::SplitReferences. Prüffrage geschärft: Ein „mirrors X“-Kommentar ist ein Signal zum Extrahieren;
    bewusste Unterschiede (hier Händler-Scope mit/ohne Nutzer) als Parameter übergeben und dort dokumentieren.
- 07.10. upstream PR 3034, Befund B4 (L22, behoben in 88aed49):
  - L22 geschärft: Wer eine neue Bedeutung neben eine bestehende Spalte stellt (hier: offener Transfer =
    Umbuchung, obwohl kind "standard"), definiert sie EINMAL als Scope/SQL-Helfer plus Ruby-Prädikat und
    ersetzt dann per grep alle Stellen, die die alte Spalte prüfen (where kind, TRANSFER_KINDS,
    UNCATEGORIZED_EXCLUDED_KINDS, transfer?). Durchgerutscht: Uncategorized-Scope und -Filter, gemischte
    Typfilter (Ausgabe+Umbuchung), Tagessummen im Helper, InvestmentFlowStatement.
  - L14: NOT IN/IN mit unkorreliertem Subselect (UNION ALL) statt korreliertem EXISTS mit OR, damit Postgres
    die IDs einmal hasht.
  - L3/Brakeman: Kein #{...} in where-Strings, auch nicht für Konstanten-SQL; stattdessen Scope + .or(...).
    Brakeman meldet es sonst als SQL-Injection und die CI wird rot.
- 07.10. Fork #91 (2 Befunde aus befunde-2026-10-07-neu.md Teil 1 behoben, Commit 993a41a, Thread „Fälschbarer App-Name Sure Mobile“):
  - L1 geschärft (Normalisierung, bekannte Art): NFKC faltet keine Doppelgänger aus anderen Schriften; „Ѕurе Mobile“ (kyrillisch Ѕ/е)
    kam durch die Namenssperre. Prüffrage: Bei jeder Namens-/Marken-Sperre zusätzlich kyrillische, griechische und armenische
    Doppelgänger der betroffenen Buchstaben testen und vor dem Vergleich auf Latein abbilden (kleine Map, kein Gem nötig).
  - L13 (bekannte Art): Branch von upstream main abgezweigt, Fork-main zwei Commits dahinter, dadurch ca. 180 fremde Zeilen im
    Fork-PR. Prüffrage: Fork-PR-Branch auf origin/main setzen (oder Fork-main vorher synchronisieren), Diff gegen die PR-Basis prüfen.
- 07.10. upstream PR 3510 (B3 aus befunde-2026-10-07-neu.md, Commit d7696b0, Kette 3511/3512/3515/3516/3518):
  L22: Eindeutigkeit einer externen Kennung (IBAN) nie ohne Fachprüfung festlegen: Revolut/Wise haben eine
  IBAN für mehrere Währungskonten, Gemeinschaftskonten kommen über zwei Zugänge. Prüffrage: „Kann dieselbe
  Kennung real mehrere Datensätze tragen?“ Folgefehler: Sync-Warnung bei JEDEM Lauf → bekannte Konflikte vorab
  prüfen und nur einmal loggen. Index-Änderung nach schon ausgeführter Migration immer als NEUE Migration
  (Produktiv-Build), in jeder Kettenkopie; find_by auf nicht mehr eindeutige Spalten durch Auswahl ersetzen.
- 07.10. upstream PR 3994 (Commit 62e0843, Thread „PR 3994: SSO-Registrierung“, Befund aus befunde-2026-10-07-neu.md Teil 1): L18
  (bekannte Art, durchgerutscht): Die neue Regel „SSO legt bei invite_only/closed nur für Eingeladene Konten an“ änderte
  Verhalten für bestehende Installationen (z. B. invite_only plus ALLOWED_OIDC_DOMAINS als Selbst-Onboarding), aber
  docs/hosting/oidc.md beschrieb JIT weiter nur über AUTH_JIT_MODE und ALLOWED_OIDC_DOMAINS. Behoben mit Abschnitt
  „Onboarding mode“ und Upgrade-Hinweis in oidc.md §3.3 plus Verweis in docker.md/hetzner.md. Prüffrage L18 geschärft:
  Verschärft ein PR eine Zugangs- oder Registrierungsregel, die Doku-Seite des betroffenen Mechanismus (hier SSO/JIT,
  nicht nur die Onboarding-Seite) im selben PR anpassen und dort sagen, was Bestandsinstallationen tun müssen.
  Der Vorschlag „JIT in die Default-Familie zulassen“ wurde bewusst nicht übernommen (Owner-Entscheidung: nur persönliche
  Einladung).
- 07.10. PR 3573 (zweite Runde, Commit 47ac1c7):
  - L16 (neue Prüffrage): Saldo-Schnappschüsse eines Providers (current_anchor/reconciliation) sind Stand zum
    Sync-Zeitpunkt, nicht Tagesende. Wer sie mit dem Buchungsjournal vergleicht, prüft: Buchungen desselben Tages
    nach dem Sync, Vormerkungen im Schnappschuss, Passiv-Vorzeichen. Anker nur auf exakten Tagen (ohne Buchungen).
  - L22: Erster Ansatz (Tage mit Buchungen ausblenden, dann pauschale Toleranz) hat echte Lücken verdeckt; die
    Review-Runden zeigten das. Prüffrage: Verliert der Fix Erkennung, die vorher richtig war? Test mit Lücke kleiner
    als die Tagesumsätze.
- 07.10. (Fork 35, Commit 5bde9b4): Befund B8 aus befunde-2026-10-07-neu.md behoben (L2). `user_modified` stand noch
  in der Annotate-Erlaubt-Liste der API; read_write konnte so den Sync-Schutz für fremde Buchungen setzen.
  Durchgerutscht, weil beim Angleichen an upstream PR 4000 ein älterer 4000-Stand kopiert wurde. Prüffrage
  geschärft: Wer Code aus einem fremden/offenen PR übernimmt, holt vor jedem Push dessen neuesten Kopf
  (git fetch upstream pull/N/head) und vergleicht die übernommenen Dateien.
- 07.10. upstream PR 3034, CodeRabbit-Review auf 88aed49 (3 Befunde behoben in caf1741):
  - L4: Einstellung speichern und davon abhängige Aufräumarbeit (destroy vieler Zeilen) gehören in EINE
    Transaktion, sonst bleibt bei Fehlern ein halber Zustand. Jobs danach außerhalb enqueuen.
  - L1/L22: Wächter auf „noch nicht bestätigt“ (pending?) gehört in jede Methode, die beim Bestätigen
    Daten ableitet; sonst überschreibt ein zweiter Aufruf nachträgliche Nutzeränderungen.
  - L11 geschärft: Pluralformen je Sprache prüfen (pl/ru/uk: one/few/many/other, ro: one/few/other);
    rails-i18n nutzt sie, fehlendes `few` gibt grammatisch falschen Text. Test mit count 2–4.
- 07.10. upstream PR 3246 (Commit 3f5ba6e, Thread „PR 3246: CSP-Befunde“, zwei Befunde aus befunde-2026-10-07-neu.md Teil 1): L18
  (bekannte Art, durchgerutscht): Eine CSP-Allowlist wurde beim Booten aus EINER ENV-Variable gebaut (PLAID_ENV),
  obwohl der wirksame Wert auch aus Settings > Providers (config_value hat Vorrang) oder PLAID_EU_ENV kommt; und
  PostHog-Hosts hingen nur am Analytics-Schlüssel, während die Self-Hosted-Feedback-Umfrage ohne Schlüssel lädt.
  Folge: stille CSP-Blockade (nur Konsolenfehler). Behoben: alle Plaid-API-Hosts erlaubt; PostHog-Hosts per
  Request-Proc mit denselben Bedingungen wie die Views (Analytics + Feedback-Projekt), Test gegen den echten Header.
  Prüffrage L18 geschärft: Leitet ein PR eine Allowlist, Grenze oder Sicherheitsregel aus Konfiguration ab, ALLE
  Quellen des wirksamen Werts aufzählen (ENV, Settings-UI/config_value, EU-/Zweit-Provider, Defaults) und ALLE
  Integrationen, die denselben Dienst laden (hier Analytics UND Feedback-Umfrage). Bedingung aus derselben Stelle
  wie die View lesen, nicht nachbauen; Test prüft den gesendeten Header im Produktions-Zweig.
- 07.10. PR 3776 (Commit d744df1): Befunde B2 aus befunde-2026-10-07-neu.md behoben.
  - L22: Der Fix gegen überschriebene Provider-Logos (#2925) saß nur im Enhancer; der zweite LLM-Weg
    (AutoMerchantDetector Case 2) setzte logo_url weiter ungeprüft und mit roher URL. Prüffrage geschärft: Wer eine
    Invariante am Modell einführt (before_save „nur leeres Logo füllen“), sucht alle Stellen, die das Feld selbst
    setzen (`grep logo_url =`/`logo_url:`), und lässt sie das Feld weglassen, statt es vorab zu füllen.
  - L21: Vierte handgebaute Brandfetch-URL neben `Setting.brand_fetch_icon_url`; jetzt nutzen ProviderMerchant und
    FamilyMerchant den Helfer (Account:560 bleibt außerhalb des PR-Umfangs).
- 07.10. upstream PR 3020 (Maintainer-Wunsch „Design-System nutzen“, DS-Umbau der Split-Felder): Zwei neue Lehren.
  - L6/L21 (bekannte Art, durchgerutscht): Splits-Dialog und Regel-Formular hatten handgebaute Selects/Tag-Picker statt
    StyledFormBuilder, DS::Select, DS::MerchantSelect, DS::TagSelect. Beim Umbau zeigten sich zwei a11y-Lücken der
    DS-Bausteine bei Wiederholung: DS::Select vergab feste ids („category_id_label“), also doppelte ids je Zeile
    (neu: scoped_ids), und Merchant-/Tag-Trigger hatten kein id, auf das `<label for>` zeigt. Prüffrage geschärft:
    Wird ein DS-Baustein in einer Liste wiederholt, Test auf eindeutige ids und gelabelte Steuerelemente je Zeile.
  - Neue Fehlerklasse (L1): Ein virtuelles Feld (attr_accessor `split_rows`) an einem nested-attributes-Kind wird
    beim Update übersprungen, weil autosave nur geänderte Kinder speichert. Folge: Bearbeitete Split-Regeln wurden
    nie gespeichert (Neuanlage ging). Behoben per `value_will_change!` im Setter, Controller-Test für das Update.
    Prüffrage: Setzt ein Formular ein virtuelles Attribut an einem bestehenden Kind-Datensatz, gibt es einen
    Update-Test (nicht nur Create)?
  - L10 (07.10., PR 3573, CodeRabbit, Commit a979c95): Ein angezeigter Betrag darf keine bekannte Unsicherheit
    enthalten. Ist nur eine Spanne sicher (Tag mit Buchungen nach dem Sync), nur den sicher erklärten Teil zeigen.
  - L18 (07.10., upstream PR 3794, Lektionen-Prüfung, Commit 0ecc773): Rechte enger gemacht (Instanz-Einstellungen nur
    noch für super_admin bei mehreren Familien), aber Altinstallationen ohne super_admin hatten keinen Weg zurück.
    Behoben mit Upgrade-Hinweis samt Befehl in docker.md, Satz in oidc.md und Verweis im Hinweistext der Seite.
    Prüffrage: Sperrt eine neue Rechteprüfung jemanden aus, der vorher durfte, nennt dann die Fehlermeldung oder der
    Hinweis an genau dieser Stelle den Weg zurück (nicht nur die Doku)?
  - L18 (07.10., upstream PR 3794, CodeRabbit, Commit e0c73e8): Der neue Upgrade-Hinweis nannte pauschal „AI settings“ als
    instanzweit, obwohl die Assistenten-Auswahl pro Familie ist. Prüffrage: Beschreibt ein Hinweis Rechte, deckt er sich
    Feld für Feld mit der Prüfung im Code (welche Felder global, welche pro Familie)?
  - L21 (07.10., upstream PR 3843, Lektionen-Prüfung B2, Commit 611337b): Die Race-Logik (find, Savepoint-create,
    rescue name taken, find_by!) war eine Zeile-für-Zeile-Kopie von `FamilyMerchant.find_or_create_with_name` aus dem
    eigenen offenen PR 3824. Behoben, indem 3843 den Helfer byte-gleich mitbringt und aufruft; gleiche Hunks mergen
    in beide Richtungen konfliktfrei (geprüft mit `git merge-tree`), ohne die PRs zu stapeln. Prüffrage geschärft:
    Vor jedem find-or-create, Race-Rescue oder Brandfetch-/URL-Bau auch die eigenen offenen PRs nach einem Helfer
    durchsuchen (`git grep` auf deren Heads), nicht nur main.
- 07.10. upstream PR 4013 (1 Befund behoben, Commit f603d6c, Thread „Befunde PR 4013“):
  - L2/L21 (bekannte Art, durchgerutscht): Der Rake-Task rules:apply_all lief weiter Regel für Regel über
    RuleJob.perform_now, während UI und Job auf einen Rule::Runner-Durchlauf umgestellt waren (O(N²) Abfragen).
    Prüffrage geschärft: Wer einen Kernablauf umbaut, sucht per grep auch in lib/tasks und db/seeds nach den
    alten Einstiegen und stellt sie auf denselben Weg um.
  - L16/L8 (neue Prüffrage): `perform_now` auf einem Job mit `retry_on` wirft den Fehler nicht, sondern plant
    still einen Retry ein; Aufrufer (Rake, Konsole) melden dann Erfolg. In Tasks das Model direkt aufrufen
    oder die Ausnahme selbst behandeln, mit Exit-Code ungleich 0; Test mit belegter Sperre und assert_no_enqueued_jobs.
  - L22 (07.10., upstream PR 3719, Lektionen-Prüfung B4, Commit fdf22e0): Der PR machte nur die Anzeige
    (`categorizable?`, `payment?`) robust gegen ein vom ProviderImportAdapter überschriebenes `kind`, Budgets und
    Berichte lasen weiter das falsche Feld (Kredit-Rückzahlung doppelt als Ausgabe). Behoben an der Ursache: der
    Adapter leitet das `kind` gematchter Beine aus dem Transfer ab (repariert auch Altbestand). Prüffrage geschärft:
    Wenn ein Kommentar „X kann später überschrieben werden“ erklärt, warum die Anzeige X ignoriert, prüfen, wer X
    sonst noch liest, und das Überschreiben selbst abstellen.
  - L21 (07.10., upstream PR 3719, gleicher Commit): Drei Kopien der Transfer-Kind-Regel (Transfer.kind_for_account,
    Transfer::Creator, Family::DataImporter); Creator und DataImporter rufen jetzt die Modellmethode.
- 07.10. upstream PR 3098 (Thread „Befunde PR 3098“, Commits f5eff9a, 7b5fff9, 6e7b9bc):
  - L18 (bekannte Art, durchgerutscht): Drei neue ENV-Defaults (MARKET_DATA_SYNC_*) und ein Cron-Job, der von
    schedule.yml in einen Startup-Hook wanderte, ohne .env.example, Hosting-Doku und Upgrade-Hinweis. Prüffrage
    geschärft: Verschiebt ein PR einen Job aus config/schedule.yml in Code, steht in docs/hosting, wo man ihn nach
    dem Upgrade findet (/sidekiq Cron-Tab, Log-Präfix) und wie man ihn neu anlegt. Bei ENV-Booleans dokumentieren,
    welcher Wert als „an“ zählt (hier nur "1", „true“ schaltet ab).
  - L1 (Altbefund aus befunde-2026-10-07.md): Ein Status wie resolution_pending, der nur gesetzt, aber nie
    zurückgesetzt wird, macht eine Wiederholung dauerhaft. Prüffrage: „Welcher Weg setzt den neuen Status wieder
    zurück, auch wenn der nächste Versuch ‚kein Treffer' statt ‚Erfolg' ergibt?“
  - L11 (Altbefund): de-Texte für die neuen Einstellungen nachgetragen.
- L16 (07.10., upstream PR 3777, Lektionen-Prüfung, Commit f3f025a): Am 100-Seiten-Deckel abgeschnittener Erstabruf
  („longest“ oder langes Startdatum) wurde als Erfolg gemeldet, nur Rails-Log; danach inkrementell, Rest nie geholt.
  Behoben: DebugLogEntry bei jedem Abschneiden, Erstabruf (BOOK, Seitenlimit) als Sync-Fehler mit übersetztem Text,
  Seiten bleiben gespeichert. Neue Prüffrage: Wenn ein Teilergebnis als Fehler gemeldet wird, läuft die
  Weiterverarbeitung (Syncer Phase 3, Saldo-Jobs) trotzdem? Sonst wird aus „teilweise“ ein „gar nichts“ für alle
  Konten des Items (vom Code-Review gefunden, Syncer verarbeitet jetzt erst und meldet dann den Fehler).
- 07.10. Fork #15 (Befund aus der L16-Prüfung, Commits 458b8da + 9d13d6c, Thread „Befunde Fork 15“):
  - L16 (bekannte Art, durchgerutscht): Ein Hintergrundjob meldete Erfolg, obwohl der Upload in den
    Dokumentenspeicher `nil` lieferte; kein Retry, kein DebugLogEntry, die Liste zeigte „durchsuchbar“.
    Prüffrage: „Gibt jede Sync-/Upload-Methode bei einem Fehlschlag etwas zurück, das der Job als Fehler
    behandelt, und loggt der Job nach den letzten Versuchen per DebugLogEntry?“
  - L6/L8 geschärft (eigenes Review): Ein Retry darf keinen Zustand hinterlassen, der für immer „wartet“.
    Prüffrage: „Was zeigt die UI, wenn alle Versuche scheitern oder der Dienst gar nicht eingerichtet ist?
    Gibt es dafür einen Endzustand (Opt-in zurücknehmen, Button ausblenden) statt eines ewigen ‚läuft‘?“
  - Nachtrag 07.10. (bae97dd): Der neue Regel-Systemtest war in der Upstream-CI rot („Rule updated“ fehlte), lokal
    9-mal grün. Gehärtet: auf den gewählten Tag im Trigger warten und das offene Tag-Menü vor dem Speichern
    schließen; danach CI-Systemtests grün. Prüffrage: Öffnet ein Systemtest ein Dropdown/Overlay, schließt er es
    vor dem nächsten Klick auf Knöpfe darunter?
- 07.10. Fork #22 (Befund aus der L18-Prüfung, Commit f8cac7c, Thread „Befunde Fork 22“): L18 (bekannte Art,
  durchgerutscht): `WEBUI_AUTH` von False auf True ohne Hinweis, wie man sich danach anmeldet. Open WebUI hatte im
  Modus ohne Login schon admin@localhost/admin angelegt; neue Konten sind nur „pending“. Behoben: Hinweis in der
  Compose-Datei, Upgrade-Abschnitt in docs/hosting/docker.md, Port 8080 nur noch auf 127.0.0.1. Prüffrage
  geschärft: Schaltet ein PR Auth für einen Drittdienst ein, wie lautet das Konto, das Bestandsinstallationen
  schon haben (im Quellcode des Dienstes nachsehen), und ist der Dienst bis zur Passwortänderung nur lokal erreichbar?
- 07.10. Fork #56 (Befund aus befunde-2026-10-07-neu.md Teil 1, Commit 16b55cc, Thread „Befunde Fork 56“): L18
  (bekannte Art, durchgerutscht): Neuer ENV-Schalter PAPERLESS_ALLOW_PRIVATE_HOSTS, dessen Default je nach
  SELF_HOSTED wechselt, stand nur in einer Fehlermeldung. Behoben: kommentierter Eintrag mit beiden Defaults in
  .env.example, neue docs/hosting/paperless.md mit Default-Tabelle, Test nach dem Muster von openai_test
  („knob is documented“). Prüffrage geschärft: Steht jede ENV-Variable, die der Diff neu liest (`grep ENV\[`),
  in .env.example und docs/hosting, und bei modusabhängigem Default beide Defaults? Eine Fehlermeldung, die eine
  ENV nennt, ist keine Doku.
- 07.10. Fork #80 (Befund aus befunde-2026-10-07-neu.md Teil 1, Commit cb71ab5, Thread „Befunde Fork 80“): L18
  (bekannte Art, durchgerutscht) mit L16: Der Default einer neuen Einstellung (Edelmetall-Referenz Yahoo GC=F usw.)
  setzte einen Anbieter voraus, der auf Standard-Installationen (twelve_data) nicht aktiv ist; der Import lieferte
  dann still 0 Kurse bei „Sync erfolgreich“. Zusätzlich setzte find_or_create_by! den Anbieter nur beim Anlegen.
  Behoben: Warn-DebugLogEntry statt stillem No-op, Warnhinweis je Metall in den Einstellungen, geänderter Anbieter
  wird auf die bestehende Referenz übernommen (Default Yahoo bleibt, Owner-Entscheidung). Prüffrage geschärft:
  Setzt ein neuer Default einen Anbieter, ein Feature oder einen Schlüssel voraus, der nicht standardmäßig aktiv
  ist? Dann muss die UI das sichtbar machen und der Lauf einen DebugLogEntry schreiben. Und: Werte im Block von
  find_or_create_by! gelten nur beim Anlegen; soll die Einstellung später wirken, auch den Fundfall aktualisieren.
  - Nachtrag 07.10. (fac1423, CodeRabbit): `127.0.0.1:`-Portbindung ist erst ab Docker Engine 28.0.0 wirklich nur
    lokal; ältere Engines lassen Hosts im selben L2-Netz durch. Prüffrage L18 ergänzt: Verspricht ein PR „nur lokal
    erreichbar“, nennt er die Mindestversion der Plattform und den Ausweg (Firewall) für ältere.
- 07.10. Fork #54 (Befund aus befunde-2026-10-07-neu.md Teil 1, Commit 260ab91, Thread „Befunde Fork 54“):
  - L6 (bekannte Art, durchgerutscht): Die Speicher-Kette pro Gruppe im Konten-Zieh-Controller nutzte `fetch` ohne
    Timeout; ein hängender Request blockierte alle späteren Speicherungen, der Fehler-Toast kam nie. Jetzt
    `AbortSignal.timeout(saveTimeout)`. Prüffrage geschärft: Wer Requests verkettet (Promise-Kette, Warteschlange),
    braucht pro Request ein Timeout, sonst blockiert einer alle folgenden.
  - L21: Dritte Kopie der Zieh-Logik (Dashboard/Berichte/Konten). Entscheidung: gemeinsame Basis als eigener Fork-PR.
  - Nachtrag 07.10. (Fork 92, 35bcc51): Basis controllers/sortable_base.js umgesetzt, Unterschiede als Schalter. Prüffrage L7 dazu: Systemtests, die
    ein Speichern per fetch prüfen, brauchen im Test-Env ein CSRF-Meta-Tag (Controller brechen ohne ab) und ein Warten auf genau diesen Request.
  - Nachtrag 07.10. (ead2436, CodeRabbit): Als Ausweg „Host-Firewall (UFW)“ empfohlen, aber Docker leitet
    veröffentlichte Ports per NAT an UFW vorbei. Richtig: Docker aktualisieren, sonst DOCKER-USER-Kette. Prüffrage:
    Funktioniert die empfohlene Abhilfe auf der Plattform wirklich (Doku des Herstellers geprüft)?
- 07.10. Fork #85 (Befund aus befunde-2026-10-07-neu.md Teil 1, Commit 28070e0, Thread „Befunde Fork 85“):
  - L20 (bekannte Art, durchgerutscht): Fork #85 und #87 legten beide neu test/controllers/passwords_controller_test.rb
    an (add/add-Konflikt für den zweiten Merge). Behoben ohne Stapeln: Tests von #85 in eigene Themen-Datei
    passwords_sso_only_test.rb. Prüffrage geschärft: Legt ein PR eine neue Datei an, vorher prüfen, ob ein anderer
    offener PR (Fork und eigene Upstream-PRs) dieselbe Datei anlegt (`git merge-tree` gegen die Geschwister-Branches);
    bei mehreren PRs zum selben Controller Testdateien nach Thema benennen.
- 07.10. Fork #87 (Befunde aus befunde-2026-10-07-neu.md Teil 1, Commit 118aa51, Thread „Befunde Fork 87“):
  - L1 (bekannte Art, durchgerutscht, Muster aus 3264): Neue Passwort-Validierung hatte `return if password.blank?`.
    Bei `has_secure_password` wird `""` ignoriert, `update` meldet Erfolg ohne Änderung. Prüffrage geschärft: Wer eine
    Validierung „nur wenn gesetzt“ schreibt, prüft, ob der Weg einen neuen Wert erzwingen muss (Passwort ändern = Pflicht).
  - L11: Fehlertexte nur in 9 von 19 Locales. Prüffrage: Wo dieselbe Regel schon in anderen Locale-Dateien übersetzt ist
    (z. B. views/registrations), müssen neue Keys in genau diesen Locales stehen; i18n-Test über alle Locales.
  - L21: Fünfte Kopie der Passwortregeln. Jetzt eine Quelle (PasswordPolicy), Texte je Weg bleiben.
  - L20: Gleiche neue Testdatei in Fork 85 und 87; der Fork-85-Thread hat seine umbenannt, merge-tree sauber.
- 07.10. (Fork 93, Zieh-Fehler, CodeRabbit):
  - L6 geschärft: Zustand, der erst beim „Loslassen“ gespeichert wird, braucht neben disconnect() auch pagehide
    (volle Seitenladung, Tab schließen) und fetch mit keepalive. Prüffrage: Was passiert mit offenem UI-Zustand bei
    Turbo-Navigation UND bei voller Navigation?
- 07.10. (Fork 94, 72-Byte-Grenze, eigenes /code-review vor dem PR):
  - L21: Byte-Prüfung zuerst doppelt (Policy und Model). Jetzt ein Helfer PasswordPolicy.too_long?.
  - L7: Ein neuer Test („ohne neues Passwort keine Prüfung“) war auch ohne Fix grün; entfernt.
  - L15: Signup lehnt jetzt mehr ab, rswag-Beschreibung und openapi.yaml nachgezogen.
  - L11 geschärft: Wird `count:` an alle Texte einer Schleife gereicht, landet die falsche Zahl in fremden Texten,
    sobald dort %{count} steht. Interpolationswerte nur an den Text geben, zu dem sie gehören.
- 07.10. (Fork 96, Abfragekosten Transfer-Art beim Sync, eigenes /code-review vor dem PR):
  - L14 geschärft: Memoisieren pro Adapter/Objekt nur, wenn klar ist, wie lange das Objekt lebt. Die meisten
    Entry-Processoren bauen je Zeile einen neuen ProviderImportAdapter; ein Konto-weiter Vorrat je Adapter lud so die
    ganze Transfer-Historie pro Zeile. Prüffrage: Wie oft wird das Objekt pro Sync gebaut, und ändert der Sync die
    gecachten Daten selbst (Trade Republic legt Transfers mitten im Sync an und löscht sie)? Lösung: eine
    eager_load-Abfrage je Zeile statt Cache.
  - L7/L22: Bestehende Tests mussten für den Cache umgebaut werden – Warnsignal, dass der Fix ein Verhalten bricht.
    Ein zweiter neuer Test war ohne Fix grün; entfernt.
- 08.10. (Fork-PR-Job, Befunde auf Fork 89, 90, 91, 93):
  - L2 (Fork 89): Der Insight-Generator IdleCashGenerator las `family.accounts.visible` und zeigte so Namen und Saldo
    privater Konten im familienweiten Insight-Feed. Jeder Generator, der in einem familienweiten Feed landet, muss
    `shared_accounts` nutzen; neuer Test mit privatem und geteiltem Konto.
  - L1/L7 (Fork 91): Die Prüfung auf reservierte Client-Namen entfernte nur Unicode-Formatzeichen (\p{Cf}); U+034F
    (Combining Grapheme Joiner, kein Cf) umging sie. Bei Namens-/Blocklistenprüfungen alle unsichtbaren Zeichen
    normalisieren, nicht nur eine Kategorie.
  - L7 (Fork 90, 93): Ein Test war zu schwach. Concurrency-Fixes brauchen einen echten Zwei-Verbindungs-Test (ohne
    transaktionale Tests); ein JS-Unload-Test muss wirklich navigieren und das gespeicherte Ergebnis auf der Zielseite
    prüfen, statt ein Event künstlich auszulösen.
- 08.10. (Merge main in Fork 59, Thread „Konflikt Fork #59 Transfer-Art“):
  - L2/L13: Beim Merge von main nicht nur die Textkonflikte lösen. main hatte eine neue Pflicht für alle Einträge in
    config/schedule.yml eingeführt (`active_job: true`, CronScheduleTest); unser Eintrag mergte konfliktfrei und
    brach den Test. Prüffrage nach jedem main-Merge: Welche neuen Invarianten/Tests bringt main, und erfüllen
    unsere neuen Einträge (Jobs, Kinds, Routen) sie? Volle Testsuite vor dem Push.
  - L10: Neue Aufrufer aus main (kind_for_leg, categorizable?) mussten die zusätzlichen Parameter (Buchungsdatum)
    bekommen, sonst rechnen sie anders als Creator/Import und laden je Zeile die Familie nach.
- 08.10. (Issue 4037 Punkte 1–3, Thread „Issue 4037“):
  - L10: Fix für verknüpfte Einzahlungen im Investment-Bericht übersah das Spiegelbild (verknüpfte Auszahlungen
    fallen genauso heraus). Prüffrage bei jedem Richtungs-Fix (Zufluss/Abfluss, Einzahlung/Auszahlung, Soll/Haben):
    Gilt derselbe Fehler für die Gegenrichtung? Test für beide Richtungen.
  - L3: Eine neue Read-only-Anzeige (Kategorie des Abgangs-Beins auf dem Zugangs-Bein) zeigte Daten eines Kontos,
    das der Betrachter nicht sehen darf. Wer Daten des Gegenbeins anzeigt, nutzt dieselbe Schwärzung wie der
    Gegenkonto-Name (@accessible_account_ids) und testet mit einem nicht freigegebenen Konto.
  - L12: `title` am Wrapper wird vom title des DS::Pill überdeckt und ist für Tastatur/Touch unsichtbar; Hinweise
    über DS::Tooltip.
- 08.10. (Fork #98, Upstream-Kopie des Insights-Freigabe-Fixes, Thread „Saldo-Warnung nach Freigabe-Entzug“):
  - L7: Ein Test für einen Sonderweg (hier: Ablauf einer per Lese-Filter versteckten Zeile) prüft die
    Vorbedingung ausdrücklich (`assert_not ...visible.exists?`), sonst kann er über den normalen Weg grün werden.
- 08.10. (upstream PR 4064, Nacharbeiten Issue 4037, CodeRabbit):
  - L2: Eine Sperre (Kategorie nur am Abgang) hing am änderbaren `kind` des Beins; ein auf „standard“
    umgestelltes Zugangs-Bein umging sie über beide Schreibwege. Sperren an den stabilen Datensatz (Transfer)
    hängen, nicht an ein Feld, das der Nutzer über denselben Controller ändern kann; Test mit geändertem Feld.
  - L18: `ENV["X"].present?` macht aus `X=0`/`X=false` ein Ja. Schalter per
    `ActiveModel::Type::Boolean.new.cast(ENV["X"]) || false` lesen.
- 08.10. (Review upstream PRs 4044/4046/4048, Owner-Entscheidung Application ID):
  - L3/L24: Nicht nur Schlüssel und Tokens, auch Identifikatoren, die Teil eines Credentials sind (Enable
    Banking `application_id` = JWT-`kid`), nie ins Formular vorbefüllen; „leer = behalten“-Regel wie beim
    Zertifikat, Key in `filter_parameters`, möglichst `encrypts`. Prüffrage: Welche Felder im Admin-Formular
    sind Teil eines Credentials, und welche davon kommen mit Wert zurück?
  - L2/L24 (Bug, den upstream PR 4048 behebt): Eine Sammlung (Provider-Karte) wurde zugelassen, sobald EIN
    Element sichtbar ist (`(ids & accessible_ids).any?`), dann aber komplett gerendert. Prüffrage: Wenn ein
    Container wegen eines sichtbaren Elements angezeigt wird, filtert die Anzeige dann auch seine übrigen
    Elemente, Summen, Namen und Detaillisten? Test mit „eins geteilt, eins nicht“ und Name des nicht geteilten
    Elements darf nicht im HTML stehen.
  - L24/L8 (Bug, den upstream PR 4046 nebenbei behebt): Ein Partial, das auch per Broadcast gerendert wird,
    las `Current.user.accessible_accounts`; ohne Betrachter ist `Current.user` nil, der Render warf, und
    `Sync#perform_post_sync` loggte nur, sodass der Sync-Hinweis bei Trading 212 nie ankam. Prüffrage: Läuft
    jedes per Broadcast gerenderte Partial mit `Current.user = nil`? Test: Partial per
    `ApplicationController.render` ohne Betrachter rendern.
- 10.10. (upstream PR 3833, Schwärzung von DebugLogEntry-Metadaten, eigenes Security-Review):
  - L3: Wer eine Schwärzung lockert (hier: Geld-Container durchlaufen statt ganz ersetzen), prüft drei Wege:
    (1) Ausnahmen nach Namensmuster („*_currency“) treffen auch Schlüssel mit Betrag
    (`amount_in_account_currency`), also nur exakte Namen und nur im Container freigeben; (2) Hash-Schlüssel
    selbst können Identifikatoren sein (IBAN, Adresse als Key), solche Hashes ganz schwärzen; (3) bei
    Schlüsseln, die zugleich Geld- und Identifikator-Muster treffen (`address_balances`), gewinnt immer der
    Identifikator. Test je Weg mit Klartext-Wert, der nicht im Ergebnis stehen darf.
- 10.10. (upstream PR 3510, Merge mit upstream PR 3824, eigenes Code-Review):
  - L2: Ein „find_or_create“-Helfer, der jedes `RecordNotUnique` als „Name schon da“ deutet, verschluckt
    Verletzungen anderer Unique-Indizes (hier family_id + iban) und macht aus „IBAN vergeben“ ein 404
    (`find_by!` findet nichts). Prüffrage: Hat die Tabelle mehr als einen Unique-Index? Dann im Rescue prüfen,
    ob wirklich der gesuchte Datensatz existiert, sonst die Original-Exception weiterwerfen.
  - L2: Wird ein Feld beim Umwandeln/Kopieren still geerbt (IBAN vom geteilten Händler), kann eine Änderung an
    einem ganz anderen Feld (nur Website) an dessen Eindeutigkeit scheitern, die der Nutzer nie angefasst hat.
    Geerbte Werte mit Unique-Regel vorher gegen den Ziel-Mandanten prüfen und im Konfliktfall weglassen; Test
    „nur Website ändern, IBAN gehört schon einem anderen Händler“.
- 10.10. (PR 4005, behoben in 278a152): Ablauf-Lektion: CodeRabbit-„Nitpick comments“ stehen oft nur im
  Review-Body, ohne Inline-Thread. Sie sind Befunde wie Threads (umsetzen, kurzer PR-Kommentar, danach
  „@coderabbitai review“, weil CodeRabbit nach mehreren Commits pausiert). Test-Lektion: Ein Gast-/Rechte-Test
  muss dasselbe Format wie die Nachbartests nutzen (Turbo Stream statt HTML) und ein Setup, in dem der
  Nicht-Gast die Wirkung sieht; sonst ist er auch ohne die Prüfung grün. Je geänderter Zweig ein Test.

- 12.10.2026, upstream PR 4013 (Codex-Review, 4× P2), Fork-Branch feat/rule-order-stop-processing, Commit 36cf5e8:
  - L22/L10 (neue Prüffrage): Mehrere Aktionen auf einer ActiveRecord-Relation werten die WHERE-Bedingungen bei jeder Aktion neu aus. Ändert eine Aktion ein Feld, auf das die Bedingung filtert (Umbenennen), sieht die nächste Aktion andere Datensätze als die einmal geplückten IDs, mit denen Buchführung (Claims) arbeitet. Prüffrage: Arbeiten alle Schritte und die Buchführung auf derselben, einmal festgelegten ID-Menge?
  - L8: Code im `ensure` läuft außerhalb des `rescue`. Kann er selbst werfen (hier ungültiger action_type aus Import), bricht er die ganze Schleife ab. Prüffrage: Was in `ensure` steht, darf nicht werfen oder braucht eigenes Rescue; Test „kaputter Datensatz gefolgt von gesundem“.
  - L13: Kommentar und PR-Text versprachen „Einzelregel = wie im vollen Lauf“, der Code simulierte Änderungen der Regeln darüber aber nicht. Zusagen in Kommentaren/PR-Text auf das beschränken, was ein Test belegt.
  - L12: Handgebauter Icon-Button (Reorder-Griff) statt DS::Button variant: :icon.
  - Nachtrag 12.10. abends (Owner-Entscheidung zu P2-2, Commit 6e784ef): Statt die Zusage abzuschwächen, führt „Regel anwenden“ jetzt die aktiven Regeln darüber vorher aus. Lehre (L13/L19): Wenn ein Review „simulieren oder Vertrag abschwächen“ anbietet, die dritte Option prüfen (Vorgänger wirklich ausführen) und dem Owner vorlegen, bevor man abschwächt.

- 13.10.2026, upstream PR 3020 (eigenes /code-review vor dem Push, Split-API um Händler/Tags erweitert), Fork-Branch feat/split-transaction-rule-action, Commit dc711c0:
  - L2 (Wege-Tabelle): Neues Feld im Modell (Händler/Tags pro Split-Teil) erreichte Web-Dialog, Regel und Import, aber nicht den inzwischen in main gelandeten API-Weg. Weil PATCH alle Teile ersetzt, löschte eine API-Rundreise die neuen Felder still. Prüffrage nach jedem Merge von main: Ist ein neuer Weg (API-Endpunkt) dazugekommen, der die neuen Felder noch nicht kennt?
  - L1/L8: Strong Params verwerfen nicht-skalare IDs (Array/Hash) still; die API muss sie vorher mit 422 ablehnen, sonst wird der Datensatz ohne das Feld gespeichert.
  - L21: Merchant-Scope (available_merchants_for) stand in zwei Controllern; jetzt Entry::SplitReferences.for_user.
  - L13: Doku „nullable, Standard = Händler der Hauptbuchung“ verschwieg, dass null wie Weglassen wirkt; Doku präzisiert.
- 13.10.2026 Wochenauswertung (erster Lauf Review-Lern-Job; Liste befunde-woche-2026-10-13.md):
  Fork 06.–13.10.: 36 CodeRabbit-Befunde in 23 PRs (27 bekannt, 7 durchgerutscht, 2 neu). Bugfix-Rückblick
  13.04.–13.10. auf Upstream-main: 465 Code-Fixes per blame ihrem Verursacher zugeordnet, 146 genau geprüft
  (58 bekannt, 78 durchgerutscht, 10 neu). Neue Lektionen L26–L31 (oben). Upstream 06.–13.10.: 38 Befunde in 16 eigenen PRs (29 bekannt, 9 durchgerutscht), 15 PRs gemergt.
  Eigene Verursacher-PRs: 2968 (Fixes 3460, 3462), 3397 (3444), 3058 (3907), 3719 (4064).
  Geschärfte Prüffragen:
  - L16 (25 durchgerutscht, größte Lücke): (a) Snapshot-Abgleich: Was passiert mit Positionen/Konten, die der
    Provider nicht mehr liefert, und wird eine leere Antwort von einem Ausfall unterschieden (3234, 3484)?
    (b) Einheit je Feld festlegen (Gesamt vs. pro Stück, Kontrakt-Multiplikator, netto nach Gebühr) und
    Gegenprobe: Summe der importierten Trades = vom Anbieter gemeldeter Bestand/Saldo (1692, 3744, 4086, 4038).
    (c) Jedes stille return/next und jeder unbekannte Typ/Code bekommt DebugLogEntry mit Zählung oder einen
    Fallback (2212, 3653, 4105, 3090). (d) Auth, Fehlerformen und Felder gegen echte Doku/Sandbox und Payloads
    mehrerer Banken prüfen, nicht nur gegen eigene Mocks (1888, 2968, 3112). (e) Ein Schalter wirkt auf Abruf
    UND Neuverarbeitung gespeicherter Payloads (2835); Ausweichen auf einen schwächeren Endpunkt oder ein
    abgelehnter optionaler Parameter wird als Teilergebnis gemeldet, nicht still (3391, 1789). (f) Jeder
    Bulk-Weg (update_all bei Merge/Convert/Unlink) setzt user_modified (1981). (g) Namens-/unscharfe Zuordnung
    nur eindeutig und nie auf eine lebende, schon verknüpfte Entität (3116). (h) Erster Durchlauf ohne
    Credentials und Erst-Sync über Provider-Limits hinaus durchspielen (1613, 2998). (i) Mehrere Listings
    pro Symbol: das preisbare wählen; zeitabhängige Faktoren auch historisch (2413). (j) Neuer Schritt im
    Sync: steht ein früher `return unless …` davor, der für ihn nicht gilt (Fork 80)?
  - L6 (13): Mobilbreite 320 px mit langen Namen, Dialog-Dropdowns je Breakpoint, Icons shrink-0 (1693, 2148,
    2962, 3729); Browser zurück/vor mit Turbo-Cache (3886); Safari/WebKit (3365); Broadcast/Refresh darf offene
    Formulare anderer nicht zerstören (1964, 2105); Stimulus-Zustand im DOM statt Instanzvariable wegen Morph
    (2812); verschachtelte Formulare/button_to (3940); im Browser erzeugte Nested-Attribute-Keys rein numerisch,
    Systemtest durch den echten Submit (3444, eigener PR 3397); fetch beim Seitenwechsel mit keepalive (Fork 93);
    eingeschränkte Auswahlliste zeigt gespeicherten Altwert weiter (Fork 66).
  - L1 (14): Options-Hash-Keys Symbol/String normalisieren (3916); nichts aus gerundeten Größen zurückrechnen
    (4111); Duplikat fachlich definieren, nicht über size > 1 (2569); Formular-Default = Modell-Ableitung
    (3070); Preflight-Pflichtfelder = NOT-NULL-Spalten (2775); mehrere „NULL = alles“-Einträge dürfen nicht
    über 100 % summieren, bei jeder Zustandsänderung prüfen (3160); Präfixe wie „Apple Pay:“ vor dem
    Händler-Match abschneiden (3460, eigener PR 2968); Monatsgrenzen mit travel_to (2880); Current.family
    kann in Layout/Fehlerseiten nil sein (2006); Parser-Test je Formatfamilie (2500); Fallback-Werte auch im
    JS-Konsumenten (4032); beim Kopieren/Splitten neue Felder mitnehmen (Fork 74).
  - L12 (5): Jeder Zustand in Hell und Dunkel angesehen, Kontrast AA; jede Utility/jedes Token existiert
    wirklich; bei DS-Änderung alle Aufrufer per grep prüfen (1464, 1929, 2139, 2287, 3521).
  - L10 (4): Invariante start + Flows = end in jedem Sonderfall-Zweig (2031); Zeitraumvergleiche mit gleich
    vielen verstrichenen Tagen (3457); Chart, Trend und Text mit derselben Rundung (3091); API-Scope = Web-Scope (1723).
  - L2 (4): Bulk-Aktionen über alle Entryable-Typen (1877); jeder Weg, der eine Familie anlegt, macht den
    Ersteller zum Admin (3024); Normalisierung auch auf update_columns-/validate:false-Wegen (2299);
    neue Matcher für alle Serientypen (3932).
  - L3 (3): Neue Betragsfelder im Privacy-Modus (3801); Backfill-Roundtrip je Spaltentyp inkl. json/leer
    (2615); ohne konfigurierte Verschlüsselung Klartext verweigern statt still speichern (3415).
  - L4: Uniqueness-Validierung wirft RecordInvalid (:taken) vor dem INSERT, beide abfangen (Fork 33);
    Elternobjekt kann zwischen Laden und Schreiben gelöscht werden, InvalidForeignKey sauber behandeln (2896).
  - L5: db/schema.rb-Version = höchste Migration im Branch, nach jedem Merge neu dumpen (Fork 100).
  - L7: Ende-zu-Ende-Test des ganzen Flows, nicht nur Einzelteile (2884); Generatoren einmal real ausführen (3047).
  - L8: Kann ein Programmierfehler (NameError) im rescue verschwinden, während der Sync Erfolg meldet (2702)?
    Ein fehlender Einzelwert bricht nicht das ganze Konto ab (3493); kein wiederkehrendes Log-Rauschen (2776).
  - L9: Nur IDs/Primitive cachen, keine ActiveRecord-Objekte (3907, eigener PR 3058).
  - L11: Lokalisierte Zahlen/Prozente in festen Spaltenbreiten mit mehreren Locales prüfen (2275).
  - L13: Kurz vor dem Merge auf aktuellen main bringen und volle Suite laufen lassen (3584).
  - L14: Provider-Calls nur für noch gebrauchte Datensätze (3888).
  - L18: OpenAI-kompatible Endpunkte ohne /models (3184); unbegrenzte ID-Listen in URLs sprengen Proxy-Limits (3018).
- 13.10.2026, upstream PR 3020 (CodeRabbit-Review 5499220665, 2 Befunde, behoben in 3a37fe8):
  - L2/L22: Eine gemeinsame Sperr-Methode (Entry#split_once!) wurde für Regel und API eingeführt, aber der dritte Weg (manueller Split-Dialog) blieb ohne Sperre. Prüffrage: Wenn eine Absicherung „für alle Wege“ zentralisiert wird, die Wege-Tabelle durchgehen und jeden Aufrufer der alten, ungesperrten Methode umstellen.
  - L22 (Ursache): Re-Check unter der Sperre prüfte nur Eigenschaften der gesperrten Zeile (entries), nicht die der zugehörigen Zeile (transactions: pending, Transfer), die ein Sync parallel ändern kann. Prüffrage: Liest die Bedingung unter dem Lock Spalten aus einer Tabelle, die nicht gesperrt ist?
  - Upstream (eigene PRs, 06.–13.10.), zusätzlich geschärft:
    - L4: Unter dem Lock ALLE Vorbedingungen neu prüfen, nicht nur einen Teil (3020: pending/Transfer fehlten);
      Zustandsübergänge idempotent, Test „Aktion zweimal aufrufen ändert beim zweiten Mal nichts“ (3034 confirm!).
    - L2: Für eingeschränkte Rollen jedes erlaubte Feld auf Seiteneffekte prüfen (user_modified sperrt Syncs, 4000).
    - L8: Rechtefehler je Format antworten: HTML Redirect, Turbo Stream/JSON 403 (4005).
    - L10: Auswahl und Ausführung auf derselben Treffermenge, nicht zweimal abfragen (4013, Codex-P2 nach Merge).
    - L11: Pluralformen je Locale vollständig (pl/cs/ru: one/few/many/other), Test mit 2, 5 und 12 (3034).
    - L6: Formularzeilen in der Standard-Dialogbreite mit langen Namen prüfen; lieber zwei Zeilen als drei
      schmale Spalten (3020, gariasf).
    - L19: Neue Features vorher im Discord-Kanal für aktive Beitragende abstimmen (Maintainer, 4013).
    - L20: Nutzer-sichtbare Verhaltensänderungen bekommen einen Release-Notes-Satz in der PR-Beschreibung (4064).
- 13.10.2026, eigenes Lektionen-Review der IBAN-Kette (upstream PRs 3510, 3511, 3512, 3515, 3516, 3518; alle behoben, Details pr-drafts/iban-3511/review-2026-10-13.md):
  - L3/L18: `encrypts` auf eine bestehende Klartext-Spalte wirft beim Lesen alter Zeilen, sobald Schlüssel gesetzt sind (3510, EnableBankingAccount#iban). Prüffrage: Hat die Spalte auf main schon Daten? Dann `support_unencrypted_data: true` pro Spalte plus Backfill-Eintrag und Test mit Klartext-Altzeile.
  - L3: Neue sensible Parameter in filter_parameter_logging (3510); neue verschlüsselte Spalten in security_backfill.rake (3511).
  - L2/L3 (neu geschärft): Ein Sync darf nie familienübergreifende Objekte (ProviderMerchant) mit Daten einer Familie anreichern; eine andere Familie erbt sie sonst beim Umwandeln (3515).
  - L22: Ist ein Bezeichner wirklich eindeutig? Ein Gemeinschaftskonto hat mehrere Zahler mit derselben IBAN; exakter Namensabgleich zuerst, IBAN nur familienweit als Rückfall (3515).
  - L1: Eine spätere Lieferung, die nur ein Teilfeld trägt, darf das andere nicht löschen (3511, IBAN vs. Kontonummer); neue Felder auch beim manuellen Zusammenführen und bei Split-Kindern mitnehmen (3511).
  - L1/L8: Import bricht nicht wegen einer einzelnen kollidierenden Eindeutigkeit ab; Wert verwerfen und als übersprungen zählen (3510).
  - L29: Aufräumlogik nur in einer überschriebenen destroy!-Methode greift nicht bei `dependent: :destroy`; in einen Callback legen und jeden Löschweg testen (3518).
  - L2: Seit 3762 bleibt die Art ausstehender Überweisungen „standard“; `transfer?` allein sagt nicht mehr, ob eine Buchung schon verknüpft ist (Regel „als Überweisung markieren“, Vorschläge; 3518).
  - L3/L2: Automatisch erzeugte Texte dürfen keine Namen von Konten enthalten, die nicht alle Leser des Zielkontos sehen dürfen (3518).
  - L13 (Struktur): Gestapelte PRs, deren Basis-Branch eingefroren ist, bekommen spätere Korrekturen des Basis-PRs nicht; vor jedem Review per merge-tree prüfen, ob ein Folge-PR eine Korrektur still rückgängig macht (3511).
  - L11: Neue Texte in jede Locale, die den Nachbarschlüssel hat (in allen sechs PRs fehlend).
  - L2: Sammel-Update (Bulk) muss Kategorie-, Händler- und Tag-IDs wie die Einzel-Pfade über die Familie auflösen (Fork #37, 13.10.).
  - L1/L8: Nicht lesbare Beträge nicht stillschweigend als 0 werten, sondern enthalten (nil); sonst bestätigt ein Abgleich einen falschen Kandidaten (Fork #44, 13.10.).
  - L1: Ganzzahl-Parsing aus Formularen mit Basis 10 (`Integer(s, 10, exception: false)`), sonst wird „010“ als Oktal gelesen (Fork #59, 13.10.).
  - L7: Neu angelegte abgeleitete Datensätze in anderer Währung müssen alte Zeilen ablösen, sonst zwei Werte pro Datum (Fork #80, 13.10.).
  - L31: Beim Einfügen von Methoden zwischen Doc-Kommentar und `def` verrutscht die Doku (Fork #41, 13.10.).
  - L7: Test-Helfer, die `fetch` umwickeln, dürfen den Body-Typ nicht annehmen (FormData, Blob) (Fork #92, 13.10.).
- 13.10.2026, Fork #102 (Kurs in Fremdwährung umrechnen), Befunde aus /code-review, vor dem PR behoben:
  - L1/L22 (geschärft): `Money#-`/`Money#+` prüfen die Währung nicht, sie nehmen den Betrag des rechten Operanden ungeprüft. Prüffrage: Stammen bei jeder Rechnung mit zwei Money-Werten (Trend, Differenz, Summe) beide aus derselben Währung? Kurse (`Security#current_price`) sind in Börsenwährung, Trades und Holdings nicht unbedingt.
  - L10/L31: Einen Kurs zum Datum des Kurses umrechnen, nicht zu heute. Sonst passt der angezeigte Kurs nicht zu Wert und Kosten, die PortfolioCache zum Kursdatum umrechnet.
  - L8: Kann ein Wert nicht umgerechnet werden, nicht still die Information verlieren: den Originalwert unter seiner Währung zeigen, ihn aber aus Vergleichen und Prüfungen in anderer Währung heraushalten (Konvertieren-Auswahl).
  - L6: Ein neues Partial für mehrere Aufrufer muss nil selbst abfangen und darf sich nicht auf die Prüfung jedes Aufrufers verlassen.
- 13.10. Fork #104 (Lektionen-Prüfung vor Push, Commit d9e6d273d, Thread „Suchfeld am Handy im Dunkelmodus“):
  - L12 (bekannte Art, beim Bauen durchgerutscht): Der Fix für das helle Combobox-Fenster am Handy deckte nur den
    Leerzustand ab; der markierte Treffer blieb im Dunkelmodus hellgrau mit weißer Schrift (Gem-Variable
    --hw-active-bg-color), dazu eine weiße Linie (--hw-option-bg-color). Prüffrage geschärft: Bei Farb-/Theme-Fixes
    an Fremd-Bausteinen (Gems, JS-Libs) alle Zustände mit echten Daten ansehen (leer, mit Treffern, markiert,
    Hover, Fehler) und alle festen Farbvariablen des Bausteins per grep auflisten, nicht nur die sichtbar kaputte.
- 13.10. Fork #105 (Verkauf nur aus eigenen Beständen), Befunde aus /code-review, vor dem PR behoben:
  - L2: Eine neue Prüfung (Verkaufslimit) muss an jedem Schreibweg hängen; die Sammelbearbeitung (Datum verschieben) war zuerst vergessen. Prüffrage: grep nach allen `update`/`save`-Stellen des Modells, auch Bulk-Wege.
  - L28: Eine Regel für „Sell“ lässt sich über andere Labels (Transfer, Sweep Out) umgehen. Am Vorzeichen bzw. der Wirkung prüfen, nicht am Label.
  - L4: Prüfen-dann-Speichern unter Sperre (Konto-Zeile), sonst zählen zwei gleichzeitige Verkäufe dieselben Stücke.
  - L14: Bestandsrechnung pro Tag nicht neu starten; einmal rechnen (auf das eine Wertpapier begrenzt) und memoisieren.
  - L6: Nach 422 müssen alle Formularwerte (Datum, Auswahl, Menge, Preis, Gebühr) im neu gerenderten Formular stehen.
- 14.10. upstream PR 4185 / Fork #105 (Verkauf nur aus eigenen Beständen), Befunde nach dem PR:
  - L1 (CodeRabbit): Termingeschäfte (Trades mit Datum nach heute) und ein angekündigter Split in der Zukunft: Mengen in unterschiedlichen Einheiten addiert. Bei einem Reverse-Split ging ein Verkauf durch, der später ins Minus führt. Prüffrage: Werden Mengen über einen Split-Stichtag hinweg addiert, jede auf die Einheit eines gemeinsamen Stichtags umrechnen, auch für Splits nach heute.
  - L13 (Nachtreview): nb.yml hatte auf main CRLF, die Bearbeitung schrieb LF, dadurch Diff über die ganze Datei. Prüffrage vor dem Push: `git diff --stat origin/main` je Locale-Datei mit der Zahl neuer Schlüssel vergleichen.
- 13.10. upstream PR 4184 (Einstandspreis-Dialog, Fork #103, Fix-Commit 1dc6438), Befunde von CodeRabbit und Codex:
  - L1 (bekannte Art, durchgerutscht; CodeRabbit + Codex P1): Beim Umstieg von handgebautem Feld auf `money_field`
    ging die feste 2-Stellen-Formatierung (`%.2f`) verloren. `money_field` rundet ohne `precision:` auf die
    Nachkommastellen der Währung, bei JPY also 0. Folge: 2 × 12,20 zeigte 24, und „Speichern“ ohne Änderung schrieb
    12,00 je Stück zurück, also eine stille Datenänderung. Beim Bauen war mir die JPY-Rundung aufgefallen, ich hielt
    sie aber für harmlos, weil ich nur an die Anzeige dachte, nicht an den Rückweg beim Speichern. Prüffrage geschärft:
    Wird ein Eingabefeld auf einen gemeinsamen Baustein umgestellt, die Formatierung des vorbelegten Werts (Präzision,
    Rundung, Locale) mit dem alten Feld vergleichen, mit einer Null-Nachkomma-Währung (JPY) testen und fragen:
    „Speichert unverändertes Absenden denselben Wert?“
  - L6 (bekannte Art; Codex P2): `aria-hidden` auf „×“ und „=“ versteckt Zeichen, die hier Bedeutung tragen (Formel
    zwischen den Feldern). Screenreader lasen nur „Pro Anteil, 10 Anteile, Gesamt“. Prüffrage: `aria-hidden` nur für
    rein dekorative Zeichen; Operatoren, Einheiten und Vorzeichen bleiben lesbar.
- 13.10.2026, Fork #106 (Money-Währungsschutz), Befunde aus /code-review und CodeRabbit, behoben:
  - L7: Ein Test, der „kein Fehler“ prüft, ist wertlos, wenn der Code darunter breit `rescue => e` macht (Insight-Registry, Account-Syncer). Dann im Melde-Modus prüfen (`capture_error_reports`), nicht auf Exceptions warten.
  - L7: Kontrolltest („der Test sieht den Fehler wirklich“) nicht an eine Stelle hängen, die gerade woanders repariert wird; sonst wird er nach dem Fix rot. Den Fehler direkt auslösen.
  - L7: Seiten-Smoke-Tests nicht 302 als Erfolg werten; eine Umleitung rendert die geprüfte Logik nie.
  - L22: Bei Prüfungen in Hot Paths (Operatoren, Sortierung) Meldungen je Aufrufstelle entdoppeln, sonst flutet ein Sync das Log.
- 13.10. (Upstream-Vorbereitung AI-Compose, Fork #107, Nachfolger von Fork #22): L18 (bekannte Art, durchgerutscht):
  Der feste WEBUI_SECRET_KEY wurde durch einen generierten ersetzt, ohne Upgrade-Hinweis. Folge für Bestandsinstallationen:
  Open-WebUI-Anmeldungen enden, mit dem alten Schlüssel verschlüsselte Daten (OAuth-Sitzungen/-Verbindungen) sind unlesbar.
  Behoben per Hinweis in docker.md und Compose-Kommentar. Prüffrage geschärft: Wird ein Schlüssel eines Drittdienstes
  (nicht nur SECRET_KEY_BASE) geändert, in dessen Quelle nachsehen, was er alles ableitet bzw. verschlüsselt.
- 13.10. (Upstream-Vorbereitung Versuchslimit Passwortänderung, Nachfolger von Fork #84): L3 (bekannte Art, durchgerutscht):
  Die Drossel war je Session-Cookie geschlüsselt; mehrere Sitzungen desselben Nutzers hatten je eigenes Budget. Jetzt
  je Nutzer (Session-ID → user_id per `Session.where(id:).pick(:user_id)`, nur für PATCH/PUT /password). Prüffrage
  geschärft: gilt auch für Rack::Attack-Drosseln hinter Login, nicht nur für Rails `rate_limit`; Test mit zwei
  `open_session` desselben Nutzers, die zusammen das Limit reißen.

- 13.10. (Fork PR 109, Upstream-Kopie „Gemeinsame Insights ohne private Konten“, Pre-PR-Review):
  - L2/L22: Wird ein familienweiter Generator auf geteilte Konten eingeschränkt, kann die Menge leer sein. Ein
    Budget-Insight meldete dann „im Plan, 0 ausgegeben“, obwohl die Mitglieder privat ausgeben. Prüffrage: Was
    sagt jedes Insight, wenn der Rechte-Scope leer ist oder nur einen Teil zählt? Positive Meldungen („im Plan“)
    bei leerem Scope unterdrücken, je ein Test.
- 13.10. Fork 111 (Index entries/exchange_rates, vor dem PR behoben): L5 geschärft: Wird ein Index durch einen
  neuen ersetzt (add + remove in getrennten Migrationen), den alten nur droppen, wenn der neue per
  `indisvalid` gültig ist; sonst abbrechen. Gültigkeit über `to_regclass(name)` prüfen statt `pg_class.relname`
  (sonst zählt ein gleichnamiger Index in einem anderen Schema). Neu datierte Migrationen: up mit
  valid_index_exists?-Guard, damit Instanzen mit den alten Zeitstempeln nicht scheitern.
- 13.10. (Upstream-Neuaufbau Fork 88 → Fork 112, Pre-PR-/code-review): L2 durchgerutscht: Wege-Tabelle nannte den
  Einstellungs-Weg (PasswordsController) nur mit Modelltest, kein Controller-Test; ergänzt. L7 bestätigt: ein
  Negativtest „falsches aktuelles Passwort“ auf main wäre rot, weil `has_secure_password validations: false` die
  password_challenge-Prüfung abschaltet (behoben im Passwortregel-PR); solche Tests erst nach dessen Merge aufnehmen.
- 13.10.2026 (L7, Fork 113, IDs im Buchungsformular, Review vor Upstream): Rechte-Fix testete nur den Owner-Weg. Ergänzt: Test für das Annotieren-Recht (read_write, eigener slice-Zweig in permitted_entry_params) und Positivtest, dass ein Anbieter-Händler aus dem Picker weiter speicherbar ist. Prüffrage geschärft: Bei Rechte-Fixes je Rollenzweig (owner/full_control/read_write) einen Test und einen Positivtest für den erlaubten Sonderfall.
- 13.10. (Fork 114, Upstream-Fassung von Fork 45, Commit auf claude/project-thread-nhlazm):
  - L13/L20 (bekannte Art): Ein zwei Wochen alter Fork-PR war auf dem neuen main rot, weil upstream PR 4046
    inzwischen 29 Tests ergänzt hatte, die genau das alte Verhalten (Toast direkt beim Sync-Ende) festschreiben.
    Prüffrage geschärft: Vor dem Upstream-Bringen alter Fork-PRs immer die volle Suite auf aktuellem main laufen
    lassen, nicht nur die eigenen Tests; Tests anderer PRs anpassen statt abschwächen (hier: Job im Capture ausführen).
  - L4/L9 (neue Prüffrage): Debounce per Cache-Zeitstempel: Lebt der Cache-Eintrag länger als die längste
    Job-/Recheck-Kette? Sonst hält sich ein verspäteter älterer Lauf für den neuesten (Code-Review-Befund, behoben).
- 13.10. Upstream-Fassung von Fork #91 (Fork #115, Thread „OAuth-Client-Namen und https-Redirects“, 2 Befunde aus Lektionen-Review und /code-review behoben):
  - L1 (bekannte Art, wieder durchgerutscht): Nach dem U+034F-Nachtrag wurde nur dieses eine Zeichen ergänzt; Variation Selectors
    (U+FE0F), Hangul-Füller (U+3164) und nicht komponierbare Kombinationszeichen (U+0332) umgingen die Namenssperre weiter.
    Prüffrage geschärft: Bei Namens-/Blocklisten nach NFKC immer `[\p{Cf}\p{Mn}\p{Me}\p{Default_Ignorable_Code_Point}]` entfernen,
    nicht einzelne Codepunkte nachtragen; Test mit je einem Zeichen pro Klasse.
  - L21: Loopback-Hostliste stand doppelt (Initializer und Controller); auf eine Konstante zusammengeführt.
- 13.10. Fork 116 (Passwortregeln upstream, Commit 6b9da9074, Pre-PR-/code-review): L7/L11 durchgerutscht. Der Test
  „sign-up names each broken password rule in the user's language“ rief nur generate_message unter de auf und prüfte
  dann die englische Seite; ohne de-Übersetzung blieb er grün. Prüffrage geschärft: Ein Sprach-Test rendert die echte
  Seite in der Sprache (Accept-Language oder locale-Param) und prüft den übersetzten Text per assert_select; einmal ohne
  die Übersetzung laufen lassen, er muss rot sein.
- 13.10. Upstream-Fassung von Fork #19 (Fork #117, Thread „SimpleFIN-SSRF-Schutz“, 7 Befunde aus /code-review behoben):
  - L16 (neue Prüffrage): Einmal-Token (Claim, OAuth-Code): Läuft nach dem verbrauchenden Request noch eine Prüfung,
    die vorübergehend scheitern kann (DNS, Netz)? Dann geht der Token verloren. Nach dem Verbrauch nur lokale Prüfungen,
    die volle Prüfung vor dem nächsten Request.
  - L8 (bekannte Art): Eine neue Vorprüfung außerhalb von with_retries machte DNS-Fehler nicht mehr wiederholbar, und der
    neue Fehlertyp :invalid_url wurde im Importer nicht behandelt (kein requires_update, kein DebugLogEntry).
    Prüffrage geschärft: Jeder neue error_type braucht einen Abnehmer bei allen Aufrufern; Vorprüfungen gehören in den Retry-Block.
  - L3/L22 (bekannte Art): SSRF-Guard prüfte DNS getrennt vom Verbindungsaufbau (DNS-Rebinding) und ließ IPv6-Formen mit
    eingebetteter IPv4 (NAT64, 6to4, IPv4-kompatibel), Multicast und reservierte Bereiche durch. Prüffrage geschärft:
    Verbindung auf die geprüfte Adresse pinnen (Net::HTTP#ipaddr), eingebettete IPv4 auspacken.
  - L7: Ablehnungstests prüften nur „irgendein Fehler“; jetzt immer error_type prüfen.
- 13.10. Upstream-Kopie Fork #17 (Familienprüfung Export-/Import-/Dokument-Dateien, Fork #118), Befunde aus /code-review vor dem PR behoben (Commits 1ce21a057, a5e18bdb5):
  - L30 (bekannte Art): PROTECTED_RECORD_TYPES in active_storage_authorization.rb ist eine handgepflegte Liste; jetzt Reflection-Test
    über alle App-Modelle mit Anhängen (nur Logos von *Item, Account#logo, User#profile_image, ArchivedExport öffentlich).
    Falle: ActiveRecord::Base.descendants enthält Framework-Modelle (ActionText::RichText, ActionMailbox::InboundEmail); per
    const_source_location auf app/ begrenzen.
  - L7: Positivtest nur mit Kontoinhaber prüfte den Zweig „geteiltes Konto“ nicht; Test mit Mitglied auf geteiltem Konto ergänzt.
  - Offen (nicht in diesem PR): Transaktions-Anhänge nur nach Familie statt Kontofreigabe; getrackte Varianten/Vorschauen auf dem
    Disk-Pfad; ArchivedExport; API-Export-Download braucht Browser-Sitzung (L2).
- 13.10. (Fork 119, Sammeländerung nach Freigaberechten, Pre-PR-Review vor dem Upstream-PR behoben):
  - L2 (bekannte Art, durchgerutscht): Annotate-Felder im Web-Bulk standen als Sperrliste (`except(:date, :name)`);
    jetzt Erlaubt-Liste `slice(:notes, :category_id, :merchant_id, :tag_ids)` wie im Einzel-Formular.
  - L10 (neue Prüffrage): Wer den Scope einer Seite einschränkt (Kategorisier-Assistent: annotatable statt
    accessible), prüft auch Zähler und Menüpunkte, die auf diese Seite führen. Sonst zeigt „Kategorisieren (3)“
    auf eine Seite, die sofort „alles erledigt“ meldet. Cache-Key-Version dabei erhöhen (L9).
  - L4: Wird ein Sammel-Update in mehrere `bulk_update!`-Aufrufe geteilt (je Rechte-Stufe), gemeinsam in eine
    Transaktion legen, sonst bleibt bei einem Fehler die Hälfte geändert.
  - L7: Tests für gemischte Auswahl (full_control + read_write + nicht geteilt in einem Request).
- 14.10. (Datei-Zugriff Restlücken, Nachfolger von Fork #118; Befunde aus /code-review vor dem PR behoben):
  - L2 (bekannte Art): Getrackte Varianten (ActiveStorage::VariantRecord) und Vorschaubilder (Blob#preview_image) sind eigene
    Blobs mit eigenem record_type; eine Typ-Allowlist sieht sie nicht. Prüffrage ergänzt: Wird ein abgeleiteter Blob über die
    Anhänge seines Quell-Blobs geprüft (Blob-, Darstellungs- und Disk-Route)?
  - L7: Ablehnungstest für Varianten nur mit Fremdfamilie; ergänzt um Positivtest (Inhaber) und Mitglied ohne Kontofreigabe,
    sonst bliebe ein „immer ablehnen“-Guard grün.
  - L8: Datei direkt aus dem Controller senden (send_data + download) braucht ein rescue für ActiveStorage::FileNotFoundError.
- 14.10. (Fork #80 Edelmetalle, Claude-Review auf 541775b):
  - L2 (bekannte Art): Neue Member-Actions (edit_bullion, remap_bullion) bekamen set_holding, aber nicht die
    Schreibrecht-Prüfung; die Schwester-Action remap_security hatte sie. Prüffrage: Steht jede neue Action, die
    set_<model> bekommt, auch in der Permission-before_action, so wie ihre Schwester-Action?
- 14.10. upstream PR 4189 (Codex P2, CodeRabbit Minor, behoben in 168d9a5): L5 durchgerutscht in der down-Richtung:
  `add_index ... if_not_exists: true, algorithm: :concurrently` im down überspringt einen INVALID-Index.
  Prüffrage geschärft: Der valid_index-Guard (gültig behalten, ungültig droppen und neu bauen) gilt für JEDEN
  concurrent add, auch im down eines remove-Migrationsschritts.
- 14.10. upstream PR 4183 (Maintainer-Review r4266365259, Commit 0008ee5e2, Thread „Suchfeld am Handy im Dunkelmodus“):
  - L7 (bekannte Art, durchgerutscht): Der Farbtest deckte nur das Handy-Fenster ab, nicht die Desktop-Liste, die
    dieselbe Gem-Variable liest. Beim Nachtragen zeigte sich: Der Handy-Test maß zufällig den Hover-Zustand (Mauszeiger
    lag nach dem Klick über dem ersten Treffer), nicht die Auswahl. Prüffrage geschärft: Prüft ein Systemtest
    Zustandsfarben (Hover, Fokus, Auswahl), wird der Zustand explizit hergestellt (hover, focus) und jede Ansicht
    getestet, die dieselbe Regel nutzt (Desktop und Handy); vor dem Test per Selektor klären, welche CSS-Regel den Wert
    wirklich setzt. L13: PR-Text sagte „highlighted“, gemeint war „hovered“; nach dem Befund korrigiert.
- 14.10. upstream PR 4184, Maintainer-Review (jjmata), Fix c5f3b52:
  - L1 (bekannte Art: nil vs. 0): Der Editor behandelte einen gespeicherten Einstandspreis von 0 (z. B. geschenkte
    Anteile) wie „nicht gesetzt“ (`positive?`-Prüfung) und zeigte leere 0.00-Platzhalter. Die Prüfung stammte aus dem
    alten Code und ist beim Umbau unbesehen mitgewandert. Prüffrage geschärft: Beim Vorbelegen eines Felds nil
    (fehlt) und 0 (echter Wert) getrennt behandeln; `present?`/`positive?`/`zero?`-Prüfungen aus übernommenem Code
    gezielt mit dem Wert 0 testen.
- 14.10. Upstream 4194 (SimpleFIN-SSRF, Review Codex + Maintainer, 6 Befunde in 89443f66e behoben):
  - L2 (bekannte Art): Die neue Prüfung lief beim Neu-Verbinden erst im Job; der Controller meldete „aktualisiert“.
    Prüffrage geschärft: Wird eine Prüfung in einen Job verlegt, braucht jeder synchrone Einstieg (create, update) dieselbe Vorabprüfung.
  - L3 (bekannte Art): SSRF-Liste ohne Alibaba-Metadaten (100.100.100.200), Pinning über Proxy nur bei https (CONNECT),
    gepinnt nur auf die erste Adresse (kein Fallback). Prüffrage: Metadaten-Adressen aller großen Clouds, Proxy-Weg je Schema, Fallback.
  - L8: Verworfene Jobs (discard_on) ohne DebugLogEntry.
- Upstream 4181 (Review jjmata, 14.10.):
  - L7/N+1: Eine Liste, die je Eintrag umrechnet (Konvertieren-Auswahl), fragte den Wechselkurs je Wertpapier ab; bei fehlendem Kurs ein Provider-Aufruf pro Zeile. Gemeinsamer `rates`-Hash je Liste, Test erwartet genau einen Abruf.
  - Neu beachten: Auswahl- und Anzeige-Logik (welcher Preis, welche Klammer, welche data-Attribute) gehört in Helper oder Model, nicht in ERB-Partials oder `<% %>`-Blöcke.
- 14.10. (upstream PR 4188, Commit 1765d963e, 5 Befunde von Codex, CodeRabbit und Maintainer behoben):
  - L4 (bekannte Art, durchgerutscht): Debounce über Zeitstempel-Vergleich (`latest > scheduled_at`) lässt
    zwei Läufe durch, wenn Zeitstempel gleich sind oder Cache-Schreibvorgänge in falscher Reihenfolge ankommen.
    Prüffrage geschärft: Debounce-Marker immer als eindeutiges Token (UUID) mit Gleichheitsprüfung, nie Zeitstempel.
  - L4/L9: TTL des Markers muss Queue-Rückstau und Retries überdauern (hier 1 Tag), sonst laufen späte Jobs alle.
  - L21: Zweite Kopie eines vorhandenen Musters (IdentifyRecurringTransactionsJob) → gemeinsames Concern
    (app/jobs/concerns/family_debounce.rb) statt Kopie; der Fix greift dann an beiden Stellen.
  - L8: rescue loggt Backtrace wie der Nachbar-rescue (Maintainer-Hinweis).
- 14.10. upstream PR 4193 (OAuth-Client-Namen, 2 Review-Befunde behoben in 86e25a5):
  - L1 (bekannte Art, Codex): Bidi-Steuerzeichen (U+202E u. a.) wurden als \p{Cf} still entfernt; „‮elibom erus“ wurde als
    „elibom erus“ gespeichert, aber als „sure mobile“ angezeigt. Prüffrage geschärft: Zeichen, die die ANZEIGE umordnen
    (\p{Bidi_Control}), bei Namens-/Markenprüfungen ablehnen statt entfernen; nur unsichtbare Füllzeichen entfernen.
  - L1 (CodeRabbit): Doppelgänger-Map vergaß kyrillisch г (≈ r). Prüffrage: Map für JEDEN Buchstaben des geschützten Worts prüfen.
- 14.10. Fork 92 (Dashboard auf sortable-list, eigenes /code-review, Fix f11eb99):
  - L6 (bekannte Art: Touch): Beim Umzug auf einen gemeinsamen Controller übernahm das Dashboard das
    touchcancel-Abbrechen, aber nicht die Klasse `[-webkit-touch-callout:none]`, die die Reports-Abschnitte dafür
    tragen; iOS-Linkvorschauen hätten das Halten abgebrochen. Prüffrage geschärft: Wird eine Ansicht auf einen
    gemeinsamen Controller umgestellt, alle Markup-Voraussetzungen der bisherigen Nutzer (Klassen, data-action-Bindungen) mit übernehmen.
  - L7: Test-Helper rief `getControllerForElementAndIdentifier(document.querySelector(...))` ohne Null-Prüfung; fehlt
    das Element noch, wirft das JS statt zu warten. Im synchronize-Block immer erst auf das Element prüfen.
  - L6 (CodeRabbit, Fix dfcd798): Im Raster-Modus („nearest“) landete eine gezogene Karte immer VOR der nächsten
    Karte; hinter die letzte Karte ließ sie sich nie ziehen (Fehler schon im alten Dashboard-Controller, beim Umzug
    unbesehen übernommen). Prüffrage: Bei Drag-and-drop jede Zielposition durchspielen, auch „ganz ans Ende“, und
    bei übernommener Logik nicht nur Gleichheit mit dem alten Verhalten prüfen.
- 14.10. upstream PR 4193 Runde 2 (Maintainer, 2 Befunde behoben in 32c6b3c):
  - L1 (bekannte Art, dritte Runde): Wortsperre über scan(/[[:alnum:]]+/) ließ „S u r e“, „S.u.r.e“, „S-u-r-e“ durch, weil Trennzeichen
    das Wort zerlegen. Prüffrage geschärft: Bei Namens-/Markensperren immer auch Trennzeichen INNERHALB des Worts testen
    (Leerzeichen, Punkt, Bindestrich) und benachbarte Tokens zusammensetzen, solange sie ein Präfix des gesperrten Worts bilden.
  - L1: Doppelgänger-Map vergaß kyrillisch у; Map nicht nur pro Buchstabe, sondern je Buchstabe ALLE gängigen Doppelgänger prüfen.
- 14.10. (upstream PR 4192, Maintainer-Review jjmata, behoben in 0df07b4):
  - L21 (neue Prüffrage): Gibt es die Erlaubt-Liste eines Rechts schon an anderer Stelle (Einzel-Formular)? Dann
    eine gemeinsame Konstante (hier AccountShare::ANNOTATE_ENTRY_ATTRIBUTES / ANNOTATE_TRANSACTION_ATTRIBUTES)
    statt einer zweiten Liste, sonst laufen Einzel- und Sammelweg auseinander.
  - L14: Rechte-Aufteilung einer Auswahl in einer Abfrage (ID plus Schreib-Flag per pluck) statt zwei SELECTs.
  - L2: Methoden ohne eigene Rechteprüfung (Entry.bulk_update!) dokumentieren, was der Aufrufer vorher eingrenzen muss.
- 14.10. upstream PR 4204 „Passkey nur mit MFA-Code“ (Codex P2 behoben, Commit edbc926, Thread „MFA-Code vor Passkey“):
  - L23 geschärft (bekannte Art, durchgerutscht): „Erst beim Speichern verbrauchen“ reicht nicht, wenn die
    Browser-Zeremonie selbst eine Wirkung hat. navigator.credentials.create() legt mit residentKey: preferred
    einen discoverable Passkey auf dem Gerät an, auch wenn der Server ihn danach wegen falschem Code verwirft
    (belegt Speicherplätze auf Hardware-Keys). Prüffrage: „Hat der Schritt VOR der Prüfung eine Wirkung außerhalb
    des Servers (Gerät, Drittanbieter, E-Mail)? Dann vorher prüfen, ohne zu verbrauchen, und erst beim Speichern
    verbrauchen.“ Muster: User#otp_code_status (Antwort wie verify_otp, verbraucht nichts) in options.
  - L3 (Ratenlimit, CodeRabbit auf 4204, Commit 9968456): Prüft ein zweiter Schritt denselben Code, braucht jeder Schritt
    ein eigenes Limit (rate_limit name:). Ein gemeinsamer Zähler mit doppeltem Wert erlaubt über einen Schritt allein
    doppelt so viele Rateversuche. Prüffrage: „Kann man über jeden Einstieg allein öfter raten als das genannte Limit?“
- 14.10.2026 (upstream PR 4187, jjmata-Review, IDs im Buchungsformular): drei Befunde behoben. L21: Familienprüfung stand als Inline-Code in zwei Controllern, jetzt Concern Family::TransactionReferences (Prüffrage geschärft: Rechte-/Mandanten-Lookups nie inline im Controller, sondern als Model-Methode, die API/Bulk wiederverwenden). L8: eager Param-Prüfung machte aus dem 422-Re-Render (Anlegen ohne Konto) einen 404; Prüffrage: Läuft die neue Prüfung auch in Zweigen, die nur das Formular neu zeigen? L14: teurer Lookup bei jedem Auto-Submit auch für unveränderte Werte; Prüffrage: Auto-Submit-Formulare senden alle Felder, unveränderte Werte nicht neu prüfen.
- 14.10. (upstream PR 4205, CodeRabbit/Codex, in c572be9 behoben):
  - L14 (bekannte Art, durchgerutscht): Datei-Download per `send_data blob.download` lädt die ganze Datei in den Web-Worker.
    Prüffrage: Dateien aus Active Storage über `ActiveStorage::Streaming#send_blob_stream` ausliefern (Fehler danach nur noch als nackter Status).
  - L15 (bekannte Art): Endpoint liefert Binärdatei, rswag deklarierte weiter `produces "application/json"`. Für die 200-Antwort
    `metadata[:response][:content] = { "application/zip" => { schema: { type: :string, format: :binary } } }` setzen.
- 14.10. upstream PR 4190 (Passwortregeln, jjmata-Review, behoben in edad8fff6): L13/L2 durchgerutscht. Die Lücke
  „Passwortänderung prüft altes Passwort und Bestätigung nicht“ (Ursache wie unser eigener 72-Byte-Fix:
  `has_secure_password validations: false`) war bekannt und wurde bewusst auf den offenen Upstream-PR 3264 verwiesen.
  Der Maintainer erwartet sie im PR, der dieselbe Ursache an anderer Stelle behebt. Prüffrage geschärft: Behebt ein PR
  eine Folge einer gemeinsamen Ursache (hier validations: false), alle Geschwister-Folgen derselben Ursache im selben PR
  mit beheben, auch wenn ein anderer offener PR sie schon enthält (gleicher Code, damit der Merge trivial bleibt).
- 14.10. (upstream PR 4202, Commit 84af249): L18 (bekannte Art): Service-URL von host.docker.internal auf Compose-Namen
  umgestellt, aber NO_PROXY nicht mitgezogen (Codex). Prüffrage: Ändert sich ein interner Hostname, auch NO_PROXY/Proxy-
  Ausnahmen und Allowlists prüfen. L13 (bekannte Art): Kommentar „Platzhalter sicher, weil nur loopback“ war falsch, andere
  Container im Compose-Netz erreichen den Dienst auch (CodeRabbit). Hinweis: `${VAR:?}` in Compose bricht die ganze Datei,
  auch bei inaktivem Profil – Pflicht-Variablen nur für Dienste ohne Profil.
- 14.10. upstream PR 4191 (Token- und Sitzungs-Widerruf bei Passwortänderung, Commits f9fdc2d, d26f540):
  - L4/L2 (CodeRabbit): Prüfwert (Passwort-Fingerprint) wurde erst nach einem reload gebildet, also schon vom neuen
    Passwort. Prüffrage: Wird ein Vergleichswert direkt nach der Authentifizierung erfasst, vor jedem reload/Lock?
    Jeder Ausgabeweg (Token, Web-Sitzung, MFA-Abschluss) muss die Zugangsdaten im Lock erneut prüfen.
  - L13 (jjmata): Widerruf deckte nur OAuth-Tokens ab, Web-Sitzungen blieben nach Änderung/Reset aktiv. Prüffrage:
    „Welche ANDEREN Zugangswege hat das alte Geheimnis geöffnet (Sitzungen, API-Keys, Geräte)?“
  - L7: Negativtests (falsches altes Passwort, falsche Bestätigung) waren wegen `validations: false` auf main nicht
    rot zu bekommen; zweimal passiert. Vor dem Schreiben eines Negativtests prüfen, ob main die Prüfung überhaupt hat.
- 14.10. Fork 70 → Fork 124 (Regel-Aktion „Zeile an Notiz anhängen“, Commit 9e4075c):
  - L1 (CodeRabbit-Security-Review): Duplikatprüfung verglich den ganzen Wert mit einzelnen Notizzeilen; ein
    mehrzeiliger Wert (API, Regel-Import, Assistent) wurde bei jedem Lauf erneut angehängt. Prüffrage: Passt der
    erlaubte Wertebereich (auch über Nicht-UI-Wege) zur Idempotenz-/Duplikatprüfung, z. B. Zeilenumbrüche, \r\n?
- 14.10. (L7, Fork 85 → Fork 125): Testdatei umbenannt, Klassenname aber nicht (`PasswordsControllerTest` in `passwords_sso_only_test.rb`). Upstream 4190/4191 legen dieselbe Klasse an; Ruby öffnet sie erneut, deren `setup` (sign_in) liefe vor fremden Tests mit. Prüffrage: Klassenname passt zum Dateinamen und ist im Repo inklusive offener eigener PRs eindeutig?
- 14.10. Fork 72 → Fork 127 (Regeln sofort anwenden, upstream-Kandidat), /code-review:
  - L1/L8 (bekannte Art): Hinweise auf Seiten (Transaktions-Drawer, Regelliste) riefen `claimed_attributes` und
    `matching_scope` ohne Absicherung auf; eine importierte Regel mit unbekanntem Aktionstyp oder nicht unterstütztem
    Operator hätte die Seite mit 500 abbrechen lassen. Der Runner fing das schon ab, die neuen Hinweis-Wege nicht.
    Prüffrage: Ruft neuer Anzeige-Code dieselben Model-Methoden wie ein abgesicherter Hintergrundweg auf? Dann dieselbe
    Absicherung (hier `Rule::Action#reserved_attributes`, `Rule.hint_safely`) und ein Test mit kaputtem Import-Datensatz.
  - L8: `perform_later` liefert bei abgelehntem Enqueue `false` statt zu werfen; das `rescue` allein fing nichts. Und
    `update!`/`update_positions!` in One-Click-Aktionen ergaben 500 statt Hinweis.
  - L2/L7 (Nacht-Review 15.10.): Assistent-Funktionen und Kategorie-Schnellwahl als Auslöser verdrahtet, aber ohne Test.
    Prüffrage: Hat jeder im PR-Text genannte Einstiegspunkt einen eigenen Test, der den Aufruf belegt?
  - L1 (Nacht-Review 15.10.): Import setzte `apply_immediately` per `|| false` zurück, wenn ältere Exporte den Schlüssel
    nicht haben. Prüffrage: Neues Feld im Import nur zuweisen, wenn der Schlüssel vorhanden ist (`data.key?`).
- 14.10. Fork 33 → Fork 128 (Unique-Indizes je Transfer-Seite, /code-review vor Upstream):
  - L5/L29: Die Duplikat-Bereinigung in der Migration behauptete „wie Transfer#destroy!“, setzte aber jede freie Seite auf
    `standard`; destroy! tut das inzwischen nur bei bestätigten Transfers und nur für Transfer-Arten. Prüffrage: Kopiert
    eine Migration Modell-Verhalten (destroy!, confirm!), nach dem Rebase auf aktuelles main gegen den heutigen Modellcode
    abgleichen, auch für die Seite, die beim behaltenen Datensatz bleibt (Art ggf. neu ableiten).
  - L9: Roh-SQL-Änderungen an Transfers/Arten ohne `entries.updated_at`; Familien-Cache (entries_cache_version) merkt nichts.
    Prüffrage: Ändert Roh-SQL berichtsrelevante Daten, werden die Einträge mit angefasst?
  - L7: Datenlöschender Teil der Migration ohne Test; Assertion `count <= 1` war immer wahr. Prüffrage: Hat jede
    datenverändernde Migration einen Datentest (Unique-Index im Test kurz durch normalen ersetzen, DDL rollt zurück)?
  - L4/L8: Manuelles Verknüpfen (TransferMatchesController) lief bei RecordInvalid/RecordNotUnique in einen 500.
- 14.10. (L6, Fork 129 aus Fork 39): Auf das `close` eines bestimmten Dialogs warten reicht nicht. Ein Drawer, der im selben Frame durch den nächsten ersetzt wird, verlässt das DOM ohne `close`, und der zurückgehaltene Hinweis ging verloren. Prüffrage: Was passiert, wenn das Element, auf dessen Event ich warte, ohne dieses Event verschwindet? Lösung dort: `close` am document im Capture-Modus hören und erst ausliefern, wenn kein `dialog[open]` mehr da ist; Systemtest „Drawer ersetzt“.
- 14.10. (L16/L27, Fork 126 aus Fork 41, eigenes Review vor Upstream): (1) Eine neue „nur bei Eindeutigkeit“-Bedingung im exakten Zweig ließ den Fall ohne `next` in den Fuzzy-Zweig fallen; dort bekamen beide gleich hohen Vormerkungen denselben Fuzzy-Vorschlag. Prüffrage: Wenn ein Guard einen Treffer verwirft, läuft der Code danach in einen schwächeren Heuristik-Zweig weiter? (2) Re-Aktivierung (`excluded: false`) vor der Schutzprüfung: bei `import_locked` ohne `user_modified` blieb die Buchung vorgemerkt und wurde bei jedem Sync wieder ausgeschlossen (Schleife). Prüffrage: Läuft eine Zustandsänderung vor einer Schutzprüfung, die den Folgeschritt dann verhindert? (3) CodeRabbit wollte die Bereinigung bei `success: false` überspringen; abgelehnt, weil eine dauerhaft fehlerhafte Zeile die Bereinigung sonst für immer abschaltet (Begründung als Code-Kommentar). Prüffrage: Kann ein „nur bei Erfolg“-Gate durch einen dauerhaften Einzelfehler einen Wartungsschritt für immer blockieren?
- 14.10. (L4/L31, upstream 4209 aus Fork 34, Codex P2 ×3): Dedupe/„Anhängen an einen wartenden Datensatz“ verlängert. (1) Ein Laufzeit-Flag, das nur im Job-Argument lebt (balances_only), geht verloren, wenn eine volle Anfrage sich anhängt. (2) Ein wartendes Kind eines anderen Parents wurde übernommen; der neue Parent schloss ab, ohne auf es zu warten. (3) Ein Wartender kurz vor der 24-h-Stale-Grenze blieb anhängbar, die angehängte Anfrage wäre mit ihm verworfen worden. Prüffrage: Wenn eine Anfrage an einen bestehenden Datensatz angehängt wird: Geht dabei etwas verloren, das nicht in der Zeile steht (Job-Argumente, Parent-Zugehörigkeit), und kann ein Aufräumjob den Datensatz verwerfen, bevor er läuft?
  - Runde 2 (CodeRabbit, gleiches PR): Der erste Fix deckte jeweils nur den neuen Zweig ab, nicht den alten (sichtbares Fenster), und filterte nach `.first` statt davor. Prüffrage geschärft: Gilt der Fix für alle Zweige der Auswahl (alte und neue), und wird vor der Auswahl des ersten Treffers gefiltert, nicht danach? Laufzeit-Flags, die über die Auswahl entscheiden, beim Anlegen persistieren.
  - L13 (bekannte Art, durchgerutscht trotz 4013): Job- und Runner-Kommentar versprachen „exakt wie im nächtlichen
    Lauf“, obwohl nächtliche Regeln oberhalb nur gematcht, nicht ausgeführt werden (Umbenennung oberhalb wird erst
    nachts gesehen). Gleicher Befund wie Codex P2-2 auf 4013. Behoben in 30ec017 (Text + Test). Prüffrage: Vor dem
    Upstream-Push die Review-Befunde des Vorgänger-PRs (gleiche Klasse/Datei) gezielt gegen den neuen Code prüfen.
- 14.10. (L6, upstream 4210, Codex 2× P2): Trotz Nachtrag oben kam ein weiterer Weg ohne `close` durch: ein Stream ersetzt den Modal-Frame (SimpleFIN), und Turbo ruft das überschriebene `event.detail.render` erst nach dem nächsten Paint auf, wenn der Dialog schon zu sein kann. Prüffrage geschärft: Wer etwas bis zu einem Ereignis zurückhält, prüft (a) Entfernen ohne Ereignis (MutationObserver solange etwas wartet) und (b) ob das Ereignis schon vorbei ist, wenn der Rückruf später läuft (beim Einreihen nachprüfen).
- 14.10. (L4/L1, upstream 4215, Codex): (1) Sperr-Reihenfolge: Bereinigung sperrte `entries` vor `transactions`, ein Transaction-Save (touch auf Entry) tut es umgekehrt → Deadlock-Gefahr. Prüffrage: Sperrt neuer Code mehrere Tabellen, in derselben Reihenfolge wie die normalen Saves/Touches? (2) Marker per `will_save_change_to_x?` gelöscht: Schreibt der Nutzer denselben Wert (veraltete Seite), bleibt der Marker. Prüffrage: Hängt eine „Nutzer hat entschieden“-Logik nur an Wertänderungen statt an der Schreibabsicht?
  - Runde 2 (CodeRabbit Minor, Fix 492b5f0): Der Marker wurde über das geladene `entryable` gelöscht. War die Transaktion vor dem Sync geladen, kannte sie den Marker nicht und speicherte nichts. Prüffrage: Räumt ein Callback Daten auf, die ein anderer Prozess geschrieben haben kann, dann direkt auf der gespeicherten Zeile (SQL), nicht nur auf dem geladenen Objekt.
  - Runde 3 (CodeRabbit Minor im Review-Text, Fix f94ad33): Mehrdeutigkeit war nur auf einer Seite abgedeckt (zwei Vormerkungen), nicht bei zwei exakten Buchungen; die fielen in den Fuzzy-Zweig. Gleiche Fehlerart wie (1) oben. Prüffrage: Für jede Mehrdeutigkeitsregel beide Seiten (n:1 und 1:n) prüfen.
  - L1/L10 (CodeRabbit auf Fork 124, Commit a9a2bf7): Notiz-Aktionen mit leerem Wert änderten nichts, reservierten
    aber trotzdem das Feld („top rule wins“) und sperrten Regeln darunter. Bekannte Art (bei Name-Aktion schon über
    `actionable?` gelöst). Prüffrage: Hat jede neue Regel-Aktion ein `actionable?`, das genau die No-op-Werte ablehnt?
- 14.10. (L8, upstream 4219, CodeRabbit Minor, Fix 3ba8a6c): Meldungs-Dedup mit festem Deckel (500 Schlüssel je Prozess) verstummte danach dauerhaft; ein lange laufender Prozess hätte neue Fehlstellen still verschluckt. Prüffrage: Hat ein Dedup/Rate-Limit für Fehlermeldungen einen Weg zurück (leeren, ablaufen, verdrängen), statt nach dem Deckel für immer zu schweigen?
- 14.10. upstream PR 4216 (Codex, Runde 1, Commit 9c9175cc0):
  - L5/L4: Datenbereinigung in einer Online-Migration las den Status vor der Transaktion und ohne Sperre; ein während
    der Migration bestätigter Transfer wäre mit altem Status gelöscht worden. Prüffrage: Werden Zeilen, nach deren Zustand
    eine Migration entscheidet, in derselben Transaktion per FOR UPDATE gelesen?
  - L1/L27: Eindeutigkeit „eine Buchung, ein Transfer“ nur je Spalte; dieselbe Buchung konnte Eingang des einen und Ausgang
    des anderen Transfers sein (Vorzeichenkorrektur durch Provider), und der Matcher prüfte nur dieselbe Rolle.
    Prüffrage: Gilt eine Eindeutigkeit über mehrere Rollen/Spalten hinweg, und prüfen Matcher und Bereinigung alle Rollen?
  - L29: Kind-Reset übersprang Beine, die nur noch ein Pending-Transfer hielt. Prüffrage: Zählt beim „wird noch benutzt“
    nur ein Datensatz, der die Wirkung tatsächlich gesetzt hat (bestätigt), oder jeder?
  - L1/L22 (eigenes Claude-Review auf Fork 124, Commit 2590bda): Idempotenz nur zwischen Regeln geprüft, nicht
    zwischen zwei Aktionen derselben Regel (Ersetzen + Anhängen schrieb die Notiz bei jedem Lauf neu). Prüffrage:
    Konvergiert jede erlaubte Kombination von Aktionen in EINER Regel bei wiederholten Läufen? Sonst Validierung.
- 15.10. Fork 92 (Fork-PR-Job Claude-Review, Fix 7a40ea3):
  - L6 (bekannte Art: UI-Zustand): dragOver/drop liefen auch für Drags von außen (Datei, Text); ohne gezogenes
    Element fügte `Element.before(null)` den Text „null“ ein und speicherte. dragEnd ließ das zuletzt gezogene Element
    stehen, sodass ein späterer Fremd-Drop eine alte Karte verschob. Prüffrage: Bei Drag-and-drop Ereignisse von
    außen (Datei, Text, andere Liste) durchspielen und Zustand am Ende jedes Wegs (drop, dragend, touchcancel) zurücksetzen.
- 15.10. upstream 4205 (jjmata, Fix 2229197):
  - L2 (bekannte Art: Pfadliste unvollständig): Die Pfad-Tabelle prüfte nur die vier gemeldeten Lücken. FamilyExport#export_file
    lief weiter offen über die Blob-Routen, weil der Schutz dafür nur im Parallel-PR 4203 stand. Prüffrage: Steht jeder
    Datensatztyp mit has_one_attached/has_many_attached auf diesem Branch selbst geschützt oder begründet frei, unabhängig
    von noch offenen Nachbar-PRs?

- 15.10. (upstream PR 4206, Codex P1/P2, CodeRabbit, jjmata):
  - L9/L2 (bekannte Art, durchgerutscht): Gespeicherte Ableitungen (Insight-Body, LLM-Text) überleben eine
    Rechteänderung, wenn der Vergleichsschlüssel nur Zahlen-Buckets enthält. Prüffrage: Steht im gespeicherten
    Vergleichswert auch die Menge, aus der gerechnet wurde (z. B. Digest der Konto-IDs)? Was passiert mit
    Bestandszeilen beim Deploy? Lösung hier: accounts_digest in metadata, nur Digest geändert = Text neu, Status bleibt.
  - L10: Ein Guard „gibt es Daten?“ muss dieselben Filter nutzen wie die Rechnung (hier
    IncomeStatement#eligible_accounts), sonst greift er bei ausgeschlossenen/deaktivierten Konten nicht.
- 15.10. upstream 4209, Runde 3 (jjmata + CodeRabbit Minor im Review-Text, Fix 3552a8f):
  - L8/L4: Session-Advisory-Lock wird nur bei Verbindungsende frei; ein hängender (nicht abgestürzter) Job hielt
    ihn auch nach „stale“ durch den Cleaner, der Syncable blieb bis zum Worker-Neustart blockiert. Fix: Cleaner beendet
    die haltende PG-Sitzung, wenn sie über 1 h idle ist. Prüffrage: Hat jede neue Sperre einen Weg, der sie bei
    Hängen (nicht nur Absturz) freigibt, und passt er zur bestehenden „abgeschrieben“-Logik?
  - L4 (bekannte Art): Nach dem Erwerb der Sperre wurde der Zustand nicht neu gelesen (start! auf veraltetem
    Objekt, Fenster einer angehängten Anfrage fehlte). Prüffrage: Nach jeder Sperre, auf die gewartet werden kann,
    Datensatz neu laden und ALLE Vorbedingungen (auch Löschungs-Guards) unter der Sperre prüfen.
- 15.10. upstream PR 4207 (L9, Codex P2, Fix 4ec92a1): Cache-Key je Nutzer über `Current.account_share_version` (Anzahl + neuestes updated_at der Freigaben) blieb gleich, obwohl sich die sichtbaren Konten änderten: `reassign_owned_accounts!` setzt owner_id per update_all (kein Freigabe- und kein Konto-Zeitstempel), und eine ersetzte Freigabe mit älterem Zeitstempel hält Anzahl und Maximum. Lösung: Digest der tatsächlich verwendeten Konto-Zeilen in den Key. Prüffrage: Ist eine Cache-Version aus count/max(updated_at) gebaut, kann sie für eine andere Menge gleich bleiben (update_all, insert_all, Besitzwechsel)? Wenn die Menge ohnehin geladen wird, die Menge selbst hashen.
- 15.10. upstream 4216, jjmata (Fix 29f96567d):
  - L4/L10 (bekannte Art, durchgerutscht): Der Rollen-Fall (Buchung ist Zufluss eines Transfers und Abfluss eines
    anderen) war nur im Auto-Matcher und in der Migration abgedeckt, nicht im manuellen Abgleich. Prüffrage: Wenn eine
    neue Invariante nicht per Index geht, steht sie im Modell (alle Schreibwege) statt in einem einzelnen Aufrufer?
  - Rails: errors.added?(:attr, :taken) ist false für Uniqueness-Fehler (die tragen value: als Option);
    errors.of_kind? verwenden.
- 15.10. upstream PR 4201 (Passwortänderung drosseln; Codex 2× P2, CodeRabbit, Maintainer; behoben in 2e9b611):
  - L2 (bekannte Art, durchgerutscht): Drossel-Schlüssel nahm den Sitzungsinhaber, geprüft wird aber `Current.user`
    (bei Impersonation der impersonierte Nutzer). Prüffrage geschärft: Jeder Schlüssel für „wessen Passwort/Code
    wird geprüft“ folgt `Current.user` inkl. Impersonation; Test mit laufender und beendeter Impersonation.
  - L3 (neue Art): IP-Drossel vor einem Endpunkt hinter Login zählte auch Anfragen ohne gültige Sitzung, die nie
    eine Prüfung erreichen. Folge: Fremde hinter derselben IP (NAT) sperren angemeldete Nutzer aus. Prüffrage: Zählt
    eine Drossel nur Anfragen, die die geschützte Prüfung tatsächlich erreichen? Test: ohne/gefälschtes/abgelaufenes
    Cookie → kein IP-Schlüssel.
- 15.10. upstream PR 4208 (Passwortänderung bei SSO-only sperren; Maintainer; behoben in 5fbc856):
  - L2 (bekannte Art, durchgerutscht): Sperre nur auf der eigenen Passwortseite, der Admin-Weg
    (Admin::UsersController#update + Passwortfeld in der Nutzerliste) setzte weiter Passwörter. Prüffrage geschärft:
    Bei jeder Regel „X darf nicht gesetzt werden“ alle Schreibwege des Attributs suchen (grep auf das Attribut in
    app/controllers, inkl. Admin, API, Reset, Registrierung) und je Weg entscheiden: gleiche Regel oder begründete Ausnahme.
  - Runde 4 (CodeRabbit Minor, Fix 300be2bf8): Schlug das Freigeben der Session-Sperre fehl, ging die Verbindung
    mit noch gehaltener Sperre zurück in den Pool. Prüffrage: Wird eine Verbindung, deren Sitzungszustand (Sperre,
    SET, temp. Tabelle) nicht sicher zurückgesetzt werden konnte, verworfen (throw_away!) statt gepoolt?
  - L4 (CodeRabbit Major, Fix d98cd7b62): Eine neue Modell-Validierung „gibt es schon …?“ ist check-then-insert.
    Prüffrage: Wenn kein Index die Invariante abbildet, sperrt die Prüfung vorher (pg_advisory_xact_lock je
    betroffenem Datensatz, sortiert), damit ein paralleler Schreiber wartet und den Commit sieht?

- **15.10.2026, Fork 130 (Gruppensumme/Sparkline), eigenes /code-review:** L9 geschärft: Ändert sich die Rechenlogik hinter einem gecachten Fragment mit `skip_digest: true` (Sidebar `account_sidebar_tabs_vN`), Version hochzählen. L7 geschärft: Cache-Tests laufen in der Testumgebung gegen `:null_store` und prüfen dort nichts; für Cache-Key-Tests `Rails.stubs(:cache).returns(ActiveSupport::Cache::MemoryStore.new)` und ohne den Key-Fix einmal rot laufen lassen. L7: Negative Query-Regex nach Scope-Änderung (DISTINCT, JOIN) an die neue Form anpassen, sonst trifft sie nie.

- **15.10.2026, Fork 131 (Kontonummern maskieren), CodeRabbit Major, Fix b4ca3887d:** L1 geschärft: Schreibt eine Datenmigration erzeugte Werte um (z. B. Standard-Kontonamen), muss jede Namensform dieselbe Regel bekommen. Hier blieb „Mein Sparkonto Fio banka <Nummer>“ unmaskiert, weil nur die Klammer-Form eigene Wörter davor erlaubte. Prüffrage: Hat jede Form (Klammer, Präfix, nackte ID) einen Test mit eigenem Text des Nutzers davor?
- **15.10.2026, Fork 132 (Restlücken Verschlüsselung), eigene Nachprüfung, behoben vor Merge:** L17 geschärft: Die Duplikat-Suche nach PR-Titeln übersah, dass upstream 3510 dieselbe Spalte (EnableBankingAccount#iban) schon verschlüsselt, dort deterministisch. Ein zweites `encrypts` mit anderem Schema hätte die Spalte nach beiden Merges unlesbar gemacht. Prüffrage: Für jede Spalte, die der PR anfasst, `git grep '<spalte>'` auf allen offenen PR-Branches (auch eigenen und gestapelten), nicht nur Titel. L3/L18 erneut: Neues `encrypts` auf eine Spalte mit Altdaten bekommt `support_unencrypted_data: true` je Spalte, auch wenn eine Migration den Bestand verschlüsselt (Nachzügler-Prozesse, später gesetzte Schlüssel).
- **16.10.2026, upstream PR 3997 (Sidebar-Sparklines), Merge mit main nach upstream PR 3576, eigenes /code-review:** L9 erneut: Ein Merge, der das Markup eines `skip_digest`-Fragments gegenüber beiden Seiten verändert (main v3, Branch v4), braucht eine neue Version (v5), auch wenn keine Seite allein sie bräuchte. L7 geschärft: Eine Abwesenheits-Prüfung („kein Timeout-Hinweis“) auf genau das Element begrenzen, um das es im Test geht, sonst lässt jede andere langsame Anfrage den Test wackeln.
- **16.10.2026, upstream PR 4184 (Einstandswert-Editor), jjmata CHANGES_REQUESTED, Fix 4caf207 (Fork 133):** L1 geschärft: Ein Feld mit fester Anzeige-Präzision (`precision: 2`) rundet über `money_field` auch eingefügte Werte. Bei Preisen pro Stück unter einem Cent (0,0049 × 10.000) wird daraus 0. Prüffrage: Liefern Tippen und Einfügen bis zum gespeicherten Wert dasselbe Ergebnis? Einen Systemtest für beide Wege schreiben.
- **16.10.2026, upstream PR 3997, rote CI (test_system) nach Merge mit main, Fix 9eb020e8a:** L7/L26 geschärft: Ein Timer, der auf ein Abschluss-Ereignis wartet (hier `turbo:frame-load`), muss beim Auslösen prüfen, ob die Arbeit inzwischen fertig ist (`busy` weg). Turbo nimmt `busy` beim Ende der Anfrage weg, feuert `frame-load` aber erst nach dem Rendern; auf einem ausgelasteten Haupt-Thread überschrieb der Timeout-Hinweis die gerade geladene Sparkline. Prüffrage: Kann das Abschluss-Ereignis später kommen als das tatsächliche Ende, und überschreibt der Timer dann ein Ergebnis?
- **16.10.2026, upstream PR 4210 (Regel-Popup), jjmata-Hinweis, Fix c7442aa:** L6 geschärft: Wer auf „Dialog zu“ wartet, muss alle Wege abdecken: `close`-Event, Entfernen aus dem DOM UND Entfernen des `open`-Attributs (schließt in Chromium ohne `close`). MutationObserver dafür mit `attributes: true, attributeFilter: ["open"]`.
- **16.10.2026, upstream PR 4203 (Datei-Zugriff), jjmata-Nitpick, Fix d24895a (gleich in 4205 5c37f07):** L8 geschärft: Neue Rechte-Prüfungen neben bestehenden übernehmen deren rescue-Liste (hier `NoMethodError` wie `transaction_attachment_authorized?`), damit sie gleich „fail closed“ mit 404 statt 500 enden. Kopien derselben Methode in Parallel-PRs gleich halten.
- **16.10.2026, upstream PR 4202 (AI-Compose-Defaults), CodeRabbit Minor, Fix 67c4012:** L1 (Doku): Ein Hinweistext, der eine Sicherheitseigenschaft für „die Dienste“ behauptet („nur auf Loopback“), muss gegen alle `ports:`-Einträge der Datei geprüft werden; hier blieben Sure (3000) und Pipelock (8889) auf allen Schnittstellen. Prüffrage: Nennt jede pauschale Sicherheitsaussage in Kommentaren oder Doku die betroffenen Dienste namentlich, und stimmt sie mit `docker compose config` überein?
- **16.10.2026, Fork 131 (Kontonummern maskieren), eigenes Review vor Freigabe, Fix d1615512f:** L5 geschärft: In einer Migration ist `quote(x)` nicht `connection.quote(x)`. `Migration#quote` reicht per method_missing das erste Argument als Tabellenname weiter, `quote(nil)` liefert `''` statt `NULL`. Prüffrage: Nutzt jede Migration mit selbst gebautem SQL `connection.quote`, und gibt es einen Test mit nil-Wert? L3 erneut: Wer ein Leck in neuen Importen schließt (Mercury-`details` in Notizen), prüft den Bestand und räumt ihn per Migration auf, dabei gesperrte (vom Nutzer bearbeitete) Felder auslassen.
- 16.10.2026, upstream PR 3020 (Nachtjob-Review + eigenes Review auf high, behoben in b273b56):
  - L2/L4: Sperre nur für „Split anlegen“ zentralisiert; „Split bearbeiten/aufheben“ (Web und API) liefen weiter ohne bzw. mit eigener Sperre. Prüffrage: Für jede Schreibaktion auf dieselbe Zeile (anlegen, ändern, löschen) dieselbe Sperre in derselben Reihenfolge?
  - L1: Prozent-Anteile auf 2 Stellen gerundet ergaben Bruchteile von Yen; Rundung nach Währung, aber gedeckelt auf die Spaltenskala (Krypto hat 8 Stellen, Spalte 4). Unbekannter Währungscode darf die Schleife nicht abbrechen.
  - L8: name.blank? wirft bei kaputtem UTF-8 → 500. Text-Gültigkeit vor blank?/length prüfen.
  - L2/L22: JSON-String verbirgt NUL als \u0000; Textprüfung auf dem dekodierten Wert, gemeinsam für beide Importer.
- **17.10.2026, upstream PR 4185 (Verkauf nur aus Bestand), PR-Check-Review (high), behoben lokal:** L1 geschärft: Anzeige einer Menge mit fester Präzision (`precision: 8`) rundet AUF, wenn die Spalte mehr Stellen speichert (scale 18); wer den angezeigten Bestand verkauft, wird abgelehnt, und die Meldung nennt auf beiden Seiten dieselbe Zahl. Prüffrage: Hat jede angezeigte Menge, die der Nutzer zurück eingeben kann, die volle Spaltenpräzision? L8 geschärft: `Date.iso8601` wirft ab 129 Zeichen einen reinen `ArgumentError`, kein `Date::Error`; `rescue Date::Error` reicht für Params nicht. L3 erneut: Neue Warnungen mit Mengen brauchen `privacy-sensitive` wie die Werte daneben.
- **17.10.2026, upstream PR 4205 (Datei-Zugriff), PR-Check-Review (high), behoben lokal:** L8 geschärft: Nach `send_blob_stream` (ActionController::Live) ist die Antwort schon geschrieben; ein `rescue` mit `render json:` wirft `DoubleRenderError`. Prüffrage: Prüft jedes rescue nach einem Stream `performed?`, bevor es rendert?
- **17.10.2026, upstream PR 4184 (Einstandswert-Editor), PR-Check-Review (high), behoben lokal:** L10 erneut: Der Editor wertete einen gespeicherten Einstandswert 0 als echt, `Holding#avg_cost` nur, wenn er gesperrt ist; unverändertes Speichern sperrte so 0 über dem berechneten Wert. Gleiche Regel an einer Stelle (`Holding#known_cost_basis`) für Anzeige und Berechnung.
- **17.10.2026, upstream PR 3997 (Sidebar-Sparklines), PR-Check-Review (high), behoben lokal:** L6/L26 geschärft: Ein Guard „nur auslösen, solange `busy`“ deckt auch den Fehlerfall zu: Turbo nimmt `busy` nach einem Netzfehler weg, ohne `turbo:frame-load`. Prüffrage: Hat jeder Timer, der auf ein Abschluss-Ereignis wartet, auch einen Weg für den Fehlerfall (`turbo:fetch-request-error`)?
- **17.10.2026, upstream PR 3020 (Split-Regel), PR-Check-Review (high), behoben lokal:** L1: Feste Anteile ohne Prüfung der Nachkommastellen werden gerundet gespeichert, die Kinder ergeben dann nicht mehr den Elternbetrag. L13: Eine Auswahl „kein Händler“, die in Wahrheit den Händler der Hauptbuchung übernimmt, verspricht etwas anderes, als sie tut; Beschriftung nach dem tatsächlichen Verhalten. L14: Zeilen, die nie passen (Split-Kinder, ausgeschlossene), schon in der Abfrage ausfiltern statt je Zeile prüfen.
- 17.10. upstream 4205 (PR-Check + CodeRabbit, Fix 190c16f):
  - L2 (bekannte Art: fail-open bei fehlendem Datensatz): `disk_service_blob` gab bei gültig signiertem Disk-Key ohne
    Blob-Zeile nil zurück, und `return unless authorized_blob` ließ die Datei ohne Prüfung durch (nachgestellt: 200).
    Prüffrage: Führt jedes "nicht gefunden" in einer Autorisierungs-Kette zu 404 statt zum Überspringen der Prüfung?
  - Neu (Parallel-PRs): Der PR-Text behauptete "merged sauber mit 4203", geprüft war das nur vor einem späteren Commit.
    Prüffrage: Nach jedem Push `git merge-tree` gegen alle offenen Nachbar-PRs auf derselben Datei wiederholen, und
    Merge-Aussagen im PR-Text nur mit dem geprüften Commit machen. Gemeinsame Prüfungen in getrennten Zeilen halten
    statt dieselbe Liste/Case-Verzweigung in beiden PRs zu ändern.
- **17.10.2026, upstream PR 4184 (Einstandswert-Editor), PR-Check, Fix 3ec289e:** L10 geschärft: Speichert das Modell eine andere Größe als das Formular sendet (Preis pro Anteil mit 4 Stellen vs. auf Cent gerundetes Total), entsteht beim Umrechnen ein Rundungsfehler, auch beim unveränderten Speichern. Prüffrage: Sendet das Formular genau die gespeicherte Größe mit deren Nachkommastellen?
- **17.10.2026, upstream PR 3020 (Split-Regel), PR-Check-Befunde a–c, behoben lokal:** Neu (Regel-Aktionen, die Datensätze anlegen): Die Split-Aktion erzeugte Kinder, die weder beansprucht noch gesperrt waren; eine tiefere Kategorie-Regel überschrieb deren Kategorie im selben und jedem späteren Lauf. Prüffrage: Was eine Aktion auf neu angelegten Datensätzen setzt, ist es gegen tiefere Regeln geschützt (Sperre/Claim)? Und: Ergibt jede andere Aktion in derselben Regel nach/vor dieser Aktion noch Sinn, sonst Kombination per Validierung verbieten. Und: Bietet der Assistent/MCP eine neue Aktion mit beschreibbarem Wertformat an, sonst dort sperren.
- 17.10. upstream 4216 (CodeRabbit "Include cross-role links", Fix 81a886bfe):
  - L4/L10 (bekannte Art, durchgerutscht): Nach Einführung der Rollen-Validierung im Modell prüfte die Rettung im
    TR-Settlement (`settlement_side_linked?`) weiter nur gleiche Rollen; ein `:taken` aus dem Rollentausch wurde neu
    geworfen und ließ das Event scheitern. Prüffrage: Wenn eine Validierung neue Ablehnungsgründe bekommt, deckt jeder
    `rescue RecordInvalid`/„schon verknüpft?“-Check der Aufrufer dieselbe Bedingung ab wie die Validierung bzw. der Vorab-Check?
- **18.10.2026, upstream PR 4184 (Einstandswert-Editor), PR-Check-Review (high), behoben lokal:** L10 erneut: Nach „unbekannter Wert lässt die Felder leer“ wandelte der Controller ein leeres Feld per `"".to_d` in 0 und sperrte es; Speichern ohne Eingabe sperrte so wieder 0. Prüffrage: Wird ein leerer Parameter vor `to_d`/`to_i` als „fehlt“ erkannt (`presence`), wo 0 ein echter, gesperrter Wert ist?
- **19.10.2026, Fork 135 (Kursquelle im Positionsfenster), /code-review vor PR, behoben vor Push:** L7: Ein Test „offline ohne Anbieter → keine Quelle“ war auch ohne den Offline-Zweig grün, weil in der Testumgebung gar kein Anbieter aktiv ist; erst ein gestubbter Standardanbieter trennt die Fälle. Prüffrage: Läuft der Negativfall gegen eine Umgebung, in der der Fallback tatsächlich etwas liefern würde? L11: Neue Keys standen nur in en/de, Nachbar-Keys in 17 Sprachen. L13: „(deaktiviert)“ auch für aktivierte Anbieter ohne API-Key; Beschriftung nach tatsächlichem Zustand („nicht verfügbar“). L21: Anbietername an drei Stellen verschieden geschrieben (humanize vs. Übersetzung); eine Helper-Methode für alle.
- **19.10.2026, upstream PR 3020 (Split-Regel), PR-Check nach main-Merge, behoben lokal:** Neu (Merges): main und der PR fügten in `Rule::Runner#record_failure` fast denselben `DebugLogEntry.capture`-Block ein; git hat beide ohne Konflikt übernommen, jeder Fehler wurde doppelt geloggt. Prüffrage: Nach jedem main-Merge die automatisch zusammengeführten Stellen, die beide Seiten berührt haben, auf doppelte Blöcke prüfen (Log-Einträge, Validierungen, Callbacks), nicht nur die Konfliktstellen.
- **20.10.2026, upstream PR 4184 (Einstandswert-Editor), Maintainer-Review gariasf + /code-review max, behoben in a4baec2/1be30f2:** L33/L10 erneut: Leeren des Gesamtfelds schrieb per `parseLocaleFloat("") = 0` „0.00“ in das gesendete Pro-Stück-Feld. Prüffrage: Setzt ein berechnetes Nachbarfeld bei leerer Quelle ebenfalls leer statt 0? Neu (Turbo): `data-turbo-confirm` auf einem Formular mit `data-turbo="false"` ist toter Code; Prüffrage: Läuft jedes `turbo_confirm` wirklich über Turbo, und gibt es einen Systemtest, der den Dialog sieht? Folgefehler beim Aktivieren: Der Klick im Bestätigungsdialog schloss das umgebende DS-Popover (Outside-Click). Prüffrage: Wenn ein Dialog über einem Popover/Menü aufgeht, schließt ein Klick darin das Popover? Neu (Privacy): neue Eingaben mit Beträgen/Mengen brauchen `privacy-sensitive privacy-sensitive-interactive`. Neu (A11y): Schließen per Cancel muss den Fokus auf den Auslöser zurückgeben. L21: ein Sonderschalter (`round_paste:`) statt der vorhandenen Regel (`step="any"` = ungerundet) ist unnötige API; erst prüfen, ob eine bestehende Bedingung den Fall schon trägt.
- 20.10.2026 Wochenauswertung (99 Befunde, 30 PRs; Upstream 82 in 25 PRs, Fork 8, Bugfix-Rückblick 9; Liste befunde-woche-2026-10-20.md; 30 durchgerutscht, keine neue Lektion):
  - L6: Bricht `data-turbo-confirm` unter `data-turbo=false` weg (wirkt nur bei Turbo-Submits)? (upstream PR 4184) Wird ein Element entfernt statt geschlossen (Frame-Replace) und fehlt so das close-Ereignis? (upstream PR 4210) Schluckt ein Redirect in einem Modal-Frame die Flash-Meldung, braucht die Antwort einen Frame-Ausbruch? (Bugfix 3849) Hängen Timer und Ladezustände am Ereignis, das sie messen (Lazy-Frames: before-fetch-request)? (Bugfix 3576) Funktioniert Drag-and-drop auch hinter dem letzten Element? (Fork 92)
  - L12: Klickflächen mindestens 36 px, Größen wie vorhandene Paare auf main? (upstream PR 4184)
  - L10: Liest die UI materialisierte Tabellen (Holdings), die erst nach dem Sync stimmen? (upstream PR 4185)
  - L9: Enthält der Upsert-/Dedupe-Schlüssel jedes Feld, das in gespeicherten Text einfließt? (upstream PR 4185) Ist ein Versionszähler aus count/max(updated_at) wirklich monoton, oder wird der Schlüssel erst nach dem Lesen gebildet bzw. eine Generation geführt? (upstream PR 4207)
  - L8: Überleben zeitbasierte Marker (Cache-TTL) Warteschlangen-Verzug und Retries? (upstream PR 4188) Wird vor dem Einreihen synchron validiert, nicht erst im Job? (upstream PR 4194) Wird vor dem Aufräumen auch eine Rückgabe success:false geprüft, nicht nur Ausnahmen? (Fork 126)
  - L5: CONCURRENTLY mit if_not_exists: wird ein INVALID-Index erkannt und neu gebaut, auch in down? (upstream PR 4189) Sperrt eine Bereinigung in einer Online-Migration die Zeilen und liest den Status innerhalb der Transaktion? (upstream PR 4216)
  - L3: `has_secure_password validations: false`: werden Abfrage und Bestätigung selbst geprüft? (upstream PR 4190) SSRF: umgeht ein Umgebungs-Proxy das IP-Pinning, werden Metadaten-IPs aller Clouds (169.254.169.254, 100.100.100.200) immer gesperrt und IPv4-übersetzbare IPv6 normalisiert? (upstream PR 4194, Fork 117) Rack::Attack-Schlüssel vor der Anmeldung: verbrauchen unangemeldete Anfragen das Budget echter Nutzer? (upstream PR 4201)
  - L2: Zählen halb fertige Anmeldungen (MFA-Zwischenzustand in der Session) als eigener Pfad? (upstream PR 4191)
  - L1: Unicode-Confusables-Tabelle statt Handliste? (upstream PR 4193, früher Fork 91) Wird vor dem Normalisieren geprüft bzw. abgelehnt, wenn das Original gespeichert und angezeigt wird (Bidi)? (upstream PR 4193) Steht ein Modus nur in Job-Argumenten und ist so für Dedupe/Join unsichtbar, statt an der Zeile gespeichert? (upstream PR 4209) Sind vor einem `update_all` geladene Assoziationen danach veraltet? (upstream PR 4215) Brauchen neue Aktionstypen `actionable?` für leere Werte wie in upstream PR 4013? (Fork 124)
  - L4: Gleiche Sperrreihenfolge überall (Transaktion vor Entry, wie touch: true)? (upstream PR 4215) Eindeutigkeit über zwei Rollen-Spalten braucht mehr als zwei Einzelspalten-Indizes. (upstream PR 4216)
  - L19: Der Maintainer will `*.example.*`-Dateien nicht gehärtet haben; solche PRs nicht öffnen. (upstream PR 4202, geschlossen)
  - L23: Laufen Server-Prüfungen, die scheitern können, vor unumkehrbaren Client-Schritten (Authenticator speichert ein Credential)? (upstream PR 4204)
  - Review-Prompt (Teil D): Die durchgerutschten Befunde fallen alle unter vorhandene Schritte (Lektionsfragen L1–L12, L23); kein Vorschlag für Teil A.

- 20.10.2026, Fork 137 (Folge-PR zu upstream PR 4184), Vor-PR-Review, behoben:
  - L3/L21 (bekannte Art): Privacy-Klassen nur im Drawer ergänzt; `sync_prices.turbo_stream.erb` rendert den Marktwert als Kopie ohne Unschärfe neu. Prüffrage: Gibt es Turbo-Stream-, Broadcast- oder Partial-Kopien derselben Zeile (`rg dom_id(...:market_value)`), die beim Ändern der Klasse mitgezogen werden müssen?
  - L11 (bekannte Art): Neuer Key nur in Locales mit dem Nachbar-Key `edit_security`; nl, nb, pt-BR, ro übersetzen die Zeile, hatten ihn nicht. Prüffrage: Key in jede Locale, die das Label der Zeile übersetzt. Außerdem: CRLF-Locale-Dateien (nb.yml) beim Bearbeiten nicht nach LF umschreiben (`git diff --stat` prüfen).
  - L6/L11 (neu sichtbar): Bisher tote Rückfragen wurden erreichbar und zeigten den englischen Fallback „Confirm“ aus `confirm_dialog_controller.js`. Prüffrage: Wird eine Rückfrage ohne confirmText erreichbar, prüfen, ob der Dialog lokalisiert ist.

- 20.10.2026, Fork 138 (DestroyJob-Fehler ins Debug-Log), Vor-PR-Review, behoben:
  - L8 (bekannte Art): Neues Logging in einem `rescue`, dessen Aufräumschritt (`update!` auf das Flag) selbst an einer Validierung scheitern kann; dann fliegt der Fehler aus dem rescue, Sidekiq wiederholt den Job und jeder Versuch loggt erneut. Prüffrage: Kann der Code innerhalb eines rescue selbst werfen (Validierung, gelöschter/gefrorener Datensatz)? Rücksetz-Flags wie im Vorbild per `update_column`.
  - L21 (bekannte Art): `DestroyableLater#restore_scheduled_for_deletion` löste dasselbe Problem schon mit `update_column`. Prüffrage: Gibt es für denselben Zustand bereits eine Rücksetz-Methode, deren Begründungskommentar auch hier gilt?
  - L29 (neu sichtbar): DebugLogEntry mit `account:` für einen schon gelöschten Datensatz verletzt den FK und `capture` verwirft den Eintrag still. Prüffrage: Kann der zu verknüpfende Datensatz beim Loggen schon weg sein (`destroyed?`)?

- 20.10.2026, Fork 139 (Super-Admin setzt Marktdaten instanzweit zurück), Vor-PR-Review, behoben:
  - L1/L2 (neu sichtbar): `Security::Price.delete_all` hätte auch Preise von Offline-Wertpapieren gelöscht, die weder `MarketDataImporter` noch Konto-Syncs je neu laden (`Security.online`). Prüffrage: Wer löscht geteilte Daten zum Neuladen, prüft, ob jeder gelöschte Datensatz einen Weg zurück hat (Offline-, manuelle, Custom-Einträge ausnehmen).
  - L8 (bekannte Art): Ein gemeinsames rescue um `import_all` hätte bei einem Fehler im Preis-Import auch den Kurs-Import übersprungen. Prüffrage: Unabhängige Schritte einzeln abfangen; und ein Job, der erst löscht und dann lädt, darf nach dem Löschen nicht wiederholbar scheitern (sonst löscht der Retry erneut).
  - L4 (bekannte Art): Instanzweiter Lösch-Job ohne Sperre gegen doppeltes Auslösen. Prüffrage: Kann derselbe zerstörerische Job zweimal parallel laufen (`sidekiq_options lock: :until_executed`)?
  - L13 (bekannte Art): Hinweistext versprach „alle Wertpapierpreise“, nach dem Fix bleiben Offline-Preise. Prüffrage: Nach jedem Review-Fix die UI-Texte gegen das neue Verhalten lesen.

- 20.10.2026, Fork 140 (Datencache leeren nur für die eigene Familie, Issue 92), Vor-PR-Review, behoben:
  - L14 (neu sichtbar): Ein `clear_cache`-Import je Konto überspringt die „schon vorhanden“-Prüfung, also wird ein Wertpapier oder Währungspaar, das k Konten teilen, k-mal voll beim Provider geholt (Kontingent). Prüffrage: Wird ein Import mit clear_cache/force in einer Schleife über Konten aufgerufen? Dann Fenster je Wertpapier/Paar zusammenführen und einmal holen.
  - L10 (neu sichtbar): `ExchangeRate::Importer` bevorzugte unter `clear_cache` an Tagen ohne Provider-Kurs (Wochenende) den alten DB-Kurs, `Security::Price::Importer` dagegen den Provider. Prüffrage: Wer „überschreiben statt löschen“ einführt, prüft, ob die Lückenfüllung alte Werte stehen lässt.
  - L7 (bekannte Art): Bestehender Controller-Test prüfte noch das alte Löschverhalten. Prüffrage: Bei Verhaltensänderung eines Jobs nach allen Tests suchen, die ihn über `perform_enqueued_jobs` mitlaufen lassen.
  - L11/L13 (bekannte Art): Nur en/de angepasst, 17 Sprachen beschrieben weiter das alte instanzweite Löschen. Prüffrage: Ändert sich die Bedeutung eines Textes, alle Locales nachziehen, nicht nur neue Keys.

- 20.10.2026, Fork 142 (Vorzeichen beim Reimport des eigenen CSV-Exports, upstream Issue 1092), Vor-PR-Review, behoben:
  - L2 (bekannte Art): Die Erkennung lief nur im Upload-Schritt. Das Drag-and-drop auf der Buchungsliste (`ImportsController#create`) legt den Import direkt an, und „Vorlage übernehmen“ (`apply_template!`) kopierte das Vorzeichen eines älteren Bank-Imports zurück. Prüffrage: Wer eine Import-Voreinstellung setzt, sucht alle Stellen, die `raw_file_str` schreiben oder Einstellungen kopieren (Upload, Drop-Zone, Vorlage, API).
  - L1 (bekannte Art): Bei erkanntem Sure-Export blieben Datums- und Zahlenformat auf den Familienwerten, bei deutschen Einstellungen scheitert der Rundweg trotzdem. Prüffrage: Ist ein Format eindeutig erkannt, alle festen Eigenschaften dieses Formats vorbelegen, nicht nur die gemeldete.
  - L7 (bekannte Art): Der Integrationstest reichte das gespeicherte Vorzeichen selbst zurück, statt zu prüfen, was das Formular vorauswählt. Prüffrage: Bei Voreinstellungen den gerenderten Wert prüfen (`option[selected]`).
  - L1 (neu sichtbar): Beim Ersetzen der Datei wurde die alte Kopfzeile mit dem neuen Trennzeichen gelesen. Prüffrage: Vergleiche mit dem alten Zustand nutzen alle alten Werte (`*_was`), nicht eine Mischung.

- 20.10.2026, Fork 144 (Zeitzonen-Dropdown, upstream Issue 325), Vor-PR-Review, behoben:
  - L1 (bekannte Art): Der Wechsel vom nativen Select auf `DS::Select` schickt bei fehlender Zeitzone ein leeres verstecktes Feld. Gespeichert würde `""`, und `in_time_zone("")` wirft in den Provider-Importen. Prüffrage: Wird ein Formularfeld auf ein anderes Bauteil umgestellt, prüfen, was es im leeren Zustand absendet, und leere Strings im Modell auf nil normalisieren.
  - L7 (bekannte Art): Eine Assertion suchte „St. Petersburg“ in Optionen, die es nach dem Fix gar nicht mehr gibt, und konnte nie rot werden. Prüffrage: Jede negative Assertion einmal gegen den alten Code laufen lassen.
  - L1/L14 (neu sichtbar): Listen aus Systemdaten (tzdata) unterscheiden sich je Host: alte Alias-Namen (Europe/Kiev und Europe/Kyiv) tauchten doppelt auf, und die Liste wurde bei jedem Aufruf neu gebaut. Prüffrage: Listen aus Host-Daten einmal pro Prozess bauen und mit dem Datenstand der CI testen. Nachtrag nach roter CI: TZInfo erkennt Alias-Namen aus Zonendateien nicht (`canonical_identifier` ist dort immer der Name selbst), deshalb Umbenennungen ausdrücklich zuordnen.
- 20.10.2026, Fork 141 (Kurs-Sperre pro Währungspaar), beim Bauen und in der CI behoben:
  - L4 (neu sichtbar): Eine wiederholte Sperrabfrage (`SELECT pg_try_advisory_lock(...)`) wird in Jobs vom ActiveRecord-Query-Cache beantwortet. Der wartende Job sah dadurch nie, dass die Sperre frei wurde. Prüffrage: Jede wiederholte Zustandsabfrage per SELECT (Sperren, Polling) in `uncached { }` ausführen und mit einem Test prüfen, der die Freigabe während des Wartens simuliert.
  - L7 (bekannte Art): Eine Test-Hilfsverbindung las `:user` aus der DB-Konfiguration, Rails nennt den Schlüssel `:username`. Lokal half PGUSER, in der CI (DATABASE_URL) schlug die Anmeldung fehl. Prüffrage: Tests mit eigener DB-Verbindung auch mit DATABASE_URL statt Einzel-ENV laufen lassen.
- 20.10.2026, Fork 146 (saubere Upstream-Kopie von Fork 92, Dashboard auf sortable-list), im Review max vor dem Upstream-PR behoben:
  - L7 (bekannte Art): Die Assertion „kein Speichern“ las den Antwortstatus direkt nach den Events. Ein fälschlich gestarteter PATCH hätte da noch nicht geantwortet, der Test konnte nie rot werden. Prüffrage: Negative Assertions auf Netzwerk-Aufrufe zählen den Aufruf synchron beim Absenden, nicht die Antwort.
  - L14 (neu sichtbar): Beim Zusammenlegen zweier Drag-Controller wurde vor dem Messen (getBoundingClientRect) eine Klasse entfernt, das erzwingt bei jedem dragover/touchmove ein zusätzliches Layout. Prüffrage: In Event-Handlern mit hoher Frequenz erst messen, dann DOM/Klassen ändern.
- **20.10.2026, Fork 135 → Upstream-Branch feat/holding-price-source, Review vor Upstream-PR, behoben vor PR:** L10/L13: Eine Anzeige leitete aus einem Fehlergrund (`health_check_failed`) ab, dass ein Fallback-Anbieter das Papier bepreist; der Health-Check prüft aber auch reine Sync-Papiere, die nie Anbieterkurse hatten. Prüffrage: Belegt der Zustand, aus dem ich eine Herkunft ableite, wirklich diese Herkunft, oder nur, dass jemand es versucht hat? L12: Handgebaute dt/dd-Zeile statt `DS::DetailRow`, obwohl dessen Doku die Holding-Ansicht ausdrücklich nennt; vor jeder neuen Zeile in Drawer-Listen nach DS-Komponenten greppen. L11: Neue Keys in securities.* fehlten für nb/ro, weil dort keine securities-Datei existierte; Sprachen aus SUPPORTED_LOCALES prüfen, nicht nur vorhandene Dateien.

- 20.10.2026, upstream PR 4336 (Codex P2/P1): Daten-Migration las Werte seitenweise und schrieb per `update_all` nur nach id zurück → ein Sync dazwischen wäre überschrieben worden; `down` war No-op, sodass ein Rollback verschlüsselte Werte für alten Code unlesbar ließ. Fix: Update nur, solange der gelesene Wert noch steht (`AND col::text = ?`), `down` entschlüsselt zurück. Lektion L5 (Migrationen) und L4 (Nebenläufigkeit): Prüffrage „Kann zwischen Lesen und Schreiben einer Daten-Migration ein Sync schreiben? Ist der Rollback für die Vorversion lesbar?“
- 20.10.2026, Fork 71 → Upstream-Branch feat/sync-exclusion-note (Fork 148), Review max vor dem Upstream-PR, behoben vor PR:
  - L4 (bekannte Art, zum zweiten Mal nach upstream PR 4215): Neue Sync-Schreibwege sperrten entries und schrieben danach transactions, ein normaler Save geht umgekehrt (Deadlock). Prüffrage: Schreibt ein neuer Sync-Weg in eine zweite Tabelle, die Sperr-Reihenfolge eines normalen Saves nennen oder die zweite Tabelle gar nicht anfassen.
  - L21 (neu sichtbar): Eigener Vermerk-Schlüssel in der Provider-Spalte transactions.extra statt des vorhandenen DataEnrichment-Protokolls; Folge waren Sonderfälle in Regeln und Rohdaten-Anzeige, ein Callback und eine fremde Feld-Sperre (lock_saved_attributes! sperrte „extra“ nach dem Toggle). Prüffrage: Bevor eine Herkunft/„wer hat das gesetzt“ gespeichert wird, nach Enrichable/DataEnrichment greppen.
  - L4/L16 (bekannte Art): lock! lädt per find; ein inzwischen gelöschter Datensatz warf RecordNotFound und brach die Bereinigung des ganzen Kontos ab. Prüffrage: lock!/reload in Sync-Schleifen braucht ein RecordNotFound-Verhalten.
  - L7 (neu sichtbar): upsert_all mit update_only als Symbole (%i[... updated_at]) erzeugt in Rails 8.1 eine doppelte updated_at-Zuweisung (PG-Fehler). Prüffrage: update_only als Strings übergeben und jeden Upsert-Pfad mindestens einmal im Test durchlaufen.
  - L30 (bekannte Art): Eine neue Bedingung (Nutzer-Sperre) kam in die Bereinigung, aber nicht in die zwei Stellen, die dieselben Einträge zählen (SimpleFIN-Karte, Review-Zähler). Prüffrage: Bei geänderter Auswahl alle Stellen suchen, die dieselbe Menge zählen, und einen gemeinsamen Scope nutzen.
  - L12 (bekannte Art): Turbo-Antwort ersetzte den Bereich mit dem neuen Hinweis nicht; er blieb nach dem Umschalten stehen. Prüffrage: Für jedes neue Element im Drawer prüfen, welche turbo_stream-Antwort es nach einer Änderung aktualisiert.
- 20.10.2026, Fork #149 (EB Saldo-Tiebreak, Nachfolger Fork #44), /code-review max vor Upstream-Freigabe:
  - L27 (bekannte Art): Heuristik-Stufe „neuere Buchung gewinnt“ lief vor dem direkten Beleg (Kreditrahmen-Differenz) und galt selbst als Beleg; sie konnte den Dispo-Saldo verifizieren. Prüffrage: Bei gestuften Entscheidungen zuerst die Stufe, die den gemeldeten Fehler direkt belegt; jede Stufe, die als „verifiziert“ zählt, gegen den Ursprungsfehler durchspielen.
  - L1 (bekannte Art): Gleiche Beträge zweimal gemeldet galten als Gleichstand (Warnung je Sync, nie verifiziert). Prüffrage: Duplikate mit identischem Wert vor jeder Tiebreak-Logik herausnehmen.
  - L7 (bekannte Art): Ternär `same_type.one? ? stage : :fresher` nutzte `stage` nie (immer nil bei einem Eintrag); Review-Vorschlag eines Bots ungeprüft übernommen. Prüffrage: Jeden Zweig eines übernommenen Bot-Fixes mit einem Test belegen.
  - L30 (bekannte Art): Neue Pending-Filterung (booked_raw_transactions) ohne den später auf main ergänzten Karten-Vormerkungs-Filter (unidentified_hold?). Prüffrage: Nach jedem main-Merge eigene Kopien von Filterregeln mit den Originalstellen abgleichen.
  - L26 (bekannte Art): Gleichstand im OPBD wurde entschieden und geloggt, bevor die Frische-Prüfung ihn verwarf. Prüffrage: Seiteneffekte (Logs) erst nach der endgültigen Auswahl.
  - L29 (neu sichtbar): Verifizierungs-Flag am Provider-Konto statt am Anker; nach Neu-Verknüpfung vertraute es einem fremden Anker. Prüffrage: Flags, die einen Zustand eines anderen Objekts beschreiben, an dessen Lebenszyklus binden (oder Zeitstempel prüfen).
  - L8 (bekannte Art): Debug-Warnung bei jedem Sync ohne Änderungsprüfung. Prüffrage: Wiederkehrende Provider-Warnungen nur bei Änderung loggen (Muster Account::Syncer#report_anchor_dated_away_from_holdings).
  - L1 (bekannte Art, CodeRabbit auf Fork 148): Ein neuer JSONB-Filter (`NOT (locked_attributes ? 'excluded')`) auf einer nullable Spalte schließt NULL-Zeilen stillschweigend aus. Prüffrage: Bei jedem neuen Filter auf jsonb/nullable Spalten `COALESCE` oder NOT NULL prüfen; den geteilten Concern nur anfassen, wenn alle Aufrufer NULL auch in Ruby vertragen.
- 20.10.2026, Fork #54 (manuelle Kontosortierung, Umbau auf sortable-list), /code-review max vor Upstream-Freigabe:
  - L21 (bekannte Art): Dritte Kopie der Zieh-Logik, obwohl main inzwischen einen gemeinsamen Controller hat. Prüffrage: Vor dem Upstream-PR nach jedem main-Merge suchen, ob main für eigene Hilfs-Controller inzwischen eine gemeinsame Basis hat.
  - L12 (neu sichtbar): Sortiermodus schaltete nur `draggable` der Zeile, `dragstart` von Kind-Elementen (Logo-Bild, Textauswahl) blubberte trotzdem zum Zieh-Handler. Prüffrage: Bei Zieh-Handlern prüfen, ob `event.currentTarget.draggable` gilt; Bilder und Auswahl sind von sich aus ziehbar.
  - L4 (bekannte Art): Gespiegelte Listen (gleiche Gruppe in mehreren Tabs) hatten je eine eigene Speicher-Warteschlange; Speichern aus zwei Tabs konnte überholen. Prüffrage: Eine Warteschlange je Speicherziel (URL), nicht je Controller-Instanz.
  - L12 (neu sichtbar): Aktiv-Klasse (bg-surface-inset) verlor gegen bg-transparent der Outline-Variante (gleiche Spezifität, spätere Regel). Prüffrage: Zustandsklassen auf DS-Buttons per Varianten-Präfix (aria-pressed:) setzen und im gebauten CSS prüfen.
  - L12 (bekannte Art): Stimulus-Zustand (Sortiermodus) nicht in connect() zurückgesetzt; aus dem Turbo-Seitencache wiederhergestellte Seite zeigte Leiste ohne Griffe. Prüffrage: Inline gesetzte Zustände in connect() neu anwenden.
  - L11 (bekannte Art): Handgebauter Griff (span role=button) statt DS::Button wie in der Regelliste; Fokusring ohne Dunkelmodus. Prüffrage: Gleiche Bedienelemente wie in bestehenden Listen über dieselbe DS-Komponente.
- 20.10.2026, Fork 40 → Upstream-Branch claude/project-thread-2bmqc3 (Auto-Buchung + „Jetzt buchen“, ohne „Wiederholen“), /code-review max und /security-review vor dem Upstream-PR, behoben vor PR:
  - L2 (bekannte Art, security-review): Das Einschalten der Auto-Buchung eines Transfers prüfte Schreibrecht aufs Zielkonto, spätere Änderungen (Betrag, Rhythmus, Fortsetzen, Termin-Betrag/Snooze/Reopen) nur das Quellkonto. Ein Nutzer mit Nur-Lese-Freigabe aufs Ziel konnte so steuern, was nachts dort gebucht wird. Prüffrage: Schreibt ein Hintergrundjob später in ein Konto, braucht jede Aktion, die Inhalt oder Zeitpunkt dieser Buchung bestimmt, dasselbe Schreibrecht wie die Buchung selbst, nicht nur der Schalter.
  - L2/L29 (neu sichtbar): „Verwerfen“ löschte beide Beine eines Transfers, auch wenn der Transfer-Matcher die selbst gebuchte Einzelbuchung später mit einer fremden Kontobuchung gepaart hatte. Prüffrage: Beim Löschen „mitgehender“ Datensätze prüfen, ob sie wirklich vom eigenen Vorgang stammen, nicht nur heute verknüpft sind.
  - L4 (bekannte Art): Bestätigen/Verwerfen verzweigten vor dem Lock auf einem veränderlichen Flag (pending_review); ein zweiter Klick oder veralteter Tab lief in den Matcher-Pfad und machte aus der Auto-Buchung eine Nutzer-Zahlung bzw. eine Match-Ablehnung. Prüffrage: Zweige nach dem unveränderlichen Merkmal (source), Zustand erst unter dem Lock prüfen.
  - L10 (bekannte Art): Eignungsregeln standen dreifach (Modell-Validierung, Controller can_post_now?, Drawer-ERB) und liefen auseinander (Währung fehlte im Drawer, Nachtlauf prüfte Währung/Festbetrag nicht). Prüffrage: Eine Modell-Prädikat-Methode, die Validierung, Job und Ansicht gemeinsam nutzen.
  - L1 (neu sichtbar): Änderung am Konto (Währung) ändert keine Spalte der Serie, daher lief die Validierung nie; der Job buchte in falscher Währung. Prüffrage: Hängt eine Regel an Werten eines anderen Datensatzes, im Job zur Laufzeit erneut prüfen.
  - L8 (bekannte Art): Money::ConversionError aus Transfer::Creator wurde in „Jetzt buchen“ zum 500. Prüffrage: Jeder neue Klickpfad, der Fremdwährung umrechnet, braucht ein Verhalten ohne Kurs.
  - L30 (neu sichtbar): Die Review-Liste zeigte vorläufige Buchungen nur für Termine, die die Übersicht ohnehin listet (keine Einnahmen, Transfers, Vormonat); sie blieben unbestätigt. Prüffrage: Neue Einträge in eine bestehende Liste: Filter der Liste gegen alle Typen des neuen Eintrags durchspielen.
  - L13 (bekannte Art): Re-Generierung ließ gestempelte Termine als Waisen stehen, wenn sich der Rhythmus änderte (doppelte Fälligkeit). Prüffrage: Beim Schützen von Zeilen vor einem Neuaufbau prüfen, ob die geschützte Zeile im neuen Plan noch existiert; sonst Merkmal übertragen statt Zeile behalten.
  - L14 (bekannte Art): before_destroy-Abfrage für jede gelöschte Buchung, obwohl nur selbst gebuchte (idempotency_key „recurring-…“) betroffen sein können. Prüffrage: Callbacks auf Entry mit Bedingung, die ohne Query entscheidet.
  - L30 (bekannte Art, Codex auf upstream PR 4340): Das Aufräumen hing an einem after_save, aber der Rake-Task `simplefin:pending_restore` schließt per `update_all` wieder ein und überspringt Callbacks. Prüffrage: Hängt eine Folgeaktion an einem Callback, alle `update_all`/`update_columns`-Wege auf dieselbe Spalte suchen (auch lib/tasks).
- 20.10.2026, upstream PR 4341 (manuelle Kontosortierung), Reviews nach dem PR, behoben in 37bb4f367:
  - L1 (bekannte Art, CodeRabbit): Der Cache-Schlüssel der Konto-Seitenleiste enthielt die neue Sortier-Einstellung nicht; ein Wechsel der Sortierung zeigte bis zum 12h-Ablauf die alte Reihenfolge. Prüffrage: Bei jeder neuen Einstellung, die gecachtes HTML verändert, den Cache-Schlüssel des Fragments mitprüfen und einen Test schreiben, der den Schlüsselwechsel zeigt.
  - L12 (neu sichtbar, Codex): Ein Sync-Toast-Refresh (Turbo-Morph) verwarf eine per Tastatur gegriffene, noch nicht gespeicherte Verschiebung. Prüffrage: Hat ein Bedienelement einen Zwischenzustand, der erst beim Loslassen speichert, muss der Auto-Refresh ihn als Interaktion erkennen (hier `[aria-grabbed='true']` in `#userIsInteracting`).
  - L12 (Folgebefund, CodeRabbit auf 37bb4f367, behoben in 5d30308e6): Die Sperre prüfte nur, ob das fokussierte Element in der gegriffenen Zeile liegt; nach Fokuswechsel oder Touch-Ziehen (Fokus auf body) griff sie nicht. Prüffrage: Zustände, die ein Refresh schützen soll, im ganzen Dokument suchen, nicht über den Fokus.
- 20.10.2026, upstream PR 4339 (Kontonummern/IBANs maskieren), Reviews nach dem PR, behoben in 2ac7cfb9a, f3f326a5d, 6bcca33da:
  - L5 (neu sichtbar, Codex): Spalte im selben Release gelöscht, in dem der Code aufhört, sie zu schreiben; bei Rolling Deploy (Helm, Worker nach Web) schreiben alte Worker sie noch, Syncs scheitern. Prüffrage: Spalten-Drop immer zweistufig: erst ignored_columns + kein Schreiben, Drop erst im Folge-Release.
  - L14 (bekannte Art, Codex): Daten-Migration lud jede Provider-Tabelle komplett und fragte je Zeile die verknüpften Konten ab. Prüffrage: Backfills mit Keyset-Batches und Join statt Query pro Zeile.
  - L13 (bekannte Art, Codex): Maskierungsregel (Schlüssel-Erkennung, Fio-Bankcode) lag im TransactionsHelper, Akahu-Normalisierung dreifach in ERB. Prüffrage: Datenschutz-/Fachregeln in Model/PORO, View ruft nur eine Methode.
  - L4 (bekannte Art, CodeRabbit): Migration las notes und schrieb per id zurück; parallele Änderung oder Sperre dazwischen wäre überschrieben worden. Prüffrage: UPDATE nach SELECT in Migrationen mit dem gelesenen Wert und den Sperrbedingungen absichern.
  - L1 (bekannte Art, CodeRabbit): Regex für angehängte Mercury-Details erkannte jeden Hash-Text, nicht nur Mercurys details-Schlüssel. Prüffrage: Aufräum-Muster auf die bekannten Schlüssel des Fremdformats beschränken, Gegentest mit ähnlichem Fremdtext.
  - L10 (bekannte Art, CodeRabbit): dieselbe Akahu-Kontonummer maskierte in Notizen anders (Bindestriche entfernt) als in den Details. Prüffrage: Eine Maskierungsregel, alle Anzeigeorte über dieselbe Methode mit denselben Optionen.
  - L3 (bekannte Art, CodeRabbit): Namens-Bereinigung ersetzte die volle Nummer nur als generierte Endung; umbenannte Namen mit der Nummer an anderer Stelle blieben offen. Prüffrage: Bei Datenschutz-Bereinigungen nach dem sensiblen Wert selbst suchen, nicht nach dem Format, in dem er entstand.
- 20.10.2026, Fork #151 (sortable-list: Pinch, Text-Drag, Selbst-Drop, Offline-Speicherfehler), eigenes /code-review vor dem PR, behoben vor dem ersten Push:
  - L6 (bekannte Art): Rücksetzen der Reihenfolge per DOM-Verschiebung nahm dem gegriffenen Element den Fokus. Prüffrage: Nach jedem programmatischen Verschieben von DOM-Knoten prüfen, ob der Fokus noch dort ist, und ihn zurückgeben.
  - L6 (neu sichtbar): Gleicher Text in eine aria-live-Region gesetzt wird beim zweiten Mal nicht angesagt. Prüffrage: Live-Region erst leeren, Text im nächsten Frame setzen.
  - L6 (neu sichtbar): Pinch-Schutz nur am Element; ein zweiter Finger außerhalb lief am Handler vorbei. Prüffrage: Mehrfinger-Gesten über einen touchstart-Listener am document (capture, passive) erkennen, nicht nur am gebundenen Element.
  - L4 (bekannte Art): Fehler-Toast wurde je Fehlversuch gestapelt, Rücksetzen bewegte alle Karten (Charts verbinden sich neu). Prüffrage: Wiederholbare Fehlermeldung vorher entfernen; Rollback nur die Elemente bewegen, die falsch stehen; Speichern nur bei tatsächlich geänderter Reihenfolge.
- 20.10.2026, upstream 4344 (Codex P2, behoben in a30d96a):
  - L1 (bekannte Art): Anker-Stufe ließ Buchungen ohne verwertbares Datum still weg, statt sich zu enthalten; eine undatierte Abbuchung konnte den falschen Kandidaten bestätigen. Prüffrage: Bei Abgleich-Rechnungen führt jeder unbekannte Eingangswert (Datum, Betrag) zum Enthalten, nie zum Weglassen.
  - L10 (bekannte Art): Eigene Datumslogik (Date.parse) statt der Processor-Logik (Zeitzone der Familie); um Mitternacht abweichende Tage. Prüffrage: Dieselbe Größe (Buchungsdatum) über dieselbe Methode berechnen, notfalls die vorhandene als Klassenmethode herausziehen.
- 20.10.2026, Fork-PR „Speichern und Sperren atomar“ (Branch claude/project-thread-w6kkcd), eigenes /code-review max vor dem PR, behoben in 7a4887bd6:
  - L4 (bekannte Art): Ein Transaktions-Helper beendete den Block bei Fehlschlag mit `next false`; die äußere Transaktion committete, und das innere `update` (joined) konnte seinen Rollback nicht durchsetzen. Tags, die `tag_ids=` schon geschrieben hatte, blieben trotz 422 gespeichert. Prüffrage: Ein Helper, der fremde Saves in eine Transaktion legt, muss bei false `ActiveRecord::Rollback` werfen, nie nur einen Wert zurückgeben.
  - L4 (neu sichtbar): Neue Zeilensperren (FOR UPDATE) kehrten die Sperr-Reihenfolge um: Saves schreiben erst transactions, dann entries (has_one touch); der neue Weg sperrte erst entries. Ergebnis: echter Deadlock mit Regeln/KI-Kategorisierung. Prüffrage: Vor jeder neuen Zeilensperre die Reihenfolge der vorhandenen Schreibwege per SQL-Log ermitteln und dieselbe Reihenfolge nehmen; Race-Test mit zwei Verbindungen.
  - L1 (bekannte Art): `lock!` (reload) wirft RecordNotFound, wenn der Nutzer die Zeile zwischen Laden und Sperren löscht; im Sync bricht das den ganzen Stapel ab. Prüffrage: Jedes neue `lock!`/`reload` in Sync-Pfaden braucht ein Verhalten für „inzwischen gelöscht“.
  - L1 (neu sichtbar): `lock_saved_attributes!` liest `saved_changes`; jeder Save davor (Tags, `lock_attr!`) ersetzt sie. Bulk-Edit, API-Update und Assistant sperrten so die Kategorie nicht, wenn Tags mitgeändert wurden. Prüffrage: Zwischen Save und `lock_saved_attributes!` darf kein weiterer Save desselben Datensatzes liegen.
- 20.10.2026, upstream PR 4346 (Notiz-Aktionen), Codex P2, behoben in 2affeb90b und b126e19de:
  - L4 (bekannte Art): Anhängen las die Notizen, verglich und speicherte ohne Sperre; eine Bearbeitung dazwischen (auch mit Sperre der Notizen) wurde überschrieben. Prüffrage: Jedes Lesen-Ändern-Schreiben eines Feldes, das Personen parallel bearbeiten, unter Zeilensperre mit Reload.
  - L1 (neu sichtbar): `entry.with_lock` liefert auf Entry still nichts, weil `Entry#transaction` der Delegated-Type-Leser ist und den Block ignoriert; erst ein Test mit veraltetem Objekt zeigte es. Prüffrage: Auf Entry `Entry.transaction { entry.lock! … }` statt `with_lock`/`entry.transaction do`; jede neue Sperre mit einem Test belegen, der ohne sie rot ist. Zusätzlich `RecordNotFound` aus `lock!` abfangen (gelöscht seit dem Laden).
- 20.10.2026, upstream PR 4347 (Regeln sofort anwenden), Codex 1× P1, 2× P2, CodeRabbit 6× Minor, behoben in 2f9cfd929:
  - L2 (bekannte Art, Codex P1): Der Sofort-Lauf hing an „Update erfolgreich“, nicht an „etwas geändert“; ein Update, dessen Felder die Rechteprüfung komplett herausfilterte, startete trotzdem familienweite Regeln (KI, Transfers). Prüffrage: Folgeaktionen eines Edits an die tatsächliche Änderung koppeln (Snapshot vorher/nachher inkl. Tags aus der DB), nie an den Erfolg von `update`.
  - L10 (bekannte Art, CodeRabbit 6×): Jeder Auslöser (Web, Tags, Bulk, Kategorisieren, API, Assistent) prüfte „geändert“ anders oder gar nicht; `bulk_update!` liefert die Auswahlgröße, nicht die Zahl der Änderungen. Prüffrage: Eine gemeinsame Änderungsprüfung (`Entry#rule_input_snapshot`, Block von `bulk_update!`) für alle Wege.
  - L14 (bekannte Art, Codex P2): Die Einschränkung auf die geänderten IDs kam erst nach `matching_scope`, das Regex-Treffer schon familienweit auflöst. Prüffrage: Filter, die eine teure Auflösung begrenzen sollen, vor die Auflösung reichen (Parameter statt nachträgliches where).
  - L12 (bekannte Art, Codex P2): Der Toast kam sofort, auch wenn KI-Aktionen noch als Job liefen; Auto-Refresh zeigte das alte Ergebnis, später kam kein Hinweis. Prüffrage: Hinweise auf ein Ergebnis erst senden, wenn alle asynchronen Teile fertig sind (hier RuleRun#complete_job!).
  - L1 (Folgebefund, CodeRabbit Major auf 2f9cfd929, behoben in 649d127da): Der neue Toast-Broadcast lief in RuleRun#complete_job! innerhalb von AutoCategorizeJob; ein Fehler dort ließ den Job scheitern und die KI-Arbeit wiederholen. Prüffrage: Benachrichtigungen, die in fremden Jobs nach getaner Arbeit laufen, immer best-effort (rescue + Log).
- 20.10. (Fork 155 Händlerliste merkt Listenzustand, eigenes /code-review vor dem PR):
  - L1-Art (neu formuliert): Zustand, der bei GET in die Sitzung geschrieben und später per Redirect wiederholt wird, muss vor dem Speichern gültig sein. Eine Seitenzahl 0/„abc“ hätte Pagy::VariableError dauerhaft bei jedem Besuch ausgelöst. Prüffrage: Was passiert, wenn ein ungültiger Wert gespeichert und bei jedem Besuch wieder abgespielt wird?
  - Turbo-Prefetch (bekannte Art, vgl. InsightsController#prefetch_request?): GET-Seiteneffekte (Sitzung schreiben, Zähler) feuern schon beim Hover über Links. Prüffrage: Schreibt der GET etwas? Dann Prefetch-Anfragen (X-Sec-Purpose/Sec-Purpose) ausnehmen und testen.
- 20.10. (Fork 156 Regel-Aktion mit Provider-Händlern, eigenes /code-review vor dem PR):
  - L2/L6 (neue Art): Optionslisten, die auf den Betrachter gescopt sind (accessible_by), lassen einen gespeicherten Wert fehlen, den ein anderes Mitglied gesetzt hat. Das Select fällt still auf die erste Option zurück, und Speichern überschreibt den Wert. Prüffrage: Kann der gespeicherte Wert in der gescopten Liste fehlen? Dann den gespeicherten Wert anhängen (hier Rule::Action#options + ActionExecutor#option_for) oder bewusst ablehnen.
  - L14 (bekannte Art): Neue Optionsliste per pluck aller merchant_ids gebaut, die je Regel zweimal auf der Regelliste lief. Prüffrage: Listen, die pro Zeile einer Liste gebaut werden, als Subquery statt pluck + IN-Liste.
  - L2 (bekannte Art): Umwandeln/Zusammenführen von Händlern ließ Regeln auf die alte ID zeigen; der nächste Regellauf machte die Umwandlung rückgängig. Prüffrage: Wenn Datensätze umgehängt werden, auch Referenzen in Regeln (Bedingungen inkl. Untergruppen, Aktionen) mitziehen.
- 20.10. (Fork 157 Händler bei Split-Buchungen, eigenes /code-review vor dem PR):
  - L1 (Altdaten): Weitergabe vom Eltern- an Kind-Datensätze nur über „gesperrt“ zu entscheiden hätte bestehende, ungesperrte Abweichungen (Import, Regeln) überschrieben. Prüffrage: Gibt es Altdaten ohne die neue Markierung? Dann zusätzlich am alten Wert vergleichen (z. B. merchant_id_before_last_save) statt Backfill.
  - L14 (Callback-Kosten): Ein after_update auf einem häufig geänderten Feld lief für jede Transaktion mit Entry-Load plus Kinder-Abfrage. Prüffrage: Wie oft feuert der Callback (Regeln, Sync, Bulk)? Auf eine Abfrage reduzieren.
  - L14 (teure Prüfmenge): Zum Prüfen weniger IDs nicht family.available_merchants_for (scannt alle Transaktionen) nehmen, sondern die kleinste gültige Menge (Merchants der eigenen Kinder + Familien-Merchants).
  - L6 (Turbo): Ändert eine Aktion per Callback auch andere sichtbare Zeilen, müssen deren Zeilen im turbo_stream mit ersetzt werden.
- 21.10.2026 (PR-Check, Review neuer Heads, behoben in res-Ständen):
  - L17/L3 (neu sichtbar, upstream 4344): Duplikatsperre las `metadata->>'fingerprint'` direkt in SQL; der offene eigene PR 3833 verschlüsselt `DebugLogEntry.metadata`, danach liefert die SQL-Abfrage NULL und die Sperre greift nie. Kein Textkonflikt, nur ein Widerspruch zwischen zwei eigenen PRs. Prüffrage: Liest der Diff ein Feld per SQL (jsonb-Operator, where auf Wert), das ein anderer offener PR verschlüsselt? Dann über das Modell lesen.
  - L26 (bekannte Art, upstream 4341): Manuelle Sortierung mit Name als letztem Schlüssel; gleichnamige Konten ohne Position sprangen, weil die Eingabe kein ORDER BY hat. Prüffrage: Jede Sortierung endet auf einem eindeutigen Schlüssel (id).
  - L11 (bekannte Art, upstream 4184): `data-turbo-confirm` als Hash ohne `confirmText` zeigt den hart codierten Knopf „Confirm“ in jeder Sprache. Prüffrage: Bestätigungen über `CustomConfirm.new(...).to_data_attribute` bauen.
  - L11 (bekannte Art, upstream 4340): Neue Keys nur in en/de, obwohl die Nachbar-Keys desselben Abschnitts in 14 Sprachen übersetzt sind; der Hinweis erschien englisch direkt unter übersetztem Text. Prüffrage: Neue Keys in jede Locale, die den Nachbar-Key schon hat.
- 21.10. (Fork 156, CodeRabbit auf 6ec888a, behoben in a83b7ae):
  - L1 (bekannte Art, Major): Export schrieb Provider-Händler in Regeln mit value_ref, der Import löste sie aber nur per Name über family.merchants auf und legte einen neuen FamilyMerchant an; die Buchungen zeigten auf den wiederverwendeten ProviderMerchant. Prüffrage: Löst der Import Referenzen über dieselbe ID-Zuordnung (id_mappings) auf wie die Datensätze, auf die sie zeigen?
  - L2 (Folgebefund, Minor): Der Fix für das Regel-Formular (gespeicherten Händler behalten) fehlte im KI-Regelwerkzeug; Ersetzen der Aktionen lehnte den gespeicherten Händler ab. Prüffrage: Wenn ein Weg für gescopte Optionen repariert wird, alle anderen Wege mit derselben Validierung (Assistant/MCP, API, Import) mitziehen.
- 21.10. (Fork 154, Claude-Review auf f002b47, behoben in 1d29cac):
  - L4 (bekannte Art, Unique-Kollision): Beim Zusammenführen kollidierender Positionen wurde die external_id der Quellzeile auf die Zielzeile kopiert, bevor die Quellzeile gelöscht war; der Unique-Index (account_id, external_id) lehnte das ab (vorher RecordInvalid, nach dem Wechsel auf update_columns RecordNotUnique). Prüffrage: Wird ein eindeutiger Wert von Zeile A auf Zeile B übertragen, die A ersetzt, erst A löschen, dann B schreiben.
- 21.10. (Fork 150, Claude-Review auf c0ee7c5 und /code-review max, behoben in e28a726):
  - L2 (bekannte Art): Die Zielkonto-Prüfung für auto-buchende Transfers stand nur in den Web-Pfaden; PATCH /api/v1/recurring_transactions/:id und das Assistent-Werkzeug update_bill prüften nur das eigene Konto. Prüffrage: Neue Rechte-Regel als Modell-Prädikat bauen und per grep alle Wege (Web, API, Assistant/MCP) darauf umstellen.
  - L10/L2 (neue Art, Doppelbuchung): Der nächtliche Poster mied nur Termine mit vorhandener Zuordnung, aber die Zuordnung „Buchung von Hand ↔ Termin“ macht der Matcher, der bei Familien ohne Bank-Sync im Nachtjob nie lief. Prüffrage: Hängt ein Schutz an Daten, die ein anderer Prozess erzeugt? Dann prüfen, ob dieser Prozess auf jedem Weg vorher läuft.
  - L4 (bekannte Art): Unter der Termin-Sperre wurden Schalter und verschobenes Fälligkeitsdatum nicht neu geprüft; eine Pause oder ein Snooze während des Laufs wurde überbucht. Prüffrage: Nach lock! alle Bedingungen erneut prüfen, die vor der Sperre gelesen wurden, und abgeleitete Werte (Datum) erst danach berechnen.
  - L8 (bekannte Art): Ein neuer familienweiter Schritt (Matcher) stand außerhalb des per-Serie-rescue; ein Fehler hätte alle Serien gestoppt, ohne DebugLogEntry. Prüffrage: Steht ein neuer Schritt außerhalb vorhandener Fehlergrenzen, eigene Grenze mit DebugLogEntry.capture und sicherem Ausgang.
  - L2 (Folgebefund, /security-review, behoben in Folge-Commit): Zahlung entfernen und Vorschlag ablehnen öffnen den Termin ebenfalls wieder, prüften aber das Zielkonto nicht, anders als reopen/snooze. Prüffrage: Bei einer Regel „wer X auslöst, braucht Recht Y“ alle Aktionen suchen, die X indirekt auslösen (hier: Termin wieder öffnen).
- 21.10. (upstream 4339 Maskierung, jjmata + PR-Check + eigenes /code-review, behoben in 0e0c695de bis a925a76f5):
  - L3 (neue Art, Maskierung): „Alles unter einem Nummern-Schlüssel maskieren“ hat Namen und Kartenmarken unlesbar gemacht; die erste Korrektur (nur number/no/value maskieren) hätte Nummern unter anderen Keys oder eine Ebene tiefer offengelegt. Prüffrage: Beim Lockern einer Maskierung Standard „maskieren“ beibehalten und nur bekannte beschreibende Felder freigeben (Allowlist), mit Test für beide Richtungen.
  - L5/L10 (bekannte Art, Daten-Migration): `gsub(identifier, …)` ohne Wortgrenze verändert längere Zahlen, die die Nummer enthalten. Prüffrage: Ersetzungen in Bestandsdaten immer verankern (`(?<![[:alnum:]])…(?![[:alnum:]])`) und einen Test mit „enthält die Nummer“ schreiben.
  - L1 (Altdaten): Neue Importe maskierten Akahu-Notizen, der Bestand nicht (für Mercury gab es eine Migration). Prüffrage: Ändert ein PR, was ein Import in Freitext schreibt, braucht jeder Anbieter eine Bestands-Migration oder eine begründete Ausnahme. Den Wert dafür aus den gespeicherten Rohdaten nehmen (hier extra.akahu.other_account) statt per Regex zu raten.
- **21.10.2026, upstream PR 4338 (Sparklines), Maintainer-Frage, Owner-Vorgabe:** neue Lektion L34 (Funktion vorher auf main und nachher sichtbar prüfen). L7 geschärft: Ein Systemtest für ein Diagramm prüft das gezeichnete Element (`svg path`), nicht nur geladenes Markup.
- **21.10.2026, Fork PR 160 (Rückfrage bei Entsperren/Zurücksetzen im Holding-Drawer), /code-review high:** L6-Prüffrage aus upstream 4184 hat gegriffen: zwei weitere `turbo_confirm` auf `data-turbo=false`-Formularen in holdings/show (Unlock, Reset to provider), Aktion lief ohne Dialog. Behoben mit `turbo_frame: "_top"` + `CustomConfirm`. Neu (L7, Tests): `Account.any_instance.stubs(:linked?)` im Systemtest gilt für jedes Konto und verändert auch die Seite nach dem Redirect; stattdessen echten Zustand herstellen (Plaid-Fixture am Konto). Prüffrage: Stubbt ein Systemtest per any_instance mehr als den einen Datensatz, den er meint? Geprüft und verworfen: Same-URL-Redirect mit Morph lässt die Holdings-Liste nicht veralten (im Browser nachgesehen).
- 21.10. (upstream PR 4347 Sofort-Regeln, PR-Check 21.10. und /code-review max, behoben in e910027fc und 111d2855f):
  - L2 (neue Art, veraltete Formularwerte): Das Transaktionsfenster schickte beim Speichern eines Feldes alle Felder desselben Formulars mit; Werte, die eine Regel im Hintergrund gesetzt hatte (Kategorie, Name, Tags), wurden mit dem alten Stand überschrieben und gesperrt. Ebenso schickte die Tag-Auswahl die volle Menge. Prüffrage: Kann ein Hintergrundprozess (Job, Regel, Sync) Felder ändern, während ein Auto-Speichern-Formular offen ist? Dann je änderbares Feld ein eigenes Formular oder nur die Differenz senden; Textfelder auf „change“ statt „blur“.
  - L13 (bekannte Art): Der UI-Text versprach Sofort-Regeln für jede Änderung, obwohl Aufteilen, Überweisungen und Trade-Umwandlung nicht angeschlossen waren. Prüffrage: Jede Aufzählung im UI-Text gegen die Liste der tatsächlich angeschlossenen Wege prüfen.
  - L5 (bekannte Art): Migration älter datiert als die neueste main-Migration, Schema-Version nicht hochgezählt. Prüffrage: Vor jedem Upstream-Push den Zeitstempel gegen main prüfen.
- 21.10. (Fork 150, /code-review max auf c0ee7c5 und auf die eigene Runde 3, behoben in a2326cc..HEAD):
  - L31 (Zeitbezug, bekannte Art): „Zeile vor Fälligkeit angelegt“ verglich `created_at::date` (UTC) mit dem lokalen Fälligkeitsdatum; östlich von UTC doppelte Buchung, westlich fälschlich zurückgehalten. Prüffrage: Jeder Vergleich Zeitstempel ↔ Kalenderdatum in der Zeitzone der Familie.
  - L21 (Ursache statt Symptom): Die erste Regel gegen Doppelbuchung nach Planänderung (nur „nachträglich angelegt“) traf den Hauptfall (Tag innerhalb eines schon gebuchten Monats verschoben) nicht. Prüffrage: Den vom Nutzer beschriebenen Fall als Test nachstellen, nicht nur die Variante aus dem Befund.
  - L1 (bekannte Art): Beim Behalten statt Neuanlegen von Zeilen (gebuchte Termine beim Neuaufbau) blieben abgeleitete Spalten (Währung) alt, und „beendet“ wurde wie „pausiert“ behandelt. Prüffrage: Wer eine Zeile behält statt neu zu bauen, setzt alle Spalten, die der Neubau gesetzt hätte, und unterscheidet jeden Status.
  - L1 (Export/Import): Schutz hing an einem Schlüssel (idempotency_key) und einem Stempel (auto_posted_at), die der Export nicht mitnimmt. Prüffrage: Hängt eine Regel an Spalten, die Export/Import verliert? Dann an die mitexportierte Spalte binden oder beim Import setzen.
  - L8: `params[:x].present?` als Boolean; `x=0` zählte als wahr. Prüffrage: Boolean-Parameter mit ActiveModel::Type::Boolean casten.
  - L2 (Folgebefund /security-review, behoben in b112c2e): Überspringen und „bezahlt“ eines Termins verhindern die Buchung ins Zielkonto, prüften das Zielkonto aber nicht (Owner: auch Pausieren wirkt aufs Zielkonto). Prüffrage: Zählt bei „wer X beeinflusst“ auch das Verhindern von X? Dann gleiche Prüfung.
- 21.10. (Fork Regel-Gruppen, Branch claude/project-thread-yqdxpg, /code-review max auf 2a851b6, behoben in 7b273c5):
  - L1 (neue Art, CSV): Ruby-CSV füllt bei Zeilen mit mehr Feldern als Kopfzeilen die Header mit nil auf; der Index „vom Ende gezählt“ (group_index - headers.size) traf dann das falsche Feld. Prüffrage: Positionsrechnung über CSV-Felder gegen `headers.compact.size` und mit einem Test für eine aufgespaltene Altzeile.
  - L2 (bekannte Art, verschluckte Fehler): Ein über ein Formularfeld neu gebautes Objekt (Gruppe aus „neue Gruppe“) wurde bei ungültigem Namen still verworfen. Prüffrage: Fehler eines nebenbei gebauten Datensatzes auf das Formularfeld kopieren.
  - L8 (bekannte Art): Eine fremde oder nicht existierende ID in einem belongs_to-Parameter lief auf den Fremdschlüssel (500). Prüffrage: `x_id.present? && x.nil?` als Validierungsfehler melden.
  - L4 (bekannte Art, Unique-Rennen): find_or_create_by! auf eindeutigem Namen im Import; Formularweg ohne Rettung bei RecordNotUnique. Prüffrage: `find_by || create_or_find_by!` und im Controller einmal neu speichern.
  - L10 (neue Art, Laufzeit): Jede Gruppenänderung schrieb alle Positionen neu (normalize!); ein Import mit vielen Regeln wurde quadratisch. Prüffrage: Positionen lokal verschieben (nur Einträge nach der Einfügestelle +1).
  - L11/L13 (bekannte Art): Suche ließ Freitext-Aktionen weg (Optionen nil vs. leer verwechselt); Modellnamen und Attribute ohne Übersetzung.
  - DS (bekannte Art): Handgebaute select_tag-Filter und Klappgruppe statt DS::Select und DS::Disclosure. Prüffrage: Vor jedem Formular-Element und Aufklapp-Muster app/components/DS durchsehen.
  - L1 (Daten): „Alle Regeln löschen“ ließ leere Gruppen zurück. Prüffrage: Massenlöschen auf neue abhängige Tabellen erweitern.
- 21.10.2026, upstream PR 3098 (Marktdaten-Zeitplan), Maintainer-Review jjmata, behoben:
  - L8 (bekannte Art): Fehler des neuen Marktdaten-Zeitplans (Speichern in den Einstellungen, Cron-Job beim Sidekiq-Start) landeten nur im Rails-Log. Prüffrage: Führt der Diff neue Fehlerpfade ein, die erklären, warum Kurse/Syncs ausbleiben? Dann zusätzlich DebugLogEntry.capture. Ein Logging-Helfer, der in rescue-Blöcken (v. a. Startup-Hooks) läuft, darf selbst nie werfen, auch nicht beim Zusammenbauen der Metadaten (Setting-Lesen vor dem capture-Rescue).
- 21.10.2026, upstream PR 4418 (Rückfragen im Holding-Drawer), Codex P1, behoben in b8e196d:
  - DS (bekannte Art): Der Diff fasste zwei handgebaute button_to-Knöpfe an (nur Formular-Attribut und Bestätigung), stellte sie aber nicht auf DS::Button um. Codex bewertet das upstream mit Verweis auf AGENTS.md als P1. Prüffrage: Ändert der Diff Zeilen in einem handgebauten Knopf, Dialog oder Badge, wird er auf die DS-Komponente umgestellt, auch wenn er vorher schon so war, samt gleichartiger Nachbarn im selben Block. „Minimaler Diff“ ist dafür kein Grund.
- 21.10.2026, upstream PR 3502 (Rechenleiste am Betragsfeld), Owner-Bugmeldung, behoben in 79ea55fa0:
  - DS/CSS (neue Art): `group-focus-within:` ohne Namen trifft jede `.group`-Vorfahrin; jede DS::Disclosure (jede DS::Dialog-Sektion) ist eine, daher erschien die Leiste beim Fokus auf den Namen. Prüffrage: Jede `group-*`-Variante in einer Partial/Komponente, die in fremden Containern landet, braucht eine benannte Gruppe (`group/name` + `group-*/name:`); Systemtest mit Fokus auf ein Nachbarfeld im Drawer. Nebenbefund: Ein per `display:none` verstecktes Element, das erst durch den Fokus sichtbar wird, ist per Tab nicht erreichbar, wenn zwischen Blur und Fokus kein Element der Gruppe fokussiert ist.
- 21.10.2026, IBAN-Serie (upstream PR 3510, feat/iban-foundation) und Verfügbarkeit (upstream PR 4017, feat/account-availability), Owner-Bugmeldung:
  - L13 (neue Art, Felder je Kontotyp): Ein neues Feld im gemeinsamen Formular `accounts/_form` erschien bei jedem Kontotyp, der dieses Formular nutzt: IBAN auch bei Fahrzeug, Sonstiges, Krypto und Bargeld; Verfügbarkeit beim Fahrzeug, aber nicht bei der Immobilie, weil die ein eigenes Reiter-Formular hat (Zufall statt Absicht). Prüffrage: Kommt ein Feld in `accounts/_form` (oder ein Parameter in `AccountableResource#account_params`), für jeden der Typen in `Accountable::TYPES` beantworten, ob es dort Sinn ergibt. Die Regel als Klassenmethode am Accountable ablegen (z. B. `supports_iban?`), nicht im ERB, und den Parameter für Typen ohne das Feld auch serverseitig verwerfen. Typen mit eigenem Formular (Immobilie) gesondert prüfen, damit Verhalten nicht zufällig auseinanderläuft.
- 21.10.2026, Kontogruppierung (upstream PR 4018, Branch feat/account-subgroups, Fork 53), zwei Owner-Bugmeldungen:
  - L13 (bekannte Art, Felder je Kontotyp, Gegenstück auf der Leseseite): Die Gruppierung nach Unterart oder Steuerart steckte Fahrzeug, Kreditkarte und Sonstiges in „Ohne Angabe“, obwohl deren Formular das Feld gar nicht anbietet; „Ohne Angabe“ verlangte also einen Wert, den man nicht eintragen kann. Zusätzlich zeigte die Regel „Ebene 2 immer anzeigen“ unter „Fahrzeug“ eine einzelne Zeile „Ohne Angabe“. Prüffrage: Gruppiert, filtert oder summiert der Diff nach einem Feld, für jeden Typ in `Accountable::TYPES` klären, ob das Feld dort existiert; „nicht vorhanden“ anders behandeln als „leer“ (hier: Kontotyp als Wert, doppelte Zwischenzeile weglassen). Auch abgeleitete Werte prüfen (Kreditkarte mit Anbieter-Unterart, HSA-Steuerart), damit nicht zwei gleichnamige Gruppen entstehen. Ersatzschlüssel als eigene Klasse, nicht als String-Präfix, damit kein Freitext ihn trifft.
  - L2/L13 (bekannte Art, Typen mit eigenem Formular): Das neue Feld „Eigene Gruppe“ stand nur in `accounts/_form`; die Immobilie nutzt beim Anlegen und Bearbeiten ein eigenes Reiter-Formular (`properties/_overview_fields`), dort fehlte es, obwohl der Controller den Parameter erlaubte. Prüffrage: Für jedes neue Kontofeld alle Formulare aufzählen (grep auf `accounts/form` und auf `styled_form_with model: @account`), Felder als gemeinsame Partial einbinden statt kopieren, und je Sonderformular einen Controller-Test, der das Feld im Formular findet.
- 22.10.2026, upstream PR 4339 (fix/encrypt-remaining-provider-identifiers), PR-Check-Review, behoben in ca6923a24:
  - L4/L5 (bekannte Art, Daten-Migrationen): Zwei Notiz-Migrationen arbeiten in Stapeln, liefen aber ohne `disable_ddl_transaction!` als eine Transaktion; ein Abbruch spät im Lauf verwarf alle schon maskierten Stapel und hielt Sperren bis zum Ende. Prüffrage: Jede Daten-Migration mit `in_batches`/`find_each` bekommt `disable_ddl_transaction!` und ist wiederholbar (idempotent).
  - L4 (bekannte Art, Lost Update): Die Migration, die Kontonummern aus Kontonamen maskiert, schrieb per UPDATE den berechneten Namen, ohne zu prüfen, ob der Name seit dem Lesen geändert wurde. Prüffrage: Ein UPDATE, das einen aus dem gelesenen Wert berechneten Wert schreibt, hat den gelesenen Wert in der WHERE-Bedingung.
- 22.10. (upstream PR 4347, PR-Check 22.10., behoben in Folge-Commit „Queue drawer tag saves“):
  - L4 (bekannte Art, Race): Die Tag-Auswahl brach die vorige Speicher-Anfrage per AbortController ab; der Server hatte sie aber oft schon angewendet, und die nächste Anfrage rechnete die Differenz gegen den alten Stand. Prüffrage: Wer Anfragen clientseitig abbricht, darf nicht annehmen, dass der Server sie nicht ausgeführt hat; bei Differenz-Protokollen Anfragen verketten statt abbrechen.
  - L13 (bekannte Art): UI-Text angepasst, die gleiche Beschreibung in swagger_helper/openapi.yaml nicht. Prüffrage: Bei Textänderungen nach dem alten Wortlaut in spec/ und docs/ greppen.
- 22.10.2026, upstream PR 3510 (IBAN-Basis), PR-Check 22.10., behoben in Folge-Commit auf feat/iban-foundation:
  - L3 (neue Art, Verschlüsselung umgangen): Die Enable-Banking-Übernahme schrieb die verschlüsselte Spalte accounts.iban über `enrich_attribute`; das protokolliert den Wert zusätzlich im Klartext in data_enrichments. Prüffrage: Wird ein verschlüsseltes Attribut über enrich_attribute(s), Audit-Logs, DebugLogEntry, Fehlermeldungen oder Exporte geschrieben? Dann einen Weg ohne Klartext-Kopie wählen und per Test prüfen, dass keine Protokollzeile entsteht; Altdaten in Protokolltabellen bedenken.
  - L2 (bekannte Art): Die neue Typ-Regel (supports_iban?) stand im Formular, aber nicht in Sync und Import; der Import zählte eine belegte IBAN bei Typen ohne IBAN als „skipped“. Prüffrage: Neue Typ-Regel per grep in allen Schreibwegen (Formular, API, Sync, Import) anwenden.
- 22.10.2026, upstream PR 4018 (Kontountergruppen), PR-Check-Befund auf fad52d4e0, behoben in 116065950:
  - L13 (bekannte Art): Eine Ersatz-Typgruppe (Ebene 1 Steuerart, Konto ohne Merkmal → „Fahrzeug“) mit Ebene 2 = Kontotyp zeigte eine Unterzeile, die den Gruppennamen wiederholt. Prüffrage: Bei Kombinationen von Ebenen auch die Ersatzgruppen durchspielen, nicht nur die regulären Werte.
- 22.10.2026, upstream PR 4191 (claude/project-thread-fbf35j), CodeRabbit Minor, behoben in c6c088046:
  - L2 (bekannte Art, Nebenwirkung ohne Änderung): Der Passwort-Reset beendete alle Sitzungen auch dann, wenn ein leeres Passwort gespeichert wurde und sich der Digest nicht änderte. Prüffrage: Hängt eine Nebenwirkung (Abmelden, Token widerrufen) an „Speichern erfolgreich“, prüfen, ob sich der auslösende Wert wirklich geändert hat (`saved_change_to_<attr>?`), wie es die Modell-Callbacks schon tun.
- 22.10.2026, upstream PR 4336 (fix/encrypt-remaining-provider-identifiers), CodeRabbit, behoben in 76a4fdecd:
  - L4 (bekannte Art, Lost Update): Der Verschlüsselungs-Backfill las eine Zeile und schrieb sie per update_columns zurück; ein App-Schreibzugriff dazwischen (neue last_psu_ip, DataCleanerJob löscht sie) wurde mit dem alten Wert überschrieben. Prüffrage: Ein Task, der Zeilen liest, umrechnet und zurückschreibt, liest und schreibt unter `with_lock` oder mit dem gelesenen Wert in der WHERE-Bedingung; Test mit einer Änderung zwischen Laden und Schreiben.
  - L1 (bekannte Art, CodeRabbit Major auf 8dba5cc51, behoben in a4542ce90): AccountSubgroup#total filterte nur exclude_from_reports, nicht included_in_finances?; Untergruppen-Summen ergaben nicht die Gruppensumme. Prüffrage: Neue Summen-Ebenen immer über denselben Zähl-Helper (ClassificationGroup.counted_accounts) wie die Ebene darüber, plus Test „Teilsummen = Summe“ mit geteiltem, nicht einbezogenem Konto.
- 22.10.2026, Fork PR 165 (claude/project-thread-g9cakl, Gruppen-Sparklines), /code-review vor dem PR, behoben vor dem ersten Push:
  - L1 (Datenrandfall große Mengen; Client bestimmt die Menge): Erste Fassung schickte die Konto-IDs der Gruppe in der URL; Folgen: URL-Längengrenze bei großen Gruppen, stille 500er-Kappung (Linie ≠ Summe), doppelte Frame-IDs über Tabs/Mobil. Prüffrage: Lazy-Frames für berechnete Gruppen schicken nur Schlüssel und bauen die Menge serverseitig mit demselben Helper wie die Ansicht nach; Frame-ID enthält Tab und Mobil (dom_id), Test „Frame-IDs eindeutig“.
  - L21 (Wiederverwendung): zweiter Sparkline-Controller kopierte Scope, Normalisierung und Cache-Key; jetzt gemeinsamer Concern AccountSetSparkline und Partial shared/_group_sparkline.
  - L1 (bekannte Art, Cache-Validator zu grob; CodeRabbit Minor, behoben in a564584f6): `stale?(etag:, last_modified: family.latest_sync_completed_at)` ließ einen Client mit nur If-Modified-Since nach Rechteänderung 304 bekommen. Prüffrage: Last-Modified nur, wenn es jede Änderung abdeckt, die die Antwort beeinflusst (Rechte, Freigaben); sonst ETag allein. Test mit nur If-Modified-Since.
- 22.10.2026, upstream PR 3510 (IBAN-Basis), Nachreview f649fa2f4, behoben in cc80921f6 (fix23/3510):
  - L7 (bekannte Art, Test ohne Trennschärfe): Der Test „keine IBAN-Übernahme auf ein Fahrzeug“ prüfte nur, dass die IBAN leer bleibt; das erzwingt Account#clear_unsupported_iban bei jedem Save ohnehin, der Test war ohne den neuen supports_iban?-Guard grün. Prüffrage: Gibt es eine zweite Schutzschicht (Callback, Validierung), die dasselbe Endergebnis erzwingt? Dann eine Nebenwirkung prüfen, die nur der neue Guard verhindert (hier: falscher DebugLogEntry aus der Konfliktprüfung).
  - L3/L1 (Altdaten, offen): Der Klartext-Weg über enrich_attribute lief vom 27.09. bis 22.10. im Fork-Branch production; dort können iban-Zeilen in data_enrichments liegen. Upstream main hatte den Weg nie. Prüffrage: Wird ein Klartext-Leck behoben, auch die eigenen Deployments prüfen, die den Zwischenstand liefen.
- 22.10. (upstream PR 4347, Review des Folge-Commits d60d2da48 „Queue drawer tag saves“, behoben in e9c69a857 auf fix23/4347):
  - L4/L8 (bekannte Art, Fehlerfall des Differenz-Protokolls): Die Warteschlange behob das Abbrechen, aber eine Anfrage, die serverseitig angewendet wurde und trotzdem scheiterte (500 beim Einreihen des Sofort-Regel-Jobs nach dem Speichern, verlorene Antwort), ließ savedIds auf dem alten Stand; das Zurücknehmen des Tags glich savedIds und wurde gar nicht gesendet, der Tag blieb gesperrt. Prüffrage: Bei Differenz-Protokollen (previous/next) für jeden Fehlerausgang einer Anfrage klären, ob der Server sie angewendet haben kann; unsichere Teile beim nächsten Speichern erneut als Änderung senden. Systemtest mit `Rule.stubs(...).raises.then.returns` und `page.server.reset_error!`.
- 21.–23.10.2026, Fork-PR-Job, behoben in den PR-Branches:
  - L1 (Eingabe/Encoding; Fork PR 142, 3000dae): `delete_prefix` mit BOM auf einer als Binärdaten gelesenen CSV-Zeile warf bei Nicht-ASCII-Zeichen Encoding::CompatibilityError (500). Dateiinhalte vor String-Operationen als UTF-8 lesen und scrubben.
  - L4 (Unique-Index-Reihenfolge; Fork PR 154, 1d29cac): external_id der Quellzeile wurde auf die Zielzeile kopiert, bevor die Quellzeile gelöscht war; der Unique-Index (account_id, external_id) lehnte ab. Erst löschen, dann übernehmen.
  - L8 (Zustand nach Turbo-Cache; Fork PR 137, fb09a50): Bestätigungsdialog übernahm beim Laden den aktuellen Text als Standard, nach Zurück-Navigation zeigte er die vorige Bestätigung. Zustand bei turbo:before-cache zurücksetzen.
  - L7 (N+1; Fork PR 161, 93b9f85): `rule.actions.count` löste trotz Preload pro Regel COUNT-Queries aus; `.size` nutzen und Query-Zahl im Test festhalten.
  - L4 (Fremdaufruf in Sperre; Fork PR 150, 6643b1e): Wechselkurs-Abruf lief innerhalb der gesperrten Transaktion; Provider-Abrufe vor Transaktion und Lock holen.
  - L1 (Cache-Validator; Fork PR 165, 17034f7): Antwort hing an der Turbo-Frame-ID, der ETag enthielt sie nicht (304 spielte den Body des ersten Frames ab). Alles, was die Antwort bestimmt (auch Request-Header), gehört in ETag oder Vary.
  - L7 (Test ohne Abdeckung; Fork PR 169, 0c2114c): Row-Cache ohne Tests; Cache-Hit, Invalidierung und Key-Bestandteile testen. Dazu L31: Doc-Kommentar zurück über die Methode.
  - L7 (Test prüft nur Nebensymptom; Fork PR 170, c1cc975): Mobil-Layout-Test prüfte nur Schalter und Menü, nicht den langen Namen und Chip, um die es ging. Bei Layout-Fixes das eigentlich überlaufende Element prüfen (Rechte Kante und scrollWidth ≤ clientWidth).
  - L6 (geteiltes Layout; Fork PR 170, c1cc975): flex-wrap in der Kopfzeile des Einstellungs-Layouts ließ umgebrochene Aktionen nach links springen, auf allen Einstellungsseiten; `ml-auto` hält sie rechts. Bei Änderungen an geteilten Layouts alle Nutzer der Stelle ansehen.
  - L6 (Kopfzeilen-Titel; Fork PR 170, deb0712): Beim Umbruch der Einstellungs-Kopfzeile blieb der Titel auf voller Breite; ein langer Dateiname (Kontoauszug) wurde abgeschnitten. In umbrechenden Flex-Zeilen jedes Textelement mit min-w-0 break-words versehen.
- 23.10.2026, Fork PR 171 (claude/project-thread-cuhjvv, Sortierung je Gruppierung), /code-review vor dem PR, behoben in 6ce3491de:
  - L4 (geteilte Liste, getrennt gespeichert): Die Untergruppen-Reihenfolge lag in einer Liste je Dimension, gespeichert wurde aber je Gruppe ohne Spiegelung; die veraltete Kopie einer anderen Gruppe überschrieb beim nächsten Speichern die Liste. Prüffrage: Was eine Speicherstelle teilt, muss auch dieselbe Speicher-Warteschlange und Spiegelung teilen, sonst je Liste getrennt speichern.
  - L1 (Altbestand bei neuer Ebene): Die neue Kontoreihenfolge je Gruppierung startete nach Namen und verwarf die schon gespeicherte Kontotyp-Reihenfolge. Prüffrage: Neue Sortierebene greift für noch nicht platzierte Einträge auf die bisherige Ordnung zurück.
  - L6 (verschachtelte Ziehlisten): dragend einer inneren Liste bubbelte zur äußeren und setzte aria-grabbed der per Tastatur gehaltenen Gruppe zurück. Prüffrage: Bei verschachtelten Listen jeden Drag-Handler (start, over, drop, end) auf „eigenes Element?“ prüfen.
  - L7 (Test ohne Trennschärfe): Untergruppen-Test erwartete die alphabetische Standardordnung. Gespeicherte Reihenfolge immer gegen die Standardordnung testen.
  - L21 (Wiederholung): dreifach kopierter sortable-list-Datenblock; jetzt Helper sidebar_sortable_list_data/item_data und Partial accounts/_sort_handle.
  - L6 (Grid ohne optionale Zeile; Fork PR 170, 6d47129a8): Regeln ohne Namen ließen im Grid eine leere erste Zeile; Platzierung und row-span an das Vorhandensein der optionalen Zeile koppeln. Bei Layouts mit optionalen Elementen jeden Fall (mit und ohne) im Screenshot prüfen.
- 23.10.2026, Fork PR 161 (claude/project-thread-yqdxpg, Filter als Popover), /code-review vor dem Push, behoben in fe4e2bb:
  - L6 (Radios im Suchformular): Enter auf einer Radio-Option löst implizites Absenden des GET-Formulars aus und lädt die Seite neu. Prüffrage: Neue Eingabefelder in einem Formular, das nur über ein Feld absenden soll, fangen Enter ab (keydown.enter → preventDefault).
  - L6 (Fokus nach Ausblenden): Der ✕-Knopf eines Filter-Badges blendet sein eigenes Badge aus, „Fertig“ schließt das Popover; der Fokus fiel jeweils auf body. Prüffrage: Versteckt eine Aktion das fokussierte Element, setzt sie den Fokus bewusst (hier zurück auf den Filter-Knopf).
  - L6 (nur Client-Zustand): Badges wurden nur per JS eingeblendet; ein Turbo-Morph setzt sie auf den Serverstand (versteckt) zurück. Prüffrage: Sichtbarer Zustand, der aus der URL folgt, wird serverseitig gerendert und vom Controller nur nachgeführt.
- 23.10.2026, Fork PR 172 (claude/project-thread-qim9n7, Budgets/Plan abschaltbar), /code-review vor dem PR, behoben in 08717dd:
  - L2 (Wege beim Abschalten einer Funktion): Budget-Seiten und API waren gesperrt, die Budget-Freigaben (Settings::BudgetSharesController) aber nicht. Prüffrage: Beim Abschalten einer Funktion alle Controller suchen, die ihre Daten schreiben, auch die unter settings/ und in der API.
  - L7 (datumsabhängiger Test): Der Insight-Test brauchte Ausgaben im laufenden Monat, die Fixture-Buchungen liegen aber 1–4 Tage zurück; an den ersten Tagen eines Monats wäre er rot gewesen. Prüffrage: Monatsbezogene Tests legen ihre Buchung selbst mit Date.current an.
  - L21 (Logik im View): Das Berichts-Partial fragte das Familien-Flag selbst ab, obwohl der Controller es schon prüfte. Das Flag läuft jetzt über metrics[:show_budget] aus dem Controller, damit es nur eine Quelle gibt.
- 24.10.2026, upstream PR 3510 (feat/iban-foundation, IBAN-Basis), cubic-Review vom 23.10. (23 Hinweise, 19 behoben, 4 begründet abgelehnt), behoben in c7ee0b354:
  - L1 (Normalisierung vor der Leer-Prüfung): Das Write-only-Feld prüfte `blank?` auf der Roheingabe; „-“ war nicht leer, wurde im Modell zu nil normalisiert und löschte die gespeicherte IBAN. Prüffrage: Leer-/Unverändert-Prüfungen laufen auf dem normalisierten Wert, nicht auf der Eingabe.
  - L6 (Formular nach Fehlschlag): Platzhalter und Entfernen-Schalter lasen `iban.present?` aus dem ungespeicherten Objekt; nach einem fehlgeschlagenen Speichern zeigten oder versteckten sie den Schalter falsch. Prüffrage: Zustandsanzeigen „gespeichert ja/nein“ lesen `attribute_in_database`.
  - L11 (RecordNotUnique pauschal): Der Rescue meldete jede Unique-Verletzung als IBAN-Fehler, auch die Namens-Index-Kollision. Prüffrage: Bei mehreren Unique-Indizes den verletzten Index aus der Fehlerzeile lesen (nicht aus DETAIL, das enthält Nutzereingaben) und Unbekanntes weiterwerfen.
  - L2 (Nebenweg im Rebuild-Pfad): `remove_iban` wurde in create/update entfernt, im 422-Rebuild nicht (UnknownAttributeError). Prüffrage: Jeder Pfad, der Params ans Modell gibt, filtert dieselben Nicht-Attribute.
  - L16 (Provider-Sync): Assoziation vor dem Anlegen als nil gecacht (Log ohne account_provider); beim Relink blockierte das alte Konto die IBAN; fehlgeschlagene Speicherungen loggten bei jedem Sync. Prüffrage: Nach `x.present?`-Checks über die Assoziation anlegen; bei Umhängen erst freigeben, dann übertragen; wiederkehrende Sync-Fehler nur einmal loggen.
  - L13 (Migration down): `down` brach mit roher Unique-Verletzung ab und ließ einen ungültigen Index zurück. Prüffrage: Auch `down` bekommt den Duplikat-Preflight mit IDs und einen Migrationstest.
  - L1 (Import, Währungswechsel): Der Import behielt die vorhandene IBAN, die in der neuen Währung schon vergeben war; save! hätte den Import abgebrochen. Prüffrage: Ändert ein Import einen Teil des Unique-Schlüssels, den behaltenen Wert neu prüfen.
  - L7 (Tests): doppelter Test, Test ohne Mindestanzahl (`next unless` konnte alles überspringen), Fehlermeldung ohne ID-Prüfung.
- 24.10.2026, upstream PR 4347 (feat/rules-apply-immediately, Regeln sofort anwenden), cubic-Review vom 23.10. (15 Hinweise, 12 behoben, 3 begründet abgelehnt), behoben in 42242d4 und 3153c30; dazu 4 Befunde aus dem eigenen /code-review max auf die Fixes:
  - L6 (Erfolg falsch erkannt): Die API rief den Folge-Job mit `if @transaction` auf, das ein before_action schon gesetzt hatte; ein abgelehntes Update löste ihn trotzdem aus. Prüffrage: Folgeaktionen hängen an einem Flag, das nur der Erfolgszweig setzt, nie an einer Instanzvariablen aus dem Laden.
  - L11 (Race, nicht alle Schreiber gesperrt): Das Tag-Zusammenführen im Drawer las und schrieb ohne die Zeilensperre, die toggle_tag! und die Regel-Aktion nehmen. Prüffrage: Alle Schreiber desselben Felds nehmen dieselbe Sperre; das Lesen passiert nach dem Sperren (im Modell, nicht im Controller).
  - L5 (N+1): Snapshot je Eintrag mit eigener Tagging-Abfrage in bulk_update!. Prüffrage: Vorher-/Nachher-Vergleiche in Schleifen laden Zuordnungen einmal gesammelt.
  - L26 (Zustandsübergang statt Zustand): fail_job! hätte bei jedem Sidekiq-Retry erneut den Toast gesendet, weil nur „pending == 0“ geprüft wurde. Prüffrage: Einmalige Nebenwirkungen (Broadcast, Mail) hängen am Übergang, der im Lock festgestellt wird, nicht am Endzustand.
  - L28 (Zählerbedeutung): Bei asynchronen Runs stehen die synchronen Änderungen in transactions_processed, nicht in transactions_modified; gemischte Regeln boten ihr Ergebnis nie an. Prüffrage: Vor dem Auswerten eines Zählers nachlesen, wer ihn in welchem Modus wie befüllt.
  - L29 (Kommentar widerspricht Code): Die Ignorierliste schloss `excluded` aus, obwohl die Split-Aktion es liest. Prüffrage: Bei „liest niemand“-Listen jede Spalte per rg in Bedingungen und Aktionen suchen.
  - L6 (Frontend, stille Fehler): Fehlgeschlagenes Tag-Speichern blieb unsichtbar; eine HTML-Antwort nach Redirect hätte als Erfolg gegolten. Prüffrage: fetch-Erfolg = ok, nicht redirected, erwarteter Content-Type; Fehler sichtbar machen, ohne Layout (absolut verankerte Menüs) zu verschieben.
  - L7 (Tests): Ein Test bestand auch ohne Fix, weil die untere Regel nach der Umbenennung nicht mehr passte; ein Sperr-Test stubbte with_lock weg. Prüffrage: Jeder neue Test wird einmal ohne den Fix ausgeführt und muss rot sein.
- 24.10.2026, Fork-Branch claude/project-thread-k7e9gx (upstream issue 1206, Einladungen an bestehende Accounts sperren), eigenes /code-review max vor dem PR, 7 Befunde behoben in bd38163:
  - L7 (Tests): Ein bestehender Test legte eine Einladung für ein Mitglied an und brach mit der neuen Validierung (volle Suite rot). Prüffrage: Nach einer neuen Validierung alle `create!` des Modells in test/ per rg auf Fixture-Daten prüfen, die sie verletzen.
  - L2 (Wege): Nur der Passkey-Login hatte einen Test für „Einladung bleibt offen“; Passwort-Login ergänzt. Prüffrage: Wird ein Aufruf aus mehreren Login-Wegen entfernt, je Weg ein Test, mindestens für die Hauptwege.
  - L2 (Sackgasse): Wer sich ohne Token registriert, landete auf einer Annahmeseite mit „Neues Konto“, das am vergebenen E-Mail scheitert. Prüffrage: Nach dem Entfernen eines Wegs jeden verbliebenen Button der Seite mit dem neuen Zustand durchspielen.
  - L29 (Verwaiste Verweise): Kommentare in vier Dateien und `ProviderItemOwnable.owned_item_classes` verwiesen auf das gelöschte `accept_for`. Prüffrage: Nach dem Löschen einer Methode rg nach dem Namen in app/, lib/, test/ und in Kommentaren.
  - L11 (i18n): Neue Keys nur in en/de, obwohl 13 weitere Locale-Dateien im Diff angefasst wurden. Prüffrage: Wer eine Locale-Datei ändert, ergänzt dort auch die neuen Keys.
  - L13 (PR-Text): Der Fix ändert gewolltes Upstream-Verhalten (Übernahme bestehender User, upstream issue 3884); das muss im PR-Text stehen.

- **24.10.2026, Fork 173 (Saldo zählt Überweisungen bei sonstigem Vermögen/Verbindlichkeit), vor-pr-Review:**
  L2: Hängt ein Saldo neu an einem Feld (hier `kind`), dann alle Wege prüfen, die dieses Feld ändern, ohne einen Sync anzustoßen (confirm!, reject!, unlink, Leg-Löschung, Konto-Löschung, Assistant). Behoben: Sync im Model (Transfer) statt in jedem Controller. L1: Begleitzeilen mitdenken (Überweisungsgebühren mit transfer_id und Art standard). L11: Hinweistext, dessen Aussage sich umkehrt, in allen Locales ändern, nicht nur en/de. L7/L27: ausgenommene Typen (Property/Vehicle) mit eigenem Test absichern. Testfalle: `assoc.destroy_all` auf einer schon geladenen has_many-Assoziation löscht beim zweiten Mal nichts; in Tests `Model.where(...).delete_all` nehmen.

- **24.10.2026, Fork 155 → Upstream-Branch claude/project-thread-n49j7k (Händlerliste merkt Seitengröße), vor-pr-Review max, 2 Befunde behoben in 92f00d5:**
  - Korrektur zur Prefetch-Prüffrage oben (Zeile „Turbo-Prefetch …“): Prefetch-Anfragen nur auszunehmen reicht nicht. Turbo 8 beantwortet den Klick mit der Antwort des Hover-Prefetches und schickt keine zweite Anfrage; ein ausgenommener Prefetch heißt also, der angeklickte Zustand wird nie gespeichert. Prüffrage: Schreibt ein GET Zustand, den ein Link-Klick ändern soll, dann die Links mit `data-turbo-prefetch="false"` ausnehmen (oder den Prefetch mitschreiben), nicht nur den Prefetch serverseitig ignorieren. Test: Attribut per assert_select.
  - L33/L7 (Eingabetypen): `value.match?` auf Werten aus `params.permit` brach mit NoMethodError, weil JSON-Bodies auch bei GET Integer/Float/true durchlassen. Prüffrage: Auf permitted Scalars nie String-Methoden ohne `.to_s` aufrufen; Test mit `as: :json`.

- **24.10.2026, Fork 138 → Upstream-Branch fix/destroy-job-failure-logging (DestroyJob protokolliert Löschfehler), vor-pr-Review max, 5 Befunde behoben:**
  - L22 (Ursache statt Symptom) / L2: Ein neues `retry_on` im Job lief, nachdem das Model (Account#destroy) den Zustand schon zurückgesetzt hatte (pending_deletion → disabled). Der Retry hätte ein inzwischen wieder aktiviertes Konto gelöscht. Prüffrage: Wer ein Retry einführt, prüft, ob tiefere Schichten im Fehlerfall schon Zustand zurücksetzen; Rücksetzen erst, wenn der Job aufgibt.
  - L1 (Datenrandfälle): `update_column` umgeht Validierungen, aber keine partiellen Unique-Indizes, deren Bedingung die Spalte selbst ist (trade_republic_items, `scheduled_for_deletion = false`). Prüffrage: Beim Zurücksetzen eines Flags in db/schema.rb nach `where:` mit dieser Spalte suchen.
  - L13 (Diagnose): Ein selbst geworfenes RecordNotDestroyed ohne `errors.full_messages` verliert den Abbruchgrund. Und ein Restore auf einem schon gelöschten (frozen) Datensatz ersetzt den echten Fehler durch FrozenError. Prüffrage: Bei Fehlerprotokollen den Grund (errors, cause) mitschreiben und `destroyed?` vor Zustandsänderungen prüfen.
  - L31 (Zeitbezug): Feste 3 s × 3 Versuche decken einen laufenden Sync nicht ab; polynomially_longer mit 5 Versuchen.

- **24.10.2026, Fork 140 → Upstream-Branch fix/data-cache-clear-family-refresh (Fork-PR 176, Cache leeren je Familie), upstream-Review max, 6 Befunde behoben:**
  - L1 / L22 (Datenrandfälle, Ursache): `clear_cache` überschrieb in beiden Importern (Kurse, Preise) jeden Tag im Fenster. Liegt gespeicherte Historie vor dem ersten Provider-Wert (früherer Provider, kürzere Abdeckung), wurde der Startwert über alle diese Tage fortgeschrieben und echte Historie instanzweit plattgemacht. Prüffrage: Wer gespeicherte Werte durch Provider-Werte ersetzt, ersetzt nur im Bereich, den der Provider tatsächlich liefert; Test mit Historie vor dem ersten Provider-Datum.
  - L13 (Verhalten unverändert): Beim Herauslösen einer Methode rutschte ein Guard (`needs_exchange_rates?`) hinter den Provider-Lookup. Prüffrage: Bei Extraktion die Reihenfolge der Guards im alten Aufrufer beibehalten.
  - L21 (Wiederverwendung): Fenster-Merge doppelt (MarketDataImporter und Refresher) → `Window#merge`.
  - L16 (Provider-Diagnose): DebugLogEntry ohne `provider` → nicht unter dem Provider-Filter sichtbar.
  - L10 (Tests): Reihenfolge „erst Refresh, dann Holdings löschen“ war von keinem Test abgedeckt (alle stubbten den Refresh).
  - L29 (veraltete Texte): Job-Kommentar und Test-Meldung beschrieben noch das alte Löschverhalten.

- **24.10.2026, Fork 141 → Upstream-Branch claude/project-thread-74197v (Kurs-Import-Sperre pro Paar), upstream-Review max, 2 Befunde behoben (+3 Aufräum-Punkte):**
  - L4 (Nebenläufigkeit): Eine Session-Advisory-Sperre wurde im `ensure` freigegeben. Lief der Import in einer offenen Transaktion des Aufrufers (Demo-Generator) und schlug eine SQL-Anweisung fehl, war die Transaktion abgebrochen, das Unlock warf `InFailedSqlTransaction` und die Sperre blieb auf der Pool-Verbindung hängen. Prüffrage: Bei Session-Sperren mit Unlock im `ensure` prüfen, ob der Block in einer fremden Transaktion laufen kann; dann Savepoint (`requires_new`) um den Block und Test mit fehlschlagendem SQL.
  - L4 / L14 (Warten ohne Nutzen): Die Sperre wurde genommen, bevor geprüft wurde, ob überhaupt etwas zu importieren ist; Syncs mit vollständigen Kursen hätten bis zu 120 s gewartet. Prüffrage: Bei wartenden Sperren den billigen „nichts zu tun“-Check vor die Sperre ziehen (und danach wiederholen).
  - L29 (veraltete Texte): TwelveData-Kommentar verwies noch auf die entfernte 5-Minuten-Cache-Sperre. L21: Sperrschlüssel im Test nachgebaut statt öffentlicher Key-Methode; Provider-Name ein viertes Mal hergeleitet statt `ExchangeRatePair.resolve_provider_name`.

- **24.10.2026, Fork 152 → Upstream-Branch fix/save-and-lock-atomic (Speichern und Sperren atomar), upstream-Review max, 6 Befunde behoben (+6 begründet abgelehnt):**
  - L10 (Tests nach Rebase): Ein Test mit `use_transactional_tests = false` löschte im Teardown die Familie per `delete_all`; seit upstream die Familie beim Anlegen Klassifizierungsregeln bekommt (after_create_commit), scheiterte er bei jedem Lauf am Fremdschlüssel. Prüffrage: Nach dem Holen von main nicht-transaktionale Tests neu laufen lassen; Teardown wie die Geschwister-Tests (`Rule.where(family_id:).destroy_all` vor der Familie).
  - L4 (Sperr-Reihenfolge): Eine neue Zeilensperren-Reihenfolge (Transaktion vor Eintrag) gilt erst, wenn alle Stellen sie nutzen, die beide Zeilen sperren oder schreiben. Übersehen waren Entry#enrich_attributes (Claim-Pfad im Import), API-/Assistant-Update, Bulk-Edit, FinanceKit (`entry.lock!`) und merge_with_duplicate!. Prüffrage: Bei neuer Sperr-Reihenfolge per `grep "\.lock!"` und nach Schreibfolgen alle Gegenstellen auflisten.
  - L4 (veraltete Daten nach Warten): Wer auf eine Zeilensperre wartet, muss danach frisch lesen, was er zusammenführt (hier `locked_attributes`), sonst überschreibt er das Ergebnis des Wartens.
  - L4 (verschachtelte Transaktion): `raise ActiveRecord::Rollback` in `transaction do` ohne `requires_new` wird in einer äußeren Transaktion verschluckt; der Test grünt nur, weil die Fixtures eine nicht-joinbare Transaktion öffnen. Prüffrage: Helfer, die per Rollback zurückrollen, mit `requires_new: true` und Test in `Entry.transaction do … end`.
  - L2 (Wege-Tabelle): Den Recheck unter Sperre an allen Schreibwegen eines Imports einbauen (hier fehlte die Übernahme eines manuellen Duplikats).
  - L10 (volle Suite): `Model.where(...)` in einer Instanzmethode, die aus einer Klassenmethode auf einer Relation heraus läuft (`Entry.bulk_update!` über `all.each`), erbt deren Scope (DISTINCT, includes) → `FOR UPDATE is not allowed with DISTINCT`. Prüffrage: Zeilensperren und Einzel-Lookups per id mit `unscoped` bauen, und nach Review-Fixes immer die volle Suite laufen lassen, nicht nur die betroffenen Dateien.

- **24.10.2026, Fork 157 → Upstream-Branch fix/split-row-merchant (Fork-PR 180, Händler bei Split-Zeilen), Review max vor Upstream, 4 Befunde behoben:**
  - L6 / L34 (Turbo-Stream-Zustand): Nach einer Händleränderung am Elterneintrag wurden die Split-Zeilen flach statt in der Split-Gruppe ersetzt, weil der Drawer des Elterneintrags nie `grouped=true` trägt. Prüffrage: Wer per Turbo-Stream Zeilen ersetzt, die von einem anderen Drawer aus geändert wurden, leitet den Darstellungsmodus aus dem Zielkontext ab, nicht aus Params des auslösenden Drawers; Test prüft Markup (Link/Einrückung), nicht nur das Ziel.
  - L14 (Index): Callback suchte den Elterneintrag per `entryable_id` (kein Index) bei jeder Händleränderung jeder Transaktion; jetzt `entry.id` + Index auf `parent_entry_id`.
  - L1 (Datenrandfall): `locked_attributes` mischte String- und Symbol-Key `merchant_id` (json-Duplicate-Key-Warnung, ab json 3.0 Fehler). Prüffrage: jsonb-Hashes mit einheitlichen String-Keys bauen.
  - L14 (N+1): ersetzte Zeilen ohne Preload gerendert; jetzt `includes`.

- **24.10.2026, Fork 161 → Upstream-Branch claude/project-thread-er202b (Fork-PR 182, Regel-Gruppen), Merge auf main + Review max vor Upstream, 8 Befunde behoben:**
  - L26 (Reihenfolge, gemeinsame Positionsfolge): Upstream `Family#add_classifier_rule!` schob nur `rules` um 1 nach unten; mit `rule_groups` in derselben Folge landete eine Gruppe vor der losen Regel davor. Prüffrage: Nach jedem main-Merge `grep "position = position"` und `update_all.*position` über alle Tabellen derselben Positionsfolge.
  - L34 (sichtbares Ergebnis, Turbo-Morph): Der Faltzustand wurde nur in `connect()` angewendet; ein Morph-Refresh (Regel-Schalter → `stream_redirect_back_or_to`) öffnete die Gruppen, das `toggle`-Event löschte den gespeicherten Zustand. Prüffrage: Jeder Stimulus-Controller, der Server-Markup clientseitig umstellt (hidden, open, draggable), hört auf `turbo:morph@window`; Systemtest „Zustand nach Refresh“.
  - L1 (CSV-Randfall): Gruppen-Spalte per `headers.compact.size` gezählt; eine leere Kopfzelle verschob die Spalte. Kopfzeilenlänge aus der Rohzeile nehmen.
  - L4 (Sperrreihenfolge): `after_save` nahm die Advisory-Sperre erst nach dem Zeilen-UPDATE, alle anderen Positionsschreiber umgekehrt → Deadlock möglich. Sperre in `before_save` nehmen. Dazu `create_or_find_by!` rettet nur RecordNotUnique, nicht `:taken` aus der Uniqueness-Validierung.
  - L3 (Fehlerweg): `render :new, status: 422` bei Formular mit `turbo_frame: :_top` ersetzt die ganze Seite durch den Dialog. Redirect mit Alert.
  - L25 (Rechte in Data-Attributen): Filter-Optionen waren auf sichtbare Konten gefiltert, `data-rule-accounts` aber nicht (UUIDs fremder Konten im DOM).
  - L9 (Doku): Neuer Reset-Zähler ohne `docs/api/openapi.yaml`-Regenerierung.
  - L27 (Anzeige): Suchtext nahm bei Split-Aktion das rohe JSON statt `executor.value_display`.

- Nachtrag 24.10.2026, Fork 167+169 → Fork 183 (Zeilen-Fragment-Cache der Buchungsliste), /code-review max:
  - L24/L9 (Fragment-Cache, neue Fehlerart „gecachte Formulare“): Gecachte Zeile enthielt `button_to`-Formulare (Transfer bestätigen/ablehnen) mit dem CSRF-Token der Browser-Sitzung; das Ablehnen-Formular läuft ohne Turbo (kein X-CSRF-Token-Header) → InvalidAuthenticityToken auf zweitem Gerät. Prüffrage: Jeder `cache`-Block nach `button_to`/`form_with` in allen Zuständen durchsuchen; Sitzung (gehasht) in den Schlüssel oder Formular außerhalb des Caches.
  - L9 (Cache-Schlüssel unvollständig): Inflow-Zeile hängt von `kind` des Outflow-Beins ab, Schlüssel hatte nur dessen Kategorie. Prüffrage: Für jede Helper-Verzweigung im gecachten Partial den gelesenen Datensatz im Schlüssel nachweisen, je Teil ein Test, der ohne ihn rot ist.
  - Effizienz (3.8): `cache_key_with_version` von Konto/Kategorie wechselt bei jedem Saldo-Sync bzw. `touch(:last_used_at)`; für angezeigte Daten nur die angezeigten Attribute schlüsseln.
- **24.10.2026, upstream PR 4464 (Händlerliste merkt Seitengröße), CodeRabbit Runde 1, 2 Befunde behoben:**
  - L1 (Datenrandfälle, Gegenrichtung): Gespeicherter Zustand wurde nur über `request.query_parameters` gesteuert; JSON-Body-Parameter wurden bei vorhandenem Zustand übergangen, und eine Anfrage nur mit unbekannten Parametern löschte den Zustand. Prüffrage: Bei „Zustand merken/wiederherstellen“ beide Richtungen testen: (a) Eingabe aus Query UND Body, mit und ohne bereits gespeicherten Zustand, (b) Anfrage ohne erlaubte Parameter darf nichts überschreiben. Entscheiden über `params.keys & ERLAUBTE_KEYS`, nicht über Query-String.
- **24.10.2026, upstream PR 4465 (Kurs-Import-Sperre), Bot-Review CodeRabbit + Codex, 2 Befunde behoben (4ca0ab0):**
  - L4 (Nebenläufigkeit): Ein vor dem Warten gebautes Objekt mit memoisiertem Zustand (Importer#clamped_start_date aus first_provider_rate_on) wurde nach dem Warten weiterverwendet; die wartende Seite sah nicht, was die erste gespeichert hatte, und rief den Provider erneut. Prüffrage: Alles, was nach dem Erwerb einer Sperre gelesen werden soll, erst nach dem Erwerb laden (frisches Objekt, kein Memo von vorher); Test, der den Zustand während des Wartens ändert.
  - L16 (Provider-Diagnose): Neuer DebugLogEntry ohne Konto/Familie, obwohl der Aufrufer (Account::MarketDataImporter) das Konto kennt. Prüffrage: Bei jedem neuen DebugLogEntry den Kontext aller Aufrufer durchreichen, wo vorhanden.
- **24.10.2026, Fork 154 (Remap/Reset mit negativen Holdings), /code-review max vor Upstream, 6 Befunde behoben; danach Duplikat upstream PR 4391 gefunden:**
  - L1 (Datenrandfälle): Validierungen per `update_columns`/`update_all` zu umgehen öffnete die Merge-Arithmetik für negative Zeilen (gewichtete Kostenbasis und Preis wurden negativ gespeichert). Prüffrage: Wer Validierungen umgeht, prüft jede abgeleitete Rechnung im selben Pfad mit negativen Eingaben (je ein Test).
  - L16 (Diagnose): Neue Rescues mit `Rails.logger.warn` statt `DebugLogEntry.capture`, obwohl die Meldung auf den Support verweist. Prüffrage: Jeder neue Rescue mit Support-Hinweis schreibt einen DebugLogEntry mit Konto-Kontext.
  - L17 (Duplikate): Die Upstream-Duplikatsuche lief erst beim PR-Anlegen, nach Review und Umbau. Prüffrage: Duplikatsuche upstream als ersten Schritt eines „Fork NN für upstream“-Threads.

- **24.10.2026, upstream PR 4469 (DestroyJob), Bot-Befunde nach dem Öffnen (Codex P1, CodeRabbit), 3 behoben:**
  - L22/L2: `retry_on` für Fehler, die nach dem Commit des Löschens fallen, läuft ins Leere: der Retry kann den gelöschten Datensatz nicht laden, `discard_on ActiveJob::DeserializationError` verwirft ihn still. Prüffrage: Bei Retries im Lösch-Job prüfen, ob der Datensatz danach noch existiert (`destroyed?`), sonst sofort melden.
  - L13: Aufräumschritte (Restore) in `ensure`, damit ein scheiternder Log-Schreibvorgang sie nicht überspringt; ein gescheiterter Restore gehört ins selbe Debug-Log wie der Ursprungsfehler.
  - Nachtrag upstream PR 4468 (Bots, 24.10.): L4 erneut: `unlock_for_sync!` (Eintrag vor Buchung) und `Entry#destroy` (Eintrag vor Buchung über dependent: :destroy) fehlten in der Gegenstellen-Liste; Prüffrage schärfen: auch Entsperr- und Lösch-Wege auflisten (`grep "update!(.*locked_attributes"`, `destroy`). L13 (Rückgabevertrag): Ein Rescue, das ein gelöschtes Objekt als Ergebnis zurückgibt, bricht Aufrufer, die es weiterreichen (FinanceKit `identity.update!(entry:)`); bei „gelöscht während des Imports“ einen gültigen Zustand zurückgeben.

- **24.10.2026, upstream PR 4467 (Split-Zeilen-Händler), Codex + CodeRabbit, 2 Befunde behoben (fb71936):**
  - L4 (Race): Callback lud Kind-Zeilen per `find_each` und schrieb ohne Sperre; eine parallel gespeicherte Drawer-Änderung des Kinds wurde überschrieben. Prüffrage: Wer in einem Callback andere Datensätze bedingt ändert, prüft die Bedingung unter `with_lock` erneut (oder bedingtes atomares Update).
  - L1 / L22 (Zustand aus Gleichheit abgeleitet): „geerbt“ wurde nur aus Gleichheit mit dem alten Elternwert geschlossen; ein per Regel gesetzter, zufällig gleicher Händler galt danach als geerbt. Prüffrage: Herkunft (geerbt vs. eigen) explizit speichern oder beim Zusammenfallen sperren, nicht aus Wertgleichheit raten.

- **26.10.2026, Fork PR 184 (Kontonamen in Regeln, /code-review vor PR):**
  L2 geschärft: Eine Regel-Aktion, die Buchungen in ein Zielkonto schreibt, braucht writable_by, nicht accessible_by (Nur-lesen-Freigabe reicht nicht). L2/L24: Rechte-Scopes mit Current.user brauchen einen Weg ohne Nutzer (Mailer/Jobs rendern Regeltitel, z. B. Regel-Digest-Mail; accessible_by(nil) wirft). L1: Selects mit gespeichertem Wert, der nicht (mehr) in den Optionen steht, springen beim Speichern still auf die erste Option; gespeicherten Wert als Platzhalter-Option halten. IDs aus Imports case-insensitiv vergleichen.

- **26.10.2026, PR-Check-Reviews (upstream 4468, 4475, 4347/4466, 4474, 4464, 4466), 6 Befunde behoben:**
  - 4468, L4/L2: Der Pending→Posted-Claim im Provider-Import las Betrags- und Datumssperren aus einer ungesperrten Kopie; eine parallel gesetzte Nutzersperre wurde überschrieben (Probe 99 → 72). Prüffrage: Jeden Schreibweg eines Imports einzeln auflisten (bestehende ID, Duplikat-Claim, Pending-Claim, Skip) und für jeden die Sperre vor dem Lesen der Schutzbedingungen belegen. Nach dem Lock ALLE Vorbedingungen neu prüfen (auch `external_id IS NULL` des Duplikats).
  - 4475, L9: Ein Cache-Key-Teil aus `session.id` ist nil, solange das Session-Cookie fehlt (erster Aufruf nach Browser-Neustart); `compact!` lässt ihn still weg, alle cookielosen Sitzungen teilen sich das Fragment mit CSRF-Token. Prüffrage: Sitzungsgebundene Inhalte (CSRF-Formulare) nicht fragment-cachen (`cache_unless`), statt sie per Session zu schlüsseln. L9: Jede Verzweigung im Template gehört in den Key, auch abgeleitete (`supports_trades?` hängt am Krypto-Subtyp).
  - 4347/4466, L5/L17: Zwei eigene offene PRs nutzten dieselbe Migrationsversion; `db/schema.rb` mergt dann konfliktfrei, `db:migrate` wirft aber DuplicateMigrationVersionError. Prüffrage: Migrationsversion gegen alle eigenen offenen PRs prüfen; umbenannt wird der PR, dessen Migration noch nicht in Fork-production gelaufen ist.
  - 4474, L13: Testname und Commit-Text versprachen „gescheitertes Enqueue rollt zurück“, obwohl `enqueue_after_transaction_commit` gilt. Prüffrage: Rollback-Behauptungen gegen den tatsächlichen Enqueue-Zeitpunkt prüfen.
  - 4464, L7: Ein Test mit `minimum: 1` deckte nur einen von zwei Blöcken ab (Fixture ohne Provider-Händler). Prüffrage: Bei mehreren gleichartigen Stellen `count:` prüfen und Fixtures für jede Stelle anlegen.
  - 4466, L7: Ein Test stand eingerückt unter `private` (läuft, liest sich aber wie ein Helfer).
  - 4347, L16: Ein Zähler offener Jobs (`pending_jobs_count`), den auch Sidekiq-Retries herunterzählen, darf nicht allein über „zuletzt geleert“ entscheiden: ein erfolgreicher Retry nach einem Fehlschlag fand 0 vor und bot sein Ergebnis nie an. Prüffrage: Was passiert bei fail → retry → success mit einem einzigen Job?
  - 4467, L14 (verworfen): `entry&.excluded?` als Vorab-Filter im Transaktions-Callback brach 5 Split-Tests, weil das geladene `entry` beim Speichern der Transaktion veraltet sein kann. Prüffrage: Vorab-Filter in Callbacks nur auf frisch gelesenen oder eigenen Spalten aufbauen.
  - 3510, L8: Constraint-Namen nie aus der Fehlermeldung parsen (lc_messages kann übersetzt sein → 500); `error.cause.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)` nutzen, Regex höchstens als Fallback. Tests mit gestubbter englischer Meldung decken das nicht ab.

- **26.10.2026, upstream PR 4469 (DestroyJob), PR-Check + CodeRabbit-Major, 1 Befund behoben (20ba9ae):**
  - L13/L2: Ein Wiederherstellungsweg nach einem Fehler (`restore_after_failed_destroy`) feuerte AASM-Bang-Events, die mit Validierungen speichern; eine fremde Validierung (Besitzer nicht mehr in der Familie) ließ das Konto unsichtbar in `pending_deletion` und ersetzte den Ursprungsfehler im Log. Prüffrage: Recovery-Pfade schreiben den Zustand direkt (`update_columns`/bedingtes `update_all`) und können an keiner Validierung scheitern, die mit dem Fehler nichts zu tun hat.

- **26.10.2026, upstream PR 4347 (Sofort-Regeln), PR-Check, 1 Befund behoben (1d03669):**
  - L13/L7: Eine KI-Aktion meldet als `modified_count` die an die KI übergebenen Buchungen; der Sofort-Job las diese Zahl als „geändert“ und bot den Neu-laden-Hinweis bei jeder Änderung an. Prüffrage: Bei jedem Zähler, der eine Entscheidung steuert (Hinweis, Mail, Retry), nachlesen, was jeder Beitragende wirklich hineinzählt (hier: übergeben vs. geändert); Test mit einer Regel, die nur an die KI übergibt.
  - Gegenprobe zum PR-Check: Die Behauptung „abgelehntes API-Update startete die Regeln nie, Rails setzt beim Rollback die Werte zurück“ war falsch; mit dem alten Controller ist der Test rot (`raise ActiveRecord::Rollback` setzt die Attribute im Speicher nicht zurück). Prüffrage: „Test ist auch ohne Fix grün“ immer durch tatsächliches Zurücksetzen des Fixes belegen, nicht herleiten.

- **26.10.2026, upstream PR 4467 (Split-Händler), PR-Check + /code-review max, 4 Befunde, 3 behoben (74e939f):**
  - L1/L13: Der Drawer bot „(none)“ an, aber im Split-Editor hieß leer „Händler der Hauptbuchung“, deshalb ging „kein Händler“ beim Neu-Splitten verloren. Prüffrage: Hat derselbe Leerwert in allen Formularen, die dieselbe Spalte bearbeiten, dieselbe Bedeutung? Und überlebt ein Rundweg (bearbeiten, speichern, wieder öffnen, speichern) jeden Zustand, auch die Sperren?
  - L26: Der Split-Editor lud die Zeilen ohne ORDER BY (jetzt `created_at, id`).
  - L10: Die Folge-Regel (ungesperrt und gleicher Händler wie die Hauptbuchung) stand im View-Helper, jetzt in `Transaction#follows_parent_merchant?`.
  - L2/L7: Der Platzhalterwert war nur für update getestet; ein create-Test kam dazu.
  - Offen (L15): Ein API-PATCH kennt „eigener Händler“ und „kein Händler“ nicht; ein Rundweg über die API löst diese Zustände wieder auf.

- **26.10.2026, Fork PR 185 (KI-Job-Wiederholungen zählen doppelt, /code-review vor PR), 1 Befund behoben:**
  - L4/L22: Ein Zähler pro Lauf (`pending_jobs_count`), den Jobs selbst herunterzählen, muss pro Job idempotent sein: Sidekiq wiederholt unter derselben job_id und stellt mindestens einmal zu. Der erste Fix machte nur den Zähler idempotent, die mitaddierte Änderungszahl (`transactions_modified`) zählte bei erneuter Zustellung doppelt. Prüffrage: Jeden Wert, den ein Job-Rückmelder schreibt (Zähler, Summen, Status, Fehlertext), für fail → retry → success und für doppelte Zustellung nach Erfolg einzeln durchspielen.

- **26.10.2026, Fork PR 189 (Ausgaben-Donut: verrechnete Kategorien, upstream Issue 2902), /code-review vor PR, 4 Befunde behoben (77f6a2e):**
  - L6/L13: Der neue Hinweis erklärt fehlende Kategorien, aber die Sichtbarkeit des Widgets hing weiter nur an `categories.present?`; im verwirrendsten Fall (alles erstattet) verschwand das Widget samt Hinweis. Prüffrage: Hängt die Sichtbarkeit des Containers auch von dem neuen Inhalt ab, den der Diff hinzufügt? Test für „nur der neue Inhalt“ schreiben.
  - L10: Für die Liste wurden `CategoryTotal`s mit Bruttobetrag und Schein-Gewicht 0 gebaut, neben Geschwistern mit Nettobetrag. Prüffrage: Trägt ein wiederverwendeter Werttyp in jedem Feld dieselbe Bedeutung wie bei den Geschwistern? Sonst nur das liefern, was der Aufrufer braucht.
  - L10/L12: Link-Aufbau mit Verzweigung stand im ERB, und dieselbe Transaktions-URL wurde zweimal gebaut; jetzt Helper plus eine Controller-Methode.
  - L7: Ein Controller-Test löschte die Fixture-Buchungen nicht; die Fixtures enthalten bereits eine verrechnete Kategorie, der „kein Hinweis“-Test war deshalb zuerst rot.

- **26.10.2026, Fork PR 190 (SimpleFIN-Backfill für neu verknüpfte Konten, upstream Issue 2864), /code-review vor PR, 3 Befunde behoben (426fcf5):**
  - L8/L1: Der erste Entwurf setzte die „History geholt“-Markierung nur für Konten, die im Lauf zurückkamen. Ein Konto, das der Provider nie liefert (geschlossen, Login abgelaufen), hätte den teuren Rundlauf bei jedem Sync erzwungen und das Tageslimit von SimpleFIN aufgebraucht. Prüffrage: Kann eine neue Auslösebedingung für einen teuren Provider-Abruf dauerhaft wahr bleiben, wenn der Provider ein Objekt nie liefert? Abschlussmarkierung an den Lauf hängen, nicht an das Ergebnis pro Objekt; nur abgebrochene Läufe wiederholen.
  - L2: Auch der Onboarding-Weg zählt: Der erste Sync einer neuen Verbindung läuft vor dem Verknüpfen; eine nur für verknüpfte Konten gesetzte Markierung hätte direkt danach einen zweiten vollen Lauf ausgelöst. Prüffrage: Jeden Weg durchspielen, auf dem ein Objekt in den Zustand „verknüpft“ kommt (Setup, Relink, Repair, später verknüpfen).
  - L1: nil („nie geholt“) und [] („geholt, leer“) auf einer Payload-Spalte als Signal zu nutzen, war zu implizit; eine eigene Zeitstempel-Spalte macht den Zustand ausdrücklich.

- **26.10.2026, Fork PR 191 (Import-Konten gehören dem importierenden Nutzer, upstream Issue 2997), /code-review vor PR, 5 Befunde behoben (4300e95):**
  - L2/L3: Wer einen Owner ändert, ändert auch die Sichtbarkeit. Neue Import-Konten gingen am Familien-Standard „geteilt“ vorbei (nur `Account.create_and_sync` teilt automatisch); der Admin hätte Konten des Mitglieds verloren. Prüffrage: Läuft jeder neue Anlage-Weg durch dieselbe Teilen-Logik wie die UI?
  - L29: Konten, die einem Mitglied gehören, wandern bei `transfer_to_family!` mit, behielten aber `import_id` der alten Familie; ein Revert dort hätte sie gelöscht. Prüffrage: Welche Verweise (import_id, statement, provider) zeigen nach einem Familienwechsel noch in die alte Familie?
  - L2: Ein Import kann von einem anderen Mitglied fortgesetzt und veröffentlicht werden; maßgeblich ist der Veröffentlicher, nicht der Ersteller.
  - L1: Deaktivierte, noch nicht gelöschte Nutzer dürfen nicht Owner werden (`active?` prüfen).
  - L7: Ein Test, dessen erwarteter Wert gleich dem Fallback ist (API-Key des ältesten Admins), kann nicht rot werden; Testnutzer muss vom Fallback abweichen.

- **26.10.2026, L4/L8 (Fork #192, upstream issue 3039):** Erster Ansatz übernahm eine unowned Holding vor dem Save per `update_columns` (zweiter Schreibweg). Review fand: Validierungen (negatives qty) und Übertrag der Vortags-Korrekturen (Remap, gesperrter Einstandswert) fielen weg, DB-Fehler wurden ohne Savepoint verschluckt. Lösung: Lookup so erweitern, dass die Zeile in den normalen validierten Save-Weg läuft. Prüffrage: Baut ein Fix gegen Unique-Kollisionen einen zweiten Schreibweg neben `save!`? Dann lieber die Suche korrigieren, die die Zeile verpasst.

- **26.10.2026, Fork PR 194 (Regelliste schneller), /code-review vor PR, 3 Befunde behoben (e11594a):**
  - L12: Eine Memoisierung pro Objekt braucht einen Reset bei `reload`, sonst liefert ein langlebiges Objekt alte Labels. Prüffrage: Wird jeder neue Memo-Cache bei `reload` geleert?
  - L1: `min_by(&:id)` auf einer geladenen Assoziation scheitert an ungespeicherten Einträgen (id nil); `actions.first` ignorierte sie. Prüffrage: Kann die geladene Sammlung neue Datensätze enthalten?
  - Tempo: Bei `a || b` die billige In-Memory-Prüfung zuerst, sonst baut jede Zeile teure Provider-Objekte.
- **26.10.2026, Fork PR 195 (Bestände: Kostenbasis-Editor lazy), /code-review vor PR, 2 Befunde behoben (df80f0e):**
  - Lazy Turbo-Frames in dieser App brauchen `refresh: :morph`, sonst setzt ein Morph-Refresh den geladenen Frame auf den Platzhalter zurück und Turbo lädt nicht neu. Prüffrage: Hat jeder neue `loading: :lazy`-Frame `refresh: :morph`?
  - Platzhalter mit Text (`entries/loading`) statt stummem Skelett, damit Screenreader „Laden“ hören.
- **26.10.2026, Fork PR 196 (Tags-Seite ohne N+1), /code-review vor PR, 2 Befunde behoben (4b7952c):**
  - L2: Neue Klassenmethoden, die IDs prüfen, nehmen die Familie und lesen über `family.transactions` (wie `Category.ids_with_transactions`), nicht über die globale Tabelle.
  - Partial-Locals mit Default wie beim Geschwister-Partial; `render collection` mit `locals` gibt diese auch an strikte Spacer-Partials weiter (Fehler „unknown local“).

- Nachtrag 26.10.2026 (Fork 197, Ladezeiten aller Seiten): /code-review max fand (1) zwei getrennte Prozess-Caches für dieselbe Aufgabe (alle Locale-Übersetzungen eines Keys) → ein gemeinsamer Helfer `LanguagesHelper.folded_translations`, eingefroren (L10, L14); (2) Kontozugriff von Hand nachgebaut statt `Current.user.accessible_accounts` → bestehenden Scope nutzen, damit spätere Änderungen greifen (L2); (3) Preload einer Assoziation, die immer gleich @holding.security ist → überflüssige Abfrage weg (L14); (4) Kommentar beschrieb den alten Code → aktuelles Verhalten beschreiben. Messlehre: Nach dem Laden von Demo-Daten erst `VACUUM ANALYZE`, sonst messen Planner-Fehlschätzungen (700 statt 12 ms) statt echter Hotspots.
- Nachtrag 26.10.2026 (Fork 198, Budget-Reservierungen gebündelt): /code-review max fand (1) Bündel-Abfrage schrieb vorhandene Scopes von Hand nach und filterte family_id nur auf der gejointen Tabelle → `RecurringTransaction.bills`/`due_between` nutzen und auf der indizierten Spalte der Haupttabelle filtern (L14); (2) veralteter Verweis-Kommentar in einer anderen Datei (paycheck_planner) → bei Verschiebungen per grep alle Kommentar-Verweise mitziehen; (3) viermal gleicher Test-Aufbau → Helfer. Vorsicht: `bc.budget = self` auf synthetischen Zeilen mit has_many_inversing (load_defaults ≥ 7) kann die Zeile in die has_many-Liste schieben. Vorbestehend, gemeldet: Bill-Reservierung im Budget nicht nach Kontozugriff gefiltert (L2).
  - Nachtrag 27.10. (Review-Job, fe37560): L7/L21: `Import#publish_later` bekam ein neues Schlüsselwort, die Unterklasse `SureImport` überschreibt die Methode aber ohne es; der Web-Publish eines Sure-Imports wäre mit ArgumentError (500) gescheitert. Der Controller-Test stubbte `publish_later` und konnte es nicht merken. Prüffrage: Bei jeder Signaturänderung `grep "def <methode>"` über alle Unterklassen; mindestens ein Test ruft den echten Weg ohne Stub.
- 27.10.2026 Wochenauswertung (149 Befunde; Upstream 123 in 25 PRs, Fork 9 in 5 PRs, Bugfix-Rückblick 17; Liste befunde-woche-2026-10-27.md; 58 durchgerutscht, keine neue Lektion; neuer Bot cubic-dev-ai):
  - L5 (Rolling Deploy, jetzt fünf Fälle): Läuft während und nach der Migration noch der alte Release (Worker nach Web, Rollback)? Liest er verschlüsselte Werte als Klartext, schreibt er gelöschte Spalten oder bereinigte Daten (PII, Kontonamen) zurück? Dann Spalten-Drop und einmalige Bereinigung in einen Folge-Release verschieben. (upstream PR 4336, 4339)
  - L1: Liefert `jsonb::text` den Wert gequotet (verschlüsselter Umschlag)? (upstream PR 4336) Erben Unterschlüssel eine Maskierung, die nur für den Elternschlüssel gilt? Ersetzt ein `gsub` ohne Wortgrenze auch Teile fremder Zahlen? (upstream PR 4339) Wird eine gelöschte Zeile als Erfolg zurückgegeben? (upstream PR 4468) Laufen AASM-Bang-Events durch Validierungen, die der Wiederherstellungsweg nicht erfüllt? (upstream PR 4469) Löscht eine Anfrage nur mit unbekannten Parametern gespeicherten Zustand? (upstream PR 4464) Wird ein eindeutiger Wert nach Wechsel eines Teilschlüssels (Währung) zum Duplikat? (upstream PR 3510) Sortiert `ORDER BY … DESC` in PostgreSQL NULL zuerst? (Fork 168) Ergibt ein jsonb-Operator auf einer nullable Spalte NULL, sodass `NOT` die Zeile ausschließt (COALESCE)? (Fork 148) Verwirft `blank?`/`strip` Werte aus reinen Leerzeichen, die Inhalt sind (Stream-Chunks)? (Bugfix 4515)
  - L2: Zählt ein Update ohne echte Änderung (gleicher Wert, gleiche Tags, leeres permitted-Hash) als Auslöser für Folgearbeit (Regeln, KI, Mails)? Vorher/Nachher-Schnappschuss vergleichen, an allen Schreibwegen. (upstream PR 4347, sechs Stellen) Wird ein neuer permitted-Parameter auch im Re-Render-/Rebuild-Weg entfernt? (upstream PR 3510) Ist ein Export-Import-Rundweg für Verweise auf Provider-Datensätze geprüft (ProviderMerchant vs. FamilyMerchant)? (Fork 156)
  - L4: Werden Wert und zugehöriges Sperr-Flag in einem Schritt gespeichert? (upstream PR 4340) Ist vor der Sperre memoisierter Zustand nach dem Warten noch gültig (neu laden)? Wartet eine Sperre mit offener äußerer Transaktion? (upstream PR 4465) Wird bei RecordNotUnique geprüft, welcher Index verletzt ist? (upstream PR 3510) Bleiben Löschen und Neuaufbau-Einplanung atomar? (upstream PR 4474) Bricht ein Client-`abort` nur die Antwort ab, während der Server weiterschreibt (serialisieren)? (upstream PR 4347)
  - L8: Wird nach einem Fehler erneut versucht, obwohl der Commit schon durch ist (Retry verpufft)? (upstream PR 4469) Löst ein Fehler nach erledigter Arbeit (Broadcast) einen Retry der teuren Arbeit aus? Gilt ein Login-Redirect mit 200 als Erfolg? Wird erst nach Ende asynchroner Kind-Jobs aktualisiert? (upstream PR 4347) Liefert ein fremder Lock still 0 statt eines Hinweises? (upstream PR 4474)
  - L9: Enthält der Cache-Key jede Eingabe, die das Markup umschaltet (Subtyp über supports_trades?, Übersetzungsdateien)? (upstream PR 4475) Überschreibt ein Hash mit gleichem Schlüssel still, statt die Kollision zu erkennen? (upstream PR 4344) Ändert sich Last-Modified bei jeder Änderung, die die Antwort beeinflusst (Rechte), sonst nur ETag? (Fork 165)
  - L6: Bleibt ein halb fertiger Bedienzustand (gegriffene Zeile per Tastatur/Touch) bei Morph-Refresh und Wegnavigieren erhalten? (upstream PR 4341) Zeigt das Formular nach einem Fehler den gespeicherten statt den eingegebenen Zustand (`*_in_database`)? (upstream PR 3510)
  - L3/L25: Fließen Namen nicht zugänglicher Datensätze in abgeleiteten Text (Suchattribut, data-*)? (upstream PR 4466) Kann ein Nur-Lesen-Mitglied über ein leeres Update kostenpflichtige Aktionen auslösen? (upstream PR 4347) `encrypts` ohne `support_unencrypted_data` bei Klartext-Altzeilen? (upstream PR 3510)
  - L33: Wird die Blank-Prüfung auf den normalisierten Wert angewendet („-“ wird nil und löscht)? (upstream PR 3510) Leeres Passwort: liefert `update` true, ohne den Digest zu ändern? (upstream PR 4191)
  - L14: Hält eine Warteschleife eine DB-Verbindung? (upstream PR 4465) Läuft ein teurer Scope (Regex) vor dem einschränkenden ID-Filter? (upstream PR 4347)
  - L13: Stimmt jeder Hinweistext mit dem Code überein (versprochene Ausnahmen, Auswirkung auf geteilte Daten anderer Familien)? (upstream PR 4347, 4474)
  - L16/L18: Übernimmt eine Kreditkarte die IBAN des Abrechnungskontos? (upstream PR 3510) Ruft der Sync Produkte ohne Einwilligung ab? (Bugfix 4524) Läuft eine Aktion ohne Provider trotzdem zerstörerisch? (upstream PR 4474) Läuft ein in `after_initialize` gestarteter Thread bei Puma-Clustern auch in den Workern? (Fork 168) Hinweistexte ohne Dollar-Annahme. (upstream PR 3020)
  - L7: Läuft ein Test leer durch, wenn nichts geprüft wird (Zähler und Mindestanzahl)? (upstream PR 3510) Läuft der Test gegen den Store der Produktion (Redis statt Memory)? (Bugfix 4328)
  - L26/L27/L30/L31: Gibt das verwaiste Konto den Wert frei, bevor der neue ihn übernimmt? (upstream PR 3510) Erkennt eine Bereinigung fremde Daten gleicher Form? (upstream PR 4339) Wird beim Bearbeiten ein bestehender Wert außerhalb der Allowlist akzeptiert? (Fork 156) Zeitstempel in der Konto-Zeitzone geparst? (upstream PR 4344) Erweiterte Bedingungen treffen alte Ereignisse erneut? (Bugfix 4150) Händler-Ownership nach Wertkollision? (upstream PR 4467)
  - L5: Eindeutige Migrationsversion nach parallelen PRs? (Bugfix 4435)
  - Review-Prompt (Teil D): Alle durchgerutschten Befunde fallen unter vorhandene Lektionsfragen. Vorschlag für Teil A (nur nach Owner-Ok): bei Migrationen ausdrücklich „alter Release läuft parallel“ prüfen lassen.
  - L33 (Fork 201, 27.10.): Normalisiert eine zentrale Eingabe-Umwandlung "" oder `null` zu einem leeren Wert ([]), den ein zerstörerischer Empfänger als „alles ersetzen durch nichts“ liest (update_rule conditions "" löschte alle Bedingungen)? Leere und null-Werte unverändert durchreichen, damit die Validierung des Empfängers greift. Wird bei geglücktem JSON.parse der geparste Wert verworfen (Nicht-Array)?
  - L7 (Fork 201): `all?` auf einer leeren Ergebnisliste ist immer wahr; zusätzlich einen erwarteten Treffer prüfen.
  - L11 (Fork 202, 27.10.): Neuer UI-Key (`copied`) nur in en/de angelegt, obwohl alle 16 Locales den Nachbar-Key (`copy_button`) übersetzen; Nachbar-Key-Test in test/i18n_test.rb ergänzen.
  - L7 (Fork 202): Layout-Test prüfte nur `document.body.scrollWidth`; zusätzlich rechte Kanten von Inhalt und Button gegen den Container prüfen und alle betroffenen Zeilen (OIDC und SAML) abdecken.
  - L12 (Fork 202): Gleiche handgebaute Kopierzeile zweimal im Diff → gemeinsames Partial; DS::Button `:sm` mit Text ist nur 28 px hoch, Standardgröße nutzen.
  - L1/L13 (Fork 203, 27.10.): Sperrt ein „Nutzer-Edit“ auch vorbefüllte Werte? Bearbeiten-Dialoge und PATCH-APIs senden jede Zeile vollständig zurück; nur geänderte Werte sperren (alte Sperrlage übernehmen), Vorbelegung bzw. API-Default (Eltern-Name) nicht als Edit werten.
  - L12 (Fork 203): Gleiche Test-Hilfsmethode in Web- und API-Test kopiert → in test/support (EntriesTestHelper) teilen; Keyword-Argument nicht wie Fixture-Accessor nennen (`categories:` verdeckt `categories(:x)`).
- 27.10. (Fork PR 206, Issue 3488 Trade-Republic-Login drosseln, vor dem PR behoben in 526d9e7): L3 (bekannte Art):
  Drossel nur je IP und je Nutzer reicht nicht, wenn Registrierung offen ist und jeder neue Nutzer Familien-Admin wird;
  mehrere Konten raten dann gegen dieselbe Ziel-Telefonnummer. Prüffrage geschärft: „Gibt es ein Ziel (E-Mail, Telefonnummer,
  Konto beim Drittanbieter), gegen das mehrere eigene Konten zusammen raten können? Dann zusätzlich je Ziel drosseln (gehasht).“
  L8: Poll-Budget nachgerechnet (QR ~90/min je Login, Settings und Accounts pollen parallel) und von 180 auf 300 erhöht.
  L13: Kommentar behauptete, initiate_login sende die gespeicherte PIN; die PIN wird nie gespeichert (attr_accessor), im Code prüfen.
  Auch: gemeinsamer Sitzungs-Lookup in Rack::Attack prüft jetzt den Inaktivitäts-Timeout wie Session.find_active_by_cookie.
- Nachtrag 27.10.2026 (PR-Check, upstream 4468, Pending→Posted unter Sperre): Nach dem Row-Lock galt ein Pending-Treffer mit geänderter external_id als „von einem anderen Import übernommen“ und wurde übersprungen; zwei parallele Syncs derselben gebuchten Buchung endeten so in „External has already been taken“ (Unique-Index) oder im Übernehmen eines zweiten Pending-Eintrags. Fix: Trägt der Treffer nach dem Sperren schon die eingehende external_id, ihn unverändert zurückgeben. Prüffrage: „Deckt die Nachprüfung nach dem Lock auch den Fall ab, dass der Konkurrent genau dieselbe Arbeit erledigt hat?“ (L-Nebenläufigkeit). Gemeldet, nicht gefixt: 4474 Wechselkurs-Refresh ohne/mit unbekanntem Provider bricht DataCacheClearJob vor dem Löschen ab, obwohl die Seite genau diesen Zustand verspricht → Prüffrage: „Läuft die Aktion hinter einem konfigurationsabhängigen UI-Text in genau diesem Zustand durch?“
- 27.10. (Fork PR 208, Issue 3360 Anfangssaldo beim Sure-Import, vor dem PR behoben): L1/L14 (bekannte Art):
  Erster Ansatz lief Balance::ForwardCalculator im Import, um das Ergebnis des späteren Syncs vorwegzunehmen. Der Sync lädt aber
  vorher Kurse und baut Holdings aus Trades neu (löscht Holdings ohne Trade) → Depotwerte verschwanden, eine unbekannte Währung brach
  den ganzen Import ab. Prüffrage: „Sagt der Diff das Ergebnis eines späteren Jobs voraus, ohne dessen Vorbereitungsschritte
  (Kurse laden, Holdings neu bauen, Purge)? Dann nur mit den Daten rechnen, die sicher feststehen, sonst altes Verhalten.“
  L1: Rohwert vs. geparster Wert: Bedingung prüfte den rohen Datums-String, die Datierung den geparsten → bei „not a date“
  widersprachen sich beide; eine gemeinsame Helper-Methode nutzen. L1: Flüsse müssen genau die Eintragstypen des Kalkulators
  abdecken (Trades bewegen auch Girokonten). Chunked Import-Sessions: In-Memory-Stand stirbt mit dem Chunk.
- 27.10. (Fork PR 207, Issues 3044+3392 PEM-Schlüssel Coinbase/Enable Banking, vor dem PR behoben in 8ea11d4): L14/L1/L13 (bekannte Art):
  L14: Regex mit faulem `(.*?)` plus Rückverweis `\1` auf ungedeckelter Eingabe ist quadratisch (160 KB = 5 s, Rack erlaubt 4 MB);
  Körper auf `[^-]*` begrenzen und Eingabe deckeln. Prüffrage: „Läuft eine neue Regex auf freier Nutzereingabe ohne Längengrenze,
  mit Rückverweis oder verschachteltem `.*`?“ L1: Fehler, die nur im Hintergrund-Sync entstehen, sieht der Nutzer nicht, wenn die
  Provider-Ansicht `sync_error` nicht zeigt → beim Speichern validieren (nur bei Änderung des Feldes, sonst blockieren Altdaten).
  L13: Fehlermeldung für Ed25519-Secret riet, BEGIN/END-Zeilen einzufügen, die es dort nicht gibt; je Ursache eigene Meldung.
  L14: Schlüssel wurde pro API-Request neu geparst → einmal je Provider-Instanz memoisieren.
- **27.10.2026, Fork-Branch claude/project-thread-z5ijik (Issue 2119, Holding-Übernahme beim Sync), code-review max vor PR, behoben:**
  L8/L21: Savepoint plus DebugLogEntry um einen vorhersehbaren Konflikt (external_id hält schon eine andere Zeile) hätte den ganzen
  Provider-Snapshot verworfen und bei jedem Sync neu geloggt. Prüffrage: „Ist der Fehler, den der neue rescue/Savepoint auffängt,
  aus lokalem Zustand vorhersehbar? Dann vorher prüfen (hier `external_id_taken?`) und den Rest der Änderung durchlassen; der
  Savepoint bleibt nur Netz für Races.“ L13: Log-Text „adopt“ passte nicht zu allen Zweigen (auch eigene Zeilen), Testname versprach
  Sicherheits-Sperre, die der Test nie berührt.
- **27.10.2026, Fork PR 210 (Issue 3501, Dialog schließt bei Textauswahl), code-review max vor PR (zwei Runden), behoben:**
  L5/L34: Ein Klick-außerhalb-Handler, der nur das Ziel des `click` prüft, schließt bei Zügen über die Inhaltskante (Druck innen,
  Loslassen außen und umgekehrt) und bei Tastatur-Klicks auf Knöpfe, die sich selbst entfernen (Ziel ist dann abgehängt).
  Zweite Runde: gemerkter Pointer-Zustand blieb nach `pointercancel`/Rechtsklick stehen und ließ einen späteren Tastatur-Klick
  schließen. Prüffrage: „Gilt die Entscheidung für Maus, Touch UND Tastatur (`detail === 0`)? Wird jeder gemerkte Eingabezustand
  auf jedem Endweg (click, cancel, kein click) zurückgesetzt?“ L6: Listener als `data-action` (mit `:capture`) statt
  addEventListener (docs/llm-guides/ui.md). L13: Kommentare an Umgehungen (stopPropagation im Regel-Editor) nachziehen, wenn sich
  das beschriebene Verhalten ändert.
- **27.10.2026, Fork PR 211 (Issue 3223, Wertpapierwechsel per getipptem Ticker und API), code-review max vor PR, behoben:**
  L5/L13: `name_when_new` an einer Such-Combobox macht jede nicht ausgewählte Eingabe zum Freitext („Apple“ statt Auswahl) und
  der Resolver wählte dann still ein anderes Wertpapier, gesperrt gegen Syncs. Prüffrage: „Ändert ein neuer Freitext-Weg, was
  bisher automatisch ausgewählt wurde? Kann ein Name statt Ticker durchrutschen?“ L2: Cash-Wertpapiere sind kontogebunden und
  waren als Quelle UND Ziel möglich; eine Prüfung im Modell (`remappable_to?`) statt drei verstreuter Ziel-Prüfungen. L21: Nach
  dem gespeicherten Umbau darf ein Nachschlagen (`find_by!`) nicht in einen 500er laufen; Rückfallwert wählen. L8: API-Params
  vor `permit` auf Hash prüfen (`{"holding": "x"}` gab 500). L14: Neuberechnung bei unverändertem Ziel überspringen.
- **27.10.2026, Fork PR 216 (Issue 3352, Split-Knopf ohne Recht), code-review max vor PR, behoben:**
  L2: Wer einen Knopf nach Recht ausblendet, prüft alle Knöpfe derselben Ansicht mit demselben Muster („sichtbar, aber beim
  Speichern verweigert“): im Kategorie-Dropdown auch „Transfer zuordnen“ und die Ausschluss-Checkbox; Dropdown suchte die Buchung
  familienweit statt in `accessible_by`. L6: Eine Rechte-Prüfung auf einer Aktion, die im Modal-Frame lädt (new/edit), braucht
  `frame_redirect_to`, sonst zeigt Turbo „Content missing“ statt der Meldung. Prüffrage: „Lädt die verweigerte Aktion in einem
  Turbo-Frame?“
- **27.10.2026, Fork-PR SSO-only-Registrierung (Issue 1430), code-review vor PR, behoben:**
  L2: Wer einen Einstieg komplett sperrt (Registrierung bei SSO-only), prüft den Bootstrap: Auf einer frischen Instanz
  leitet `self_hosted_first_login?` auf die Registrierung um, und bei JIT `link_only` kann SSO niemanden anlegen; ohne
  Ausnahme „noch kein User“ wäre die Instanz ausgesperrt. Prüffrage: „Wie entsteht der erste Benutzer, wenn dieser Weg zu ist?“
  L13: Eine neue Wirkung eines bestehenden ENV-Schalters (AUTH_LOCAL_LOGIN_ENABLED sperrt jetzt auch Registrierung) gehört in
  die Hosting-Doku (docs/hosting/oidc.md), sonst wundern sich Self-Hoster nach dem Update.
- **27.10.2026, Fork-PR IP-Adressen verschlüsseln (Issue 387), code-review max vor PR, behoben:**
  L5: Wer eine Spalte verschlüsselt, prüft Nachbarspalten mit derselben Information: ein ungesalzener SHA-256-Digest einer
  IPv4-Adresse ist in Minuten umkehrbar und macht die Verschlüsselung wertlos; Digest per HMAC mit Schlüssel aus
  `key_generator`. Prüffrage: „Liegt der geschützte Wert noch in anderer Form (Hash, Kopie, Log) daneben?“ L5: Datenmigration
  mit PII nicht über `execute`/`select_rows` der Migration (die schreibt jedes SQL samt Klartext in die Ausgabe), sondern über
  `connection` direkt, nur Zähler ausgeben. L5: Zeilenweises Umschreiben einer heißen Tabelle (sessions) nicht in der einen
  DDL-Transaktion; `disable_ddl_transaction!` plus Transaktion je Batch, ein UPDATE … FROM (VALUES …) je Batch.
  L10: Backfill-Test deckt jede neu aufgenommene Tabelle ab (hier fehlten Impersonation-Logs).
- **27.10.2026, Fork-PR OIDC-Cookie-Überlauf (upstream Issue 1571), code-review max vor PR, behoben:**
  L4: Wer Zustand aus der Browser-Session (Cookie) in eine gemeinsam genutzte DB-Zeile verlegt (hier: id_token einer
  wartenden MFA-Anmeldung auf `oidc_identities`), verliert die Bindung an den Browser; zwei parallele Anmeldungen
  überschreiben oder vertauschen den Wert. Lösung: Zufalls-Nonce plus Datensatz-ID im Cookie, Abruf nur mit passender
  Nonce (`secure_compare`). Prüffrage: „War der Wert vorher pro Browser? Was passiert bei zwei Geräten gleichzeitig?“
- **27.10.2026, Fork-PR Kategorie bei Umbuchungen (Issue 1059), code-review max vor PR, behoben:**
  L7: Vor dem PR nach bestehenden Tests suchen, die das alte Verhalten festschreiben (hier „confirming a transfer keeps
  the outflow category“); erst der volle Testlauf fand ihn. Prüffrage: „rg nach dem Attribut im Testname, bevor die Suite läuft.“
  L16: Wer ein Attribut sperrt, damit ein Sync es nicht zurückschreibt, prüft alle Schreibstellen im Import-Adapter, nicht nur
  `enrich_attribute` (die Auto-Kategorie für „Contribution“ ignorierte die Sperre). L1: Eine Sperre, die eine Aktion setzt,
  wird beim Rückgängigmachen (Transfer löschen) wieder gelöst, sonst bleibt die Buchung für Regeln und Syncs dauerhaft gesperrt.
- **27.10.2026, Fork-PR Wechselkurs-Tests in Summen (upstream Issue 1607), code-review max vor PR, behoben:**
  L7: Ein Test, der einen Fallback dokumentiert („fehlender Kurs → 1:1“), legt einen Kurs auf einen Nachbartag, sonst
  unterscheidet er exakte Datumssuche nicht von „nächster Kurs“. Jede SQL-Spalte mit eigener Umrechnung (hier der
  Zins-Zweig) braucht eine eigene Assertion mit Kurs ≠ 1. Assertions, die das Ergebnis nur so etikettieren, wie es
  angefragt wurde (Währung der Serie), prüfen nichts; streichen. Prüffrage: „Würde der Test rot, wenn ich genau diese
  Zeile kaputt mache?“ (Mutationsprobe je Spalte).
- 27.10.2026, Fork 238 (KI-Probe-Cache-Dauer, upstream Issue 3279), Vor-PR-Review, behoben:
  - L31 (Zeitbezug, bekannte Art): Aus dem Cache gelesene Zeitstempel behalten die Zone der schreibenden Anfrage; `l(..., format:)` rechnet nicht um, ein Admin sah die Ortszeit eines anderen. Prüffrage: Werden gecachte oder serialisierte TimeWithZone-Werte angezeigt, vorher `.in_time_zone` auf die Zone des Betrachters.
  - L7 (Test, bekannte Art): `freeze_time` schneidet Mikrosekunden ab; Stubs aus `setup` (vor dem Einfrieren erzeugt) können über eine Sekundengrenze ein anderes Minimum liefern. Prüffrage: Alle zeitabhängigen Stubs innerhalb von `freeze_time` bauen. ENV-Variablen, die der Test liest, in die Reset-Liste der Testdatei aufnehmen.
  - L1 (Randfall, bekannte Art): Berechnete „gültig bis“-Zeit kann schon vorbei sein (langsame Prüfungen > TTL) oder auf einem anderen Tag liegen (lange TTL). Prüffrage: Angezeigte Ablaufzeiten auf Vergangenheit und Tageswechsel prüfen.
  - L12 (i18n): Deutsches „vor %{time_ago}“ ist mit Rails-Dauern im Nominativ ungrammatisch („vor weniger als eine Minute“). Satz so bauen, dass jede Dauer passt.
- 27.10.2026, Fork 239 (eigener Zeitraum im Period-Picker, upstream Issue 22), Vor-PR-Review, behoben:
  - L6 (UI-Zustand, bekannte Art): Ein Dialog mit vorbelegtem Formular muss beim erneuten Öffnen zurückgesetzt werden (Werte UND per JS geschriebene min/max), sonst kommen mit Abbrechen/Escape verworfene Eingaben zurück. Prüffrage: Öffnen → ändern → Abbrechen → wieder öffnen durchspielen.
  - L6 (History, bekannte Art): Frame-Formular mit festem `turbo_action: advance` legt beim Übernehmen des unveränderten Werts einen doppelten History-Eintrag an; unverändert → replace. Prüffrage: Gibt es einen „nichts geändert“-Weg, und was macht Zurück danach?
  - L1 (Randfall): Datumsbereich mit Start = Ende erzeugt eine Ein-Punkt-Serie, die der Chart als leer zeigt; die Felder brauchen Mindestabstand. Prüffrage: Kleinster und größter erlaubter Bereich, auch der Vorbelegung (MTD am Monatsersten).
  - L10 (eine Regel, ein Ort): Serverseitige Kappung „Ende ≤ heute“ hätte bestehende Links mit vordatierten Buchungen verändert; Regel nur im Formular (max). Prüffrage: Ändert eine neue Server-Regel das Ergebnis bestehender URLs?
  - L12 (Design-System): Ein `display: contents`-Wrapper macht den leeren Wrapper von `DS::Dialog(disable_frame: true)` zu einem zusätzlichen Flex-Element mit Gap. Prüffrage: Was rendert eine Komponente außer dem Sichtbaren in die Toolbar des Aufrufers?
- 27.10. Fork PR 242 (upstream Issue 2422, Verschlüsselungs-Schlüssel nachträglich, /code-review vor PR, 7 Befunde behoben):
  - L4: Backfill schrieb ohne Sperre über rotierende Tokens (Questrade/SnapTrade/Trade Republic) → nur Klartext-Felder umschreiben (encrypted_attribute?), Doku stoppt worker während der Umwandlung.
  - L16/L3: handgepflegte Backfill-Liste (16 von 55 Tabellen) durch Discovery über ApplicationRecord.descendants ersetzt; Test vergleicht gegen alle Modelle mit encrypted_attributes. ActiveRecord::Base.descendants würde ActionText (Tabelle fehlt) einschließen.
  - L18/L19: Doku-Anleitungen mit Docker-Stack Schritt für Schritt prüfen: compose.example.yml reichte ENV-Schlüssel gar nicht weiter; Rollback mit `latest` kann ein neueres (verschlüsseltes) Backup treffen; Bestands-.env mit nie aktiven Schlüsseln wird durch Compose-Update scharf geschaltet.
  - L7: Kommentar nach Entfernen der Liste veraltet.
- 30.10.2026, Review upstream PR 4598 und Fork PR 244 (Sidebar-Sparkline-Timeout), /code-review max + CodeRabbit, behoben in 6a83e1d1 und f68110a5:
  - L22 (Ursache statt Symptom, neue Art): Ein flakiger Systemtest war ein echter Bug. Der Timer wurde erst bei `turbo:frame-load` gestoppt, Turbo fügt den Inhalt aber einige Repaints vorher ein; ein Ablauf in der Lücke überschreibt das fertige Diagramm dauerhaft. Prüffrage: Bevor ein flakiger Test gelockert wird, im Browser Ereignisse protokollieren und prüfen, ob die Flake einen echten Ablauf-Fehler zeigt. Turbo-Frames: Timer und Zustände am Ende der Anfrage (`before-fetch-response`) beenden, nicht an `frame-load`.
  - L7 (bekannte Art, geschärft): Ein Regressionstest mit Pause vor `before-frame-render` war auch ohne Fix grün, weil der Render das Badge überschrieb und `assert_no_selector` 5 s wartete. Prüffrage: Timing-Tests mit Gegenprobe (Fix entfernen) mehrfach laufen lassen; Vorbedingung des Szenarios (hier: Antwort vor Fristablauf) im Test selbst messen und prüfen.
  - L8 (bekannte Art): Erst stoppte jede Antwort den Timer, auch 404/500; der Warnhinweis für Fehler ging verloren. Prüffrage: Wer auf „Antwort angekommen“ umstellt, unterscheidet Erfolg (`fetchResponse.succeeded`) und Fehler.
  - L9 (bekannte Art): Markup-Änderung im gecachten Sidebar-Fragment (`skip_digest`) ohne Hochzählen der Cache-Version. Prüffrage: Ändert ein Helper Markup in einem manuell versionierten Fragment, Version hochzählen.
- Nachtrag 31.10.2026 (PR-Check): (1) upstream 4466: Textlich konfliktfreier Merge mit main brach den neuen main-Test des Demo-Generators, der alle Datenschritte stubbt, aber nicht den neuen Schritt `create_sample_rules!` des PR (NoMethodError auf nil-Kategorie). Fix: Schritt in die Stub-Liste. Prüffrage: „Ändert main dieselbe Datei wie der PR, die Tests dieser Datei auf dem Merge-Stand laufen lassen; ein sauberes merge-tree reicht nicht“ (L13). (2) upstream 3246: main machte die Sankey-Vorschau zusätzlich opt-in (cashflow_preview_enabled); der CSP-Test des PR aktivierte nur preview_features und fand das Element nicht mehr. Fix: Test setzt beide Präferenzen. Prüffrage: „Hängt ein Test an einem Feature-Gate, bei main-Änderungen am Gate (User-Präferenzen) mitprüfen.“
- 31.10.2026, upstream PR 4604 (Sparkline-Timeout), Codex P2 + CodeRabbit-Nitpick, behoben in 7426ae96:
  - L8 (bekannte Art, geschärft): `fetchResponse.succeeded` war zu grob. Eine abgelaufene Sitzung leitet auf die Anmeldeseite um, Fetch meldet 200, der Timer stoppte, Turbo meldet aber `frame-missing` und rendert nichts; das Badge kam nie. Fix: Timer bei `turbo:before-frame-render` stoppen, das nur für eine Antwort mit passendem Frame kommt. Prüffrage: „Erfolg“ an dem Ereignis messen, das den gewünschten Inhalt wirklich bestätigt (passender Frame wird gerendert), nicht am HTTP-Status; Umleitungen auf Login-Seiten mitdenken.
  - L7 (bekannte Art): Der Fehler-Test konnte auch mit falscher Verdrahtung grün sein, wenn die 500-Antwort nach der 300-ms-Frist kam. Fix: Fehler- und Frame-fehlt-Test laufen mit 1,5-s-Frist und prüfen die Antwortzeit. Prüffrage: Jede Vorbedingung eines Timing-Tests (Antwort vor Frist) im Test messen, nicht nur im Render-Lücken-Test.
  - Test-Falle: `mattr_accessor :response` in einem per `prepend` eingehängten Controller-Modul überschreibt `ActionController#response` (NoMethodError `committed?`). Prüffrage: Hilfsnamen in Controller-Prepends nie wie Controller-Methoden nennen.
- Nachtrag 31.10.2026 (Nachlauf PR-Check): (1) upstream 4190: `with_defaults(password_challenge: "")` füllt nur fehlende Schlüssel; JSON null oder ein Formularfeld ohne Wert blieb nil, und die Modellprüfung `unless: -> { password_challenge.nil? }` sprang nicht an → Passwortänderung ohne altes Passwort (auch auf main). Fix: Wert mit `.to_s` erzwingen, Tests für null und leeres Feld. Prüffrage: „Kann ein Sicherheits-Parameter per JSON null/leerem Feld nil werden, und überspringt eine Validierung dann die Prüfung?“ (2) upstream 4206: Digest und Zahlen aus derselben lazy Relation → bei Zugriffsänderung im Lauf auseinander; IDs einmal materialisieren. (3) upstream 4466: Platzieren „direkt unter der Gruppe“ in einer Schleife dreht die Reihenfolge mehrerer Elemente um → Anker nach jedem Element weiterschieben, Test mit zwei Elementen. (4) Neue Locales aus main (id) brechen Locale-Vollständigkeitstests des PR auch ohne Textkonflikt → nach main-Merge immer i18n_test laufen lassen.
- 31.10.2026, Fork-Branch claude/project-thread-3kr7ey (upstream Issue 1346, Anhänge beim Anlegen), /code-review vor dem PR:
  - L6 (bekannte Art, geschärft): Bei 422-Re-Render des Anlege-Formulars waren die gewählten Dateien still weg (Browser füllen file-Inputs nie neu), das Feld lag zudem in einem zugeklappten Disclosure. Fix: Disclosure öffnen und DS::Alert „Dateien erneut wählen“, nur wenn Dateien gesendet wurden. Prüffrage: „Was passiert mit einem neuen file-Input bei Fehler-Re-Render und bfcache?“
  - L6: Ein wiederverwendeter Stimulus-Controller ohne eigenen Submit-Knopf verwarf seine Limit-Prüfung (zu viele/zu große Dateien) → Upload lief bis zum Server. Fix: setCustomValidity auf dem Input plus Text im Dropzone. Prüffrage: „Verliert ein in ein anderes Formular verschobener Controller Funktionen, die an fehlenden Targets hingen?“

**Nachtrag 31.10.2026 (Fork 247, upstream Issue 3245):**
- L1/L7: SQL-Suche (ILIKE) auf verschlüsselten Spalten (User email deterministisch, Namen nicht-deterministisch) trifft nie; CI-Schritt „Encryption tests“ läuft Testdateien mit `encryption_ready?` erneut mit Schlüsseln. Prüffrage: Filtert/sortiert der Diff in SQL auf einer `encrypts`-Spalte? Dann beide Modi testen.
- L3: Rohe Fehlertexte (Sync#error) können importierte Zeilenwerte enthalten („Failing row contains …“); nicht in Admin-Ansichten zeigen.
- L6: Wird eine Liste paginiert/durchsuchbar, müssen Aktionen und Zurück-Links Suche, Filter und Seite behalten.
- L8: Pagy wirft bei page=0; Seitenparameter vorher klemmen.
- L14: String-Joins, die einen Tabellennamen enthalten, lassen Rails die Association-Joins aliasen (families → families_users) und brechen Bedingungen; Subquery als korrelierte SELECT-Spalte statt String-Join.
- Nachtrag 01.11.2026 (PR-Check, neue CodeRabbit-Befunde nach den Pushes vom 31.10.): (1) upstream 4466: Der Merker „letzte Regel, die Gruppe X verlassen hat“ lebte nur im Importer; Session-Importe kommen in Chunks mit je neuem Importer, also Reihenfolge-Fehler an Chunk-Grenzen. Fix: Fallback aus der DB (Lauf der von dieser Session schon importierten Regeln direkt darunter). Prüffrage: „Lebt Zustand im Importer-Objekt, der über Session-Chunks reichen muss?“ (L13; dieselbe Falle hatte schon import_recurring_allocations). (2) upstream 4190: Der eigene Ersatz für Rails' password_challenge-Prüfung (validations: false) verlangte immer einen Digest; Rails überspringt Nutzer ohne Digest. SSO-Nutzer konnten kein erstes lokales Passwort mehr setzen. Prüffrage: „Wer eine Framework-Validierung nachbaut, vergleicht Zeile für Zeile mit dem Original, auch die Ausnahmen (nil-Digest).“ (3) upstream 4206: Ein Generator (Abo-Prüfung) schrieb kein account_id in die Metadaten, so griff der Lese-Filter für nicht mehr geteilte Konten nicht. Neuer Metadaten-Schlüssel darf bestätigte Insights nicht wiederbeleben: als Konto-Schlüssel wie accounts_digest behandeln. Prüffrage: „Deckt ein neuer Lese-Filter alle Erzeuger ab, und weckt ein neuer Metadaten-Schlüssel bestätigte Zeilen?“ (4) main selbst war am 01.11. rot (3 datumsabhängige Tests: Pages-Spending-Trend, Bills snoozed, Reports treemap), also vor jedem „PR rot“ main am selben Tag laufen lassen.
- Nachtrag 02.11.2026 (upstream 4687, Kostenbasis-Editor lazy): (1) Codex P1: Eigener lazy turbo-frame je Zeile dupliziert die inzwischen gemergte Lazy-API von DS::Popover (frame_id/frame_src) und legt trotzdem pro Zeile einen Frame an. Fix: DS::Popover-API nutzen. Prüffrage: „Hat main seit dem Fork-PR eine Komponente bekommen, die genau das kann (vor Upstream-Gang main neu lesen)?“ (2) CodeRabbit: Ein fehlgeschlagener Frame-Load ließ den Platzhalter stehen, erneutes Öffnen lud nicht neu. Fix in DS::Popover: turbo:fetch-request-error und turbo:frame-missing zeigen einen Fehlertext, nächstes Öffnen lädt neu. Prüffrage: „Was zeigt ein Lazy-Frame bei Netzfehler/404/500, und gibt es einen Weg zum erneuten Laden?“
  - (3) CodeRabbit-Nachtrag: `turbo:fetch-request-error` bubbelt; ein auf dem Frame registrierter Handler fing auch Fehler beim Absenden eines Formulars im Frame ab und ersetzte das Formular samt Eingaben. Fix: nur bei `event.target === event.currentTarget` reagieren. Prüffrage: „Bubbelt das Ereignis, und kann es aus Kind-Elementen (Formulare, verschachtelte Frames) kommen?“
- 03.11.2026 Wochenauswertung (36 Befunde; Upstream 16 in 7 PRs, Fork 11 in 3 PRs, Bugfix-Rückblick 9; Liste befunde-woche-2026-11-03.md; 18 durchgerutscht, keine neue Lektion):
  - L25: Wird die Sichtbarkeit abgeleiteter Daten (Insights, Audits) beim Lesen geprüft, nicht nur beim Erzeugen (Freigabe entzogen, Mitglied neu, Abo auf privates Konto verschoben)? Trägt jede abgeleitete Zeile die Konto-Kennung, die der Lese-Filter braucht, und ist sie kein veralteter Schnappschuss? Enthalten kontolose Zusammenfassungen Beträge privater Konten? (upstream PR 4206)
  - L33: Kann ein Pflichtfeld als bloßer Key (nil) ankommen und `with_defaults`/`presence`-Prüfungen umgehen? (upstream PR 4190)
  - L2: Haben reine SSO-Nutzer einen Weg, ein erstes lokales Passwort zu setzen? (upstream PR 4190) Verliert ein Re-Render-Weg (fehlendes Konto) Dateiauswahl und Hinweis? (Fork 246)
  - L26: Lebt Reihenfolge-Zustand nur in einer Importer-Instanz und geht über Session-Chunks verloren? (upstream PR 4466)
  - L8: Wird ein fehlgeschlagener Lazy-Load beim nächsten Öffnen wiederholt (Turbo beobachtet den Frame nur einmal)? (upstream PR 4687) Login-Redirect als Erfolg kam trotz Prüffrage vom 27.10. erneut (upstream PR 4604): bei jedem fetch/Frame-Erfolg `response.redirected` bzw. Ziel-URL prüfen.
  - L6: Reagiert ein Handler auf blubbernde Ereignisse innerer Formulare (`event.target === event.currentTarget`)? (upstream PR 4687) Steht eine Fehlermeldung in einem geschlossenen Details-Panel? (Fork 246)
  - L4: Laufen zusammengehörige Writes (Flag, Weitergabe, Zuteilung) in einer Transaktion, unter Sperre neu gelesen, und Klemmung im selben UPDATE wie das Flag, wenn ein CHECK-Constraint beide verbindet? (Fork 250)
  - L12: Ist ein Datei-Picker per Tastatur bedienbar (kein `hidden` auf dem Input, Dropzone fokussierbar)? (Fork 246)
  - L1: Zeigt eine Umrechnung eine Null, obwohl kein Ausgangswert existiert? (Fork 243)
  - L7/L31: Hängen Tests vom heutigen Datum ab (scheitern am Monatsanfang)? `travel_to` auf Randtage. (Bugfix 4637)
  - L10: Zählen Überweisungen zwischen eigenen Konten in kontobezogenen Flüssen (Sankey) gleich wie in der Gesamtsicht? (Bugfix 4180)
  - L16: Werden Provider-Parameter gegen die echte API-Doku geprüft (ignorierte Parameter liefern still den ganzen Verlauf)? (Bugfix 4565)
  - Review-Prompt (Teil D): Alle durchgerutschten Befunde fallen unter vorhandene Schritte; kein Vorschlag für Teil A.
- 03.11.2026 Maintainer-Reviews fremder Upstream-PRs (erster Lauf, 60 Befunde aus 35 PRs; 35 bekannt, 22 durchgerutscht, 3 neu → L35; Liste befunde-woche-2026-11-03.md Abschnitt D):
  - L35 neu (Währungs- und Zahlenformat-Neutralität), siehe oben.
  - L20: jjmata verlangt bei jedem UI-PR Screenshots für Mobil, Desktop und Dark Mode und bei neuen Funktionen Beispieldaten im Demo-Generator (upstream PR 4600, 4615, eigener 4466). Prüffrage: Zeigen die Demo-Daten die neue Funktion, und liegen alle drei Screenshot-Varianten vor?
  - L21 (häufigster Punkt, 9×): Gibt es die Funktion schon in einer eingebundenen Bibliothek (d3 `sankeyCenter`, upstream PR 4642), in einer Nachbardatei oder als dritte Kopie eines Controller-Musters (`clear_filter`, upstream PR 4663)?
  - L9 (zu breit): Invalidiert ein Fingerprint mehr als nötig (ganze Familie statt gelesener Konten, globales `maximum(:updated_at)` über alle Familien, Zeitraum-Key statt Monats-Keys)? (upstream PR 4678, 4596)
  - L1: Liefert der Standardzustand (nichts ausgewählt) etwas anderes als gedacht (alle Währungen statt Familienwährung)? (upstream PR 4531) Trägt ein Formular den aufgelösten Standard statt nur den expliziten Parameter weiter? (upstream PR 4514) Float-Gleichheit nach getrennter Rundung, gieriger Regex? (upstream PR 4666)
  - L33: `nonzero?` verwechselt nil (nie gesetzt) mit bewusst 0. (upstream PR 4555) Eigener Zahl-Regex strenger als der Parser daneben (`to_d`)? (upstream PR 4651)
  - L8: Fängt die rescue-Liste alle Geschwister der Fehlerhierarchie? Haben Socket-Writes zum Proxy einen Timeout? (upstream PR 4651, 4695)
  - L6: Stimmen Breitenberechnungen in versteckten Dialogen (clientWidth 0)? Sendet ein Formular doppelt, weil DS::Select schon abschickt? textContent mit verschachtelten Badges? (upstream PR 4642, 4531, 4633)
  - L2: Gilt eine Änderung in einem geteilten Helfer (Sanitizer) für alle Strategien, die ihn nutzen? (upstream PR 4558)
  - L12: DS::Disclosure-Summary braucht einen w-full-Wrapper für justify-between. (upstream PR 4462)
- 04.11.2026 Nachtrag Fork-PR #3793 (Herkunft von Art/Kategorie beim Transfer-Match):
  - L1: Wird beim erneuten Ausführen einer idempotenten Aktion (confirm! auf bereits bestätigtem Transfer) der eigene Wert als „vorheriger Wert“ gespeichert? Herkunft nur beim ersten Übergang aufzeichnen.
  - L1: Kann ein gespeicherter Wiederherstellungswert fehlen oder nil sein (metadata ohne Key) und dann ein Pflichtfeld leeren? Fallback auf den bisherigen Standard.
  - L4: Neue Zeilensperre in einem Pfad, der neben Code mit fester Sperrreihenfolge läuft (Matcher sperrt nach id)? Lieber die vorhandene Sperre (Transfer-Zeile) nutzen als eine zweite, abweichend geordnete.
- 05.11.2026 Nachtrag Fork-PR 252 (Herkunft von Art/Kategorie beim Transfer-Match):
  - L4: Wird ein Zustand (pending/confirmed) aus dem im Request geladenen Objekt gelesen und danach per Update unter Zeilensperre geschrieben? Check-then-write: Status unter der Sperre lesen (Transfer.lock.where(id:).pick(:status)), nicht per lock!/reload, wenn Aufrufer die geladenen Associations weiterverwenden.

- **05.11.2026, Fork #240 (Sammelaktionen für Überweisungen), L2/L13:** (1) Neue Aktion für einen Sonderfall nicht durch Ausblenden der bestehenden Aktionen „absichern“: Owner wertete das als Verschlechterung. Prüffrage: Verschwindet durch den Diff ein bisher sichtbares Bedienelement? Dann Owner fragen oder die Aktion für den Sonderfall mitbauen. (2) Kaskaden-Löschen plus Einzel-Löschen derselben Auswahl: abhängige Datensätze (Gebühren), die die Kaskade mitnimmt, aus dem Einzelweg herausnehmen, sonst doppelt gelöscht/gezählt. (3) Vorbelegen eines Formulars aus fremdem Datensatz: nur Werte vorbelegen, die das Formular für diesen Nutzer anbietet (Konten ohne Freigabe nicht als Hidden-Value ausliefern).

- **06.11.2026, Upstream-Stapel 4754–4760 (Bot-Reviews nach der Einreichung):**
  - L2: Neue Rechte-Regel (Schreibrecht auf ein Konto, dessen Saldo Überweisungen zählt) nur am Unlink-Weg gebaut; Einzel-Löschen eines Beins und Sammel-Löschen umgingen sie (4757). Prüffrage: Welche anderen Wege zerstören denselben Datensatz per Kaskade?
  - L4/L26: `saved_change_to_*?` im after_commit ist leer, wenn im selben Request danach noch gespeichert wird (4757). Änderung in after_save merken.
  - L1/L13: Header-Erkennung nur mit BOM-Entfernung, aber Spaltenlabels als kanonische Namen gespeichert; mit BOM oder anderer Schreibweise blieb die Spalte leer (4754). Labels immer auf die tatsächlichen Header auflösen.
  - L3 (Datenschutz): Seite, die Haushalts-Admins öffnen können (Einladungslink), zeigte je nach Existenz eines Kontos andere Inhalte (4758). Neutral heißt: jede Seite, die die dritte Partei sehen kann, gleich rendern.
  - L19/L27: `update_all` umgeht Callbacks (hier Benachrichtigungs-Baseline) (4759); „lock: :until_executed“ dedupliziert ActiveJob-Wrapper nicht, weil jede Einreichung eine neue job_id hat (4760).
  - L16: Ein Reset darf nur löschen, was der Import im selben Fenster und innerhalb `max_history_days` des Anbieters wieder holt; Kontosync statt Familiensync, weil der an kaputten Verbindungen hängen bleibt (4760).
  - Prozess: Nie `i18n-tasks normalize` vor `git commit -a` laufen lassen; es formatiert alle Locale-Dateien um (passiert auf 4756, per Folge-Commit zurückgenommen).
- **06.11.2026, Upstream 4754–4760, zweite Review-Runde (jjmata und CodeRabbit):**
  - L1: Spaltenlabels aus Daten gelesen, die von einer vorherigen Einstellung abhängen (rows_to_skip vor dem Template), und Header nur aus der ersten physischen Zeile statt dem ersten CSV-Datensatz (4754). Header immer aus der Rohdatei mit dem CSV-Parser lesen.
  - L21: Konstante wiederholt eine Liste, die es schon gibt (Export-Header) (4754). Aus der Quelle ableiten (zip).
  - L6: Suche nach IANA-Kennung mit Unterstrich fand das Label mit Leerzeichen nicht (4755). Prüffrage: Wie tippt ein Nutzer den Wert, den wir im Label umformatiert haben?
  - L2: Neue Schutzregel (Konto zählt Überweisungen) nicht an Split-Kindern und nicht an der Regel-Aktion „Als Überweisung markieren“ geprüft (4757). Prüffrage: Welche Wege erzeugen oder löschen denselben Datensatz noch (Regeln, Splits, Sammelaktionen)?
  - L2: Validierung nur bei geändertem Wert, nicht bei geändertem Typ (will_save_change_to_action_type?) (4759); Namen mehrerer Provider-Händler gleich, also mehrdeutig (4759); Split-Zeilen anders als Bedingungen auflösen (4759).
  - L8: Einreihungs-Sperre in Rails.cache ist nicht prozessübergreifend; Redis nutzen und die Sperre freigeben, wenn perform_later scheitert (4760).
  - L13: Eigene E-Mail einladen gab Erfolg zurück, obwohl die Einladung nie nutzbar ist (4758). Explizit validieren.
- **06.11.2026, Nachtrag nachgeholtes Review der Fix-Commits (4757, 4760):** Alle Muster waren schon Lektionen (L1, L2, L4), sie sind trotz Prüfliste durchgerutscht; deshalb Prüffragen geschärft statt neue Lektionen.
  - L2 geschärft: Die Wege-Tabelle zählt auch, was ein Vorgang mitnimmt (Split-Kinder, Gegenbuchung, Gebühren und deren Konten) und alle Wege, die Kinder löschen (Aufteilung aufheben/neu aufteilen in Web und API). Eine gemeinsame Methode (`Transfer#accounts_changed_by_removal`) für alle Wege nutzen; Regel-Aktionen und Assistent/MCP brauchen dieselben Vorbedingungen wie der manuelle Weg (Current.user ist dort nil). Wer Datensätze anderer Konten löscht, synct diese Konten auch.
  - L4 geschärft: Einreihungs-Guard mit Token des Jobs (nur eigenen Guard löschen), Freigabe nach dem Lock, Guard behalten bei Sidekiq-Shutdown und Deadlock-Retry (ApplicationJob hat retry_on Deadlocked trotz `sidekiq_options retry: false`), Redis-Fehler beim Setzen als Fehlermeldung statt 500.
  - L13: Eigener Fix baute einen Absturz ein (Hash-Lookup nil für Einträge ohne Transfer im Sammel-Löschen). Prüffrage: Deckt der neue Code alle Eintragsarten ab, die der Weg erreicht (Bewertung, Trade)?
  - Prozess (neu, in REVIEW-PROMPT.md Teil B): Jeder Fix-Commit bekommt vor dem Push /code-review high auf den Fix-Diff.
  - Nebenbefund für eigenen Thread: DELETE /api/v1/transactions/:id prüft auf upstream main kein Schreibrecht.
- **09.11.2026, Upstream 4189 (Review jaysbeekay zum Abfrage-Zähltest):** Schwankende Abfragezahl mit `<= baseline + 1` zugelassen statt Ursache gesucht; der Reviewer bemängelte, dass so eine echte Zusatzabfrage durchrutscht. Ursache war der Query-Cache: der Zähler ignorierte `payload[:cached]`, und ob die zweite Konten-Preload-Abfrage ein Cache-Treffer ist, hängt von der ID-Reihenfolge im IN ab (Postgres-Zeilenreihenfolge). Prüffrage: Schwankt eine Zählung, zuerst Cache, Reihenfolge und Batching prüfen; Toleranzen in Zähltests nur mit nachgewiesener, nicht behebbarer Ursache.
- **09.11.2026, Upstream 4347 (Agenten-Review jaysbeekay):** Der Tag-Endpunkt hatte drei Zweige (Einzel-Toggle, Differenz mit `previous_tag_ids`, Ausweichweg mit nackter Tag-Liste). Die Zeilensperre bekamen in der cubic-Runde nur die beiden Zweige, die unsere UI nutzt; der Ausweichweg für Alt-/API-Aufrufer ersetzte die Tags weiter ohne Sperre. Behoben über `Transaction#replace_tags!` mit `with_lock`.
  - L4 geschärft: Wer eine Sperre für einen Schreibweg einführt, legt sie an alle Zweige derselben Action und alle Schwesterwege, die dasselbe Feld schreiben, auch an Ausweich- und Altwege, die die eigene UI nicht mehr nutzt (Test: `assert_queries_match(/FOR UPDATE/)` je Zweig).
- **09.11.2026, Upstream 4185 (Agenten-Review jaysbeekay):** Zwei Hinweise ohne Blocker. (1) `Trade::SaleLimit.save` sperrte das Konto immer, `save!` nur bei `guards_account?`; die Bedingung wurde in einer früheren Runde nur am Bulk-Weg eingebaut. Behoben in 0337a5578: beide nutzen `guards_account?`. (2) Sammeländerung bricht bei einem abgelehnten Verkauf komplett ab, ohne dass Code oder Test das festhielten; Kommentar und Test mit gemischter Auswahl ergänzt.
  - L4 geschärft: Schwesterwege derselben Klasse (`save`/`save!`, Einzel/Sammel) bekommen dieselbe Sperrbedingung; wer sie an einem Weg ändert, gleicht den anderen im selben Commit an.
  - Prüffrage (L13): Bricht ein Sammelweg bei einem Fehler alles ab oder nur den Eintrag? Das Verhalten im Code benennen und mit einer gemischten Auswahl testen.
- **09.11.2026, Upstream 3993 (Agenten-Review jaysbeekay, nicht blockierend):** Der Saldo-Sortiertest verglich nur zwei ganzzahlige Werte; ein Konto in Familienwährung und ein mit gebrochenem Kurs umgerechnetes Konto standen nie in derselben Sortierung. Ergänzt in 679b467 (Test mit Kurs 1,55 zwischen zwei Familienwährungs-Konten, beide Richtungen). Der zweite Hinweis (Gleichstand bei `_desc` in umgekehrter id-Reihenfolge) war Absicht und blieb.
  - L7 geschärft: Testdaten decken jeden Wertweg in derselben Assertion ab, wenn der Code Werte aus verschiedenen Quellen vergleicht (Familienwährung vs. umgerechnet, Integer vs. Decimal, gebrochener Kurs), und der umgerechnete Wert liegt zwischen den anderen statt am Rand.
  - L26 ergänzt: Auch Ruby-Sortierungen (`sort_by`) sind nicht stabil und brauchen einen eindeutigen Tiebreaker; bei `_desc` als `.reverse` festhalten, dass sich der Tiebreaker mit umdreht.
- **09.11.2026, Upstream 4189 (CodeRabbit „Major“, nach Merge von main):** Migrationen mit Zeitstempel vom PR-Start (13.10.) lagen nach vier Wochen vor neueren main-Migrationen (TrueLayer 31.10., Sync-Schedules 01.11.); ein `db:rollback` nach dem Deploy hätte die fremde, neueste Migration samt Tabellen zurückgerollt. Gleiche Art wie upstream 3827. Prüffrage (Migrationen): Vor jedem Update eines länger offenen PRs `git ls-tree upstream/main db/migrate | tail` mit den eigenen Zeitstempeln vergleichen; liegen eigene davor, auf aktuelle Zeitstempel umbenennen (Reihenfolge behalten, schema.rb-Version anpassen) und `db:rollback STEP=n` gegen das main-Schema prüfen.
- **09.11.2026, Upstream 4188 (Agenten-Review jaysbeekay):** (1) Debounce-Token wurde vor `perform_later` in den Cache geschrieben; ein abgelehntes Enqueue (oder eine zurückgerollte Transaktion, weil `ApplicationJob.enqueue_after_transaction_commit = true` das Enqueue verschiebt, den Cache-Schreibvorgang aber nicht) ließ den eigenen Lauf fallen und brach zugleich den schon wartenden ab, also gar kein Toast. Behoben: `FamilyDebounce.enqueue_debounced` enqueued nach Commit und schreibt den Token nur bei `successfully_enqueued?`; Toast-Job sendet sonst sofort. (2) Recurring-Test nutzte noch Float-Zeitstempel und bestand nur, weil jeder abweichende Wert als überholt galt. (3) Grenze `Sync::VISIBLE_FOR` im Klassenkommentar benannt.
  - L4/L8 geschärft: Bei „Marker schreiben + Job enqueuen“ den Marker erst nach bestätigtem Enqueue schreiben und beide nach Commit ausführen; Test mit abgelehntem Enqueue und mit Rollback.
  - Prüffrage (L8): Was passiert mit bereits wartenden Läufen, wenn dieser Schritt (Enqueue, Commit) fehlschlägt? Gibt es einen Fallback, wenn gar nichts eingereiht wurde?
  - L7 geschärft: Beim Wechsel eines Protokolls (Zeitstempel → Token) alle Tests auf das neue Format umstellen und einen Positivtest ergänzen (eigener Token im Cache → läuft), sonst bestehen Negativtests zufällig.
- **09.11.2026, Upstream 4689 (Review jaysbeekay, Performance-PR):** Drei Hinweise, alle behoben in 2060333. (1) `LanguagesHelper.folded_translations` merkte sich Übersetzungen per `@cache ||= {}` prozessweit und leerte nie: nach einem I18n-Reload in der Entwicklung veraltet, gestubbte oder gespeicherte Übersetzungen wanderten zwischen Tests. Jetzt in `Current` (wird mit `resets` pro Request/Job geleert). (2) `where(account_id: x.ids)` erzeugte je Transfer-Leg eine literale `IN (...)`-Liste, die mit der Kontozahl wächst; gemessen bei 1000 Konten 6,0 ms statt 1,8 ms (alter Join). Jetzt `x.select(:id)` als Unterabfrage, 0,6–0,75 ms für 10–1000 Konten. (3) Umgebaute `Category#any_locale_display_name_matches?` und neuer Helper ohne direkten Test.
  - L9 geschärft: Jeder neue Cache braucht eine Antwort auf „Wann wird er geleert?“. Modul- oder Klassen-Memoization (`@x ||=` auf `self`) nur für Werte, die sich zur Laufzeit nie ändern; alles aus I18n, Settings, DB oder ENV gehört in `Current` (mit `resets`) oder bekommt einen Key/Reload-Hook. Test: Wert ändern, `Current.reset`, neuer Wert kommt an.
  - L14 geschärft: Kein `.ids`/`pluck` als Filterliste in eine zweite Abfrage, wenn eine Unterabfrage (`select(:id)`) geht; die Liste wächst mit den Daten. Performance-PRs messen vorher/nachher auch den großen Fall (viele Konten/Einträge) und stellen die Zahlen in die PR-Beschreibung, nicht erst auf Nachfrage.
  - L7 geschärft: Wird eine Methode für eine Optimierung umgebaut oder neu eingeführt, bekommt sie im selben PR einen direkten Test; indirekte Abdeckung über Aufrufer reicht nicht.
  - Merge-Hinweis: add/add-Konflikt in einer Testdatei (main legte dieselbe Datei an) beide Testsätze behalten, Basisklasse vereinheitlichen (hier `ActionView::TestCase`), `setup` aus main behalten.
- 10.11.2026 Wochenauswertung (52 Befunde; Upstream 43 in 14 PRs, Fork 5 in 2 PRs, Bugfix-Rückblick 4; Liste befunde-woche-2026-11-10.md; 24 durchgerutscht, keine neue Lektion):
  - L5: Hat ein Upgrade-Pfad einen Weg für Altdaten (Klartext-Spalten vor Verschlüsselung), damit niemand ausgesperrt wird? (upstream PR 3221) Liegt die Versionsnummer einer neuen Migration hinter allen neueren Migrationen auf main? (upstream PR 4189)
  - L8: Wird ein Token/Zustand geschrieben, bevor `perform_later` fehlschlagen kann, sodass die Rückmeldung verloren geht? (upstream PR 4188) Wird ein vorgezogener Rollback bei abgebrochener Geste zurückgenommen? (upstream PR 4756) Steht ein `raise` vor statt im rescue-Block? (upstream PR 4773)
  - L1: Deckt ein CSV-Import Header-Varianten, BOM und Zeilenumbrüche in Anführungszeichen ab? (upstream PR 4754) Werden Metadaten-Keys mal als String, mal als Symbol gelesen? (upstream PR 4773)
  - L4: Wird ein Memo vor einem Settings-Reset gebildet und danach weiterbenutzt? (upstream PR 4754) Wird ein Guard per Token-Vergleich gelöscht (compare-and-delete), nicht blind? (upstream PR 4760) Schreibt confirm! noch, wenn die Zeile schon gelöscht ist (pick liefert nil)? (Fork 252)
  - L31: Wird ein sommerzeitabhängiger utc_offset pro Prozess gemerkt, und hartcodieren Tests den Offset? (upstream PR 4755)
  - L3: Umgehen kaskadierende Löschungen die Schreibrechte? Verrät eine Einladungsseite, ob ein Konto existiert? (upstream PR 4757, 4758)
  - L2: Wird nach dem Bearbeiten bestätigter Werte neu synchronisiert? Kann ein Split-Kind Transfer-Leg sein? (upstream PR 4757) Übergibt jeder Aufrufer eines Partials den neuen Parameter? (upstream PR 4795) Mobile Paginierung zum dritten Mal gefixt (Bugfix 4741 nach 4421, 4545): bei Listen immer „zweite Seite“ prüfen.
  - L33: Wird ein ungeprüfter Wert gegen eine uuid-Spalte gesucht, und umgeht ein Wechsel des Aktionstyps die Validierung? (upstream PR 4759)
  - L9: `index_by` auf nicht eindeutigen Namen? (upstream PR 4759) Leeren preload/reload alle Memos? (upstream PR 4753, 4761)
  - L16: Beachtet ein Reset alte Klemmungen? Braucht der Refresh-Grant `redirect_uri`? (upstream PR 4760, 4750) Gegen ein echtes Provider-Konto getestet? (upstream PR 4557) Vergibt der Provider IDs neu (Plaid), sodass Konten doppelt entstehen? (Bugfix 4726)
  - L10: Gibt es FX-Paare für die Kurswährungen der Wertpapiere? (upstream PR 4760) Gilt ein gemeinsamer Filter in Summen und Statistiken (Median, Durchschnitt) gleich? (Fork 261)
  - L29: Wird außerhalb der Nachladefenster gelöscht? (upstream PR 4760) Zählen beendete Rechnungsserien noch mit? (Bugfix 3663)
  - L12: Behält eine DS::Table-Migration den grauen Kopf (Variante inset, kein eigenes Flag)? (upstream PR 4683)
  - L6: Veraltetes `_pressTarget` nach abgebrochener Geste? Zeitzonensuche nach exakter IANA-ID? (upstream PR 4722, 4755)
  - L13: Neue AGENTS.md-Regel: Kommentare beschreiben aktuelles Verhalten, keine datierten Umsetzungs-Tagebücher oder PR-Historie (upstream PR 4799).
- 10.11.2026 Maintainer-Reviews fremder Upstream-PRs (39 Befunde aus 32 PRs; 29 bekannt, 10 durchgerutscht, keine neue Lektion; Abschnitt D):
  - L20: jjmata fordert auf rund 20 PRs „offene Review-Kommentare beantworten“ vor dem Merge; sehr große PRs (264 Dateien) in Stapel von 40–50 Dateien teilen.
  - Review-Prompt (Teil D): Alle durchgerutschten Befunde fallen unter vorhandene Schritte; kein Vorschlag für Teil A (die Kommentar-Regel aus AGENTS.md steht schon im Repo selbst).
- 11.11.2026 Review upstream PR 4734 (fremd; 1 Befund aus /code-review max, bekannte Art, Beispiele ergänzt):
  - L8 (Prüffrage geschärft): Macht eine neue Bedingung (z. B. `saved_changes.any?`) einen wiederholten Request zum Leerlauf, müssen Speichern und Nachschritte (sperren, markieren, Sync) in einer Transaktion stehen; sonst repariert der Retry einen Teilfehler nie (Vorbild `Api::V1::TransactionsController#update`). Prüfen per Fehlerinjektion: jeden Nachschritt einmal fehlschlagen lassen, dann Retry (upstream PR 4734).
  - L2 (Beispiel): Dieselbe Fehlerart im Schwesterweg suchen. Das Web-Update markiert Trades immer, und das Notizfeld im Drawer sendet bei blur auch ohne Änderung (Auto-Submit); ein Klick hinein und hinaus schützt die Buchung vor Provider-Updates (upstream PR 4734, vorbestehend).
- 11.11.2026 upstream PR 3190, Review jjmata (2 Befunde, Commit 03dd9aa):
  - L30 (Prüffrage geschärft): Eine handgepflegte Liste aller verschlüsselten Spalten (Backfill-Task) braucht einen Test, der sie gegen die Quelle der Wahrheit abgleicht (`encrypted_attributes` aller Modelle nach eager_load). Neue Provider (Coinspot, Fio, Monobank, Sharesight, Trade Republic) und neue Felder fehlten, weil niemand die Liste nachzog.
  - L3 (neue Prüffrage): Bei Schlüsselwechsel mit `previous`-Schemas verschlüsselt Rails deterministische Felder weiter mit dem ÄLTESTEN Schlüssel und sucht auch damit (`serialize_with_oldest?`). Wer eine Rotation dokumentiert, muss das für deterministische Felder ausdrücklich lösen und die neuen Geheimtexte gegen den neuen Schlüssel prüfen. Zusatz aus /code-review: `support_unencrypted_data` gibt nicht entschlüsselbaren Geheimtext als Klartext zurück; ein Backfill darf ihn nicht erneut verschlüsseln.

- 11.11. (upstream 3190, Settings-Secrets umschlüsseln, ac86e0ea6): Rotations-/Reparatur-Tasks: Trockenlauf meldet `would_…`, nicht den Endzustand; falsch eingegebener alter Schlüssel muss als Fehler erkennbar sein (sonst „alles neu eingeben“); Secret-Eingaben strippen; in Warnungen/UI keine Kommandos mit Secret inline (Shell-History). Bei SECRET_KEY_BASE-Wechsel alle `key_generator`-Ableitungen prüfen (Settings-Encryptor, SsoIdentityBlock-HMAC).

- 11.11.2026 Upstream-Kandidat zu Issue 2422 (Fork 264, Ersatz für Fork 242; /code-review max, 10 behobene Befunde):
  - L30 (geschärft): Statt handgepflegter Liste verschlüsselte Modelle zur Laufzeit finden (eager_load + `encrypted_attributes`, nur benannte Basisklassen); Test gegen die `encrypts`-Zeilen im Quellcode UND ein Klartext-Wert in jeder verschlüsselten Spalte jeder Tabelle. Eine Liste aus einem anderen PR kann auf main falsch sein, wenn jener PR selbst Spalten verschlüsselt.
  - L3 (neu): Rails speichert verschlüsselte json/jsonb-Werte als JSON-OBJEKT `{"p":…,"h":{…}}`, nicht als String. Eine Sperre gegen Doppelverschlüsselung, die nur Strings prüft, lässt fremden Geheimtext in Payload-Spalten durch (Datenverlust, in upstream 3190 nachgestellt). `Encryptor#encrypted?` prüft nur die Form (`{"p": null}` gilt als Chiffrat); ganze Hülle prüfen. Klartext-Objekte mit Schlüssel "p" lösen im Getter NoMethodError statt Decryption aus.
  - L8 (neu): Ein Reparatur-Task, dessen Fehler ein Stopp-Kriterium sind, braucht `ok:false` und Exit-Status ≠ 0; der Trockenlauf muss die Zeilen melden, die der echte Lauf abweisen wird.
  - L13: Ändert ein PR eine Anleitung, auch alle In-App-Links auf alte Anleitungen prüfen (Settings-Partial verlinkte eine externe Anleitung mit falscher Reihenfolge). Zusammengesetzte Assertions (`hash.keys.uniq`) können nie fehlschlagen.

- 12.11.2026, Fork PR 165 (Gruppen-Sparklines), Umbau auf upstream 4675/4692, /code-review vor dem Push, behoben in ea5ce4718:
  - L10/L1: Eine Normalisierung, die für eine homogene Menge gedacht ist (LinkedInvestmentSeriesNormalizer: Start = spätester erster Import aller Konten), schnitt in gemischten Gruppen auch an Girokonten ab. Bei gemischten Mengen nur die Konten entscheiden lassen, für die die Regel gilt.
  - L9: ETag ohne Locale, obwohl der Body den Trend lokal formatiert; alles, was den Body ändert, gehört in ETag und Versions-URL.
  - L14: Gemeinsamen Key-Teil (family.build_cache_key mit Query) nicht pro Frame neu berechnen.
  - L21/Konflikte: Upstream-Code nicht in einen eigenen Concern umbauen, wenn upstream ihn weiterentwickelt; eigenes Modell daneben verhindert wiederkehrende Merge-Konflikte (Produktiv-Build 06.11. gestoppt).

- 12.11.2026, Fork PR 266 (Trade-Drawer: Notizfeld ohne Änderung sperrt nicht mehr), /code-review, behoben in 872cbbf:
  - L33 (neu): Wer „unverändert“ an `saved_changes` festmacht, muss die Browser-Form des Werts kennen: Ein leeres Textarea sendet "" (gespeichert nil oder ""), Zeilenumbrüche kommen als CRLF (Importe speichern LF). Eine Normalisierung `"" → nil` macht gespeicherte "" wieder zur Änderung; besser den eingereichten Wert mit dem gespeicherten vergleichen (CRLF→LF, nil→"") und bei Gleichheit aus den Params streichen.
  - L2: Auto-Submit bei blur gibt es auch im Transaktions-Drawer (Name, Notiz); Schwesterweg per Probe-Test geprüft, eigener Thread.

- 17.11.2026, Review upstream PR 3787 (SECRET_KEY_BASE in .env.example und Anleitungen, nachgestellt mit Docker):
  - L18 (geschärft): Befehle in Upgrade-Anleitungen an dem Punkt testen, an dem der Leser wirklich ankommt. `docker compose exec` liest zuerst die (schon ausgetauschte) compose.yml und scheitert mit demselben Fehler, der den Leser hergeführt hat; `docker inspect` auf den alten Container geht immer.
  - L30 (geschärft): Eine Liste „öffentlich bekannter Werte“ muss alle je ausgelieferten Werte enthalten: Compose-Standard, `.env.example`-Platzhalter, wörtlich übernommene Anleitungszeilen (`$(openssl rand -hex 64)` in `.env`) und „replaceme…“-Platzhalter. Sonst schweigt die Warnung, auf die die Doku verweist.

- **17.11.2026, upstream PR 3573 (Maintainer-Review):** Ein Zustand, der nur unter einer strengen Bedingung (hier: „exakter Snapshot an einem Tag ohne Buchungen“) schließen kann, bleibt auf typischen Daten ewig offen. Bei jedem Öffnen/Schließen-Zustand prüfen: Gibt es auf realistischen Daten (tägliche Aktivität) überhaupt einen Weg zurück? Test mit „Problem gelöst, aber nie ein ruhiger Tag“ ergänzen. Zweiter Punkt: vorhandene Scopes aus main nutzen statt Logik zu duplizieren (L10).

- **17.11.2026, upstream PR 5168 (Kurs-Cache sekundengenau), Codex P2, Fix 078dead2f:** L21/L9 geschärft: Eine neue Klassenmethode hieß `ExchangeRate.cache_version`. Auf einem Scope (`ExchangeRate.where(...).cache_version`) gewinnt aber Rails' `Relation#cache_version` (Sammelversion mit COUNT), die Delegation an die Klasse greift nicht. Der Budget-Fingerprint lief so an unserer Methode vorbei, und die Aussage „identisches Ergebnis“ im PR-Text war falsch. Prüffrage: Heißt eine neue Klassenmethode wie eine Methode von ActiveRecord::Relation (cache_version, cache_key, size, count, any?, ids …)? Wird sie auch auf einem Scope aufgerufen, dann einen Test auf dem Scope schreiben, der prüft, welche Methode wirklich läuft. Das eigene /code-review hatte den Scope-Aufruf sogar vorgeschlagen, ohne die Namenskollision zu sehen.

- 17.11.2026 Review upstream PR 4992 (fremd; Plaid-Secrets als deklarierte verschlüsselte Settings + Pflicht-Migration; /code-review max, 12 Kandidaten, 6 im Bericht):
  - L5/L18 (geschärft): Benennt eine Pflicht-Migration Daten um, die der neue Code nur noch unter dem neuen Namen liest, entsteht ein Fenster zwischen Start des neuen Codes und Commit der Migration. In Sure wartet der Worker (Compose) nicht auf `db:prepare` im Web-Container, und Helm migriert erst im post-upgrade-Hook. Entweder beide Formen lesen, bis die Migration durch ist (Vorbild `EncryptExistingProviderIdentifiers`), oder das Fenster belegt unschädlich machen.
  - L5 (neu): Eine Konfliktprüfung in einer Pflicht-Migration darf nur echte Konflikte stoppen; leere Zielzeilen, die der neue Code im Fenster selbst anlegt, bereinigen. Ein Abbruch stoppt alle späteren Migrationen und lässt den Docker-Web-Container in einer Neustart-Schleife hängen.
  - L9/L7: Cache leeren erst nach dem Commit (nicht in der Migrations-Transaktion). Cache-Tests brauchen einen echten Store (MemoryStore); die Testumgebung nutzt NullStore, der Test bleibt sonst immer grün.

- **17.11.2026, Fork 282 (Issue 3233, SSO-Sperren):** L7: Migrationen mit Wegwerf-Modellklassen nie nach einer App-Konstante benennen (`self.name = "SsoIdentityBlock"`), sonst landen sie in `ActiveRecord::Base.descendants` und kippen Reflection-Tests (Backfill-Abdeckung) je nach Reihenfolge. L8: Sperrlisten-Prüfungen dürfen bei einem kaputten Einzelwert weder alle Logins mit 500 abbrechen noch still alles freigeben; Fehler abfangen, loggen, nur diesen Teil überspringen. L5: `down` einer Migration, die Daten von einem Schlüssel unabhängig macht, muss `IrreversibleMigration` werfen, wenn der Rückweg Sperren still aufheben würde. L30: Liste öffentlicher Standardschlüssel aus allen Anleitungen ableiten (auch Helm-README).
- 17.11.2026 Wochenauswertung (60 Befunde; Upstream 34 in 16 PRs, Fork 11 in 2 PRs, Bugfix-Rückblick 15; Liste befunde-woche-2026-11-17.md; 22 durchgerutscht, keine neue Lektion):
  - L5: Startet die App mit jeder erlaubten Konfigurationskombination (vollständige ENV-Schlüssel plus veralteter Credentials-Block)? Ersetzt eine Betriebsanleitung vorhandene explizite Schlüssel, sodass alte Daten unlesbar werden? Hat ein gezieltes `db:migrate:down` einer Index-Migration einen sicheren Zustand, solange die Folgemigration angewendet ist? (upstream PR 3189, 4945; Fork 263)
  - L16: Verhält sich das Framework so, wie der PR annimmt? Deterministisch verschlüsselte Attribute werden bei Rotation unter dem ältesten Schema geschrieben und vom Backfill nicht rotiert. (upstream PR 3189, 3190)
  - L15: Funktionieren kopierbare Befehle in Anleitungen wirklich (Dry-Run als Standard, expliziter Vorschau-Parameter, Berichtsprüfung vor dem Schreib- und Neustartschritt, Dienste vor dem Backup stoppen)? Mehrfach wiederholt in 4936 und 4945.
  - L3: Trifft ein Schwärzungsmuster alle Schreibweisen (token, authToken, response_body) und auch Metadaten, die kein Hash sind? Bleiben ohne Verschlüsselung personenbezogene Daten (E-Mail, IP, frei eingegebene Labels) dauerhaft im Klartext in Audit-Zeilen? (upstream PR 4945; Fork 263)
  - L25: Bleibt ein Audit-Verlauf nach dem Löschen des Nutzers (user_id auf NULL) noch auffindbar? (Fork 263)
  - L8: Zeigt ein Formular eine Meldung, wenn eine Transaktion wegen eines Neben-Writes (Audit) zurückgerollt wird? (Fork 263)
  - L9: Liefert der Query-Cache nach dem Warten auf eine Sperre noch den alten Wert (`uncached` um die Zählung nach dem Lock)? (upstream PR 4465)
  - L34: Ruft Ruby wirklich die neue Methode auf (Relation#cache_version überdeckt eine gleichnamige Klassenmethode)? Optimierung im Test mit der tatsächlich ausgeführten SQL prüfen. (upstream PR 5168)
  - L13: Wird der Basis-Branch eines gestapelten PRs nachgezogen, wenn der untere PR gemergt ist (sonst Riesen-Diff und fremde Workflows)? (upstream PR 3511)
  - L20: Ändert ein PR gespeicherte Daten aller Nutzer (Umklassifizierung)? Dann ohne Preview-Gate nicht mergebar, abtrennen. (upstream PR 4017)
  - L2: Gilt eine Prüfung im Create-Pfad auch im Update-Pfad (Preis in der Trades-API)? (Fork 268) Gibt es einen Rotationsweg für reine Docker-Installationen ohne lokale Dateien? (upstream PR 4936) Zählt eine „nur ein Haushalt“-Prüfung Demo-Haushalte mit? (Bugfix 4916 ← eigener PR 3794)
  - L3: Überschreibt `merge` einer Berechtigungs-Scope eine vorhandene Bedingung auf derselben Spalte? (Bugfix 4991)
  - L33: password_challenge als explizites null kam in Fork 263 trotz Prüffrage vom 03.11. erneut; upstream per eigenem 4990 behoben. Bei jedem Passwort-Parameter `nil` und bloßen Key testen.
- 17.11.2026 Maintainer-Reviews fremder Upstream-PRs (108 Befunde aus 79 PRs, 387 Rohzeilen aus 193 PRs; 73 bekannt, 35 durchgerutscht, keine neue Lektion; Abschnitt D):
  - L2 (Probe gleich Produktion): Nutzt ein Health-Check dieselbe URL-Regel, dieselben Optionen (strict) und dasselbe Token-Limit wie der echte Aufruf? Sonst meldet er grün, während Produktion scheitert. (upstream PR 4773, 4879)
  - L3: Loggt eine Bibliothek bei Debug-Level Antwortkörper oder Ausnahmen, bevor unsere Schwärzung greift? Prüft ein Guard den imitierten Nutzer, beendet aber die echte Admin-Session? (upstream PR 4773, 4987)
  - L8: Fällt ein Element nach einem gefangenen Fehler dauerhaft aus (nicht zurückgestellt, nie wiederholt)? Wird ein Zeitplan erst nach erfolgreichem Einreihen weitergeschoben? Bricht ein unlesbares Credential eine ganze Seite? (upstream PR 4889, 4873, 4894)
  - L1: Löscht ein leeres Passwortfeld für ein unlesbares Secret beim Speichern das gespeicherte Ciphertext? Korrigiert eine elsif-Kette nur einen von mehreren Konflikten? Ergeben Lots mit Gegenvorzeichen negative Preise? (upstream PR 4894, 5001, 5043)
  - L16: NO_PROXY mit führendem Punkt matcht in Ruby nur Subdomains. Verschiebt sich eine Action/ein Image in ein anderes Repo, Umzug als offiziell belegen (Lieferkette). (upstream PR 4773, 4951)
  - L7: Deckt ein Architektur-Test per Regex auch mehrzeilige Aufrufe und einfache Anführungszeichen ab? Gibt es Code nur für einen Test-Stub? (upstream PR 4919, 5054)
  - L20: jjmata will bei Nebenläufigkeit und Finanzlogik Belege echter Tests durch Menschen, Bot-Reviews gibt es genug (upstream PR 4317, 4894, an uns gerichtet).
  - Review-Prompt (Teil D): Vorschlag für Teil A: bei Health-Checks, Probes und Diagnosepfaden prüfen, ob sie denselben Code bzw. dieselben Parameter wie der Produktionsaufruf nutzen. Owner-Ok 17.11., in REVIEW-PROMPT.md 3.7 eingetragen, dazu 3.4 (Rotation, Konfigurationskombinationen) und 3.12 (Doku-Befehle, Datenänderung für alle, menschlicher Testnachweis).
- 18.11.2026 Reviewer-Befund upstream PR 4187 (Tag-IDs im Buchungsformular):
  - L2 (Wege gleich behandeln): Filtert ein Weg fremde IDs, verhält er sich dann wie die anderen Wege? Wurden alle Tag-IDs als fremd verworfen, löschte das Formular alle Tags, das Sammel-Update ließ sie stehen. Bei Listen-Parametern immer drei Fälle testen: gemischt, nur fremd, explizit leer. Behoben in fde0f01b6.
- 19.11. (Fork PR 285, Review-Job, L13/L29 behoben in 37c30ad): Wer eine Methode entfernt, sucht ihren Namen auch in Kommentaren anderer Dateien (hier `setting_encryptor` in lib/active_record_encryption_config.rb). Doku-Aussagen über Sonderfälle („neue Installationen …“) gegen jeden Schreibweg prüfen, hier deklarierte Setter vs. dynamische Provider-Felder.

- **19.11.2026, L7 (Fork 286, API-Transaktion create 403/404):** /code-review fand dünne Assertions: 404-Test prüfte nur den Status, und kein Positivtest für full_control nach Verschärfung einer Rechteprüfung. Behoben: Fehler-Body geprüft, full_control-Create-Test ergänzt. Prüffrage geschärft: Wer eine Rechteprüfung ändert, testet auch die höchste erlaubte Stufe positiv.
- **19.11.2026, L1/L2 (upstream PR 5358, Bot-Befunde Codex P1 und CodeRabbit Major, behoben in 28d7c0b7e):** Gleiche ID heißt nicht gleiche Bewegung. Eine ID, die nur aus einer wiederverwendeten transaction_id ohne entry_reference entsteht, kann zwei Buchungen an verschiedenen Tagen treffen. Und eine Vormerkung (PDNG) darf eine gebuchte Zeile (BOOK) nie ersetzen. Prüffrage bei jedem „ersetze bei gleicher ID“: Ist die ID auf beiden Seiten eindeutig, stimmt Referenz oder Datum, und kann ein schwächerer Status einen stärkeren überschreiben?
- **19.11.2026, L2/L1 (Fork-PR Kostenbasis beim Cache-Leeren, /code-review vor dem PR):** Erster Ansatz „gesperrte Zeilen nicht löschen“ war zu grob: (a) eine ältere gesperrte Zeile belebt eine Korrektur wieder, die der Nutzer auf der neuesten Zeile aufgehoben hat (Provider-Import übernimmt von der neuesten früheren Zeile); (b) einzelne Provider-Zeilen ergeben einen unvollständigen „neuesten Snapshot“, der alle anderen Wertpapiere versteckt; (c) bei mehreren Providern je Konto muss der neueste Snapshot pro account_provider bestimmt werden. Prüffrage: Wer Zeilen beim Löschen verschont, prüft, welche Lesewege diese Zeilen danach als „neuesten Stand“ deuten (latest_provider_holdings_snapshot_date, previous_holding_for), und testet „Korrektur aufgehoben“ und „mehrere Provider“.
- 19.11. (Fork PR 285, E2E vor Freigabe, L22/L8 behoben in e244f62): Erweitert ein PR einen bestehenden Sammel-Task (Backfill), prüfen, ob ein neuer Fehlerfall den Abschluss für alle anderen Modelle blockiert. Bereits vorher unlesbare Daten sind ein Bericht, kein Fehlschlag.

- Nachtrag 19.11.2026 (Fork 290, Import-Lesen fremder Konten), L2: Wer einen Lese-Filter einführt, prüft auch, ob der Nutzer selbst Objekte in den verborgenen Zustand bringen kann (Auswahllisten und Auto-Zuordnung nach Name über alle Familienkonten; im Job ohne Current.user angelegte Konten gehören dem Admin). Sonst sperrt er sich aus dem eigenen Objekt aus. Prüffrage: „Kann der Nutzer das Objekt über einen erlaubten Weg unsichtbar für sich selbst machen?“
- **19.11.2026, L9/L4/L7 (Fork 291, Familienwechsel hängt Kategorien/Händler/Tags um, /code-review vor dem PR):** (a) Wer per update_all Werte umschreibt, die anderswo mit einer Spalte verglichen werden (data_enrichments.value vs. category_id/merchant_id), zieht sie mit, ändert aber keine Zeitstempel, die als „wann behauptet“ gelesen werden (enriched_from_sql since:, Grace-Fenster). (b) Kopien alter Datensätze mit create! scheitern an heute strengerer Validierung (Farbe) und rollen den ganzen Vorgang zurück: Fallback auf Standardwerte. (c) Massen-Umschreiben in einer Transaktion: betroffene Zeilen vorher sperren. (d) Test, der auch ohne Fix grün bleibt (Enrichment-Vergleich alter Wert = alte Spalte), um die eigentliche Wirkung ergänzen.
- **19.11.2026, L1/L7/L5 (Fork 292, Enable-Banking-IDs ohne entry_reference, /code-review vor dem PR):** (a) Wer ein ID-Schema ändert, statt zu migrieren, muss die alte ID auch in der Besitzer-Auswahl berücksichtigen (Zeile mit Eintrag unter alter ID zählt als „schon gespeichert“), nicht erst danach. (b) Leere vs. nur Leerzeichen: `.presence` statt `.empty?` verschiebt still bestehende IDs. (c) Erben eines alten Eintrags nur bei echtem Treffer (Betrag/Datum), nie nach Position, sonst überschreibt eine fremde Buchung ihn. (d) Lambdas, die auf ein Array lesen, das in derselben Schleife überschrieben wird, liefern danach falsche Werte: vor dem Überschreiben auswerten. (e) Testdaten mit `n.days.ago` einmal berechnen. Prüffrage: „Welche schon gespeicherten IDs ändern sich durch das neue Schema, und wer erbt sie?“

- **19.11.2026, L29/L2 (Fork-PR „Transfers, Daueraufträge und Imports beim Familienwechsel“, /code-review vor dem PR, 4 Befunde behoben):** (a) Verschobene Serien behielten Kategorie/Familien-Händler der alten Familie; update_columns umgeht die Validierung, deshalb ungültiger Zustand. (b) Imports hängen auch über account_statement_id an einem Konto, nicht nur über account_id/import_id. (c) Familienweite Serien ohne Konto verweisen über Zahlungen (recurring_allocations.entry_id), Preisänderungen und Ablehnungen auf Buchungen verschobener Konten. (d) Transfer-Gebühren liegen auf eigenen Buchungen; eine Gebühr kann auf der anderen Seite liegen als die beiden Beine. Außerdem: zusammengesetzte Fremdschlüssel (import_session_id, family_id) verhindern das stückweise Umhängen. Prüffrage: Beim Umhängen eines Datensatzes in eine andere Familie alle Spalten aufzählen, die auf Familien-Objekte zeigen (auch indirekt über Buchungen, Statements, Sessions, Mappings), und für jede entscheiden: mitnehmen, lösen oder löschen; update_columns nur, wenn danach `valid?` stimmt (im Test prüfen).

- **19.11.2026, L10/L13/L5 (Fork 294, Geschäftsjahr für YTD und Berichte, /code-review vor dem PR, 6 Befunde behoben):** (a) Wer die Bedeutung eines Zeitraums ändert (YTD/Quartal folgt dem Geschäftsjahr), prüft auch Links mit festen Daten aus der URL (Lesezeichen, geteilte Links, CSV-URL): Daten, Titel und Blättern müssen dasselbe Fenster zeigen, sonst einrasten. (b) Werte für den KI-Assistenten, deren Bedeutung sich ändert („paid_this_year“, „current_year“), brauchen eine Angabe im Tool-Text oder ein Feld wie `paid_this_year_since`; in Jobs ist Current.family nil, also die Familie explizit übergeben. (c) Angezeigte Formate wie „2026/27“ über I18n. (d) CHECK-Constraint `validate: false` plus eigene Validierungs-Migration. (e) Gruppierung pro Jahr gehört ins Modell und in SQL, nicht per pluck in den Controller. Prüffrage: „Welche bestehenden URLs, Tool-Antworten und Jobs lesen den Begriff, dessen Bedeutung ich ändere?“

- **19.11.2026, L2/L3/L8 (Fork-PR Personen-Verrechnung, /code-review max und Security-Review vor dem PR, 14 + 2 Befunde behoben):** (a) Wer einen Spiegel-Datensatz anlegt (Bein auf dem Verrechnungskonto), hängt das Löschen an das verbindende Objekt (Transfer), nicht an einen Lösch-Weg (Entry): „Transfer entfernen“, Konto löschen und API-Re-Split gingen am Entry-Callback vorbei. (b) Sobald ein Löschen ein privates Konto mittrifft, braucht jeder Lösch-Weg dieselbe Schreibprüfung auf dieses Konto (Transfer entfernen/ablehnen, Einzel-, Sammel- und API-Löschen), nicht nur der neue Controller. (c) Ein Name aus einer Verknüpfung (Person hinter dem Bein) nur anzeigen, wenn der Nutzer das Objekt selbst sehen darf. (d) Werte aus dem Cache (accounts.balance) vor einer Buchung, die sie ausgleicht, unter Sperre neu berechnen, sonst Doppelbuchung bei zweitem Klick. (e) Eindeutigkeit nur in dem Bereich, den der Nutzer sieht, sonst verrät die Fehlermeldung private Namen. Prüffrage: „Welche bestehenden Wege löschen oder zeigen das neue verknüpfte Objekt, und prüft jeder davon die Rechte auf dessen Konto?“

- **19.11.2026, L1/L2 (upstream PR 3515, dgilperez CHANGES_REQUESTED, behoben in 5bd827b3a, Push wartet auf Freigabe):** Eine vom Nutzer selbst eingetragene Kennung (Händler-IBAN) lief erst als letzter Fallback nach der Namenssuche über geteilte ProviderMerchants. Dadurch schlug ein Name, den irgendeine Familie importiert hatte, die eigene Angabe, und der Gemeinschaftskonto-Schutz griff gar nicht (unbekannter 2. Zahler landete trotzdem beim 1.). Behoben: eigene IBANs zuerst, mehrere Händler mit derselben IBAN werden über den Namen getrennt, sonst normale Suche. Prüffrage: „Gewinnt eine ausdrückliche Angabe des Nutzers gegen Daten, die aus geteilten oder fremden Quellen stammen? Und schützt die Reihenfolge den Fall, mit dem ich sie begründe, im Test wirklich?“

- **19.11.2026, L2/L7 (upstream PR 3361, dgilperez CHANGES_REQUESTED, behoben in a96b1586a):** (a) Instanzvariablen, die nur einen Link für ein Partial bauen und deshalb in jedem Render-Weg (show, Update-Stream, fehlgeschlagene Validierung) gesetzt werden müssen, gehören ins Partial selbst; sonst vergisst ein neuer Weg sie. (b) Bestehende Vorbelegungs-Parameter des Ziels nutzen (rules#new kennt action_type/action_value, wie die Kategorie-Regel-CTA). (c) Beim Umbau zeigte ein bestehender Test, dass Gäste den Link sahen, obwohl RulesController sie mit require_non_guest! abweist. Prüffrage: „Erfüllt jeder Nutzer, der einen Link sieht, auch die before_actions des Ziel-Controllers?“

- **19.11.2026, L13/L3 (upstream PR 3510, Review dgilperez, behoben in 1c62137d6 und 8236abe6b):** (a) Wer eine Versionsnummer in einer gemeinsamen Zähl-Liste belegt (CURRENT_BACKFILL_VERSION + Manifest-Digest), muss nach jedem main-Merge prüfen, ob ein anderer PR dieselbe Nummer schon genommen hat; der Merge löst sich oft ohne Konflikt auf „gleiche Zahl“, nur der Digest-Test fällt. Bei Ketten wandert jede Nummer der Folge-PRs mit (3515: 13 → 14). (b) Ein Passwortfeld für etwas, das kein Passwort ist (IBAN „nur schreiben“), lädt Passwortmanager ein, das Login-Passwort einzutragen und zu speichern. Prüffrage: „Ist dieses Feld wirklich ein Passwort? Sonst Textfeld mit autocomplete=off und nur die letzten 4 Zeichen als Kontrolle anzeigen.“
  - Nachtrag 20.11. (3510): Die Nummer verschob sich über Nacht erneut (main nahm 13 mit upstream PR 5225, 3510 → 14, 3515 → 15). Antwort- und PR-Texte mit Versionsnummern direkt vor dem Posten gegen den aktuellen Branch-Stand prüfen, nicht gegen den Entwurf vom Vortag.

- **20.11.2026, L5/L1 (upstream PR 5358, Review arnaurodondev/dgilperez, behoben im PR-Text, kein Code-Push):** (a) Der PR-Text behauptete „the new tests fail without the change“, tatsächlich scheiterten nur 2 von 5; die anderen 3 sind Schutztests, die auch auf main grün sind. Vor dem Posten jeden neuen Test einmal gegen main laufen lassen und im Text zwischen „belegt den Fix“ und „Schutztest“ unterscheiden. (b) Wer eine Heuristik einführt, die zwei Fälle nicht unterscheiden kann (Korrektur vs. wiederverwendete transaction_id am selben Tag ohne entry_reference), schreibt die Folge als „Known limitation“ gleich in den PR-Text, auch wenn main dort ebenfalls eine Buchung verliert. Prüffrage: „Welcher Fall sieht für meine neue Regel genauso aus wie der gewollte, und was passiert dann mit Daten, die der Nutzer schon bearbeitet hat?“

- **20.11.2026, L7/L5 (Fork-PRs 202 und 285, Fork-PR-Job, behoben):** (a) Fork 202: Ein neuer UI-Schlüssel (`copy_failed`) kam nur nach en/de, obwohl der Nachbarschlüssel (`copied`) in 17 Sprachen steht und ein i18n-Test genau diese Parität prüft. Prüffrage: „Steht der Nachbarschlüssel in mehr Sprachen als mein neuer, und prüft der vorhandene Paritätstest auch den neuen Schlüssel?“ (b) Fork 285: Die Doku versprach mehr als der Code („ohne gespeicherte Einstellungen“ statt „ohne gespeicherte API-Schlüssel“). Doku-Sätze zu Bedingungen gegen die genaue Abfrage im Code lesen.

- **21.11.2026, L1/L2 (upstream PR 4467, dgilperez CHANGES_REQUESTED, PR eingegrenzt in 02881237f):** (a) Eine Weitergabe von Werten (Händler der Hauptbuchung → Split-Zeilen) brauchte Sperren, die aus Gleichheit erraten wurden. Ein Wert, den eine Regel gesetzt hatte, sah nach einem Wechsel der Hauptbuchung wie eine Nutzer-Eingabe aus, wurde gesperrt, und spätere Regeln übersprangen ihn. Ein Fix für einen Bot-Befund (Codex P2) hatte genau diesen Fehler eingebaut. (b) Wer im Drawer eine Sperre aufhebt (Händler einer Split-Zeile), prüft die Nachbarfelder mit derselben Begründung (Kategorie war aus demselben Grund gesperrt). Prüffrage: „Woher weiß mein Code, wer einen Wert gesetzt hat? Wenn nur aus Gleichheit: welche Regel, welcher Import oder welche API kann denselben Wert setzen?“ und „Gilt der Grund der Sperre, die ich aufhebe, auch für die Nachbarfelder?“

- **21.11.2026, L1/L10 (upstream PR 4468, dgilperez CHANGES_REQUESTED, behoben in 3e2a4ae97 und 954d4a1d5):** (a) Eine Fallback-Schleife („nächsten Kandidaten nehmen“) wurde durch main stumm wertlos, weil die Suche seit upstream 4215 nur noch eindeutige Treffer liefert; die eigenen Tests scheiterten erst nach dem Merge. Nach jedem main-Merge prüfen, ob die Voraussetzungen der eigenen Logik (Rückgabe-Vertrag einer Suchmethode) noch gelten. (b) Sperren doppelt genommen: lock_with_entryable! und danach enrich_attribute sperrten dieselben Zeilen erneut, und lock! verwarf die geladene Transaktion (Neuladen). Bei Korrektheits-Fixes mit Zeilensperren die Abfragen pro Zeile gegen main zählen (Import 9 → 13 vor, 10 nach dem Fix). (c) Ein schreibender Helfer (lock_attr!) schrieb den ganzen Sperr-Hash aus einer alten Kopie zurück und löschte so frisch gespeicherte Sperren. Prüffrage: „Schreibt dieser Helfer einen ganzen Hash/eine ganze Liste aus einer vorher geladenen Kopie zurück?“
- **21.11.2026, L7 (upstream PR 3361, dgilperez bei Approval, ergänzt in ce2f85b93):** Ein neuer Lookup über einen ID-Parameter (merchant_id in rules#new) hatte nur einen Test für die kaputte ID, nicht für die gültige eigene und die fremde Familie. Prüffrage: Wer eine ID aus Parametern nachlädt, testet drei Fälle: eigene gültige ID, fremde ID (Mandantentrennung, Test muss ohne Scope rot werden) und kaputte ID.

- **21.11.2026, L4 (Fork-PR 150, Fork-PR-Job, behoben in 4bd39493e):** Ein Fix für einen Race-Befund sperrte die Konten mit den IDs des Serien-Objekts vom Laufbeginn und lud die Serie erst danach neu; wurde die Rechnung zwischendurch auf ein anderes Konto umgehängt, prüfte und buchte der Lauf gegen ein ungesperrtes Konto. Prüffrage: „Stammen die IDs, die ich sperre, aus demselben (frischen) Stand, gegen den ich danach prüfe und schreibe? Sonst neu laden → sperren → unter der Sperre prüfen, dass die IDs noch gelten.“
- **21.11.2026, L7 (Fork-PR 171, Fork-PR-Job, behoben):** Der Fix für einen Reconnect-Fall im Stimulus-Controller (gehaltene Tastatur-Zeile und bestätigte Reihenfolge, wenn eine äußere Liste die Liste verschiebt) kam ohne Test, der genau den Reconnect auslöst. Vorsicht beim Nachstellen: `moveDown` verschiebt das Nachbarelement, nicht das gegriffene; den Reconnect gezielt über die Liste erzeugen, deren Element wirklich bewegt wird, und den Test einmal gegen den Stand ohne Fix rot sehen. Prüffrage: „Löst mein Test den Pfad aus, den der Fix behandelt (hier: Element wird aus dem DOM genommen und wieder eingefügt)?“

- **21.11.2026, L4 (Fork-PR 250, Fork-PR-Job, behoben in d1199e6a2):** `Budget#copy_from!` sperrte erst die budget_categories-Zeilen (update!/lock) und holte danach in `recompute!` den Advisory-Lock der Rollover-Kette; ein paralleles Recompute nimmt die Sperren umgekehrt (Advisory-Lock, dann upsert auf dieselben Zeilen) → Deadlock, Postgres bricht eine Transaktion ab. Ein Fix für einen Bot-Befund (Zeilensperre gegen veraltete Werte) hatte das Fenster vergrößert, die Lücke bestand aber schon vorher. Behoben: Ketten-Lock zuerst (reentrant), Test mit echten Verbindungen, ohne Fix `PG::TRDeadlockDetected`. Prüffrage: „Welche Sperren nimmt der Code, den ich am Ende aufrufe (Recompute, Job, Callback), und in welcher Reihenfolge nehmen andere Wege dieselben Sperren?“

- **21.11.2026, L3/L1 (Fork-PR 247, Fork-PR-Job, behoben in abc899f0a):** `User.admin_search` suchte die volle E-Mail mit `where(email:)`; bei `encrypts … deterministic` plus `normalizes` trifft das unverschlüsselte Altzeilen nicht (bekannte Grenze im Encryption-Initializer), Login nutzt deshalb `find_by_email_with_legacy_fallback`. Unsere erste Antwort lehnte den CodeRabbit-Hinweis mit „extend_queries deckt das ab“ ab, ohne es zu testen. Prüffrage: „Geht jede neue Suche nach einem verschlüsselten Attribut über denselben Fallback wie Login, und habe ich eine Ablehnung mit einem Test gegen eine Altzeile belegt statt aus der Konfiguration geschlossen?“
  - Nachtrag 21.11. (4468, nächtlicher PR-Check, behoben in 9e7c10ac7): Beim Optimieren nur den Import-Weg gezählt; der neue sichere Schreibweg (Savepoint + Neuladen je lock_attr!) machte dafür das Anlegen teurer (54 statt 40 Statements). Ein Marker, der an einem Savepoint hängt, verfällt beim Release. Prüffrage: „Welche anderen Wege rufen den Helfer auf, den ich sicherer mache (Anlegen, API, Assistent), und was kosten sie jetzt?“ Behoben: alle Sperren in einem Schreibvorgang, frisch eingefügte Zeilen gelten als gesperrt.

- **21.11.2026, L1/L6 (Fork-PR 80, Fork-PR-Job, behoben in e3ed70ffa):** (a) Eine Bereinigung „alte Währung auf ersetzten Daten löschen“ lief je Währung der neuen Zeilen; enthielt die Quelle für einen Tag Preise in zwei Währungen, löschte jeder Durchlauf die Zeile des anderen und der Tag blieb leer. Prüffrage: „Kann die Quelle für denselben Schlüssel (Datum) mehrere Varianten liefern, und lösche ich dann gegenseitig?“ Vorher auf eine Zeile je Schlüssel reduzieren. (b) Beim Neuladen eines Formular-Frames wurden Beträge erhalten, die zugehörigen Währungsauswahlen nicht; derselbe Betrag ging in anderer Währung raus. Prüffrage: „Gehört zu jedem Feld, das ich beim Neuladen erhalte, ein Partnerfeld (Währung, Einheit), das mit muss?“

- **21.11.2026, L4 (Fork 211, Fork-PR-Job, behoben in d15ba50b9):** Der Fix „Datensatz unter dem Lock neu laden“ ließ die No-op-Prüfung davor stehen: Ein wartender Remap auf die ursprüngliche (veraltete) Security kehrte vor dem Lock mit Erfolg zurück, obwohl die Zeile inzwischen woanders lag. Prüffrage geschärft: „Steht vor dem Lock noch eine Prüfung (Early Return, Guard), die auf dem vorher geladenen Zustand beruht? Dann gehört auch sie hinter das reload.“

- **21.11.2026, L9/L4 (Fork 237, Fork-PR-Job, behoben in cac650d86):** Cache-Version aus `count + max(updated_at)` erkennt keinen Statuswechsel, dessen Zeitstempel älter ist als der einer anderen Zeile (Restore nach fehlgeschlagener Löschung, der auf einen Row-Lock wartete). Behoben durch Zählung je Status in derselben Abfrage. Prüffrage: „Ändert jede relevante Zustandsänderung die Version auch dann, wenn ihr Zeitstempel nicht der neueste ist?“

- **21.11.2026, L2/L7 (Fork 172, Fork-PR-Job, behoben in 434358057):** Eine Rechte-/Schalterprüfung, die in einem langen Job wiederholt wird (Assistent-Antwort), lief über den Query-Cache und konnte den alten Schalterwert liefern; Prüfung jetzt in `uncached`. L7: Der erste Test war ohne Fix grün, weil der Tool-Aufruf selbst schrieb und so den Cache leerte; erst mit gestubbtem Tool-Body und einem Raw-Write als „anderer Prozess“ wurde er rot. Prüffrage: „Liest eine wiederholte Prüfung in einem Job frische Daten, und leert mein Test den Cache versehentlich selbst?“

- **21.11.2026, L2 (Fork-PR 150, Fork-PR-Job/Owner-Entscheidung, behoben):** Ein Bot-Befund (CodeRabbit: „Stoppen ohne Zielkonto-Recht erlauben“) wurde umgesetzt, obwohl eine Owner-Entscheidung genau das Gegenteil festlegte; der Code-Kommentar widersprach der Entscheidung schon vorher, und PR-Text/Wege-Tabelle blieben auf der alten Regel. Beim Zurückdrehen fiel ein zweiter Weg auf, der nie geprüft war: Assistent `record_bill_payment` erledigte Termine ohne Zielkonto-Recht. Prüffrage: „Widerspricht der Bot-Vorschlag einer Owner-Entscheidung im PR-Text? Dann vorlegen statt umsetzen. Und: Deckt die Wege-Tabelle jeden Weg ab, der dieselbe Wirkung hat (Web, Menü, Löschen, API, jede Assistent-Funktion)?“

- **22.11.2026, L7 (Fork 237, Fork-PR-Job, behoben in 467c98818):** Der Test zum Cache-Fix verglich nur Versions-Strings, nicht das zwischengespeicherte Ergebnis (CodeRabbit-Rückfrage stand nach dem Resolve noch offen). Jetzt Summen mit MemoryStore während „pending_deletion“ zwischenspeichern und nach dem Restore prüfen (ohne Fix rot: 1 statt 3). Prüffrage: „Prüft der Test eines Cache-Fixes das gelieferte Ergebnis aus dem Cache, nicht nur den Key? Und: Kam nach meinem Resolve noch eine Bot-Antwort im Thread?“

- **22.11.2026, Nachtrag Fork-PR 300 (Beleg-Eingang, /code-review vor dem PR, alle behoben in deb10a4):** Muster waren bekannt, deshalb nur Prüffragen geschärft. (1) L4: Hintergrund-Lesen schrieb Felder ohne Lock zurück und konnte eine gleichzeitige Handkorrektur überschreiben → Merge unter `with_lock` (lädt neu), „manuell“ erst danach bestimmen. (2) L2/L33: Duplikatprüfung je Familie verriet fremde private Belege → je Hochlader (Index und Abfrage). (3) L1: Summen-Erkennung schloss „Gesamt inkl. MwSt“ und „Net à payer“ als Steuer-/Netto-Zeile aus → Ausschlusswort nach „inkl./incl.“ ignorieren, Gewicht-3-Labels nie ausschließen. Prüffrage: „Kann ein Ausschlusswort Teil der Bezeichnung des Gesuchten sein?“ (4) L1: Währung aus freiem Text („ALL PRICES“ → Lek) → nur Kürzel direkt am Betrag. (5) L1: US-Datum 03/04 als 3. April gelesen → Schrägstrich-Daten bei USD Monat zuerst. (6) L35: Dateiname > 255 Zeichen → 500 statt Kürzen mit Endung. (7) L12: Währung ungeprüft in neue Buchung → bekannte ISO-Codes erzwingen. (8) L8: Normalisierung erst nach `will_save_change_to_attribute?` → „ Bäcker “ galt als Änderung. (9) Symbol „Fr.“ kollidierte mit „Fr.“ (Freitag) → entfernt. (10) Design-System: handgebaute Panels zweimal → DS::Card. /security-review: keine Befunde (Hochlader-Scope in Controller und Active-Storage-Initializer, writable_by bei Verknüpfen und Anlegen, ERB-escaped).
  - Nachtrag 22.11. (Fork-PR 300, CI rot, behoben in 72f5289): Neues Modell mit `encrypts` ohne Eintrag in `ActiveRecordEncryptionConfig::BACKFILL_MANIFEST` (plus Versions-Bump und Digest im Test). Lokal nicht aufgefallen, weil nur die Beleg-Tests liefen. Prüffrage: „Füge ich `encrypts` hinzu? Dann Manifest, CURRENT_BACKFILL_VERSION und Digest in security_backfill_test.rb mitziehen und test/lib/tasks/security_backfill_test.rb lokal laufen lassen.“

- **22.11.2026, L8/L1/L9 (Fork-PR 303, QR-Codes auf Belegen, /code-review vor dem PR, behoben in cde9eb3):** (1) L8: Ein externes Programm, das per Signal stirbt, liefert `exitstatus` nil; `status.zero?` warf NoMethodError außerhalb des Rescue. Prüffrage: Bei jedem Prozess-Aufruf nil-Exitstatus behandeln. (2) L8: Eine spätere Stufe warf einen Fehler und verwarf damit die Ergebnisse früherer Stufen. Prüffrage: In Stufen-Pipelines darf ein Fehler in Stufe N nicht wegwerfen, was Stufe 1..N-1 schon gefunden hat. (3) L1: libvips mit `access: :sequential` plus `autorot` scheitert bei gedrehten Handyfotos (EXIF 6/8) still. Prüffrage: Bildoperationen mit Zufallszugriff nie auf sequenziell geöffneten Quellen. (4) L9/L10: „Lernen beim Bestätigen“ als Momentaufnahme verpasste Händler, die später per Regel oder von Hand gesetzt werden. Prüffrage: Abgeleitete Zuordnungen lieber beim Lesen aus der Quelle berechnen als beim Schreiben kopieren.

- **22.11.2026, L3/L8/L1 (Fork-PR 304, E-Rechnungen ZUGFeRD/XRechnung, /code-review vor dem PR, behoben in c1a9742):** (1) L3: DTD-Sperre per Text-Regex (`<!DOCTYPE`) greift nicht bei UTF-16-XML. Prüffrage: Nach dem Parsen zusätzlich `internal_subset`/`external_subset` prüfen, nicht nur Rohbytes. (2) L3: Rekursiver Baum-Lauf (PDF-Name-Tree) nur mit Tiefenlimit lässt Breite b^Tiefe zu. Prüffrage: Graph-Läufe über fremde Daten immer mit Besucht-Menge und Knoten-Budget. (3) L3: Alle eingebetteten Dateien vorab entpacken summiert Größenlimits. Prüffrage: Lazy lesen, Anzahl begrenzen, beim ersten Treffer aufhören. (4) L8: Neue erste Stufe ohne Rescue machte bisher lesbare PDFs zu „fehlgeschlagen“. Prüffrage: Eine neue Stufe darf alte Stufen nie verhindern (Fehler loggen, weiter). (5) L1: Währungscodes aus Fremddaten case-insensitiv vergleichen; Geldbeträge nur in der Währung anzeigen, aus der sie gelesen wurden.

- **22.11.2026, L8/L2/L1 (Fork-PR Belege per E-Mail, /code-review vor dem PR, behoben in b4df598):** (1) L8: Net::IMAP hat außer bei IDLE kein Lese-Timeout; `open_timeout`/`idle_response_timeout` wirken nicht auf select/fetch. Prüffrage: Hat jeder Netzwerk-Job eine Gesamtfrist? (2) L2: `imap.expunge` löscht alle \Deleted-Mails des Postfachs, nicht nur die eigenen; bei UIDPLUS `uid_expunge(uids)`. (3) L8: Dauerhaft unlesbare Nachrichten (leerer Body) blieben ungelesen und wurden jede Runde neu geholt; jetzt als gelesen beiseitegelegt. Fehler je Nachricht mit `rescue StandardError` + DebugLogEntry, damit ein S3-Fehler nicht den ganzen Lauf abbricht. (4) L1: Obergrenze „10 Anhänge“ zählte auch abgelehnte Dateitypen. (5) L8: `user.update!` für zwei eigene Spalten lief über alle User-Validierungen; ein veraltetes Feld blockierte das Feature. (6) L1: `ENV.fetch("PORT", 993).to_i` ergibt 0 bei leerem Wert; `.presence`. (7) L13: Oberfläche erschien schon, wenn nur die Adresse, aber kein Zustellweg konfiguriert war.
  - Nachtrag: Neue `encrypts`-Spalten am User ebenfalls ins BACKFILL_MANIFEST (Version 15), Lehre aus Fork-PR 300 angewendet.
  - Nachtrag 22.11. (Fork-PR 303, CI rot, behoben in c1ff1be und fdbf78a): (a) Der Secret-Scan (pipelock) wertet IBAN-förmige Literale in Tests als Fund; Demo-IBANs in Fixtures aus Teilen zusammensetzen. (b) Brakeman meldet per `join(" OR ")` gebaute SQL-Bedingungen (auch mit `?`-Platzhaltern) als SQL-Injection; stattdessen ein gebundenes Array (`@> ANY (ARRAY[?]::jsonb[])`). Brakeman nach jedem späteren Commit erneut laufen lassen, nicht nur vor dem ersten.

- **22.11.2026, Fork 301 (Familien-Export, CodeRabbit):** `Zip::OutputStream.write_buffer(io)` (rubyzip 3.x) schreibt über ein `dup` des übergebenen Files und gibt es offen zurück: Rückgabewert schließen. Große Zwischendateien mit `Tempfile.create(anonymous: true)` anlegen, damit ein abgeschossener Worker nichts auf der Platte lässt. (L8)
  - Nachtrag 22.11. (Fork-PR 300, CodeRabbit über Fork 301, behoben in 1d4a28603): (1) L4: `attachments.attach(io:)` lädt erst nach dem Commit hoch; ein Speicherfehler hinterlässt eine Verknüpfung ohne Datei → Blob vor dem Lock mit `create_and_upload!`, bei Fehler `purge`. Prüffrage: „Läuft ein Upload in after_commit, während ich den Erfolg schon in der Transaktion festschreibe?“ (2) L2: Verknüpfte Buchung wurde auch nach Ende der Kontofreigabe angezeigt → nur bei `accessible_by`. (3) L4: Merge Pending→Gebucht zog Anhänge/Tags mit, aber keine neuen Verweise (receipts) → bei neuer Zuordnung zu Buchungen alle Merge-/Umhänge-Wege greppen. (4) L1: Betrags-Regex aus Kontoauszügen verlangte Tausendertrenner ab 4 Stellen; „letzter Betrag der Zeile“ nahm die enthaltene MwSt.

- **22.11.2026, L1/L8 (Fork-PR 304, CodeRabbit, behoben in 7647c13):** (1) L1: Vergleich `HASH[key] == node.namespace&.href` ist bei unbekanntem Key und fehlendem Namespace `nil == nil` → true. Prüffrage: Bei Lookup-Vergleichen erst `key?` prüfen, nie zwei mögliche nils vergleichen. (2) L8: Ein breites `rescue StandardError` um Parser *und* Datei-Download verschluckte Speicherfehler, das Ergebnis galt als „fertig, nichts gelesen“. Prüffrage: I/O vor dem Rescue-Block ausführen, Rescue nur um den Teil, der wirklich weiterlaufen darf.
  - Nachtrag 22.11. (Fork-PR 300, CodeRabbit über Fork 304, behoben in 86b02923c): `ActiveStorage::Blob.create_and_upload!` speichert die Zeile vor dem Upload, und `attach(io:)` lädt erst nach dem Commit hoch. Beides hinterlässt bei Speicherfehlern Datensätze ohne Datei, bei Belegen sogar eine Duplikat-Sperre. Erst hochladen (`build_after_unfurling` + `upload_without_unfurling`), dann speichern. Betragsfelder mit Währungswahl: `step: "any"`, nicht nach der Startwährung.

- **22.11.2026, L4/L2/L1 (Fork-PR 307, Belege automatisch zuordnen, CodeRabbit, behoben in 6d9129175):** (1) L4: Bestätigen/Ablehnen-Knöpfe schickten nur die Beleg-ID; ein neuer Vorschlag zwischen Anzeige und Klick wurde ungesehen bestätigt. Prüffrage: Trägt jede Bestätigungs-Aktion die ID dessen, was der Nutzer gesehen hat, und wird sie unter dem Lock verglichen? (2) L4: Entscheidungen nach `suggested?` (dismiss) und Prüfungen vor einem Upload außerhalb des Locks (Bank-Wartezeit) liefen auf veraltetem Zustand. Prüffrage: Jede Bedingung, die vor einem Lock geprüft wird, im Lock wiederholen. (3) L2: Übersichtsliste zeigte Vorschläge auf Konten ohne Freigabe, die Detailseite nicht. Prüffrage: Gleiche Sichtbarkeitsregel in Liste, Detail und Drawer. (4) L1: Eindeutigkeitsregel („genau ein Treffer“) wurde durch einen Konto-Filter verfälscht; Wartezeit 0 Tage hielt trotzdem einen Tag zurück. (5) L4: Merge Pending→Gebucht muss Regeln der Zielzeile wiederherstellen (höchstens ein Vorschlag, keiner neben bestätigtem Beleg, keiner für abgelehntes Paar). (6) L8: Speicherfehler beim Verknüpfen nach gespeicherter Buchung führte zu 500 statt Hinweis; `rescue StandardError` + DebugLogEntry nur um den Schritt nach dem Commit.
  - Nachtrag 22.11. (Fork-PR 300, CodeRabbit über Fork 307, behoben in diesem Commit): (1) after_create_commit-Enqueue ohne Rescue → Beleg ewig „wird gelesen“. (2) Fehler-Rescue speicherte denselben dirty Datensatz erneut (Betrag zu groß für numeric) → vor dem Fehler-Update `reload`. (3) `attachments.attach` liefert false statt Exception → Rückgabewert prüfen. (4) Maskierung nur auf raw_text, nicht auf daraus gelesene Felder. (5) Nullbetrag als „nichts gefunden“ behandelt → Fallback griff Wechselgeld. Prüffrage: „Ist 0 ein gültiges Ergebnis, das den Fallback stoppen muss?“ (6) Datumsformat nach Familienwährung statt nach gedruckter Währung.

- **22.11.2026, L8/L1/L13 (Fork-PR 303, QR-Codes, CodeRabbit, behoben in 95d573f):** (1) L8: `zbarimg` endet mit Status 4, wenn mindestens ein Bild keinen Code hat. Bei mehrseitigen PDFs wurden so Codes von Seite 1 verworfen. Prüffrage: „Welche Exit-Codes des externen Programms bedeuten Teilerfolg?“ Die Doku dazu lesen und den Fall mit dem echten Programm nachstellen. (2) L1: Die Kasse setzte EUR auch ohne Betrag. Weil der erste Wert je Feld gewinnt, bekam der CHF-Betrag eines späteren Codes die Währung EUR. Prüffrage: „Werden zusammengehörige Felder (Betrag und Währung) immer nur gemeinsam gesetzt?“ (3) L13: Die Anzeige „Bitte Details eingeben“ hing an raw_text, aber eine neue Lesestufe füllt die Felder ohne Text. Prüffrage: „Welche Anzeigen leiten Erfolg aus einem Feld ab, das die neue Stufe gar nicht befüllt?“ (4) Testdateien laden selbst, was sie direkt benutzen (`require "vips"`), damit sie nicht von der Reihenfolge der Tests abhängen.

### Nachtrag 22.11. (Belege, Fork 300, Befunde aus 303)
- Nach einem committeten Schritt keine weiteren Pflichtschritte hinter Enqueues hängen, die werfen können: Sperren/Flags in dieselbe Transaktion, Enqueues danach einzeln abfangen und loggen.
- Datei-Freigaben (Active Storage) müssen dieselben Rollenprüfungen wie der Controller haben, nicht nur Familie und Besitzer.
- Test-PDFs: Text vor Längen-/Offset-Berechnung in die PDF-Kodierung (Windows-1252) umwandeln.

## 22.11. (Fork 306, CodeRabbit, IMAP-Belegeingang)
- `Net::IMAP#login` schließt bei Ablehnung die Verbindung nicht: im eigenen `connect` vor dem `raise` selbst trennen.
- `create_and_extract_message_id!` lädt den Blob vor dem Insert hoch; bei Duplikat bleibt er verwaist. Vorher per Checksumme nachsehen, und `pending`-Einträge neu routen (`after_create_commit` kann scheitern).
- Löschflags erst direkt vor dem Expunge setzen, sonst bleiben abgebrochene Läufe als `Seen`+`Deleted` liegen.
- Grenzen (max. Anzahl) erst nach dem Entfernen ausgenommener Werte prüfen; Absender-Regex mit `+` von der Betreiber-Adress-Regex trennen.
- Doku zur Aufbewahrung: Incineration startet nach der Verarbeitung, nicht beim Empfang.

### Nachtrag 22.11. (Belege, Fork 300, Befunde aus 306)
- MIME-Prüfung für Allowlists nur nach Bytes (Marcel ohne name:), sonst reicht die Endung.
- Beträge vor Grenzprüfungen auf die Spalten-Skala runden (numeric(19,4)).
- Eingabefelder nicht auf Währungsstellen runden, wenn gespeicherte Werte mehr Stellen haben.
- Private Datensätze eines Nutzers (nur für ihn sichtbar) bei User#purge mitlöschen.
- Herkunfts-Flags auf dem Ziel speichern, nicht nur über eine löschbare Verknüpfung ableiten.

### Nachtrag 23.11. (Belege, Fork 300, Befunde aus 305)
- Schleifen über mehrere Uploads: unerwartete Fehler pro Datei abfangen, damit die Rückmeldung die schon gespeicherten Dateien nennt.
- Formulare für Felder, die ein Hintergrundjob füllt: angezeigte Werte mitsenden und nur Geändertes speichern.
- Datenschutz-Regexe (IBAN) case-insensitive; Positionsangaben (Label-Anfang vs. -Ende) sauber trennen.

### Nachtrag 23.11. (Fork 312, Uncategorized-Summen)
- Wird eine Buchungsart in Summen neu eingeordnet (z. B. Kreditrate von Transfer zu Ausgabe), jede Ansicht prüfen, die an diesen Summen ihre Darstellung festmacht (Transfer-Filter zeigt Inflow/Outflow nur, wenn Ausgaben 0 sind).

- **23.11.2026, L7 (Fork-PR 303, Claude-Review, behoben in 6e30842):** Tests, die ein externes Programm brauchen (zbarimg), schlugen im Dev-Container fehl, weil das Programm nur in CI und im Produktiv-Image installiert war. Jetzt gibt es einen Helfer: Er überspringt den Test, wenn das Programm fehlt, und lässt ihn scheitern, wenn `RECEIPT_QR_REQUIRED` gesetzt ist (in CI). Außerdem ist zbar-tools im Dev-Container. Prüffrage: „Steht jedes neue Systempaket an allen drei Stellen (Dockerfile, .devcontainer, ci.yml)? Und überspringen Tests sichtbar, statt rot zu werden, wenn das Programm lokal fehlt?“

- **23.11.2026, L2 (Fork-PR 307, Claude-Review, behoben vom PR-Thread in ecf93f95e/154ef7909):** Ein automatischer Vorschlag hing an einem Konto, für das der Hochlader später die Schreibrechte verlor (Freigabe entfernt oder herabgestuft). Danach stand der Beleg in keiner Inbox-Liste, und die Detailseite bot weder Bestätigen noch Ablehnen noch Verwerfen. Bestätigen gab 404 statt eines Hinweises. Prüffrage: „Was passiert mit einem Zustand, der auf eine Berechtigung wartet, wenn die Berechtigung später wegfällt (Freigabe löschen oder ändern, Kontoinhaber wechseln, Datenreset)? Ist dabei jeder Callback nil-fest, auch wenn Konto oder Nutzer schon gelöscht sind?“

### Fork-PR 307, Nachtrag (23.11.): Commit-Callbacks
- Rails behält von mehreren Commit-Callbacks (`after_destroy_commit` und `after_update_commit` usw.), die dieselbe Methode nennen, nur den letzten. Deshalb nur eine `after_commit ... on: %i[update destroy]`-Deklaration verwenden.
- Ein Callback auf einem abhängigen Datensatz (hier AccountShare) muss damit rechnen, dass der übergeordnete Datensatz schon gelöscht ist, z. B. beim Zurücksetzen der Familiendaten. Mit `return if account.nil? || account.destroyed?` absichern und vor dem Push die Tests der Lösch- und Reset-Pfade mitlaufen lassen.

### Nachtrag 23.11. (Fork 300/308/310, Claude-Review Gruppe G)
- **L1 (Fork 300, behoben in b2adfae):** Summenzeilen-Heuristik: Spar-Zeilen nach der Summe („TOTAL SAVINGS 3.00“, „Ersparnis gesamt“) tragen dasselbe Label wie die Summe und gewannen als letzte Zeile. Prüffrage: Welche Zeilen mit demselben Label stehen typischerweise *nach* der echten Summe (Ersparnis, Rabatt, Punkte)?
- **L1 (Fork 308, behoben auf dem neu aufgebauten Branch, c09d9fd2b):** KI-Antworten wie Nutzereingaben begrenzen: eine Summe ≥ 10^15 sprengte numeric(19,4), der Lauf schlug fehl und die Werte der Textstufe gingen verloren. Jeden KI-Wert vor dem Speichern auf die Spaltengrenzen prüfen.
- **L14 (Fork 300, aus 306, behoben in aa5479f):** Seitenlimit vor dem Aufbau der Seitenobjekte anwenden (`reader.page(n)` statt `reader.pages.first(n)`), sonst kostet ein langes PDF alle Seiten, und eine kaputte Seite nach dem Limit lässt den ganzen Lauf scheitern.
- **L13 (Fork 310, behoben in a85bc37):** Code-Kommentare beschreiben Verhalten, nicht Issue-Historie; keine Verweise der Form Upstream-Repo#N im Fork-Code.

### Nachtrag 23.11. (Belege, Fork 302, Gruppe gh)
- L2: Nach dem Hineinmergen eines Basis-PRs prüfen, ob neue Folgeschritte in Web-Actions (hier `auto_match!` nach update/reopen) auch in den API-v1-Schwester-Actions stehen. Behoben in 8b4fee9 durch den Stapel-Thread.
- 23.11. Issue 2541 (Thread „Depot-zu-Depot-Transfers richtig einstufen“, Fork-PR siehe Thread):
  - L10 (bekannte Art): upstream 3719 gab Transfer.kind_for_account den Parameter from_account; der spätere Aufrufer
    im KI-Werkzeug match_transfer (upstream 3818, Dry-Run-Vorschau) ließ ihn weg und sagte Depot→Depot als
    investment_contribution voraus, obwohl der echte Abgleich funds_movement bucht. Prüffrage: Hat ein optionaler
    Parameter einen Default, der für manche Aufrufer falsch ist? Dann jede Vorschau gegen den echten Weg testen.
- 23.11. Issue 3385 (Thread „Bewertung auf verknüpftem Konto im Saldo zeigen“, Code-Review vor dem Fork-PR):
  - L2/L1 (behoben): Wer den Typ eines gefundenen Datensatzes ändert (hier kind → current_anchor), muss prüfen,
    welche Arten find_by(date:) liefern kann; der Eröffnungsanker wäre sonst zum aktuellen Anker geworden.
    Prüffrage: Welche Sonderzeilen (opening_anchor, Split-Eltern, Pending) trifft dieselbe Suche?
  - L4 (behoben): `with_lock`/`lock!` auf einem übergebenen Modell wirft in Rails 8.1, wenn der Aufrufer ungespeicherte
    Änderungen hält (Vehicle-Kaufpreis im after_update). Sperre über eine frisch gelesene Zeile (`Model.lock.find(id)`).
  - L7: Account memoisiert den CurrentBalanceManager samt Anker; `reload` leert das nicht. Anker-Datum in neuem Code
    direkt abfragen statt über `account.current_anchor_date`, sonst rechnet ein nachfolgender Schritt mit dem alten Anker.

### Nachtrag 23.11. (Fork 327, Planer-Schätzung Pending-Filter)
- L1/Messlehre (Code-Review high): Ein Planer-Fix (Schätzung) nur mit Demo-Daten belegt ist zu wenig. Demo-`extra` ist meist leer, echte Bank-Sync-Daten haben fast überall ein Provider-Objekt; mit 95 % `enable_banking`-Objekten lag die Schätzung wieder nur bei 8 %. Prüffrage: Planer-/Index-Änderungen immer auch mit einer realistisch befüllten Datenform messen (jsonb-Spalten wie in Produktion) und Grenzen im PR nennen.
- L-Test: Planer-Tests ohne eigenes `ANALYZE` hängen von Statistiken ab, die Autovacuum aus Zeilen anderer Tests genommen hat (CI: 6 statt 43 geschätzt, lokal grün). Prüffrage: Schätzungs-Tests immer mit `ANALYZE` im Test; dass reltuples den Rollback überlebt, ist der kleinere Nachteil (Review-Nit verworfen).
- L-SQL: Geteilte SQL-Fragmente kein `?` (jsonb-Operator) enthalten lassen, weil Aufrufer sie in sanitize_sql_array mit Positions-Binds einbetten; `@>` statt `?`.

### Nachtrag 23.11. (Fork 330, Seitenleisten-Cache)
- L-Turbo (behoben): Wird eine Seite schneller, werden alte Rennen sichtbar. Hover-Prefetch von Turbo holte die Seite, während eine Zeile per Tastatur gehalten wurde, und zeigte nach dem Besuch die alte Reihenfolge. Prüffrage: Kann ein Prefetch zwischen Nutzeraktion und Speichern liegen? Dann `turbo:before-prefetch` bis zum Speichern abbrechen.
- L-Frame (Variante verworfen): Ein Seitenteil in einen lazy turbo-frame zu verschieben ändert sein Verhalten. Links navigieren im Frame („Content missing“), ein Fehler lässt ihn leer, ein Morph-Refresh lädt ihn neu und setzt Tab, Sortiermodus und `data-turbo-permanent`-Elemente zurück. Prüffrage: Hat der Frame `target="_top"`, einen Fehlerfall und überlebt er einen Refresh mit Zustand?
- L-Cache: Ein Cache-Schlüssel mit seitenabhängigem Teil (hier die aktive Konto-ID) vervielfacht die Einträge und damit die Misses nach jeder Invalidierung. Prüffrage: Was im Schlüssel ändert sich pro Seite statt pro Daten? Das lieber außerhalb des Caches markieren.

### Nachtrag 23.11. (Fork 331, Auto-Abgleich im Sync-Fenster)
- L-Sync (behoben): `sync_later` faltet eine Anfrage in einen laufenden Sync, aber `expand_window_if_needed` erweitert nur wartende Syncs. Ein älteres Datum während eines laufenden Syncs blieb so ohne Neuberechnung. Prüffrage: Wer etwas auf das Fenster eines Syncs stützt, muss klären, was mit Anfragen passiert, die während des Laufs eintreffen (jetzt: `full_resync_requested`).
- L-Lock: Finalisieren sperrt erst die Sync-Zeile, dann das Konto; `sync_later` sperrt erst das Konto. Eine neue Sperre in umgekehrter Reihenfolge braucht `SKIP LOCKED` (oder gar keine), sonst Deadlock.
- L-Fenster: Eine Untergrenze „Datum minus Datumsfenster“ für beide Seiten reicht nicht; zusätzlich muss mindestens eine Seite im Fenster liegen, sonst paart der gierige Abgleich alte Paare anders als ein voller Lauf.

### Nachtrag 24.11. (Fork 326, Prüfstatus-Filter)
- L2 (behoben): Ein neuer Tab im geteilten Filtermenü (`transaction_search_filters`) erscheint überall, wo das Menü gerendert wird. Die Händlerseite schloss ihn aus, der Aktivitäts-Feed der Kontoseite nicht; dessen Suche (`activity_search_params`/`EntrySearch`) kennt den Filter nicht und verwirft ihn still. Prüffrage: Für jeden neuen Filter alle Aufrufer des Menüs suchen (`rg "transactions/searches/menu"`) und je Aufrufer prüfen, ob Permit-Liste und Suche ihn anwenden; sonst ausschließen.

### Nachtrag 24.11. (Fork 67, Fork-PR-Job Gruppe N)
- L9 (behoben, 7c91ce6): Ein konfliktfreier Merge kann eine Funktion still brechen. Die Basis brachte den Reports-PageCache, der PR eine Nutzer-Einstellung (Gruppierung im Vermögensteil), die der Cache-Schlüssel nicht kannte; nach dem Umschalten kam weiter der alte Bericht. Tests liefen mit `:null_store` und blieben grün. Prüffrage: Bringt ein Merge einen neuen Cache über Code, den der PR ändert? Dann jede PR-eigene Einstellung im Schlüssel suchen und mit MemoryStore testen (bauen, umschalten, erneut abrufen).
- L7 (Fork 330, behoben e162aeb, CodeRabbit-Nitpick): Ein Cache-Test, der nur gleiches HTML vergleicht, bleibt grün, wenn jede Seite ihren eigenen Eintrag baut. Prüffrage: Belegt der Test Treffer/Schreibvorgänge (`write_fragment.action_controller` zählen) und wird er rot, wenn der seitenabhängige Teil zurück in den Schlüssel kommt?
- 24.11.2026 Wochenauswertung (241 Befunde; Upstream 41 in 22 PRs, Fork 156 in 31 PRs, Bugfix-Rückblick 44; Liste befunde-woche-2026-11-24.md; 38 durchgerutscht, keine neue Lektion):
  - L2/L29 (Daten-Lebenszyklus): Behalten Merge, Löschen und Familienwechsel alle Verknüpfungen (Beleg-Herkunft, Paperless-Links, Import-Zuordnungen)? Werden private Originale mit dem Hochladenden gelöscht? (Fork 56, 191, 302, 306)
  - L3: Trifft ein Maskierungsmuster auch geschützte und schmale Leerzeichen sowie Zeilenumbrüche aus PDF-Text? Wird dekodierter PDF-Text vor dem Parsen begrenzt? (Fork 300, 302, 306) Darf ein gespeicherter API-Schlüssel an selbst eingetragene Endpunkte gehen? (Bugfix 5549)
  - L2 (eigener Verursacher): Gilt eine Sperrliste für Gäste auch für Werkzeuge, die nach der Liste dazukamen (Regel-Tools per MCP)? Sperrlisten gegen die vollständige Tool-Registry testen. (Bugfix 5208)
  - L25 (eigener Verursacher): Der Befund vom 03.11. (Digest nur beim Erzeugen verglichen) wurde upstream als 5203 behoben. Offen gelassene Befunde aus eigenen Reviews als Folge-PR anlegen, nicht liegen lassen.
  - L5: Steht ein neuer Subtyp aus main auch in der Backfill-Liste einer Migration? Test, der Migrations-Listen gegen Modellkonstanten prüft. (upstream PR 4017) Gehört ein Nonce pro Session in ein gecachtes Fragment? (upstream PR 3246)
  - L3/L35: Datensparsamkeit vor Funktion: Von fremden IBANs nur das speichern, was der Zweck braucht (letzte 4 Stellen), Bezeichnung nicht IBAN-spezifisch (ABA, BSB). (upstream PR 3510)
  - L14/L31: Läuft eine Tagesschleife bis zu einem offenen Enddatum (9999) unter einer Sperre? Reicht eine Zeitreihe in die Zukunft? (upstream PR 5216, 5219)
  - L4: Wird ein IMAP-Eingang erst als erledigt markiert, nachdem die gespeicherte Mail verteilt ist? Wird das Ergebnis von `attach` geprüft, bevor ein Status gesetzt wird? (Fork 306, 307)
- 24.11.2026 Maintainer-Reviews fremder Upstream-PRs (107 Befunde aus 72 PRs, 295 Rohzeilen aus 177 PRs; 77 bekannt, 30 durchgerutscht, keine neue Lektion; Abschnitt D):
  - L8/L22 (Reparaturen): Wird ein Reparatur- oder Backfill-Lauf nur dann als erledigt markiert, wenn er vollständig lief? Setzt er voraus, dass der Datenabruf davor erfolgreich war (nicht nur fehlerfrei verarbeitet)? Nimmt ein Backfill die richtige Bedeutung der Altspalte an? (upstream PR 5380, 5477)
  - L1: Überschreibt ein Teil-Update eines vorhandenen Datensatzes nicht gesendete Felder mit nil? Fallen Datensätze ohne Kennung und ohne Datum auf eine Zeile zusammen? (upstream PR 5291, 5323)
  - L16: Hängt eine Kennung von der Reihenfolge ab, in der die Bank liefert? Banken garantieren keine Reihenfolge; Vorkommens-Index nach Array-Position tauscht Bewegungen. (upstream PR 5518)
  - L8: Geht beim Umbau ein Fehler-Log (DebugLogEntry) oder ein rescue um einen Schreibzugriff verloren? Bricht ein Fehler in einer Schleife alle folgenden Elemente ab? (upstream PR 5501, 5502)
  - L2: Baut ein Broadcast dieselbe URL wie der erste Render (locale)? Haben alle Aufrufer einer neuen Schnittstelle die Methode (Schattenlauf)? Nutzt eine Prognose die Betrags-Overrides einzelner Termine? (upstream PR 5501, 5521, 5450)
  - L4: Gilt `set_config(..., true)` für die ganze äußere Transaktion statt nur den Savepoint? Kommt die Rechteprüfung vor der Zeilensperre? (upstream PR 5485)
  - L20/L34: jjmata fragt weiter nach Screenshots (Mobil und Desktop), Nachweis vom Meldenden und echtem Test im Container (5363, 5426, 5375, 5642), und will zu jedem offenen Bot-Kommentar eine Antwort oder Begründung (5380, 5601, 5654). Große PRs (100 Dateien) in Modell/API, UI und Mobil teilen (5703).
  - Review-Prompt (Teil D): Owner-Ok 24.11., in REVIEW-PROMPT.md 3.7 und 3.2 eingetragen: bei Reparatur-, Backfill- und Migrationsläufen prüfen, ob „erledigt“ nur nach vollständigem Erfolg gesetzt wird und ob die Eingangsdaten vollständig abgerufen wurden; bei Merge, Löschen und Familienwechsel prüfen, ob alle Verknüpfungen mitwandern.
- 25.11.2026 Nachtrag nächtlicher PR-Check (upstream PR 3573, behoben in 68d8a7c93):
  - L11: Bekommt ein neuer Schlüssel in einem Namensraum, den main in allen Sprachen pflegt (hier accounts.health_status, 20 Sprachen), auch alle Sprachen, nicht nur en/de/es?
  - L13: Beschreiben Kommentare nach einem Umbau noch den alten Ablauf (Nachtlauf statt Seitenaufruf, Detail-Typen einer erweiterten Liste)?
- 25.11.2026 Fork-PR-Job (Fork 67, behoben in 435f8f361):
  - L9: Ein gecachter Seitenkörper zeigt auch Nutzer-*Beschriftungen* (eigener Name des Feldes „custom group“ im Gruppieren-Auswahlfeld), nicht nur Zahlen. Prüffrage: Für jede Nutzer-Einstellung, die im gecachten Markup vorkommt (auch Labels, Optionstexte), steht sie im Key? Ein Fix für eine Einstellung (hier die Gruppierung) ist der Anlass, alle anderen im selben Fragment mitzuprüfen.
- 25.11.2026 Fork-PR Betragsfelder (/code-review vor dem PR, 9 Befunde, behoben in 57ff14b44):
  - L36 neu, siehe oben.
  - L1/L35: Präzision aus der Währung kann zu klein sein (JPY 0 Stellen, Regel-Split-Anteil in Prozent braucht 2; Monarch-Saldo wird mit 2 Stellen vorgeschlagen). Prüffrage: Ist das Feld wirklich ein Betrag in Kontowährung, oder eine Quote/Vorschlag mit eigener Genauigkeit?
  - L6: Ein Template-Feld (`<template>`) ohne Objekt fiel auf `object.value` zurück und warf beim Rendern (500 bei Textbedingung). Felder im Template ohne Objekt bauen. Ein versteckt geleertes Feld muss `input` auslösen, sonst blockiert ein alter ungültiger Wert das Absenden.
  - L6: Spalten-Default 0 füllt ein neues Betragsfeld mit „0.00“, Tippen hängt an. Neues Objekt mit `amount: nil` bauen.
  - L11: Schlüssel unter dem echten Namensraum prüfen (`rule.` statt `rules.`), i18n-tasks missing zeigt es.
  - /security-review: keine Befunde (Server castet wie bisher, ERB escaped, Template serverseitig gerendert).
  - L7: Systemtests liefen lokal nicht (chromedriver gesperrt) und fielen erst in der CI zweimal: DS::Disclosure zeigt den Titel per CSS in Großbuchstaben (Text-Match per Regex ohne Groß/Klein), und das Überweisungsformular schließt beim Erfolg nur den Dialog statt umzuleiten (Test über „New transaction“ öffnen wie transfers_test). Prüffrage: Neue Systemtests an einem bestehenden Test derselben Seite ausrichten, wenn sie lokal nicht laufen.
- 25.11.2026 Fork-PR 333, /code-review max vor Upstream-Freigabe (3 wichtig, 5 klein, behoben in 1da1d6bd0):
  - L35/L1: Ein Vorschlagswert, der per `number_to_rounded` (locale-abhängig, „95,00“) an ein Zahlenfeld geht, wirft unter de (sprintf). Prüffrage: Kommen Werte für Betragsfelder als Zahl, nicht als formatierter Text? Vergleiche „unverändert“ numerisch, nicht als String.
  - L6: Ein Feldtyp-Wechsel (number → text) ändert das Auto-Submit-Ereignis (change → blur). Prüffrage: Speichert ein Auto-Submit-Feld nach dem Umbau auch beim bloßen Verlassen? Synthetische change-Events nur bei echter Textänderung.
  - L1/L31: Gepolsterte Nachkommastellen („100“ → „100.00“) gelten in String-Vergleichen als Änderung (hier Regel-Kriterien → Benachrichtigungs-Basislinie neu gesetzt). Prüffrage: Wer vergleicht den gespeicherten Text (Signaturen, dirty-Checks)?
  - L35: `min_precision` muss Untergrenze sein, nicht Ersatz der Währungsgenauigkeit (KWD 3 Stellen). Gespeicherte Werte mit mehr Stellen (scale 4) beim unveränderten Speichern nicht runden.
  - L12/L36: Beim Umstellen auf einen Baustein Attribute des alten Felds mitnehmen (autocomplete off) und die DS-Regel zur Ausrichtung beachten (einzelnes Betragsfeld linksbündig).
- 26.11.2026 PR-Check, Review neuer Heads (2× niedrig, behoben):
  - L31: Nach einer Schwellenänderung (upstream 3573, MIN_DAYS_OPEN 2 → 4) trugen Testvariablen und Kommentare noch die alte Bedeutung („first_gap_waypoint_date“, „== MIN_DAYS_OPEN“). Prüffrage: Stimmen Namen und Kommentare in den Tests noch, wenn eine Konstante ihren Wert ändert?
  - L31: Ein Umbau ersetzte die einzige Nutzung eines Partial-Locals (upstream 5833, `controller_key` in shared/_exchange_rate_tabs); der Local blieb in der locals-Zeile und bei beiden Aufrufern. Prüffrage: Wird jeder deklarierte Local nach dem Umbau noch gelesen?

### Nachtrag 26.11. (Fork 335, Cash-Flow-Warnung, Claude-Review)
- L7: Ein Test für einen Wächter muss genau diesen Wächter treffen. Der Test „Einnahme auf privatem Konto“ wurde schon vom Scope `shared_recurring_transactions` gefiltert, die neue Prüfung `cash_account_ids.include?` war ungetestet (Zeile entfernen → alle Tests grün). Fix: Einnahme auf geteiltem Nicht-Bargeldkonto (Kreditkarte). Gegenprobe: Wächter auskommentieren → Test rot.

### Nachtrag 26.11. (Fork 334, Überweisungsformular, Claude-Review, Gruppe Q)
- L11: Neuer Fehler-Key `transfers.create.amounts_invalid` nur in en+de, Geschwister-Keys in 13 weiteren Locales. Behoben (e4d1bbf) plus Test „jede Locale mit date_invalid hat amounts_invalid“ (fallback: false, rot ohne Übersetzung, 0151869). Dabei wurde nb.yml von CRLF auf LF umgeschrieben (Ganzdatei-Diff); vor dem Commit `git diff --stat` gegen die Basis prüfen: eine neue Zeile = 1 Zeile im Diff.

### Nachtrag 26.11. (upstream 5845, Cash-Flow-Warnung, Codex/CodeRabbit)
- L10: Fällt ein Posten aus der datierten Projektion (z. B. Rechnung hinter das Fenster verschoben), auch die Basislinie prüfen, aus der er herausgerechnet wurde; sonst bleibt er im Tagesverbrauch (Fix 6a7cbab9e).
- L7: Transfer-Test muss den Transfer-Wächter selbst treffen (Transfer vom geteilten Girokonto, Gegenprobe ohne Wächter rot).
### Nachtrag 26.11. (Fork-PR-Job, Fork 333)
- L35: Betragsfelder, die Nachkommastellen aus der Familienwährung ableiten, brauchen eine Mindestgenauigkeit, wenn sie Beträge in Kontowährung vergleichen (Regelbedingung, Transaktionsfilter; bei JPY/KRW wurde 12.50 abgelehnt und 1.500 als 1500 gelesen; Fix 0ae1f7c24).

## 26.11. (Fork 338, /code-review, Split-Händler vorbelegen)
- L13: Testnamen versprachen „folgt der Hauptbuchung“, obwohl der Teil den Händler nur beim Anlegen kopiert. Testnamen beschreiben, was geprüft wird (hier: „als blank an split! übergeben“).
- L10: Eltern-Händler wurde an zwei Stellen (Vorbelegung, Vergleich beim Speichern) getrennt ermittelt. Vorbelegter Wert und Vergleichswert aus einer gemeinsamen Methode holen, sonst laufen sie auseinander.

### Nachtrag 26.11. (Fork 340, Split-Namen „Kategorie - Händler“, /code-review)
- **L10 (Fork 340, behoben in f942695):** Die Regel „Kategorie - Händler“ stand doppelt (Entry#set_default_name und neue Split-Logik). Gemeinsame Methode Entry.generated_name, damit sich Format und display_name nicht auseinanderentwickeln.
- **L2 (Fork 340, behoben in f942695):** Händler-Lookup für den Namen per Merchant.where(id:) war nur durch die vorherige Filterung sicher. Immer über denselben Scope laden wie die Rechteprüfung (available_merchants_for(Current.user)).

### Nachtrag 26.11. (Fork 341, Kategorie-Suche mit Unterkategorien, Claude-Review)
- **L6 (Fork 341, behoben in 1177115):** Zeilen, die eine Suche nur als Kontext einblendet (Eltern über einem Kind-Treffer), dürfen nicht das Tastaturziel sein: ArrowDown/Enter wählten sonst die Elternkategorie. Prüffrage: Welche Tastaturwege (Enter, ArrowDown aus dem Suchfeld, „genau ein sichtbarer Treffer“) setzen voraus, dass jede sichtbare Zeile ein Treffer ist?
- **L2 (Fork 341, behoben in 1177115):** Gleiches Suchverhalten an allen Stellen heißt nicht gleiche Wirkung: In Checkbox-Listen mit Kaskade setzt ein angezeigter Elternhaken auch versteckte Kinder. Dort ganze Gruppen zeigen. Stellen mit eigener Enter-Logik (Schnellkategorisierung) einzeln prüfen.
- **L1 (Fork 341, behoben in 1177115):** Eltern-ID nur verknüpfen, wenn der Zeilenwert wirklich die Objekt-ID ist (DS::Select erlaubt eigene Werte).

### Nachtrag 26.11. (Fork 342, Split-Teile übernehmen alle Felder, /code-review)
- L1: Wird ein Wert aus `extra` kopiert, auch das zugehörige Fehler-Flag prüfen (`exchange_rate_invalid`): ein ungültiger Eltern-Kurs würde die Validierung des Kindes reißen und den ganzen Split zurückrollen. Nur gültige Werte übernehmen.
- L7: Ein Schutztest, der Schlüssel per grep sucht, muss auch Konstanten (`*_KEY`), Schleifen über Listen (`PENDING_PROVIDERS`) und ERB erfassen und veraltete Einträge melden, sonst verspricht er mehr, als er prüft.
- Hash-Splat mit String-Keys neben Symbol-Keys (`**attrs, merchant_id: …`) kann bei späterer Überschneidung still den falschen Wert setzen: `symbolize_keys`.
- **L9 (Fork 341, behoben in 0b56ae5):** Markup-Änderung in einem Partial, das in einen versionierten PageCache-Inhalt gerendert wird (ReportsController REPORT_BODY_CACHE_VERSION), ohne Versionssprung. Prüffrage: Landet ein geändertes Partial (auch über geteilte Partials wie pages/dashboard/_filter_popover) in einem gecachten Body? Dann Version erhöhen.
- **L7 (Fork 341, behoben in 0b56ae5/9bec0a3):** System-Assertion auf ein Badge traf die noch offene Auswahl statt der Zeile; Attribute einmalig lesen statt mit wartendem Matcher. Erst Schließen abwarten, dann prüfen; assert_selector/assert_checked_field statt find(...)[attr]/checked?.
- **L9 (Fork 341 nach Merge von Fork 348, behoben in 8e6a51c77):** Beide PRs ändern Markup im gecachten Berichts-Body und hatten unabhängig dieselbe Versionsnummer (8) gesetzt. Prüffrage: Nach dem Merge eines Vorgänger-PRs, der die Cache-Version schon erhöht hat, die eigene Version noch einmal darüber setzen.
- **L13 (Fork 341 nach Merge von Fork 348, behoben in f3185563b):** Kommentare aus dem gemergten Basis-PR („nur der Wächter-Test liest die IDs“, „erste sichtbare Zeile“) stimmten nach dem Zusammenführen nicht mehr. Prüffrage: Nach einem Merge die Kommentare beider Seiten an den Konfliktstellen gegen das neue Verhalten lesen.
- L7: Ändert sich ein Standardwert (hier: Split-Teile erben die Aktivitätsart), vorher per grep nach Tests suchen, die das alte Verhalten festschreiben (`split!` + Feldname), z. B. data_exporter_test. CI-Rot in Fork 342 kam genau daher.

### Nachtrag 26.11. (Fork 337, Kategoriesuche übersetzte Namen, /code-review max + high)
- **L1 (Fork 337, behoben in 1b248d4):** Wird zusätzlich nach dem angezeigten Namen gesucht, können zwei Datensätze denselben Anzeigenamen haben (Standardkategorie übersetzt + eigene Kategorie mit genau diesem Label). Enter nahm dann den ersten in Listenreihenfolge statt der Kategorie mit genau diesem gespeicherten Namen. Prüffrage: Wenn ein Vergleich von einem eindeutigen Feld (gespeicherter Name) auf ein nicht eindeutiges (Anzeigename) erweitert wird, gewinnt bei Gleichstand weiterhin das eindeutige Feld?
- **L36 (Fork 337, behoben in 1b248d4):** Derselbe Namensvergleich steckte auch in der Schnellauswahl der Buchungsliste (`category/dropdowns/show`, existing_names nur gespeicherte Namen, Filter nach display_name) und bot dort „Erstellen“ unter dem übersetzten Namen an → zweite, gleich aussehende Kategorie. Prüffrage: Alle Auswahlen derselben Art (DS::CategorySelect, Schnellauswahl, DS::Select searchable, list-filter) per grep auf dieselbe Logik prüfen, nicht nur die gemeldete.
- **L7/L11 (Fork 337, behoben in 906f3d6):** Ein Systemtest prüfte `assert_no_button 'Create "…"'` unter deutscher Oberfläche; der Key fehlte in de und fiel auf Englisch zurück. Nach einer Übersetzung wäre der Test immer grün. Prüffrage: Negative Assertions in einer anderen Locale auf data-Target/Selector statt auf übersetzten Text.

### Nachtrag 26.11. (Fork 346, Split-Teile wie neue Buchung abschließen, /code-review high)
- **L2 (Fork 346, behoben in 2f2db13):** `lock_saved_attributes!` sperrt alles aus `saved_changes`, auch Werte, die ein neuer Datensatz von woanders bekommt (Split-Teil: Konto, Datum, Währung, Art, Ersatz-Händler der Hauptbuchung). Prüffrage: Wird ein „Nutzer hat das gewählt“-Schritt auf abgeleitete Datensätze ausgeweitet, welche Werte stammen nicht aus der Eingabe? Diese ausnehmen (`except:`).
- **L3 (Fork 346, behoben in 2f2db13):** Sperren nach dem Commit des Splits geschrieben: Eine Regel dazwischen hätte ihren Wert gesperrt, ein Fehler hätte einen fertigen Split als Fehler gemeldet. Nachbearbeitung, die zum Anlegen gehört, in dieselbe DB-Transaktion/Sperre (Block an split_once!/resplit!); Jobs laufen dank enqueue_after_transaction_commit erst danach.
- **L14 (Fork 346, behoben in 2f2db13):** `lock_attr!` je Attribut = ein UPDATE pro Spalte; bei Massen-Anlage (20 Split-Teile) Hunderte Writes. Sperren in einem `update!` mergen.

### Nachtrag 26.11. (Fork 347, Enter in DS::Select-Suche, /code-review medium)
- **L1 (Fork 347, behoben in 9b5992b):** Ein „exakter Treffer“-Vergleich muss dieselbe Normalisierung nutzen wie der Filter, der die Zeilen einblendet (list-filter#normalize: Akzente, „_“ als Leerzeichen, Groß/Klein). Sonst ist eine sichtbare Zeile nie „exakt“ und Enter nimmt die erste Zeile. Prüffrage: Vergleichen Filter und Auswahl gleich?
- **L6 (Fork 347, behoben in 9b5992b):** Enter-Handler in Suchfeldern IME-fest machen: `event.isComposing` reicht in Safari nicht, dort zusätzlich `keyCode === 229`.
- **L7 (Fork 347, behoben in 9b5992b):** Ein „Formular wurde nicht abgeschickt“-Test mit leerem Pflichtfeld ist immer grün, weil die Browser-Validierung das Absenden schon blockiert. Pflichtfelder vorher füllen bzw. die Reihenfolge der Optionen im DOM festlegen, damit „erste Zeile“ nicht zufällig richtig ist.

### Nachtrag 26.11. (Fork 343, Split-Namensvorschläge, /code-review)
- **L6/L1 (Fork 343, behoben in 2115b34):** hotwire_combobox meldet `hw-combobox:selection` bei jedem Schließen der Liste, nicht nur bei einer Auswahl. Bei vorbelegten Namen (Split-Zeilen, duplizierte Buchung) setzte schon Öffnen und Verlassen die übliche Kategorie. Prüffrage bei Combobox-Events: Feuert das Event auch ohne Nutzeraktion, und gilt ein vorbelegter Wert als „gewählt“?
- **L7 (Fork 343, behoben in 2115b34):** Neuer formdata-Abgleich (sichtbarer Name gewinnt) war ungetestet; Systemtests lasen Werte einmalig (`.value`, `active_element`) statt wartend (`assert_field`, `:focus`-Selektor).
- **L36 (Fork 337, 66410b3):** Dieselbe Namenssuche (angezeigter vs. gespeicherter Name) steckte in sieben Kategorie-Listen (Schnellauswahl, Suchfilter, Kategorisieren, Klassifizierer-Training, Dashboard-/Bericht-Popover). Jede braucht dieselben Suchbegriffe (data-filter-terms), sonst findet dieselbe Eingabe je nach Liste etwas oder nichts.
- **L1 (Fork 337, 66410b3/23c8731/c5993cf):** Akzent-Faltung (NFD + \p{Mark} weg) nur fürs Finden, nie für „existiert schon“ oder Enter-Auswahl: sonst ist „Cafe“ neben „Café“ nicht anlegbar, und in anderen Schriften fallen verschiedene Wörter zusammen (Kana-Dakuten, indische Vokalzeichen). „Existiert“ = NFC + lowercase. Enter tut, was die sichtbare Zeile verspricht (Erstellen sichtbar → anlegen). Prüffrage: Welche Vergleiche entscheiden (anlegen/auswählen) und welche filtern nur, und nutzt jede die passende Normalisierung?

### Nachtrag 26.11. (upstream 3573, Maintainer-Review dgilperez)
- **L1 (upstream 3573, behoben in 4a80597b9):** Eine Abkürzung „Saldo und Ledger stimmen centgenau → Lücke geschlossen“ an einem Tag mit Buchungen ließ eine fremde Buchung gleicher Höhe als die fehlende durchgehen; die echte Lücke verschwand und kam Tage später mit falschem Startdatum zurück. Prüffrage: Kann ein zufällig gleicher Betrag die Bedingung erfüllen, und schließt sich der Fall ohne die Abkürzung beim nächsten Sync ohnehin?

### Nachtrag 26.11. (Kategorie-Suchen vereinheitlichen, Basis Fork 337, /code-review high)
- **L36 (Grundsatz, neu):** Gleichartige Auswahlen bekommen ihre Suchattribute aus EINER Quelle (CategoriesHelper#category_search_data) und vergleichen mit EINER Funktion (utils/search_match.mjs). Ein Wächter-Test (test/integration/category_pickers_search_test.rb) rendert jede Auswahl und scannt die Views auf handgeschriebene Kategorie-Suchnamen. Prüffrage: Kommt ein neues Feld dieser Art dazu, nutzt es Helper + Vergleichsfunktion, und greift der Wächter-Test dafür?
- **L1/L36 (behoben in af4eba0):** Die Schnellauswahl der Buchungsliste legte per Enter nur an, wenn keine Zeile sichtbar war; die Auswahl im Drawer legt an, sobald die Erstellen-Zeile sichtbar ist. Mit der neuen Wort-Suche trat der Unterschied öfter auf (Enter tat nichts). Prüffrage: Wenn eine Suchregel breiter wird, welche Tastaturwege setzen voraus, dass „sichtbare Zeile“ = „genauer Treffer“?
- **L10 (behoben in af4eba0):** „Existiert“-Prüfung und Wiederhol-Prüfung nach Fehlschlag verglichen Namen unterschiedlich (exactName vs. toLocaleLowerCase). Gleichheit von Namen überall über dieselbe Funktion.
- **L1 (behoben in af4eba0):** DS::Select setzte die Kategorie-ID als data-filter-id auch, wenn der Zeilenwert nicht die ID ist. ID nur verknüpfen, wenn value == object.id.
- **L7 (behoben in af4eba0):** Wächter-Test ließ Zeilen ohne ID still weg und der View-Scan war case-sensitiv. Ein Wächter muss jede Zeile prüfen (Ausnahme nur explizit benannt, hier: leere Auswahl) und darf beim Scan nicht an Schreibweisen scheitern.
- **L9 (vorab beachtet):** Geteiltes Popover-Partial landet im gecachten Berichts-Body → REPORT_BODY_CACHE_VERSION 6 → 7.

### Nachtrag 26.11. (Fork 349, Datumsfelder, /code-review medium)
- L6/L1: Ein `min` am Datumsfeld eines Formulars, das auch Betrag/Art speichert, blockiert das Speichern alter Datensätze, sobald deren Datum unter die (wandernde) Grenze fällt. Bei bestehenden Datensätzen die Grenze nie über den gespeicherten Wert legen.
- L30: Wächter-Tests prüfen ganze Anweisungen (mehrzeilige ERB-Aufrufe), überspringen `<%#`-Kommentare und decken alle Attribute derselben Bedeutung ab (z. B. `opening_balance_date`, `paid_on` = Buchungsdatum).

### Nachtrag 26.11. (Fork 350, Buchungssuche mit Händlern, /code-review medium)
- L9: Hängt ein gecachtes Ergebnis von einer weiteren Tabelle ab (Händlername), braucht der Cache-Schlüssel deren Version; `dependent: :nullify` ändert Fremdschlüssel per update_all ohne Zeitstempel.
- L14: Freitext in mehrere Bedingungen aufteilen nur mit Obergrenze (Wörter deduplizieren, kappen) und Unicode-Leerzeichen (`[[:space:]]`).

### Nachtrag 26.11. (Fork 351, Namensvorschläge im Drawer, /code-review medium)
- L2/L6: Ein Baustein aus einem ungespeicherten Formular verhält sich in einem selbst speichernden Formular (Drawer) anders: Reihenfolge der Saves, kein Zurücksetzen bereits gespeicherter Werte, Server-seitige Prüfung „nur füllen, wenn leer“ gegen zwischenzeitliche Regel-Änderungen, doppelte change-Events.

### Nachtrag 26.11. (Fork 353, Händler-/Tag-Suche + Sammelbearbeitung, /code-review medium)
- L2/R1: Ein „unverändert lassen“-Modus darf auch nach An- und Abwählen nichts senden; Löschen aller Werte braucht eine eigene, sichtbare Auswahl („Alle Tags entfernen“), nie einen versteckten Nebeneffekt.
- L30: Wächter, die Code zeilenweise prüfen, müssen umbrochene Methodenketten (Biome) wieder zusammenfügen.
- L36: Wird ein natives Feld durch einen DS-Baustein ersetzt, verwaiste Übersetzungsschlüssel in allen Sprachen entfernen (Dateien mit CRLF zeilenweise bearbeiten).
- Fork 351 (CI rot): Wird ein Feld zur Combobox, verliert das sichtbare Eingabefeld seinen Formularnamen; vor dem Push alle Systemtests suchen, die das Feld per Name (`find_field("entry[name]")`) ansprechen.

### Nachtrag 26.11. (Fork 354, eine Enter-Regel, /code-review medium)
- L2: „Enter fügt nur hinzu“ muss für jede Zeilenart gelten, auch für Zeilen, die per eigenem Formular umschalten (Tag-Menü); der angewendete Zustand braucht ein eigenes Attribut, weil aria-selected von der Tastatur-Hervorhebung überschrieben wird.
- L6: Doppelte Zeilen (Bereich „Zuletzt“) beim Suchen wirklich ausblenden, sonst zählt „einziger Treffer“ falsch.
- L30: Eine gemeinsame Regel ersetzt Sonderfälle nicht still: bisheriges Verhalten (Kategorisieren mit einer einzigen Kategorie, leere Suche) bewusst erhalten oder im PR nennen.

### Nachtrag 26.11. abends (Fork 346, Review gegen alle Lektionen)
- **L10/L21 (Fork 346, behoben in 50bec30):** Eine Liste „was der Split-Teil von der Hauptbuchung erbt“ stand nur im Stand von main, der parallele PR (Fork 342, SplitInheritance) erweitert dieselbe Menge (Abgleich, extra, Aktivitätsart). Wer als Zweiter gemergt wird, hätte diese Werte als Nutzerwahl gesperrt. Prüffrage: Hängt meine Logik an einer Menge, die ein Geschwister-PR der Serie gerade ändert? Dann dieselbe Menge übernehmen, Probe-Merge testen und einen Wächter-Test schreiben, der bei Abweichung rot wird.

### Nachtrag 26.11. (Fork 339, Split-Zeile mit Restbetrag, Review gegen alle Lektionen, behoben in 09f7a7e)
- L6 (bekannte Art, durchgerutscht): Der neue „Mitlaufen“-Handler hing per `addEventListener` am Formular (mit eigenem disconnect), obwohl docs/llm-guides/ui.md `data-action` verlangt. Fix: `input->split-transaction#followRemaining` als Aktion am Zeilen-Container (new/edit, cdb1fef; nicht am Formular, weil ein Geschwister-PR dort schon eine Aktion ergänzt), Partial `_row` bleibt unberührt. Prüffrage geschärft: Steht in einem geänderten Stimulus-Controller irgendein `addEventListener`? Dann zuerst eine `data-action` am Controller-Element prüfen (Events blubbern hoch), auch wenn man die Zeilen-Vorlage nicht anfassen will.
- L36 (bekannte Art, durchgerutscht): Die mitlaufende Zeile las ihren eigenen Anteil per `parseFloat(input.value)`. Fix: Die Zeile merkt sich den zuletzt geschriebenen Betrag in `data-follows-remaining` und rechnet damit; weicht der Text davon ab, folgt sie nicht mehr (Test mit Gegenprobe rot). Prüffrage geschärft: Liest neues JS einen Betrag aus einem Feld, das es selbst beschrieben hat? Dann den geschriebenen Wert merken statt den Text neu zu parsen; Text des Nutzers nur über den Parser des Bausteins.

### Nachtrag 26.11. abends (upstream 4757, Maintainer-Review dgilperez + /code-review high, behoben in e97f7c302)
- L2/L13: Nach jedem main-Merge prüfen, ob main denselben Weg inzwischen selbst absichert (hier upstream 4966: Split mit Transfer-Teil wird verweigert). Eine eigene, vorgeschaltete Prüfung ändert sonst die Antwort von main (Rechte-Meldung/403 statt eigener Meldung/422).
- L2/L30: Einen Weg nicht abschalten, nur weil ein Nachbarweg (Transfer::Matcher) ihn ablehnt; die Richtung der Maintainer (Split-Teile als Transfer-Beine, 4955) zählt. Bei uneinheitlichem main beide Stellen im PR nennen.
- L10: Wer den Saldo-Rechner ändert, ändert auch die Prognose (Account#scheduled_entry_flows) über dieselbe Methode; sonst stimmen Prognose und Saldo nach dem Buchungstag nicht überein.
- L2: Eine neue Rechte-Prüfung beim Löschen gilt für Web, Sammel-Löschen, API und Assistent gleich; die zwei letzten wurden vergessen.
- L1: Gesplittete Buchungen (hier eine Transfer-Gebühr) tragen ihre Zuordnung nicht an die Teile weiter; Filter auf transfer_id/IDs müssen Split-Teile mitnehmen.
- L8: Nachsync nach Löschen nicht ab dem Datum des gelöschten Eintrags, wenn andere betroffene Einträge (Gebühren, Gegenbein) früher datiert sein können; ganz syncen oder frühestes Datum nehmen.
- L7: Instanz-Flags aus after_save auch in after_rollback zurücksetzen.

### Nachtrag 26.11. (Fork 347, Review gegen alle Lektionen)
- **L1 (Fork 347, behoben in 8b1a2efc1):** Die Lektion aus Fork 337 („Akzent-Faltung nie für Enter-Auswahl“) griff auf den eigenen Nachtrag von 9b5992b: Der exakte Vergleich war gefaltet, „cafe“ nahm „Café“ statt „Cafe“. Jetzt Stufen wie die gemeinsame Enter-Regel (Fork 354): exakt (NFC + lowercase) → gefaltet → erster Treffer. (Stufe 2 am 27.11. auf nur lateinische Akzente eingeschränkt, siehe Nachtrag 27.11. Fork 347.) Prüffrage: Widerspricht ein neuer Nachtrag einer älteren Lektion? Vor dem Eintragen die Nachträge zum selben Thema lesen.
- **L7 (Fork 347, behoben in 8b1a2efc1):** Systemtests lasen den gewählten Wert einmalig (`find(...).value`). Wartend prüfen (`assert_selector "input[...][value=...]"`). Leeren Wert nicht per `[value='']` suchen: Ein verstecktes Feld ohne Wert hat oft gar kein value-Attribut.
- 26.11. (Fork 338, Review max mit allen Lektionen nach der Anpassung an Fork 340):
  - L7 (bekannte Art, durchgerutscht): Nach dem Entfernen der Blank-Regel prüfte der Ersatztest nur den gespeicherten Händler; der war dank Eltern-Fallback in split! mit und ohne Fix gleich. Prüffrage geschärft: Verdeckt ein Fallback weiter unten (hier split!) den Unterschied, den der Test zeigen soll? Dann die Übergabe an die Methode prüfen (Mocha-Erwartung) und den Rot-Lauf mit wieder eingebautem Fehler machen.
  - L13: Kommentar „wie die anderen Felder eines neuen Teils“ stimmte nicht (Kategorie/Tags werden nicht vorbelegt, bestehende Zeilen zeigen ihren eigenen Händler).

### Nachtrag 26.11. abends (Fork 337, Review mit allen Lektionen)
- **L9 (Fork 337, behoben in 2a0b528, bekannte Art durchgerutscht):** data-filter-terms im geteilten Partial pages/dashboard/_filter_popover_option und in reports/_trends_insights landen im gecachten Berichts-Body; REPORT_BODY_CACHE_VERSION fehlte (6 → 7). Prüffrage geschärft: Bei jedem geänderten Partial per grep prüfen, ob es (auch indirekt) aus einem gecachten Body gerendert wird. Bauen zwei Branches aufeinander auf, braucht jeder eigene Markup-Stand eine eigene Versionsnummer (nicht beide 6 → 7).

### Nachtrag 26.11. spät (Fork 340, Review gegen alle Lektionen, behoben in f9a013a4f)
- **L2 (Fork 340):** Ein geteilter Übersetzungsschlüssel (`splits.new.no_merchant`) wurde im Split-Dialog auf „(keine)“ umgestellt, die Regel-Split-Zeile nutzte denselben Schlüssel, erbt aber weiter den Händler der Hauptbuchung und zeigte damit ein falsches Label. Fix: eigener Schlüssel `splits.new.parent_merchant` für die Regel-Zeile. Prüffrage: Ändert der PR den Text eines Schlüssels? Dann `grep` nach allen Verwendern und prüfen, ob dort das Verhalten auch geändert ist.
- **L21 (Fork 340):** Eine Verhaltensänderung (leerer Händler bleibt leer) braucht den Geschwister-PR (Fork 338, Vorbelegung), sonst verliert ein unveränderter Split den Händler. Prüffrage: Ist der PR allein gemergt ein Rückschritt? Dann Merge-Reihenfolge im PR-Text nennen.
- **L7:** Neue Fälle (Händler leeren beim Bearbeiten, Web und API) und Model-Test für die Mandanten-Eingrenzung der Namensbildung ergänzt; Tests decken sonst nur „Anlegen“ ab.

### Nachtrag 26.11. (Fork 337, Enter wählt Akzent-Variante, Owner-Entscheidung, /code-review high)
- **L1 (Fork 337, 0ac1616c5/7562176ea, ersetzt den Enter-Teil des Nachtrags 66410b3/23c8731/c5993cf):** Der Owner hat entschieden: Enter wählt eine vorhandene Kategorie, die sich nur durch Akzente auf **lateinischen Buchstaben** unterscheidet („epicerie fine“ → „Épicerie fine“); die Erstellen-Zeile bleibt sichtbar, die Variante wird nur per Klick angelegt. Stufen: exakt (NFC + lowercase, gespeicherter Name zuerst) → lateinisch gefaltet (`sameNameIgnoringLatinAccents` in utils/normalize_search_text.js: NFD, `(\p{Script=Latin})\p{Mark}+` → Basis, NFC, lowercase) → sonst anlegen, wenn Erstellen sichtbar, sonst erste sichtbare Zeile. „Lateinisch“ nicht als Block U+0300–U+036F definieren: der faltet auch kyrillisches „й“ und griechische Tonos (und Biome meldet noMisleadingCharacterClass). „Existiert“ (Erstellen ausblenden) bleibt NFC + lowercase ohne Faltung. Prüffrage: Passen mehrere Zeilen nach der Faltung („Résumé“, „Resumé“)? Dann gibt es keinen eindeutigen Treffer, Enter darf nicht die erste nehmen.

### Nachtrag 26.11. abends (Fork 343, Review max mit allen Lektionen)
- **L7/L34 (Fork 343, behoben in 8245dd4):** Der Schutztest lief per `visit` (ganze Seite, Combobox-Controller verbindet zuerst) und war grün, während der echte Weg (Dialog per Turbo-Frame ins Modal geladen) kaputt war: dort verbindet der äußere Controller vor hw-combobox, das sichtbare Feld ist noch leer. Prüffrage: Testet der Systemtest den Weg, den Nutzer nehmen (Link → turbo-frame#modal)? Startwerte aus serverseitig gerendertem Markup lesen, nicht aus Feldern, die ein anderer Controller erst füllt.
- **Probe-Merge Geschwister-PRs (Fork 343 vs. 340):** Beide setzen `action:` im selben `data:`-Hash; Git merged ohne Konflikt, Ruby behält nur den letzten Schlüssel. Controller-Test prüft jetzt die Verdrahtung (`data-action~=`). Prüffrage: Fügen zwei PRs denselben Hash-Schlüssel hinzu?

### Nachtrag 26.11. abends (Fork 356, Kontostand aus Umsätzen, /code-review medium, vor dem PR behoben in d89139b)
- **L1:** Ein Startwert, der zu einem Stichtag eingefroren wird, verliert später importierte Buchungen mit Datum davor (Banken buchen verspätet). Statt nur „ab Stichtag rechnen“ die Summe der Buchungen vor dem Stichtag mitspeichern und jede spätere Änderung daran ab dem Stichtag einrechnen. Prüffrage: Was passiert mit Daten, die nach dem Stichtag mit einem Datum davor ankommen, geändert oder gelöscht werden?
- **L1:** Startwert-Fallback 0, wenn keine Tageszeile vor dem Stichtag existiert (Konto heute verknüpft). Nächste Quelle nutzen (Startsaldo der Stichtag-Zeile, dann gecachter Kontostand), nie still 0.
- **L2:** Ein „Provider-Saldo ignorieren“ nur in `set_current_balance` übersieht die 14 Provider, die `accounts.balance` direkt schreiben. Alle Schreibwege per grep zählen (set_current_balance, update!(balance:), ProviderImportAdapter#update_balance) und zentral abfangen.
- **L4:** Startwert im Attribut-Setter des Formulars gelesen, während ein Sync die Tageszeilen umschreibt. Werte, die aus Sync-Ergebnissen abgeleitet werden, unter derselben Sperre wie der Sync lesen (hier: erster Forward-Lauf im Materializer nach account.lock!).
- **L5/L1:** Inkrementelles Löschen alter Zeilen orientiert sich an der ältesten Buchung; verschwindet sie, gehen eingefrorene Tageszeilen verloren. Untergrenze für eingefrorene Historie = älteste vorhandene Zeile.

### Nachtrag 26.11. abends (Fork 348, Review mit allen Lektionen, /code-review max + Fix-Review high)
- **L1/L10 (behoben in c4657bc):** Der „existiert“-Vergleich nutzte toLocaleLowerCase: in einem türkischen Browser wird „Income“ zu „ıncome“, „income“ galt nicht als vorhanden → Duplikat. Namensgleichheit immer ortsunabhängig (toLowerCase), passend zu Suche und Server. Test simuliert die türkische Locale (sonst ist er in Node immer grün, L7).
- **L6 (behoben in c4657bc):** Enter/Escape während einer IME-Eingabe (Japanisch, Chinesisch) legten halbfertige Namen an bzw. schlossen das Menü. Jede Enter-/Escape-Logik in Auswahlen prüft `isComposing || keyCode 229` (gemeinsam: utils/search_match isComposing). Händler-/Tag-Auswahl haben die Lücke noch (Folgepunkt).
- **L6 (behoben in c4657bc):** Zeilen in einer ausgeblendeten Sektion (Recent) blieben `display:""` und für die Pfeiltasten erreichbar. Wer einen Container versteckt, versteckt auch dessen Tastaturziele.
- **L10/L36 (behoben in c4657bc und Folge-Commit):** „Eine Enter-Regel“ war nur halb geteilt (Schnellauswahl ohne Rückfall auf den ersten Treffer). Regel als eine Funktion (enterMatch) im gemeinsamen Modul, beide Controller rufen sie auf.
- **L1/L10 (zurückgenommen):** Leerzeichen-Faltung nur im Client hätte Client und Server uneins gemacht (Server vergleicht exakt). Erst serverseitig normalisieren (Folgepunkt `normalizes :name`), dann im Client.
- **L7 (behoben):** Tests, die nie rot werden konnten: `.every()` auf leerer Liste, `assert_no_button` mit Doppel-Leerzeichen (Browser fasst zusammen). Leere Mengen ausschließen, auf Targets/Attribute prüfen statt auf sichtbaren Text.
- **L9:** Zwei PRs erhöhten dieselbe PageCache-Version auf denselben Wert (337 und 348 → 7). Bei gestapelten PRs nach dem Merge der Basis neu zählen (348 → 8).

### Nachtrag 26.11. (Fork 357, Sync-Fehler-Benachrichtigung, /code-review medium)
- **L1 (Fork 357, behoben in e8541fef9):** Ein Insight, dessen Metadaten einen „letzten Erfolg“ als Episoden-Anker tragen, pusht täglich neu, wenn Syncs trotz Problem durchgehen (EB-Ablauf, requires_update bei weiterlaufendem Sync). Prüffrage: Welche Werte in den material verglichenen Metadaten ändern sich, solange das Problem besteht? Anker = Tag der ersten Meldung, vom vorhandenen Datensatz übernommen.
- **L2 (Fork 357, behoben in e8541fef9):** Push-Kanäle öffnen unterschiedlich: Web-Push über einen Pfad, die iOS-App über die API, die nur den geteilten Feed ausliefert. Prüffrage: Kann jeder Kanal das, worauf er hinweist, für diesen Empfänger auch öffnen?
- **L1 (Fork 357, behoben in e8541fef9):** Ein früher `return` („Fehler noch nicht meldewürdig“) übersprang einen anderen Fall (Ablaufwarnung), der dann auslief und beim nächsten Erfolg erneut pushte. Prüffrage: Beendet eine Bedingung die Prüfung, obwohl nachfolgende Fälle unabhängig davon gelten?
- **L8 (Fork 357, behoben in e8541fef9):** Ereignis-Refresh, der eine laufende Vollrunde (Advisory Lock) findet, ging verloren; einmaliger Retry nach 2 min reicht nicht. Mit Backoff mehrfach wiederholen. Fehler beim Enqueue per DebugLogEntry.capture.
- **L14 (Fork 357, behoben in e8541fef9):** `accounts.id::text = …` verhindert den Primärschlüssel-Index; Wert per Regex-geschütztem CASE nach uuid casten.

### Nachtrag 26.11. (Fork 344/345, Dezimalfelder und Wächter, /code-review max + high)
- **L6/L2 (Fork 344, behoben in bde7687da):** Ein Formular-Hook, der beim Absenden einen Wert umschreibt (`formData.set`), fasst Felder mit gleichem Array-Namen (`rate_changes[][rate]`) zu einem Eintrag zusammen; Rack paart die Zeilen nach Reihenfolge, das Darlehen war mit zwei Zinsänderungen nicht mehr speicherbar. Controller-Tests senden Params direkt und merken das nie. Prüffrage: Steht ein umgeschriebenes Feld in einer Wiederholzeile mit `[]`-Namen? Dann nur den eigenen Eintrag an seiner Stelle ersetzen und per Systemtest (`new FormData(form)`) die Reihenfolge prüfen.
- **L33/L1 (Fork 344, behoben in bde7687da):** Ungerundete Felder dürfen Eingaben nicht über eine JS-Zahl schicken: `trades.qty` hat 18 Nachkommastellen, eine JS-Zahl hält ~16 Stellen; jede andere Änderung im Drawer kürzte die Stückzahl. Prüffrage: Hat die Spalte mehr Stellen, als `Number` hält (scale > 15 oder große Werte)? Dann einfache Zahlen als Text weiterreichen.
- **L36/L35 (Fork 344, behoben in bde7687da):** Wer die Anzeige eines Bausteins ändert (gespeicherte Beträge mit Währungs-Komma „12,345“), muss alle JS-Leser dieser Felder prüfen: `cost_basis_form` las mit `parseLocaleFloat` und machte daraus 12345. Leser nehmen `submittedAmount`.
- **L1 (Fork 344, behoben in bde7687da):** Anzeige mit den Stellen des `step` rundet gespeicherte Werte mit mehr Stellen (Versicherungsrate scale 4, Zinsänderung als Text „7.2525“) beim unveränderten Speichern. Mindestgenauigkeit = Stellen des gespeicherten Werts, auch wenn er als String kommt.
- **L30/L7 (Fork 345, behoben in a6983b0b9):** Wächter-Test prüfte zeilenweise, übersah mehrzeilige Aufrufe und `"type" => "number"`, und `#{}` in einer Regex-Zeichenklasse ist Interpolation. Wächter scannen ganze Dateien und testen ihre eigenen Muster.
- Verworfen nach Prüfung: `paste_hint: false` für Dezimalfelder. Ein eingefügtes „4.125“ unter Deutsch als 4125 ist dieselbe Regel wie in jedem Euro-Betragsfeld, und ohne Hinweis würden gruppierte Pastes („1,234“ Stück, „1.234,5“) falsch oder ungültig.
- 27.11.2026 PR-Check, Review upstream 5845 (niedrig, behoben):
  - L31: Ein Testkommentar nannte einen nachgerechneten Tiefpunkt (1.083), der Generator vergleicht aber erst nach den Flüssen des Tages (1.167). Prüffrage: Zahlen in Kommentaren gegen die Reihenfolge im Code nachrechnen.

### Nachtrag 27.11. (upstream 5845, nächtlicher PR-Check)
- L10: Was aus einer Basislinie (Median) herausgerechnet wird, muss auch in ihr stecken. Eine überfällige, in den Horizont verschobene Rechnung gehört zum Vormonat und darf nicht zusätzlich vom Median abgezogen werden (Fix: nur Termine mit ursprünglichem due_on im Fenster). Test mit Median > Summe der Rechnungen wählen, sonst verdeckt die Klemmung auf 0 den Fehler.

### Nachtrag 27.11. (Fork 349–354, einheitliche Eingabe- und Suchfelder, /code-review high je PR + Fix-Reviews)
- **L1 (Fork 349):** Grenzen (min/max) eines Datumsfelds, die ein gespeicherter Wert schon verletzt (zu alt, Zukunftsdatum aus Import), blockieren das ganze Formular, auch wenn nur der Betrag geändert wird. Gespeicherte Werte weiten die Grenzen; nur der Wert aus der Datenbank zählt, nie ein nach Fehler erneut gezeigter Eingabewert (`attribute_in_database`, `*_in_database`). Validierung nur bei Änderung (`if: :will_save_change_to_date?`).
- **L7 (Fork 349, CI rot):** Ein fremder Test nutzte genau die alte Regel als Fehlerauslöser (Datum vor der Grenze → Umbenennen scheitert). Prüffrage: Welche Tests bauen auf der Regel auf, die ich lockere? `grep update_column(:date` und ähnliche Tricks.
- **L1 (Fork 349):** Ein Standardwert „heute“ für leere Felder darf nur für neue Datensätze gelten; ein gespeicherter Datensatz, der nach Fehler ohne Datum neu gezeigt wird, sonst still auf heute gespeichert.
- **L9 (Fork 350):** Cache-Schlüssel aus `count` + `max(updated_at)` übersehen `update_all`-Wege (Händler verschieben, Tags lösen). Schlüssel aus einem Hash der Paare (`sum(hashtext(id || ':' || merchant_id))`) bilden.
- **L1 (Fork 351):** Ein Vorschlag (Kategorie aus dem Namen) ist keine Nutzerentscheidung: er darf weder Attribute sperren noch Nutzungsstatistik/CTA auslösen, und er läuft unter Zeilensperre gegen gleichzeitige Regeln.
- **L10 (Fork 352):** Sortieren nach Anzeigename faltet nur lateinische Akzente (É → E); in anderen Schriften ist das Zeichen mit Marke ein eigener Buchstabe (Й nach И). Gleiche Regel in Ruby und JS (`display_sort_key` / `displaySortKey`), Id als Gleichstand-Brecher. `I18n.transliterate` macht Kyrillisch zu „?“.
- **L36 (Fork 352):** Wer die Beschriftung einer Liste umstellt (display_name), muss auch deren Reihenfolge umstellen (Überweisung sortierte noch nach gespeichertem englischem Namen). Teure Optionslisten einmal pro Seite bauen, nicht pro Zeile.
- **L10 (Fork 353):** `toLowerCase` statt `toLocaleLowerCase` für Namensvergleiche (türkisches I); bestätigt die Lektion aus Fork 348.
- **L6 (Fork 353):** `aria-label` auf einem Knopf überdeckt dessen sichtbaren Wert für Screenreader; Beschriftung per `aria-labelledby` (sr-only Label + Knopf) anhängen. Ungenutzte neue Optionen wieder entfernen.
- **L6 (Fork 354):** Enter-Regel in Stufen: gespeicherter Name, exakt gezeigter Name, gleich nach Faltung lateinischer Akzente, erster sichtbarer Treffer. Nie die Leer-Zeile („Ohne Kategorie“) als Rückfall, sonst leert ein Teilwort das Feld und das Auto-Submit speichert es. Kontextzeilen überspringen, IME-Prüfung in jedem Enter-Handler (Wächter-Test).
- **L1 (Fork 354):** Wo ein Enter viele Datensätze ändert (Kategorisieren einer ganzen Gruppe, evtl. mit Regel), gilt der Rückfall „erster Treffer“ nur, wenn genau ein Treffer übrig ist.
- **L6 (Fork 354):** Ein Server-`autofocus` in der Turbo-Stream-Antwort holt den Fokus aus dem Suchfeld; ein per Enter gewählter Eintrag schickt `from_search`, damit man weitertippen kann. Ein „schon angewendet“-Merker wird bei fehlgeschlagener Anfrage zurückgesetzt. `aria-activedescendant` nur mit vorhandener Id setzen.
- **CodeRabbit:** Bei Fork-PRs, deren Basis nicht der Standard-Branch ist, oder mit vielen Upstream-Drift-Dateien bringt CodeRabbit wenig (übersprungen, Rate-Limit oder Befunde nur zu fremden Dateien). Eigene Reviews gegen `upstream/main` als Basis laufen lassen.
- **L1 (Fork 352, CodeRabbit, behoben in bf5b2381b):** Eine Kollisionsauflösung per Zusatz („Einkommen (Income)“) kann selbst wieder kollidieren (eigene Kategorie mit genau diesem Namen). Prüffrage: Ist das Ergebnis der Auflösung eindeutig? Nach dem Zusatz erneut prüfen, dann stabil nach Id nummerieren.

### Nachtrag 27.11. (Fork 356, Claude-Review, behoben in Folge-Commit zu d89139b)
- **L2:** Wird ein Provider-Wert per Schalter eingefroren (hier: current_anchor), muss das Zurückschalten den Provider neu abrufen, nicht nur neu rechnen. Ein reiner Konto-Sync rechnete rückwärts vom wochenalten Anker und löschte die Tageszeilen danach. Prüffrage: Welcher Zustand ist während des Schalters stehen geblieben, und frischt der Sync nach dem Zurückschalten ihn auf? Tests dürfen den Provider-Abruf nicht selbst simulieren, den der Controller gar nicht startet.
- **L11 (Fork 357, behoben in e54a78e30):** Neuer Insight-Typ nur in en/de/es übersetzt; fr, nb und zh-CN führen alle anderen Insight-Typen. Prüffrage: Welche Locales enthalten den Nachbar-Key (z. B. fixed_commitments_ratio)? Dort mit ergänzen, nicht nur en + de.

### Nachtrag 27.11. (Fork 349, Claude-Review Gruppe U, PR-Text korrigiert)
- **L13:** Ein Folge-Commit (hier: Datumsprüfung in `Entry` nur noch bei geändertem Datum, `paid_on` zurück auf `date_field`) machte zwei Sätze der PR-Beschreibung falsch („Server validation is unchanged“, Guard-Liste mit `paid_on`). Prüffrage: Nach jedem Review-Fix-Commit die Abschnitte „Change“, „Effects“ und „Validation“ der Beschreibung gegen den neuen Diff lesen, besonders Aussagen „unverändert“/„keine Wirkung“.
- **L11 (Fork 357, Fork-PR-Job 27.11., behoben in e54a78e30):** Neuer Insight-Typ nur in en/de/es übersetzt, obwohl fr, nb und zh-CN alle anderen Insight-Typen führen; Titel und Text werden in der Familien-Locale gespeichert und fielen still auf Englisch zurück. Prüffrage: In welchen Locale-Dateien des Bereichs steht der Nachbar-Key (`grep -l <nachbar_typ> config/locales/views/<bereich>/`)? Dort gehört der neue Key auch hin, ein Hinweis im PR-Text ersetzt das nicht.
- **L9/L7 (Fork 354, Merge mit Fork 348):** Git hat bei einem „sauberen“ Auto-Merge dieselbe neue Zeile von beiden Seiten übernommen (`const searching = …` doppelt). Die Datei war ungültiges JS, Biome meldete nichts, nur Systemtests fielen um. Nach jedem Merge in JS-Dateien `node --input-type=module --check < datei` laufen lassen.
- **L10/pr-serien-gleiche-logik (Fork 348 ↔ 354):** Zwei PRs bauten je eine eigene Enter-Regel unter demselben Namen `enterMatch` mit anderem Rückgabewert (undefined vs. erster Treffer). Zusammengeführt: `enterMatch` = nur benannte Zeile, `enterFallback` = erste sichtbare, `enterTarget` = beides. Prüffrage vor einer Serie: Gibt es die Funktion schon im Geschwister-PR, und bedeutet sie dasselbe?
- **L6 (Fork 354, Fix-Review):** Anlegen-Zeile und Enter müssen dieselbe Frage beantworten. Zählt die Anlegen-Logik die Leer-Zeile nicht als vorhandenen Namen, darf Enter sie auch nicht als Treffer nehmen (`enterMatch(..., { blank: !createShown })`).
- **L14 (Fork 351, CI rot, behoben in 203edfb0c):** Ein Systemtest wartete nach dem Speichern auf die Flash-Meldung. Die Combobox lädt ihre Vorschläge per eigener Anfrage; landet die zwischen Speichern und Weiterleitung, ist die Flash verbraucht, obwohl gespeichert wurde (lokal mit CI-Seed und Shard-Dateien 1 von 3 nachgestellt). Prüffrage: Hat die Seite eigene Hintergrund-Anfragen (async Combobox, Polling)? Dann auf das Ergebnis warten (Dialog zu, Zeile sichtbar), nicht auf die Flash.
- **L9 (Fork 354, CodeRabbit, behoben in d718d6759):** Turbo-Streams ersetzen Zeilen einer gefilterten Liste ohne deren Filterzustand. Die neue Zeile war trotz anderer Suche sichtbar, Enter konnte sie wählen. Prüffrage: Kann eine Antwort Zeilen einer clientseitig gefilterten Liste neu zeichnen? Dann neue Zeilen nachfiltern (MutationObserver), aber nur die Sichtbarkeit: `clearHighlights` setzte auch das `aria-selected` der Tag-Zeilen zurück.
- **L6 (Fork 354, CodeRabbit + Fix-Review, behoben in d718d6759):** Ein „Toggle“-Endpunkt ist bei Wiederholung nicht idempotent: Ging die Antwort verloren, nahm der zweite Enter den Tag wieder weg. Suchtreffer senden jetzt „nur hinzufügen“ (`add_tag!`), und ein schon vorhandener Tag sperrt nichts (kein `lock_attr!`, kein Regel-Lauf). Prüffrage: Was passiert, wenn dieselbe Anfrage zweimal ankommt?
- **L5 (Fork 354, Fix-Review, vorbestehend, behoben in d718d6759):** `if (event.target.dataset.value)` ist für die Leer-Option (`data-value=""`) falsch, Enter auf „Ohne Kategorie“ tat nichts. Prüffrage: Kann der geprüfte Wert legitim leer sein? Dann auf die Rolle oder `"value" in dataset` prüfen, nicht auf Wahrheit.
- **L3 (Fork 352, Fix-Review, behoben in 2218b100c):** Die Umstellung auf `Category.option_labels` hatte die Überweisungsseite übersehen (dort noch `:display_name`); der Löschdialog beschriftete auch die zu löschende Kategorie mit. Prüffrage: `grep -rn ":display_name" app/views` nach jeder Umstellung auf eine gemeinsame Beschriftung; Kollisionen nur unter den angebotenen Einträgen prüfen.
- **L4 (Fork 351, CodeRabbit, behoben in 76f0d44e4):** Ein neues `Entry.transaction do … @entry.update(...) end` um ein bestehendes `update` schluckt dessen Rollback (verschachtelte Transaktion ohne Savepoint): Ein abgelehntes Update committete trotzdem die schon geschriebenen `tag_ids`. Prüffrage: Wird ein `update`/`save` neu in eine äußere Transaktion gelegt? Dann `|| raise(ActiveRecord::Rollback)` und Test „abgelehntes Update ändert nichts“.
- **L9 (Fork 351, CodeRabbit, behoben in 76f0d44e4):** Ein gemeinsamer „pending“-Zustand für asynchrone Speicherungen lässt eine verspätete frühere Antwort den Zustand des späteren Picks verwenden oder löschen. Prüffrage: Kann eine Antwort zu einem älteren Request gehören? Dann den Zustand an den Request selbst binden (hier: die erste `turbo:submit-start`-Submission nach dem Pick, verglichen per Identität in `turbo:submit-end`, 5d6fdd1a8). Ein Vergleich über Inhalte (gesendeter Name) reicht nicht: A, B, A hat zweimal denselben Namen.

### Nachtrag 27.11. (Fork 351, CodeRabbit-Nachfrage + /code-review high, behoben in 2f691f040)
- **L9:** Turbo bricht eine noch laufende Formular-Übermittlung ab, sobald im selben Frame (oder auf Seitenebene) ein anderes Formular abschickt. `turbo:submit-end` kommt dann ohne Ergebnis (`success === undefined`). Wer auf das Ende einer Speicherung wartet, muss „abgebrochen“ von „fehlgeschlagen“ trennen. Prüffrage: Kann ein anderes Feld im selben Frame speichern, während diese Speicherung läuft?
- **L14:** Für Reihenfolge-Tests die Antwort auf dem Server zurückhalten, nicht die Anfrage im Browser (`turbo:before-fetch-request` pausieren). Eine pausierte Anfrage verschiebt `turbo:submit-start` und erzeugt eine Reihenfolge, die echte Netzwerk-Latenz nie erzeugt. Prüffrage: Schlägt der neue Test auf dem alten Code fehl? Erst dann prüft er die behauptete Reihenfolge.
- **L1:** Ein Vorschlag, der ein leeres Feld füllt, nimmt Sofort-Regeln mit der Bedingung „Kategorie ist leer“ die Grundlage. Ein Vorschlag lässt einer passenden Sofort-Regel mit Kategorie-Aktion den Vortritt (nur `set_transaction_category` mit Wert, KI- und Bayes-Regeln lassen oft leer). Die Prüfung läuft vor der Zeilensperre, weil Regelbedingungen langsam sein können.
- **L5:** Ein „schon gewählt“-Merker (`lastPickedName`) wird bei fehlgeschlagener Speicherung zurückgesetzt, sonst lässt sich derselbe Wert nicht erneut wählen. Bestätigt die Lektion aus Fork 354.

### Nachtrag 27.11. (Fork 347, Abgleich mit Fork 337/354, Hauptregel Enter-Auswahl)
- **L1 (Grundsatz, ersetzt „Akzent-Faltung nie für Enter-Auswahl“ aus dem Nachtrag 66410b3/23c8731/c5993cf):** Enter in einer Suchliste wählt in Stufen: (1) exakt (NFC + toLowerCase, nicht toLocaleLowerCase, sonst hängt die Regel an der Browser-Sprache), (2) genau EIN Name, der nach Faltung nur lateinischer Akzente gleich ist (NFD, `(\p{Script=Latin})\p{Mark}+` → Basis, NFC, lowercase); mehrere solche Namen = kein Treffer, (3) erster echter Treffer (keine Kontextzeile, keine Leer-Zeile). Volle Faltung aller Schriften (\p{Mark} weg) nur fürs Finden. „Existiert schon“ (Erstellen ausblenden) bleibt NFC + lowercase ohne Faltung.
- **L1/L6 (Fork 347, behoben in 8b913d0c1):** Stufe 2 faltete alle Schriften und nahm bei mehreren gleichen Kandidaten den ersten. Prüffrage: Hat jede Auswahl derselben Art dieselbe Stufenregel (DS::Select, DS::CategorySelect, gemeinsame Regel)?
- **L6 (Fork 347, behoben in 912dfe4ae, aus Lektion Fork 354):** Der Rückfall „erster Treffer“ nahm die Leer-Zeile („Uncategorized“), wenn nur sie passte; in der automatisch speichernden Kategorie-Auswahl im Überweisungs-Drawer leerte ein Teilwort die Kategorie sofort. Rückfall nie auf die Leer-Zeile, nur ein exakter Name darf sie wählen.
- **Abstimmung:** Antworten zwischen Threads an die richtige Thread-Id schicken. Die Antwort zur Latein-Regel ging an einen Nachbar-Thread und kam erst am nächsten Morgen an.

### Nachtrag 28.11. (Fork 350, CodeRabbit, Such-Summen-Cache)
- **L9 (Fork 350, behoben in 5756bdd):** Die Cache-Version für Händler-Umbenennungen nutzte nur max(updated_at). updated_at wird vor dem Commit gesetzt; committet eine ältere Umbenennung nach einer neueren, bleibt das Maximum gleich und die Summen bleiben veraltet. Jetzt Hash über (Buchung, Händler, Händlername). Prüffrage: Hängt eine Cache-Version an max(updated_at)? Dann den Inhalt hashen, der das Ergebnis bestimmt, oder begründen, warum die Commit-Reihenfolge egal ist.

### Nachtrag 28.11. (Fork 351 und 356, Fork-PR-Job Gruppe W)
- **L2 (Fork 351, behoben in 41f7a3c0a):** Der Vorschlag trat zurück, sobald die Bedingungen einer Sofort-Regel passten. Die Regel kann eine gesperrte Kategorie aber gar nicht setzen (Sofort-Regeln beachten Sperren, `enrichable`). Ergebnis: Die Transaktion blieb ohne Kategorie. Prüffrage: Wer einem anderen Schreiber den Vortritt lässt, prüft, ob dieser Schreiber das Feld überhaupt setzen darf (Sperren, Rechte, Aktion ausführbar).
- **L8 (Fork 356, behoben in eb51285b3):** Die Rückkehr zum Provider-Saldo übergab den Neuaufbau allen verknüpften Items, auch solchen, die nicht synchronisieren können (FinanceKit: `syncable` = none, kein Syncer, Sync scheitert mit NameError). Das Konto wurde dann nie synchronisiert. Prüffrage: Wird Arbeit an andere Syncables delegiert, dann nur an die Menge, die auch der Familien-Sync nutzt (`syncable`-Scope), mit Rückfall auf den direkten Weg, wenn keine übrig bleibt.

- **28.11.2026, L2/L8 (upstream PR 3510, Review dgilperez 27.11., behoben in 0c19402b4):** (a) Neue Werte, die nur beim Verknüpfen und in einem Sync-Pfad gesetzt werden, erreichen bestehende Datensätze nicht, wenn dieser Sync-Pfad in der Praxis nie läuft (GET /sessions liefert Konto-UIDs als Strings, import_account wird übersprungen). Prüffrage: „Welche schon verknüpften Datensätze bekommen den neuen Wert, und über welchen Pfad läuft der Sync wirklich?“ Test mit der Antwortform, die der Anbieter tatsächlich schickt. (b) Kommt mit einem main-Merge eine neue Sprache, gilt jede Schlüssel-Paritätsprüfung auch für sie: nach jedem main-Merge die i18n-Tests laufen lassen (hier pt-BR aus upstream 5865).

### Nachtrag 28.11. (Fork 338, vorbelegter Split-Händler und Sperren, Owner-Entscheidung, behoben in f866c83)
- **L1/L2 (Fork 338):** Eine Vorbelegung ist keine Nutzerwahl, darf aber eine Sperre, die vorher galt, nicht verlieren. Prüffrage: Übernimmt ein abgeleiteter Datensatz (Split-Teil) für einen unverändert übernommenen Wert die Sperrlage der Quelle (gesperrt nur, wenn die Quelle gesperrt war), auf allen Wegen (Dialog, API, Regel, Resplit)?

### Nachtrag 28.11. (Fork 359, Rechenleiste per Taschenrechner-Button, Review gegen alle Lektionen + CodeRabbit + CI, behoben in 1297e6528, df772392c, 766ac8aef)
- **L11 (Fork 359):** Neue Keys eines Bausteins standen nur in en/de. Die Nachbar-Keys (operator_add usw.) gibt es aber auch in es, fr, id, nb, nl und zh-CN. Prüffrage: In welchen Locale-Dateien steht ein Nachbar-Key? Der neue Key gehört in alle davon.
- **L13/L6 (Fork 359):** Ein Baustein ersetzte bei offener Leiste jeden Platzhalter durch ein Beispiel. Der Platzhalter eines Aufrufers kann aber Bedeutung tragen („leer = ganzer Saldo“ im Ziele-Formular). Prüffrage: Überschreibt ein gemeinsamer Baustein Werte, die der Aufrufer übergibt? Dann nur den eigenen Standardwert ersetzen.
- **L6 (Fork 359):** Ein Controller setzte Zustand (inert, data-expanded, Platzhalter, aria) nur bei connect und focusin. Ein Turbo-Morph setzt das Server-Markup zurück, ohne den Controller neu zu verbinden. Prüffrage: Stellt ein Controller Server-Markup um? Dann auf `turbo:morph-element` neu anwenden, mit einem Test, der den Morph nachstellt.
- **L6 / ui.md (Fork 359):** Neue Listener per addEventListener und auf Modulebene statt per data-action. Prüffrage: Lässt sich der Listener als `data-action` schreiben (auch `@document`, `@window`, `:capture`)? Dann so, und den Zustand je Controller halten.
- **L12 (Fork 359):** Die Operator-Buttons einer ausdrücklich für Touch gedachten Leiste waren `size: :sm` mit Text, also etwa 28 px hoch. Prüffrage: Hat jeder Touch-Button mindestens 44 px auf `pointer-coarse`?
- **L13 (Fork 359):** Zwei Kommentare beschrieben früheres Verhalten (benannte Gruppe, „zwei Operanden“). Die Klasse `group/money-field` war nicht mehr in Gebrauch. Prüffrage: Stimmen bei einem Umbau die Kommentare der Nachbarzeilen und Tests noch, und ist jede Klasse noch in Gebrauch?
- **L7 (Fork 359):** Der PR-Text versprach Komma-, JPY- und Währungswechsel-Beispiele, getestet war nur USD. Prüffrage: Hat jede Zusage im PR-Text einen Test?
- **L6 (Fork 359, CodeRabbit):** (a) Ein Fallback-Timer behandelte „1 s vergangen“ als Ende eines Drucks und verschob das Layout, während die Maustaste noch gedrückt war. (b) Der Blur bei einem Druck leerte die Ergebnis-Zeile sofort, und auf schmalen Feldern rutschte der Inhalt darunter vor dem Klick hoch. Prüffrage: Wartet jede Layoutänderung, die ein Druck auslöst (Zeile zu, Text leer, Zeile weg), auf den Klick dieses Drucks?
- **L6 (Fork 359, CodeRabbit):** „=“ reagierte nur auf mousedown, touchstart und Tasten. Ein reiner `click` (Hilfstechnik, `detail === 0`) tat nichts. Prüffrage: Löst ein Button, der auf mousedown hört, auch bei einem Klick ohne vorherigen Druck aus, ohne doppelt auszulösen?
- **CI (Fork 359):** (a) Biome im CI ist 1.9.3. Lokal mit einer anderen Version geprüft, fehlte `useConst`. Immer `npx @biomejs/biome@<Version aus package.json> lint` nutzen. (b) Zwei Controller-Tests prüften das Markup des Betragsfelds als exakten String (data-action, `[aria-hidden]`-Anzahl). Prüffrage: Bei Änderungen an einem gemeinsamen Partial `grep -rln` in `test/controllers` nach seinen Attributen und diese Tests lokal laufen lassen.
- **L6 (Fork 359, CodeRabbit-Nachreview, behoben in Folge-Commit zu 766ac8aef):** Der Fallback für einen gehaltenen Druck prüfte nur „gedrückt“, nicht die Klick-Karenz nach dem Loslassen. Direkt nach dem Loslassen schloss er die Zeile, und ein Klick innerhalb der Karenz landete auf verschobenem Inhalt. Prüffrage: Nutzt jeder Wartepfad dieselbe Bedingung („Druck läuft oder Klick steht noch aus“) wie der Einstieg?

## 28.11.2026 – upstream 3510, ISO-20022-Umbau (eigene Befunde vor Push)
- **Concern mit `encrypts` braucht `include Encryptable` selbst.** `include A, B` bindet B vor A ein. Steht ein Concern, der im `included`-Block `encryption_ready?` aufruft, hinter Encryptable in derselben Zeile, lädt das Modell nicht. Prüffrage: „Hängt der Concern von einem anderen ab? Dann bindet er ihn selbst ein.“
- **Rails ergänzt verschlüsselte Spalten als ungeankerten Log-Filter** (`"account.account_identifier"`). Der filtert auch `account_identifier_scheme`. Tests zu Log-Filtern mit Encryption-Schlüsseln laufen lassen, nicht nur im Runner prüfen.
- **Beispielwert im Platzhalter nicht als Testwert nehmen.** Ein `refute_includes response.body, <IBAN>` schlägt sonst wegen des Platzhalters fehl, nicht wegen eines Lecks.

### Nachtrag 28.11. (upstream 4757, CodeRabbit-Runde 28.11. + /code-review high, behoben in e3d224b59)
- L4: Rechte-Prüfungen, deren Ergebnis vom Status abhängt (pending/confirmed), unter der Zeilensperre wiederholen; eine Prüfung vor `with_lock` sieht einen gleichzeitig bestätigten Transfer nicht.
- L2/L1: Gesplittete Gebühren nehmen beim Löschen ihre Teile und deren Transfers mit; „welche Konten ändern sich“ muss diese Kaskade mitzählen (mit Zyklus-Schutz).
- L2: Ein Whitelist-Zusatz für gespeicherte Werte reicht nicht, wenn das Model den Wert noch einmal validiert und MCP/API `Current.user` setzen; Tests mit gesetztem `Current.user` schreiben.
- L8: Nach einer fehlgeschlagenen Prüfung unter Sperre die Ablehnung direkt rendern, nicht erneut über eine Prüfung, die inzwischen anders ausfallen kann.

### Nachtrag 28.11. (Fork 362, Gebühren-Sync beim Lösen eines Transfers, /code-review medium, vor dem PR behoben)
- Ein Commit-Callback, der für mehrere Konten Syncs einreiht, fängt Fehler je Konto ab (rescue im Block), nicht um die ganze Schleife. Sonst lässt ein Fehler beim ersten Konto alle weiteren Konten ungesynct (L8).
- Daten, die `dependent: :destroy` löscht, müssen in einem `before_destroy` mit `prepend: true` gemerkt werden. Der Callback muss vor dem Lock-Callback deklariert sein, damit er nach dem Lock und vor dem Löschen läuft. Nach dem Destroy ist das Association-Target leer.
- CI-Nachtrag Fork 362: Systemtests bei Mobilbreite (390 px) müssen Optionen und Buttons vor dem Klick mittig scrollen (`scroll_to(el, align: :center)`). Sonst trifft der Klick die feste untere Navigation, je nachdem, wie viele Daten darüber stehen (L7).
- **Zurücksetzen nach main-Merge (29.11., PR-Check):** Ein Wiederherstellungs-Commit mit dem alten Baum nahm auch die main-Änderungen zurück, die seitdem per Merge in die Historie kamen (3511–3518, 7 main-Commits). Prüffrage vor jedem „alten Stand wiederherstellen“: Ist seit dem alten Kopf main dazugekommen? Dann Zielbaum = alter Kopf + main-Merge, und `git diff --stat upstream/main...<branch>` mit dem alten PR-Diff vergleichen.

### Nachtrag 29.11. (Fork 361, Schreib-Mitschnitt, Review low, behoben im PR-Text)
- Bei Analyse-PRs ist die Beschreibung Teil des Ergebnisses: Wer daraus abliest, was der Mitschnitt erfasst, schließt sonst zu Unrecht ganze Wege aus. Nach jedem Folge-Commit, der Umfang, Artefakte oder Laufzeit ändert (z. B. Systemtests, Coverage), „What it does“, „Effects“ und die Artefaktliste sofort nachziehen.

### Nachtrag 29.11. (Fork 361, Fork-PR-Job, Analyse-PR Schreibpfad-Trace)
- L13: Spätere Commits (Systemtests mitgetraced, COVERAGE an, Coverage-Datei im Artefakt) machten die PR-Beschreibung falsch („System tests are not traced“, „up to 12 frames“). Bei Analyse-PRs ist die Beschreibung die Lesehilfe fürs Ergebnis: nach jedem Commit PR-Text gegen Workflow und Code abgleichen. Behoben durch Aktualisierung der Beschreibung.

### Nachtrag 29.11. (Fork 360 = Rechenleiste auf 345 gestapelt, Claude-Review, behoben in 290dfb8cd/11e4b508e)
- **L13 (Fork 360):** Ein gemeinsamer Baustein ließ den Rechner-Button bei `disabled: true` weg. Das Kredit-Formular aktiviert solche Zeilen aber später per JS wieder (Wechsel auf variablen Zins), dann fehlte der Button. Prüffrage: Kann ein Aufrufer das Feld nach dem Rendern aktivieren? Dann Bedienelemente deaktiviert rendern statt weglassen.
- **L13 (Fork 360):** Die ID der Operator-Zeile kam aus dem Server-Rendern. Zeilen, die per `<template>` geklont werden, teilten sich so eine ID, und `aria-controls` zeigte auf die erste Zeile. Prüffrage: Wird der Baustein in einem `<template>` gerendert und geklont? Dann IDs im Stimulus-Controller je Instanz vergeben.
- **„Parallel im Fork bauen“ heißt nicht auf dem PR-Kopf (28.11., 3510):** Die Fork-Branches der Upstream-PRs sind deren Köpfe, ein Push dort ist upstream sichtbar. Arbeit, die erst nach Maintainer-Zustimmung sichtbar werden soll, auf einem eigenen Branch (z. B. iso20022/*) bauen.

### Nachtrag 29.11. (Fork 359/360, Owner-Test der Rechenleiste, behoben in 1b2b31b33/47898df88)
- **L13 (Fork 359):** Ein zugeklapptes Element mit Höhe 0 zählt in einem flex-col mit gap trotzdem als Kind und fügt den Abstand hinzu; dazu war der Icon-Button höher als die Textzeile. Das Feld wurde 8 px höher. Prüffrage: Ändert der neue Baustein die Höhe des Feldes im Ruhezustand? Vorher/nachher messen (getBoundingClientRect), nicht nur ansehen.
- **L6 (Fork 359):** Beträge wurden mit toFixed gerundet, das rundet den Binärwert (16,805 → 16,80; 1,005 → 1,00). Prüffrage: Wird ein Geldbetrag mit toFixed gerundet? Dann über die Dezimaldarstellung runden und Halbwerte wie 1,005 testen.
- **L13 (Fork 359):** Die Live-Vorschau verschwand bei jedem Operator, weil ein halb getippter Ausdruck („12+4+“) ungültig ist. Prüffrage: Was zeigt eine Live-Anzeige während der Eingabe zwischen zwei gültigen Zuständen?

### 29.11.2026, upstream PR 5938 (Rechner-Knopf), Codex und CodeRabbit, behoben in 9149bfa20
- L1/L33: Ein Rundungshelfer, der den Dezimalpunkt über Number verschiebt, verliert jenseits von etwa 15 Stellen die Genauigkeit. Prüffrage: neue Rundung immer mit einem Wert nahe MAX_AMOUNT mit Nachkommastellen testen, ebenso mit Exponent-Formen (1e-7, 1e21) und mit -0.
- L10: Wer die Rundung beim Absenden ändert, sucht per grep alle Stellen, die den abgesendeten Wert vorhersagen (`toFixed(precision)`: Grenzprüfung, Formular-Controller), und stellt sie auf denselben Helfer um.
- L1: Ergebnisse von Rechenausdrücken tragen Gleitkomma-Drift (1,005+0,2 = 1,2049…). Prüffrage: Summen und Produkte auf die Nachkommastellen der Operanden setzen, bevor gerundet wird.
- L6/L33: Neue Bedienelemente, die ein Feld verändern, übernehmen dessen disabled-Zustand, serverseitig und im Controller.
- L11 (bekannte Art): Neue Schlüssel auch in Locales eintragen, die die Nachbarschlüssel schon haben (pt-BR).
- **L7 (Systemtest, 29.11., 454bda782):** Der Tab-Reihenfolge-Test war in etwa 1 von 5 Läufen rot, weil er vorher eine Beschreibung tippte: Die späte Antwort der Namensvorschläge (hw-combobox) schluckte den Tab. Prüffrage: Tippt ein Systemtest in ein Feld mit asynchronen Vorschlägen, bevor er Tastatur-Fokus prüft? Dann das Tippen weglassen oder auf die Vorschläge warten; Wackler mit einer Schleife über 20 Läufe nachweisen.
- **L17 (Werkzeug, 29.11., Fork 363):** `git merge-tree --write-tree` liefert bei Konflikten trotzdem einen Baum (mit Konfliktmarkern) und nur einen Exit-Code ≠ 0. Mit `| head -1` ging der Exit-Code verloren, und ein Commit mit Markern in 4 Dateien wurde gepusht. Prüffrage: Exit-Code von merge-tree prüfen und vor jedem Push `git grep -n '^<<<<<<< '` laufen lassen.
- **L7 (CI, 29.11., upstream 5938, f598129c6):** Ein neuer Systemtest verschiebt die CI-Aufteilung (Dateien nach Name reihum auf 3 Gruppen). Danach war ein fremder, schon auf main wackeliger Test (Berichte-Trend auf Handybreite, 1 von 10) zweimal rot. Prüffrage: Ist ein roter Systemtest außerhalb des PRs auf main auch wackelig? Mit 10 Läufen auf main prüfen, dann die Ursache beheben (hier: Klick auf ein Popover neben der festen Navigation; Absenden per Tastatur), nicht neu starten.

### 29.11.2026, upstream PR 5938 Runde 2/3 und 5939 (Dezimalfelder), Codex und CodeRabbit, behoben in 81867f291 und 192c56551
- **L22 (Barrierefreiheit, 5938):** Knöpfe, die per pointerdown wirken (damit der Fokus im Feld bleibt), reagierten auf Hilfstechnik nicht, weil Screenreader und Schaltersteuerung nur einen Klick ohne Druck senden (`event.detail === 0`). Prüffrage: Wirkt ein Knopf auf pointerdown? Dann zusätzlich den reinen Klick (detail 0) binden und den Klick nach einem schon behandelten Druck überspringen.
- **L17 (Brakeman, 5939):** Einträge in `config/brakeman.ignore` hängen an Zeilennummern (Fingerprint mit Zeile). Neue Zeilen über einer ignorierten Stelle machten Brakeman rot. Prüffrage: Ändert der PR eine Datei mit ignoriertem Brakeman-Befund? Dann nichts über der Stelle einfügen oder den Eintrag mit aktualisieren.
- **L3 (Zahlen, 5939):** Mit einer neuen Präzisionsgrenze (18 Stellen) wurde die Gleitkomma-Rundung von `toFixed` sichtbar (falsche letzte Ziffern). Prüffrage: Erlaubt ein Feld mehr als 15 signifikante Stellen? Dann auf dem Text runden (Dezimalstring), nicht über Number/toFixed.
- **L13 (Layout, 29.11., upstream 5938, Review gegen alle Lektionen, behoben in cab4361b8):** Der Ausgleich `-my-1` für den Rechner-Knopf passte nur zur Desktop-Größe (28 px). Unter `pointer-coarse` ist DS::Button icon 44 px hoch, das Betragsfeld wurde auf Touch-Geräten 16 px höher (gemessen 58 → 74 px). Prüffrage: Hat ein Baustein unter `pointer-coarse` eine andere Größe? Dann die Ruhehöhe auch mit Touch-Emulation (Playwright `hasTouch`/`isMobile`) messen, nicht nur am Desktop.
- **L10/L21 (Rundung, 29.11., upstream 5939, Review gegen alle Lektionen, behoben in 307e32119):** Ein Bot-Fix rundete nur einfache Zahlen auf dem Text (Halbwerte weg von null), Ausdrücke, Grenzprüfung, Ziel-Formular, Split-/Wechselkurs-Leser und Kostenbasis blieben bei `toFixed`: „2.675“ wurde 2.68, „2,675+0“ aber 2.67, und min 1.01 lehnte „1.005“ ab. Dazu hatte der Parallel-PR 5938 einen eigenen, fast gleichen BigInt-Rundungskern, und ein Probe-Merge übernahm den `toFixed`-Rückfall ohne Konflikt. Prüffrage: Ändert ein Fix die Rundung an einer Stelle? Dann alle Stellen suchen, die den gesendeten Wert vorhersagen (`git grep toFixed`), und bei Parallel-PRs mit `git merge-tree` prüfen, ob der Merge still die alte Variante behält.
- **L13 (PR-Text, 29.11., upstream 5939):** Der PR-Text nannte einen Test („disabled operators on fixed-rate rows“), den es nicht gab, sowie umgestellte Preisfelder, die es nicht gab. Prüffrage: Jede Zusage im PR-Text per grep im Diff belegen.

### 29.11.2026 abends, upstream PR 5938, Maintainer-Review jjmata, behoben in fa96e2865
- **L10 (Eingabefilter):** Der Tippfilter ließ nur ASCII-Operatoren durch und verwarf die Glyphen, die die eigenen Rechentasten zeigen (× ÷ −). „12×4“ wurde still zu 124 und so gespeichert. Prüffrage: Blockt ein Filter Zeichen, die die Oberfläche selbst anzeigt oder die ein Mensch für gleichwertig hält? Dann normalisieren statt verwerfen, und nie aus einer Eingabe Zeichen streichen, wenn sich dadurch der Betrag ändert.
- **L10 (Rundung):** Nur Summen und Produkte wurden auf exakte Dezimalstellen gebracht, Quotienten nicht: 0.35/10 ergab 0.03, 0.35*0.1 aber 0.04. Prüffrage: Runden gleichwertige Ausdrücke (a/10 und a*0.1) auf denselben Cent? Aufgehende Quotienten exakt rechnen.
- **L22 (Barrierefreiheit):** Ein reiner Klick (detail 0) mit Fokus außerhalb des Feldes speicherte nur die Einstellung, die Leiste blieb inert und aria-expanded false. Prüffrage: Wirkt ein Knopf auch bei .click()/Screenreader-Aktivierung, wenn der Fokus woanders liegt?
- **L7 (Systemtest):** Ein Wackler wurde per Enter statt Klick „behoben“; damit prüfte der Test nicht mehr, ob der Knopf auf dem Handy erreichbar ist. Prüffrage: Umgeht ein Test-Fix das, was der Test sichern soll (Treffertest, Sichtbarkeit)? Lieber warten, bis das Element stillsteht, und dann echt klicken.

### 30.11.2026, upstream 5833/5850/5939 nach main-Merge (5938), CodeRabbit, behoben in 0e03f87d6, 38c5d4a8d, 927ef26cd
- **L1 (Idempotenz, 5850):** Ein identischer zweiter Absendeversuch einer Fremdwährungs-Überweisung galt als „veraltetes Formular“, weil der Vergleich ungerundet lief, gespeichert aber auf 4 Stellen; mit neuem Schlüssel wäre eine doppelte Überweisung entstanden. Prüffrage: Vergleicht eine Wiederholungs-/Duplikatprüfung Werte so, wie sie gespeichert werden (Skala, Rundung)?
- **L10 (Währungswechsel, 5833):** Während eines Währungswechsels liefen eingefügte Werte und die Min/Max-Prüfung mit der alten Genauigkeit („1,234“ bei CLP zu 1, −0,1 bei min 0 durchgelassen). Prüffrage: Nutzt jede Prüfung die Genauigkeit, mit der am Ende abgesendet wird?
- **L10 (Eingabefilter, 5939):** „.5“ ohne führende Null wurde abgelehnt, und ein getipptes „e“ wurde weggefiltert („1e3“ wurde 13). Prüffrage: Akzeptiert das neue Feld alles, was das alte Zahlenfeld annahm, und wird nie ein Zeichen still entfernt, das den Wert ändert (lieber sichtbar lassen und als ungültig melden)?

### 30.11.2026, upstream 4757, dgilperez CHANGES_REQUESTED 29.11., behoben in 7bc9dccaa
- **L2 (alle Wege, Sperre):** Die Rechteprüfung „unter der Sperre“ war nur für Unlink/Reject nachgezogen, nicht für Löschen (Web, Sammel, API, Assistent). Prüffrage: Wenn ein Fix eine Race auf einem Weg schließt, haben alle Wege, die dieselbe Wirkung haben (hier: Transfer verschwindet), dieselbe Sperre und dieselbe Neuprüfung? Am besten als eine Model-Methode, die alle Wege nutzen.

### 30.11.2026, Fork 338/346 (Händler-Sperre beim Split-Bearbeiten), Owner-Entscheidung, behoben in 31afe8f69 / 09b87612a
- **L1/L2 (Fork 338, Fork 346):** `resplit!` merkte sich den Sperrstatus pro Händler statt pro Teil. Folge: Ein von Hand gewählter Händler blieb ungesperrt, wenn eine Regel ihn bei einem anderen Teil gesetzt hatte, und teilten zwei Teile einen Händler, übertrug sich die Sperre des einen auf den anderen. Fix: Der Bearbeiten-Dialog schickt je Zeile die ID des Teils mit (`part_id`), `split!` entscheidet pro Teil; fremde IDs werden ignoriert (nur gegen die eigenen Teile nachgeschlagen). Prüffrage: Wird ein Zustand beim Neuanlegen von Datensätzen über einen Wert (Händler, Name, Betrag) statt über die Identität des alten Datensatzes übertragen? Dann können zwei Datensätze mit gleichem Wert ihren Zustand vermischen; die Identität mitschicken.
- **L21 (Serie):** Dieselbe Sperr-Regel stand als Kopie in einem Geschwister-PR (346). Dort mit identischem Text nachgezogen, damit der spätere Merge keinen Logik-Konflikt hat.

### 30.11. Issue 5944 (jjmata, Folge zu 5938)
- Grenzprüfung (min/max) muss genau den Wert prüfen, der abgeschickt wird, mit derselben Rundung wie der Submit. Ein JS-Number-Vergleich weicht bei vielen Nachkommastellen ab („0.0049999999999999999999“).
- Eingabefilter dürfen keine Zeichen still entfernen, die den Wert ändern (Klammern). Lieber stehen lassen und das Feld ungültig machen.
- Regressionstest immer mit Enter vor dem Blur, nicht nur mit Klick auf Absenden.

### 30.11.2026, IBAN-Kette ISO-20022-Umbau (upstream 3510–3518), eigenes Review, behoben in a37d0f39f / db171f9a3 / 2254469f6 / 2e37c940b
- **L1/L13 (Provider-Daten):** Strengere Prüfung je Scheme ließ Enable-Banking-Kontonummern still verloren gehen (`update` gibt false zurück). Prüffrage: Wenn eine Validierung schärfer wird, welche automatischen Schreibwege (Sync, Import) treffen sie jetzt, und fallen sie auf einen gültigen Wert zurück statt still nichts zu schreiben? Fix: BBAN ohne gültigen Bankcode wird OTHER.
- **L1 (Payload-Form):** `*_additional_identification` kommt laut API als Liste, Tests nutzten nur Hashes. Prüffrage: Stimmt die Form im Test mit der API-Doku überein? Nur String-Werte normalisieren (`to_s` auf Hash/Array erzeugt Schein-Kennungen).
- **L33 (Import):** Ein ungültiger Wert in einer Datei darf nicht den ganzen Import abbrechen; Händler nutzen jetzt dieselbe Weglass-Regel wie Konten.
- **L27 (Duplikate):** Beim Verallgemeinern (IBAN → alle Schemes) nicht automatisch jede Logik mitverallgemeinern: Die Duplikat-Trennung bleibt bewusst bei IBAN, sonst zerfallen echte Duplikate.
- **L7/L21 (Serie):** Spaltenumbenennung in einem Vorgänger-PR: in allen Folge-PRs nach dem alten Namen greppen (`git grep` auf jedem Kopf), auch in Tests, die nach dem Umbau-Stand dazukamen.
- **L14:** Verschlüsselte Datensätze pro Familie einmal laden, nicht pro Schleifendurchlauf.
- (Owner, 30.11.) Eingaben nie stumm verwerfen: Jede Taste, die ein Feld nicht annimmt, und jeder Text, den es nicht lesen kann, braucht einen sichtbaren Hinweis (hier im Ergebnis-Platz, aria-live), sonst wirkt das Feld kaputt.
- (Owner, 30.11.) UI-Prüfung immer auch im geöffneten Zustand (Rechner offen, Fokus) und in schmalen Feldern (≤ 160 px): Dort war die Rechenleiste abgeschnitten, geschlossen fiel nichts auf.

### Nachtrag 01.12. (Fork 369, Regel-Editor mit Such-Pickern, /code-review high + /security-review, behoben in c8e6c95 / Folge-Commit)
- Picker statt nativem Select: ein „Wert leeren“ per JS (Operator „ist leer“) muss die sichtbare Auswahl mitleeren, sonst zeigt der Picker etwas, das nicht gesendet wird (L6).
- Leere Vorlagen nicht pro Zeile rendern: bei Listen (Händler, Kategorien) wächst die Seite mit Zeilen × Einträge. Eine Vorlage pro Formular, Feldnamen beim Klonen auf den Knoten umbenennen statt innerHTML neu zu parsen (L3, L14).
- Mehrere Picker auf einem Formular: inline Angelegtes in alle anderen Picker und Vorlagen übernehmen.
- Neue Pflichtprüfung (Picker startet leer): alte, leer gespeicherte Zeilen nicht beim Bearbeiten eines anderen Felds sperren (nil → "" ist keine Änderung) (L1).
- Fallback-Label für gespeicherte, nicht gelistete Werte auf beiden Seiten (Bedingung und Aktion) (L10).
- 01.12.2026 Wochenauswertung (115 Befunde; Upstream 67 in 11 PRs, Fork 28 in 7 PRs, Bugfix-Rückblick 20; Liste befunde-woche-2026-12-01.md; 35 durchgerutscht, keine neue Lektion):
  - L10/L35 (Geldfeld): Rechnen Vorschau, Saldoanzeige, Grenzprüfung und Übermittlung mit derselben Rundung und Genauigkeit wie der Server? Summen aus ungerundeten Zeilen (100/3) melden „ausgeglichen“, der Server lehnt ab. Behält ein gespeicherter Wert beim Währungswechsel seine Nachkommastellen (JPY, > 10 Stellen)? (upstream PR 5833, 5938, 5939)
  - L33: Wird jede Eingabeform geprüft, die das Feld wirklich bekommt: Exponent (1e-1000000000, Speicher), eingefügter Text mit fremdem Trennzeichen (0.125 → 125), angezeigte Rechenzeichen (×), Locale-Trennzeichen (fa ٫), Längengrenze kleiner als gespeicherte Werte? (upstream PR 5833, 5850, 5938, 5939)
  - L4: Vergleicht eine Idempotenz-Signatur gerundete gespeicherte Werte mit ungerundeten Anfragewerten? Was passiert nach Ablauf der Signatur und nach einem Edit? Gilt „Recht prüfen nach der Sperre“ auf allen Löschwegen (auch über ein Bein oder Split-Gebühren-Kinder)? (upstream PR 5850, 4757)
  - L5: Migrationsversion gegen main und gegen offene PRs prüfen; zweimal kollidiert (upstream PR 3515). Vor dem Push `git ls-tree upstream/main db/migrate` plus offene PRs mit derselben Version durchsuchen.
  - L34: Ist jedes importierte Modul im PR enthalten (Bundle-Build)? (upstream PR 5939)
  - L29/L3 (eigener Mitverursacher 3020): Eine neue Regelaktion übernahm das rohe Namensmuster der Regel-Serialisierung (CSV-Escape fehlte) und schuf Split-Teile, die Transfer-Beine sein können. Wer einen neuen Erzeuger für ein bestehendes Objekt baut, prüft Export/Escape und das Löschen/Unsplit abhängiger Verknüpfungen. (Bugfix 4853, 4966)
- 01.12.2026 Maintainer-Reviews fremder Upstream-PRs (106 Befunde aus 64 PRs, 303 Rohzeilen aus 164 PRs; 86 bekannt, 20 durchgerutscht, keine neue Lektion; Abschnitt D):
  - L1/L16: Fehlende Messwerte sind nie 0: nil, false, [], negativer Wert dürfen keine Positionen schließen; ein unlesbarer Teil-Lot darf eine bekannte Gesamtposition nicht überschreiben. Gruppierung nach derselben normalisierten Identität wie der Resolver (Groß-/Kleinschreibung, Leerzeichen, Währung). (upstream PR 4255)
  - L29: Kann Löschen/Übernehmen die einzige Kopie einer Nutzerkorrektur (gesperrte Kostenbasis, Remap) entfernen? (upstream PR 4255)
  - L8: Bekommt ein verzögerter Job einen Datensatz als Argument, der vorher gelöscht wird (GlobalID)? Wird ein Zustellversuch vor dem Einreihen verbucht? (upstream PR 5926, 5745)
  - L34/L33: rescue auf eine nie definierte Klasse; Vergleich mit Ruby-false, obwohl der Parameter als String "false" ankommt. (upstream PR 5769, 5940)
  - L3: Ist eine Sicherheitsfunktion nur clientseitig (Daten schon im DOM)? Bedrohungsmodell im PR-Text nennen. (upstream PR 5917)
  - L19/L20: Release-Scope-Review 25.11.: November-Release nur Security, Upgrades, Datenintegrität, Reparaturen; rund 35 Feature-PRs (auch unsere 3510, 4340) auf v0.7.8 verschoben. jjmata bittet, eher alte PRs zu testen und zu reviewen als neue Features zu starten (5329); sure-design verlangt PR-Texte in eigenen Worten (5766) und eine grüne volle Suite (5849).
  - Review-Prompt (Teil D): Owner-Ok 01.12., in REVIEW-PROMPT.md 3.1 eingetragen: bei Zahlenfeldern prüfen, ob Client-Anzeige, Validierung, Übermittlung und Server dieselbe Rundung und Genauigkeit nutzen; fehlende oder unlesbare Messwerte nie als 0 behandeln, wenn daraus Schließen oder Löschen folgt.

### Nachtrag 01.12. (upstream 6016 = Fork 369, Codex + CodeRabbit, behoben in b86dcef / 936a22b)
- Inline Angelegtes in mehrere Picker verteilen: auch Picker in <template>-Inhalten (Zeilen-Vorlagen „Aktion hinzufügen“, Unterbedingungen) rekursiv mitnehmen, nicht nur die eigenen Vorlagen.
- Server-HTML eines neu angelegten Eintrags ist als „ausgewählt“ gerendert: Kopien für andere Picker vorher abwählen (aria-selected, Hintergrund, Haken).
- Kopien wie das Original platzieren: Unterkategorie hinter die Gruppe ihrer Eltern, neue Hauptkategorie auch als Eltern-Auswahl; Platzierungslogik in einen gemeinsamen Helfer (utils/category_options.js) statt kopieren. Fehlt der Elternteil, Kopie weglassen statt falsch einordnen.
- Fallback-Label für nicht gelistete gespeicherte Werte in jeder Picker-Art durchreichen (auch Kategorie, z. B. gelöschte Kategorie), nicht nur beim Händler.

### Nachtrag 01.12. (upstream 3510–3518 IBAN-Kette, CodeRabbit Full Review, behoben in d35542d83 / 06328f6c7 / da3f3deaa / c77031ba7 / 8b0229373 / e05742e60)
- Gleichheit einer Kennung immer über die ganze Identifikation (Schema, Herausgeber, Bankcode), nie nur über die Nummer: das Freigeben beim Neuverknüpfen verglich nur die Nummer (L29).
- Prüfziffer allein reicht nicht: IBAN-Länge pro Land prüfen. Masken-Heuristiken (Folge von X) nicht auf Werte anwenden, die als echte IBAN gültig sind.
- Validierungs-Zustand, der in before_validation berechnet wird, darf beim zweiten valid? nicht verloren gehen: maskierten Wert nicht normalisieren, sonst speichert valid? + save die entschärfte Nummer (L1).
- Folge-Callbacks an alle Felder hängen, die der Abgleich liest (Schema, Bankcode, Währung), nicht nur an die Nummer.
- Gleiche Hilfsfunktion für dieselbe Größe an allen Stellen (Währung einer Rohzeile im Import und im Neuabgleich).
- Ein geschützter (user_modified/import_locked) Eintrag, der über Claim-Pfade (geplant, pending) übernommen wird, folgt den Regeln des geschützten Pfads (L2-Wege-Tabelle: Claim-Wege mitzählen).
- Datenübernahme zwischen Duplikat-Kopien pro Feld und von jeder Kopie, auch von Kopien, die vorher aus anderem Grund verworfen werden.
- Neue Sortierschlüssel nur als Tie-Break hinter bestehenden Rängen (match_rank vor IBAN).
- Neue automatische Aktionen respektieren bestehende Familien-Schalter (Auto-Matching aus).
- Lock-Reihenfolge in allen Wegen gleich (Transfer vor Bein), sonst Deadlock zwischen Bestätigen und Ablehnen; zu löschende Stand-in-Zeilen unter Sperre neu lesen (L4).
- Beim Zusammenführen von Duplikaten auch Nutzer-Entscheidungen (abgelehnter Vorschlag) mitnehmen.

## L-Eingabefeld-Matrix (01.12.2026, der Owner, Anlass upstream 6032–6035: 4+ Bot-Review-Runden)
- Vor dem Einreichen eines PRs, der ein Eingabefeld (Betrag/Zahl) ändert: Testmatrix **Eingabeweg × Sonderfall** durchspielen. Wege: tippen, einfügen, Drag&Drop, Autofill/Rückgängig/Skript (value + input-Event), Währungswechsel (auch während Lookup), Blur, Enter/Submit, formdata. Fälle: leer, negativ, doppeltes Vorzeichen („--12“, „-(12)“), Vorzeichen um Währungszeichen, Komma/Punkt/Tausender, viele Dezimalstellen, Klammern, Operatoren, Buchstaben/„e“, Grenzwerte.
- Nie still verwerfen oder still ausrechnen: jeder abgelehnte Weg zeigt einen Hinweis oder markiert das Feld ungültig.
- Bei gestapelten PRs das Review einmal auf die ganze Kette (Basis main … oberster Kopf) laufen lassen, nicht nur je PR; Fixes unten erzeugen sonst Runden in allen oberen PRs.
- Touch-Emulation: Selenium-Klick aufs Betragsfeld hängt, per JS fokussieren. `i18n-tasks normalize` nie laufen lassen (schreibt alle Locales um).

## Nachtrag 01.12. abends (upstream 3510/3511, dgilperez + CodeRabbit-Nachfragen)
- **Fix erst abhaken, wenn der gemeldete Fall als Test rot→grün läuft.** 5 „Fixed“-Antworten vom Mittag waren unvollständig (CodeRabbit widersprach). Jeden Befund als Test nachstellen, Test ohne Fix laufen lassen, erst dann antworten/resolven.
- **Sperren-Wettlauf: Zuordnung unter derselben Sperre lesen, die der Gegenweg hält** (Propagation vs. Relink: erst EnableBankingAccount-Zeile sperren, dann Zuordnung frisch lesen, dann Ziel sperren; gleiche Reihenfolge auf beiden Wegen).
- **Prüfziffer allein reicht nicht:** Länder außerhalb der Registry-Tabelle ablehnen, sonst besteht „ZZ…“.
- **Nationale Formate an der Spezifikation prüfen, nicht am Normalfall** (UK-Kontonummern 6–10 Stellen laut Pay.UK, nicht nur 8).
- **Gleiche Eingabe, gleiche Deutung auf beiden Seiten:** eine IBAN unter `other` mit Schema IBAN muss beim Konto und beim Gegenkonto gleich behandelt werden.
- **Daten zusammenführen statt ersetzen** (fremde IBAN in vorhandenen Konto-Hash mergen, `other` behalten).
- **Ausgeschlossene Buchungen sind wie gesperrte zu behandeln**, auch beim Befüllen leerer Felder.
- **Pending-Kopien mit gleicher Referenz zuordnen statt verwerfen**, auch innerhalb derselben API-Antwort.

### 01.12.2026, upstream 4757, dgilperez CHANGES_REQUESTED 01.12., behoben in 344c70d50
- **L2 (Sperre eine Ebene tiefer):** Die Neuprüfung unter der Sperre von T1 deckte nicht ab, was mit T1 mitgelöscht wird (Transfer auf einem Teil einer gesplitteten Gebühr). Prüffrage: Was löscht die Aktion kaskadierend mit, und sind diese Zeilen vor der Prüfung gesperrt, in derselben Reihenfolge wie die anderen Wege (unsplit, confirm), damit es keinen Deadlock gibt? Race-Tests mit echten Verbindungen (use_transactional_tests = false, zwei Threads, pg_stat_activity wait_event_type = Lock) statt Stubs.

### 02.12.2026, PR-Check, upstream 6016 (Regel-Editor-Picker), behoben in e6ad8c1eb
- **Neue Locale-Schlüssel in alle Sprachen des Bereichs:** `rules.value_picker.*` stand nur in en/de, die Nachbarschlüssel in allen 20 rules-Locales. Prüffrage vor dem PR: In wie vielen Dateien steht der Nachbarschlüssel? Neue Schlüssel in genau diese Dateien eintragen (Fallback verdeckt die Lücke, Nutzer sehen Englisch).

### 02.12.2026, upstream 4757, dgilperez CHANGES_REQUESTED 02.12., behoben in 24ce29376
- **L2 (alle Wege, die dieselbe Wirkung haben):** Die Gegenkonto-Prüfung lief beim Web-Lösen/-Ablehnen, aber nicht beim Assistenten (unmatch_transfer, review_transfer reject) und beim Sammel-Ablehnen der Auto-Matches. Prüffrage: grep nach allen Aufrufern von reject!/destroy! auf Transfer und jeden Nutzer-Weg in die Wege-Tabelle; die Prüfung als eine Model-Methode (Transfer#removal_permitted_for?) statt pro Controller.

### 02.12.2026, Fork 371 (gleiche Werte-Regeln für Trades), /code-review vor dem PR, behoben in 78f9628
- **NOT VALID schützt Altbestand nicht vor UPDATEs:** Postgres prüft eine NOT-VALID-Check-Constraint bei jeder neuen Zeilenversion. Ein update_all auf eine andere Spalte (Security::Merger, remap_security!) scheitert dann an Altzeilen. Prüffrage: Welche update_all/update_columns berühren die Tabelle? Bei möglichem Altbestand mit ungültigen Werten keine Constraint, sondern Modellregel plus Schreiber-Liste im Test.
- **Ein Weg, der jetzt nil statt Ausnahme liefert, ändert Transaktionen der Aufrufer:** Nach `return nil` committet die umgebende Transaktion (On-Chain-Wallet löschte vorher den Anzeige-Eintrag; Coinspot buchte die Gebühr ohne Trade). Prüffrage: Alle Aufrufer der geänderten Methode lesen und nil behandeln (Rollback, Folgebuchung überspringen).
- **L1 Text → 0 durch to_d:** Wer Rohwerte vor dem Modell mit to_d umrechnet, schaltet die numericality-Prüfung aus. Rohwert durchreichen oder BigDecimal(x, exception: false).
- **Abgeleitete Defaults treffen neue Regeln:** `label || (qty > 0 ? Buy : Sell)` machte aus qty 0 einen Verkauf, den die neue qty≠0-Regel ablehnt. Prüffrage: Welche Defaults erzeugen Werte, die die neue Regel prüft?
- **02.12.2026, Fork PR 229 (Issue 387, Umbau auf Rails-Verschlüsselung), code-review max, behoben:**
  L10: `m.verbose = false` auf einer Migrations-Instanz setzt die Klassen-Einstellung für den ganzen Testprozess; Tests, die
  Migrationsausgabe prüfen, schalten sie selbst ein (mit ensure). L21: Ein Backfill-Schritt mit Sammel-UPDATE braucht trotzdem
  rescue und Bericht im JSON, sonst endet der Task mit Backtrace statt Report. L5: Migration und Modelle nutzen dieselbe
  Schlüssel-Bedingung (`ready?`), sonst bleiben Installationen mit abgeleiteten Schlüsseln unmigriert.

### 03.12.2026, upstream 6071/6072 (Tempo-PRs), CodeRabbit/Codex, behoben
- **Statusänderung an einem laufenden Vorgang nur unter Sperre mit erneuter Statusprüfung (6072):** `full_resync_requested` konnte auf einem Sync landen, der gerade abschloss, und ging verloren (veraltete Salden bis zum nächsten Sync). Gleiche Lücke für Anfragen innerhalb des Fensters. Regel: unter `FOR UPDATE SKIP LOCKED` sperren, Status erneut prüfen, sonst neuen Vorgang anlegen. Prüffrage: Was passiert, wenn der Vorgang genau zwischen Lesen und Schreiben fertig wird?
- **Ein auf ein Fenster begrenzter Abgleich darf keinem höher priorisierten Paar außerhalb des Fensters Beine wegnehmen (6072):** Der datumsbegrenzte Transfer-Abgleich schlug einen FX-Transfer vor, obwohl eine ältere exakte Gegenbuchung Vorrang hatte. Prüffrage bei jeder Eingrenzung: Welche Prioritätsregel sah vorher Kandidaten, die jetzt außerhalb liegen?
- **Freigabe nach asynchronem Speichern auch beim Verlassen der Seite (6071):** Das Prefetch-Verbot wurde beim disconnect sofort aufgehoben, obwohl ein Tastatur-Speichern noch lief. Aufräumen in disconnect darf nicht vor dem Ende laufender Speichervorgänge Sperren lösen.
- Nachtrag 03.12. (upstream 4757, behoben in 287dc238a): derselbe Fall bei `auto_matches.bulk_update.other_account_not_writable` (nur en/de statt 20 Locales). Bei Pluralschlüsseln die Formen der Nachbarschlüssel je Sprache übernehmen (pl/ru/uk one/few/many/other, ro one/few/other).
- **Nebenläufigkeitstest muss das Nicht-Warten beweisen (6072, PR-Check 03.12.):** Ein Test mit gesperrter Zeile in zweiter Verbindung war auch grün, wenn der Aufrufer auf die Sperre wartete. Prüfen, dass der Aufrufer zurückkommt, solange die Sperre noch gehalten wird; Gegenprobe mit FOR UPDATE statt SKIP LOCKED muss rot sein.
- **Sichtbare Nebenwirkungen in den PR-Text (6073):** Der ausgeblendete Anhang-Filter fehlte im Text. Jede für Nutzer sichtbare Änderung, auch ein entfernter wirkungsloser Schalter, gehört in die Beschreibung.
- **Teil-Ausführung eines gierigen Abgleichs braucht die Konkurrenz außerhalb des Fensters (6072, Runde 3):** Eine Spezialregel nur für FX übersah weitere Fälle (weiter entferntes statt näheres exaktes Paar). Allgemeine Lösung: alle Paare auf den betroffenen Buchungen ohne Datumsgrenze laden, in derselben Reihenfolge wie der volle Lauf abarbeiten, außerhalb des Fensters nur reservieren statt anlegen.
- **Neue globale Listener auch in schon offenen Tabs registrieren (6071, Codex):** Ein Listener hinter einem bestehenden „schon gebunden“-Flag wurde nach einem Update in alten Tabs nie registriert. Jeder neue Listener bekommt ein eigenes Flag.
- **Nachtrag 03.12. (Fork 240, Fork-PR-Job Gruppe A, behoben in 1ff69b6), L2:** Der Sammel-Löschweg über Überweisungsbeine umging den Ausschluss von Split-Teilen (`parent_entry_id: nil`); ein als Überweisung verknüpfter Split-Teil führte zu RecordNotDestroyed/500. Jeder Zusatzweg in einer Sammelaktion muss dieselben Ausschlüsse wie der Hauptweg prüfen (hier Split-Kinder), mit Test.

## 03.12. Fork-PR-Job Gruppe D
- **L2 (Fork 371, behoben in 88e377b):** Neue Modellvalidierung (Holding cost_basis ≥ 0) galt für jeden Save, auch für Bestandszeilen, die das System selbst neu speichert (`remap_security!`, `import_holding`). Holdings werden per `upsert_all` ohne Validierung geschrieben, Altzeilen mit negativer Kostenbasis führten beim Remap zu 500. Prüffrage: Welche Systemwege speichern Bestandszeilen erneut? Neue Wertregeln auf Altdaten mit `will_save_change_to_<attr>?` begrenzen.

### 03.12.2026, Fork-PR-Job Gruppe C (Fork 93, 294), behoben in cd65c95 / 945aed1
- **L6, halbe Übernahme aus dem Test-Stand (Fork 93):** Ein Commit aus test-stack änderte nur `disconnect()`, damit eine per Tastatur gehaltene Zeile gehalten bleibt, wenn eine äußere Liste die innere verschiebt. Die zweite Hälfte fehlte: `connect()` setzte den Griff weiter auf null. Folge: Ring sichtbar, Pfeiltasten wirkungslos, Verschiebung nie gespeichert. Prüffrage bei Stimulus: Läuft nach disconnect sofort wieder connect auf derselben Instanz, und setzt connect Zustand zurück, den disconnect bewahren wollte?
- **L1, Obergrenze „heute“ nur im laufenden Zeitraum (Fork 294):** `[Ende, heute].min` machte bei einem künftigen Geschäftsjahr das Ende kleiner als den Start, danach wurden die Daten vertauscht. Prüffrage: Was passiert mit der Kappung für vergangene und künftige Zeiträume?
- **L10, erste Trendzeile ab dem Startdatum (Fork 294):** Die Monatszeilen begannen am Monatsersten, die Summen am Startdatum. Bei einem Geschäftsjahr, das mitten im Monat beginnt, zählte der Trend Tage mit, die in den Summen fehlten.
- **L7/L13 (Fork 294):** Eine Assertion, die auch bei falschem Geschäftsjahr grün war (Label kam woanders auf der Seite vor), und eine Negativ-Assertion ohne HTML-Escape. Außerdem versprach der PR-Text einen Steuerhinweis, den die Warnung nicht enthielt.
- **L13 (Fork 207, behoben in 82b5a3a7f0):** Nach einer main-Merge-Auflösung wurden Tests vor `private` zurückgeschoben, ihre erklärenden Kommentare blieben verwaist am Klassenende. Prüffrage bei Verschiebe-Commits nach Merges: Wandern Kommentare mit ihrem Code mit?

## 03.12.2026, Nachtjob-Befunde upstream 6071/6072/6073
- Turbo: Wer im before-render-Listener den neuen Body bearbeitet, muss verhindern, dass ein Inline-Script im Body dieselbe Arbeit noch einmal macht. Per Systemtest die Aufrufe je Besuch zählen.
- Eine Schutzpause (z. B. Prefetch anhalten) gehört an die gemeinsame Speicherstelle, nicht an einen einzelnen Eingabeweg (Tastatur, Maus oder Touch).
- Status-Prüfungen wie syncing? auf geladenen Objekten sind veraltet. Vor einer Entscheidung, die vom Status abhängt, den Status unter der Zeilensperre neu lesen. Der Job muss sein Arbeitsfenster beim Start unter der Sperre neu laden.
- Keine zweite Kopie eines vorhandenen Helfers (flatten_params): gemeinsames Modul extrahieren.

### 03.12.2026, Fork-PR-Job (Fork 240), Ursache offen
- **L7, Toast-Prüfung im Systemtest nur auf CI rot (Fork 240):** Die Systemtests für Sammel-Löschen und Verknüpfung lösen prüfen den Toast-Text. Auf CI (Chrome 158, neue Shard-Aufteilung) fehlt der Toast, obwohl die Aktion durchgelaufen ist. Lokal (Chrome 153) sind die Tests grün, auch mit derselben Seed und denselben Shard-Dateien. Eine längere Wartezeit (fcd299b, 15 s) hat auf CI nicht geholfen, die Annahme „Redirect zu langsam“ ist damit widerlegt. Prüffrage: Vor einem Test-Fix die Ursache in der CI-Umgebung reproduzieren (gleiche Browser-Version); eine lokale Drosselung, die rot wird, belegt noch nicht dieselbe Ursache.
- (6072, PR-Check) Ein Deadlock-Schutz braucht einen eigenen Zwei-Verbindungen-Test, der den echten Sperr-Kreis in umgekehrter Reihenfolge nachspielt. Gegenprobe: Ohne den Schutz muss Postgres TRDeadlockDetected melden.

### 03.12.2026, Fork 380 (Release-Popup überschreibt Session-Cookie), /code-review
- **Ursache zu Fork 240 gefunden:** Der Hintergrund-Abruf GET /release_highlight lief parallel zum Formular-POST, endete zuletzt und schrieb das alte Cookie-Session zurück (Flash weg). Prüffrage bei Hintergrund-Requests (Stimulus fetch, Polling, Prefetch): Lädt die Aktion die Session? Dann schreibt der Cookie-Store sie zurück und kann neuere Stände überschreiben; Aktionen, die die Session nicht ändern, mit `request.session_options[:skip] = true` absichern.
- **L4, Schutz-Callback zuerst (behoben, prepend_before_action):** Ein normales `before_action` für das Session-Skip läuft erst nach allen geerbten Callbacks; stoppt einer davon früher (Redirect), greift der Schutz nicht. Schutz-Callbacks, die für jede Antwort gelten sollen, per `prepend_before_action`. Gegenprobe: ein CSRF-Fehler schreibt die Session ohnehin nicht (Exception läuft am Session-Middleware-Commit vorbei), daher kein eigener Test dafür.
- **L7, Race per Controller-Test:** Alten Cookie-Stand per `headers: { "HTTP_COOKIE" => ... }` mitschicken; Werte aus `cookies.to_hash` mit `Rack::Utils.escape` kodieren, sonst entschlüsselt Rails die Session nicht und der Test ist ohne Fix grün.

### Nachtrag 03.12. (Händler-Zusammenlegung dauerhaft, /code-review medium, behoben vor dem Fork-PR)
- **L2 (behoben):** Eine bestehende Tabelle (family_merchant_associations) bekam eine zweite Bedeutung (Merge statt Unlink). Ein alter Aufräum-Callback (Transaction#clear_merchant_unlinked_association) löschte jede Zeile der Kombination und hätte den Merge still entfernt. Prüffrage: Wer liest oder löscht die Tabelle schon heute, und filtert jeder davon auf die alte Bedeutung?
- **L2 (behoben):** Die Auflösung „Duplikat → Ziel“ saß nur im Sync-Weg; die KI-Händlererkennung fand das Duplikat über dieselbe Webseite wieder. Prüffrage: Alle Stellen, die einen ProviderMerchant für eine Buchung wählen (Import, AutoMerchantDetector, Regeln), per grep aufzählen.
- **L4 (behoben):** Parallele Anreicherungs-Batches konnten A→B und B→A gleichzeitig schreiben. Merges je Familie per pg_advisory_xact_lock serialisieren.
- **L2 (behoben, vorbestehend verschärft):** Automatische Zusammenlegung verschob auch vom Nutzer gesperrte Buchungen, jetzt dauerhaft. Automatische Massen-Updates immer mit `enrichable(:attr)` filtern.

### Nachtrag 04.12. (PR-Check, upstream 3512, behoben)
- **Locales nach Datei-Umzug in main:** main #6058 verschob die norwegischen Einstellungstexte in eigene Seiten-Dateien (settings/appearances/nb.yml). Ein PR, der dort neue Schlüssel hat, fehlt danach still in nb, obwohl er vor dem Merge vollständig war, und kein Test fängt es. Prüffrage nach jedem main-Merge: Für jede neue Locale-Datei aus main die PR-Schlüssel des Bereichs gegenzählen (alle Sprachen mit Nachbarschlüsseln müssen sie haben).

### 04.12.2026, Fork-PR-Job Gruppe C (Fork 371), CodeRabbit + eigenes Review, behoben in 9b3e0e4
- **L1 (neue Validierung vs. Altbestand):** Nur der Schreibweg ohne Rechnung (`will_save_change_to_cost_basis?`) war abgesichert; der Kollisions-Merge rechnet aus dem alten negativen Wert einen neuen und scheiterte. Prüffrage: Jede Stelle, die aus gespeicherten Altwerten einen neuen Wert berechnet (Merge, Durchschnitt, Summe), gegen die neue Regel durchspielen.
- **L33 (leere Eingabe):** „Nicht gesendet → gespeicherter Wert“ mit `present?` statt `key?` machte aus einem bewusst geleerten Pflichtfeld still den alten Wert. Danach crashte das Re-Render der Ansicht an `nil.positive?`. Prüffrage: Leeres Feld bis ins 422-Re-Render (Header, Prädikate) durchtesten.
- **L4 (Rollback in verschachtelter Transaktion):** `raise ActiveRecord::Rollback` ohne `requires_new` in einer äußeren Transaktion wird verschluckt; außerdem rollt ein darin geschriebener DebugLogEntry mit zurück. Prüffrage: Wer ruft die Methode innerhalb einer Transaktion auf, und überlebt das Log den Rollback?
- **L8 (verworfener Datensatz bleibt in der Association):** `account.entries.new` + Rückgabe nil lässt den ungültigen Eintrag im Target; der nächste `account.update!` validiert ihn und scheitert. Verworfene neue Records aus der Association entfernen.
- **L16 (Bulk-Schreiber):** Neue Obergrenze im Modell schützt `upsert_all` nicht; ein einziger zu großer Provider-Kurs ließ den ganzen Batch scheitern. Werte vor dem Bulk-Write filtern.
- **Fork 294, Kommentar verrutscht (behoben):** Eine neue Hilfsmethode wurde zwischen Kommentar und zugehörige Methode eingefügt. Prüffrage beim Einfügen vor einer bestehenden Methode: Gehört der Kommentar direkt darüber noch zu ihr?
- (6072, PR-Check 04.12.) Eine Suche nach „dem“ laufenden Datensatz ohne Ordnung (`visible.first` auf UUIDs) liefert einen zufälligen. Wenn mehrere gleichzeitig sichtbar sein können, immer `.ordered.first` (neuester zuerst) verwenden.

### 04.12.2026, Fork-PR „Eigene Verschlüsselungsschlüssel empfehlen“ (*_FILE für Schlüssel), /code-review + /security-review, behoben vor dem Fork-PR
- **Geerbte Umgebung (behoben):** Ein Loader, der `FOO` aus `FOO_FILE` setzt und bei „beide gesetzt“ abbricht, legt Puma-Neustarts (`exec` mit aktueller ENV) und Kindprozesse (`system("bin/rails …")`) lahm. Prüffrage bei jeder Boot-Prüfung, die ENV schreibt: Was sieht ein Prozess, der diese ENV erbt? Gleicher Wert ist kein Konflikt.
- **Schlüsseldateien (behoben):** BOM (Windows-Editor) und reine Leerzeichen ergaben still einen falschen bzw. leeren Schlüssel; leere Schlüssel zählen später als „nicht gesetzt“ und führen zurück zu abgeleiteten Schlüsseln. Prüffrage: Jeder Weg, auf dem ein Schlüssel leer, verändert oder unlesbar ankommt, muss den Start stoppen, nie auf andere Schlüssel zurückfallen.
- **Kindprozess-Tests (behoben):** Boot-Tests per `Open3` erben die ENV des Elternprozesses und dotenv lädt `.env` erneut. Variablen im Kind auf "" setzen (dotenv überschreibt vorhandene nicht), nicht auf nil.
- **Pfad-Erkennung im Shell-Skript (behoben):** Compose akzeptiert relative Pfade auch ohne `./`; eine Erkennung nur für `./…` übersieht `secrets/x`.

## 04.12.2026 – Fork 386 (Transfer-Vorschlag als Paar), Owner-Frage „UI-Regeln eingehalten?“
- Befund: Knopfpaar im Dialog mit `size: :sm` und `variant: :outline`. design-system.md „Form actions“: Standardgröße (Touch-Ziel), Nebenaktion `:secondary`/`:ghost`. Lektion (L12): bei jedem Knopfpaar den Abschnitt „Form actions“ prüfen, nicht nur Tokens/DS-Bausteine.
- Befund: Trennzeichen „•“/„→“ fest im ERB neben übersetztem Wort. Lektion (L11): ganze Zeile als ein `t()` mit Interpolation.
- (Fork 387, Randfall-Prüfung auf Owner-Wunsch, behoben in 9c19d58) **Compose-Override wird bei `-f` nicht geladen:** Eine Anleitung, die Schlüssel per `compose.override.yml` einbindet, fällt bei `docker compose -f compose.ai.yml` still auf abgeleitete Schlüssel zurück. Prüffrage bei jeder Doku mit Override: Mit welchen Befehlen (Doku-weit `-f` greppen) wird die Datei übergangen? Gleiche Frage für Rückschritt auf eine Version ohne die neue Variable. Kopierfehler aus `.env` (Anführungszeichen, `NAME=`, mehrere Zeilen) bei Schlüsseldateien ablehnen statt still verwenden.

### Nachtrag 04.12. (Fork 388, imports.raw_file_str verschlüsseln, /code-review medium + Owner-Randfallprüfung, behoben in 07c177f / 070576b)
- L3/L5 (neue Art, Nebenspalte): Wer eine Spalte verschlüsselt, sucht tote Altspalten mit demselben Inhalt (hier normalized_csv_str mit Klartext-CSV aus 2024) und entfernt bzw. verschlüsselt sie.
- L1 (neue Art, DB-Schutz geht verloren): Verschlüsselung ändert, was die DB ablehnt. PostgreSQL wies NUL-Bytes in Textspalten ab, Geheimtext enthält nie NUL, also landete die Datei und scheiterte erst später. Prüffrage: Welche Fehler hat die DB bisher beim Speichern ausgelöst, und tritt jeder davon nach dem Verschlüsseln weiter früh auf?
- L14: Callbacks, die ein verschlüsseltes Feld lesen, zuerst auf will_save_change prüfen, sonst entschlüsselt jedes Speichern die ganze Datei.
- L7: Backfill-Batch-Grenzen im Bericht ausgeben und testen.

### Nachtrag 04.12. (upstream 5354, fremdes Review, Nachprüfung)
  - L6/L34/DS: Ein Formular mit `f.hidden_field :x` neben `DS::Toggle.new(id: "x")` erzeugt zweimal `id="x"`; das `<label for>` des Schalters zeigt auf das versteckte Feld, der Klick tut nichts. Controller-Tests mit Parametern finden das nie. Prüffrage: Hat jeder neue Schalter/jedes Label eine eindeutige ID (Hidden-Felder mit `id: nil`), und gibt es einen Systemtest, der wirklich klickt?
  - L5/L8: Ein reines Flag per `update!` auf einem Datensatz mit Kreuz-Validierungen (Transfer: Datum ≤ 4 Tage, Gegenbeträge) wirft bei Altbestand RecordInvalid; in einer Daten-Migration blockiert das das Deploy. Prüffrage: Schreibt eine Migration oder ein Massen-Umschalter nur ein Flag, dann `update_column(s)` oder SQL, und Test mit „driftendem“ Altbestand.
  - L29: „Zurücksetzen auf standard“ muss nur zurücknehmen, was der Vorgang selbst gesetzt hat; hatte ein Bein vorher schon eine Transfer-Art (Provider), geht sie sonst verloren.

## 04.12.2026 – Fork 391 (Einladungen absichern, /code-review vor PR)
- **L4 (geschärft):** Rechte, die vor der Transaktion per Scope geprüft wurden (z. B. `Invitation.acceptable.find_by`), in der Transaktion atomar erneut prüfen (`where(id: scope.where(id:).select(:id)).update_all(...) == 1`, sonst Rollback). Ein `update!` auf eine inzwischen gelöschte Zeile wirft keinen Fehler. Prüffrage: „Kann sich die Berechtigung zwischen Lookup und Schreiben ändern?“
- **L8 (Beispiel):** Params, die `.downcase` o. Ä. bekommen, können Array/Hash sein → 500. `to_s` bzw. `is_a?(String)` vor String-Methoden auf Request-Params.
- **L13 (Beispiel):** Doku-Satz nur so weit fassen, wie der Code reicht (Standard-Familie gilt nur für Web-Registrierung, nicht API).
- **L2 (Beispiel):** Ein Prüf-Scope für Einladungen muss an allen Annahmewegen gelten: Web, Accept-Seite, OIDC-JIT, Mobile-SSO-Onboarding, sso_create_account.

### Nachtrag 04.12. (Fork 392, *_FILE für die übrigen Geheimnisse, /code-review high, behoben in 19e747c)
- L1/L8 (neue Art, geerbter Altwert nach Dateiwechsel): Eine „beide gesetzt“-Prüfung vergleicht im Kindprozess (Puma-Neustart, Daemon-Unterschleife) den geerbten Altwert mit der geänderten Datei und stoppt nach einer Passwort-Rotation. Prüffrage: Woher stammt der Wert, mit dem verglichen wird, und bleibt er nach einem Dateiwechsel richtig? Herkunft markieren bzw. den Startwert sichern.
- L2 (Wege): Jeder Weg, der dasselbe Geheimnis liest (App, Backup-Container, Host-Modus per docker inspect, recover mit eigenem Compose-Dienst, DB-Image selbst), braucht dieselbe Lesart; Compose-Secrets können ein anderes `target` als `/run/secrets/<name>` haben.
- L1: Gleiche Normalisierung in allen Implementierungen (Ruby und Shell): beliebige CR/LF-Mischung am Ende, UTF-8, NUL; sonst lehnt eine Seite ab, was die andere annimmt.
- L8: Bei Konfigurationsfehlern (compose config schlägt fehl) nie still auf Standardwerte (sure_password) zurückfallen.
- L7: Wächter-Test über Namen im Code nicht auf Kommentare stützen; was Rails selbst liest (SECRET_KEY_BASE, RAILS_MASTER_KEY, DATABASE_URL), ausdrücklich ausnehmen.
- Doku: Secrets sind schreibgeschützt; Werkzeuge, die ihre Konfigurationsdatei zurückschreiben (rclone mit OAuth-Token), passen nicht.

### Nachtrag 04.12. (Fork 393, Prüfwert gegen falsche Schlüssel, /code-review high + /security-review, behoben in 4ab156d)
- L8 (neue Art, Boot-Hooks): Eine Prüfung in after_initialize darf Spalten/Tabellen nicht cachen, bevor db:prepare im selben Prozess migriert (table_exists?/columns_hash → reset_column_information + schema_cache.clear!, oder bei ausstehenden Migrationen überspringen). DB-Fehler außer Verbindungsfehlern (StatementInvalid, Read-only) je Prozessart behandeln.
- L1 (Beispiel): Rake-Tasknamen enthalten Argumente („task[500]“); Ausnahmelisten vorher davon befreien.
- L13 (Beispiel): Hinweistexte nennen den schreibenden Befehl (backfill_encryption[100,0]), nicht die Trockenlauf-Voreinstellung.
- L7 (geschärft): Mutationsprobe nie per globalem sed zurückdrehen (traf eine zweite, gleich lautende Zeile); nach jeder Probe die Tests erneut laufen lassen, bevor committet wird. Rennen-Tests müssen den Konfliktpfad wirklich erreichen (Konkurrenz-Schreiben zwischen Prüfen und Schreiben einschieben).

### Nachtrag 04.12. (Fork 394, Invite-Codes länger + Ablauf, /code-review high + /security-review, vor dem PR behoben in 901aca7)
- L1: Normalisierung nur mit `[\s-]` übersah Unicode-Striche/geschützte Leerzeichen aus Mail/Chat (U+2011, U+00A0, U+200B) → alles außer erlaubtem Alphabet entfernen. Prüffrage geschärft: „Codes/Kennungen, die Menschen kopieren: Unicode-Leerzeichen und -Striche getestet?“
- L1: Normalisierung nur beim Suchen, nicht beim Speichern → before_validation normalisiert auch den gespeicherten Wert (beide Seiten).
- L5: NOT-NULL-Spalte ohne DB-Default bricht alte App-Prozesse während des Deploys (und Roh-INSERTs in Tests) → Default in der DB, der zugleich den Bestand füllt.
- L15/L10: feste Zahl („7 Tage“) im API-Doku-Text statt Konstante → Zahl aus der Doku weglassen bzw. in Views aus der Konstante interpolieren.
- (6072, PR-Check 05.12.) Wenn eine Teilmenge eine gierige Zuordnung exakt nachbilden soll, muss sie über gemeinsame Beine bis zum Fixpunkt erweitert werden. Eine einzelne Stufe reicht bei Ketten gleicher Beträge nicht. Als Test eine Kette über zwei Stufen anlegen.
- Nachtrag 05.12. (Fork 394, Claude-Review-Job, behoben in 6a028a0): L6/L1 – Sortierung nach einer nicht eindeutigen Spalte (expires_at, per Migrations-Default für alle Bestandszeilen gleich) braucht einen Tiebreaker (id), sonst springt die Liste. Prüffrage: „Neue order(...) eindeutig? Bestandsdaten mit gleichem Wert?“

### Nachtrag 05.12. (Fork-PR-Job Gruppe A: Fork 387, 388, 392)
- L5 (Rolling Deploy, Beispiel Fork 388, behoben in 9f8aeb0): Spalte per Migration entfernt, ohne `ignored_columns`. Mit `partial_inserts = false` (load_defaults ≥ 7.0) nennt jedes INSERT alle gecachten Spalten; ein Prozess, der die Spalten vor der Migration geladen hat (Helm-Migration als post-upgrade-Hook, Compose-Worker wartet nicht auf db:prepare), scheitert bei jedem neuen Datensatz mit UndefinedColumn bis zum Neustart. Prüffrage: Steht beim Spalten-Drop `self.ignored_columns += [...]` im Modell desselben Releases?
- L1 (Beispiel Fork 387, CodeRabbit, behoben in 5e9a0cf): Kopierfehler-Prüfung für Schlüsseldateien kannte `NAME=`, aber nicht `export NAME=` aus Shell-Dateien; Ruby- und Shell-Prüfung (Fork 392) gleich ziehen.
- L2/L18 (Beispiel Fork 387, CodeRabbit, behoben in 5e9a0cf): Pfade in Compose-Dateien nie aus dem Rohtext lesen (`file: ${VAR}/x`), sondern aus `docker compose config`; Doku zu `compose.override.yml` muss Ordner mit explizitem `COMPOSE_FILE` (von recover angelegt) nennen.
- L7 (Beispiel Fork 387, CodeRabbit, behoben in 5e9a0cf): Kindprozess-Boot-Tests auch die geerbten `*_FILE`-Variablen leeren, nicht nur die Klarwerte.
- (6072, 05:27-Job 05.12.) Eine Schleife bis zum Fixpunkt mit einer Abfrage je Runde braucht eine Obergrenze und einen sicheren Rückfall, hier den vollen Abgleich. Sonst kosten lange Ketten gleicher Beträge, etwa tägliche Sparraten, eine Abfrage pro Glied.
- L6 (Fork 386, behoben in 783c183): Eine Aktion, die den Datensatz löscht, leitet per redirect_back zurück. Wurde die Seite als ganze Seite geöffnet, ist der Referer die gelöschte Ressource → 404. Prüffrage: Kann der Referer die Seite des gelöschten Datensatzes sein?

### Nachtrag 05.12. (Fork 383, Händler-Webseitensuche pro Familie, /code-review medium)
- **L2/L14 (Fork 383, behoben in 7a6c7a2):** Ein Scope mit `where.not(id: …)` wurde per `merge` in `family.assigned_merchants` (`id IN (…)`) gemischt. Rails' `merge` ersetzt Bedingungen auf derselben Spalte, die Familienbeschränkung fiel weg und der Enhancer hätte Händler aller Familien an die KI dieser Familie geschickt. Fix: `NOT EXISTS` (Arel), das `merge` nicht ersetzt; Test vergleicht die Batch-Menge exakt. Prüffrage: Wird ein Scope per `merge` in einen Mandanten-Scope gemischt, filtern beide auf dieselbe Spalte? Dann `to_sql` ansehen.

### Nachtrag 05.12. (Fork 395, Teil-ID in der Split-API, /code-review high, behoben in f64470f42)
- **L8/L15 (veraltete IDs):** Eine Client-ID aus einem älteren GET (Teile inzwischen neu angelegt) gab 422 „Unknown“, und eine Vorprüfung außerhalb der Sperre konnte bei parallelem Bearbeiten durchrutschen; dann fiel die Sperre still auf die Standardregel zurück. Fix: 409 Conflict („erneut lesen“) und Nachprüfung unter der Sperre (`resplit!(known_parts_only: true)`). Prüffrage: Wird eine vom Client mitgeschickte Identität auch unter der Sperre noch einmal geprüft, und bekommt „veraltet“ eine eigene, verständliche Antwort statt eines stillen Rückfalls?
- **L15:** Doku sagte nur „id wie GET“, obwohl GET `id` und `entry_id` liefert; neuer Statuscode fehlte in rswag. Welche ID gemeint ist, ausdrücklich nennen; jeden neuen Status als rswag-Response dokumentieren.
- **L7:** Tests griffen Kinder per Position aus einer Liste, die nach `created_at` sortiert ist (Gleichstand in einer Transaktion möglich). Nach Namen auswählen.

### Nachtrag 05.12. (Fork 396/397, toten Code entfernen, /code-review high, vor dem PR behoben)
- L11: Beim Löschen eines Templates/Helpers auch die Übersetzungsschlüssel löschen, die nur dieses Template las (in allen Sprachen), sonst bleiben tote Schlüssel. Prüffrage: „Liest noch eine andere Datei diesen Schlüssel?“ Beispiel Fork 397 (lunchflow/sophtron `_loading`, `reports/_budget_performance`).
- L7: Ausnahmelisten in Architekturtests exakt fassen (`lookbooks` statt Präfix `lookbook`), sonst überspringt der Test später eigene Controller. Beispiel Fork 396.

### Nachtrag 05.12. (Fork-PR Ansparen für seltene Rechnungen, /code-review high, vor dem PR behoben in b4ddc62)
- **L2/L4 (Zeitbezug):** Die Monatsrate las `next_due_date`. Nach dem Bezahlen im Fälligkeitsmonat springt der Termin ein Jahr weiter, die Rate des laufenden Monats schrumpfte und überfällige Zahlungen wurden als „voll angespart“ gezeigt. Fix: Termin je Budgetmonat bestimmen (`due_on_for(period_start)`: überfällig → jetzt finanzieren, im Monat fällig → bleibt Ziel, später schon bezahlt → nächster Zyklus). Prüffrage: Liest eine Monatsrechnung „den nächsten Termin“ statt „den Termin dieses Monats“? Bezahlen mitten im Monat getestet?
- **L14 (Mandanten-/Rechtesicht):** Geteilte Werte (Haushaltsbudget) wurden aus Sicht des Bearbeiters berechnet (`accessible_by(user)`), sodass jedes Mitglied beim Öffnen eine andere Rate schrieb. Fix: Umfang aus dem Budget selbst (Haushalt = Konten in Berichten, persönlich = Konten des Eigentümers), wie RolloverCalculator. Prüffrage: Hängt ein gespeicherter, geteilter Wert davon ab, wer die Seite zuletzt geöffnet hat?
- **L1:** Eignung über `schedule.occurrences_per_year` las auch Regeln, die im selben Formular gerade gelöscht werden (`marked_for_destruction`). Fix: `FrequencyPreset.detect`. Prüffrage: Validierung liest Kind-Datensätze → werden zum Löschen markierte ausgeblendet?
- **L15:** Anzeige (Drawer) rechnete die Rate selbst und wich von der geschriebenen Budgetzeile ab (Wasserfall mehrerer Rechnungen). Fix: Anzeige liest dieselbe Rechnung des Allocators ohne zu schreiben. Prüffrage: Zeigen Anzeige und gespeicherter Wert dieselbe Zahl aus derselben Methode?
- **L8:** Fehlender Wechselkurs schrieb die Rate auf 0 → Kurs fehlt kurz, Sparplan weg. Fix: bisherige Rate behalten. Nutzer-Abschaltung (Rollover aus) wurde bei jeder Neuberechnung überschrieben → nur beim ersten Setzen einschalten. Importer schrieb `false`, wenn ein altes Archiv den Schlüssel nicht kennt → nur bei vorhandenem Schlüssel schreiben.
- **L11 (Fork 399, 07.12.):** Beim zeilenweisen Löschen toter i18n-Schlüssel aus `fr.yml` wurden mehrzeilige Werte direkt unter einem gelöschten Schlüssel mitgeschnitten (`transfers.show.delete_subtitle`, `mark_recurring_subtitle`), die Ansicht fiel auf Englisch zurück. Fix: Einträge wiederhergestellt. Prüffrage: Nach jedem Schlüssel-Löschen alle Locale-Dateien geparst vergleichen (Basis vs. Head): nur gelistete Schlüssel weg, kein verbleibender Wert geändert?

### Nachtrag 07.12. (Fork-PR-Job Gruppe B: Fork 404–407, Architekturtests mit Baseline; behoben von den PR-Threads in 1ccd9a2, f303bd5, 11785cf, a6c2b21)
- **L37 (neu) Architektur-/Baseline-Tests:** Ein Test, der bestehende Befunde in einer Baseline einfriert, muss (1) gegen den aktuellen main laufen, nicht nur gegen die Branch-Basis – sonst wird main nach dem Merge rot, weil dort inzwischen neue Befunde liegen (404–407: 9 Methoden, 3 Kopien, 2 Testkopien, 11 Schlüssel); (2) Bibliotheks-Hooks erkennen statt sie als „unbenutzt“ zu melden (Overrides mit `super`, RuboCop-`on_*`, OTel-`on_start`); (3) Leser außerhalb des Standardwerkzeugs kennen (i18n-Schlüssel als ganzer String an Partials oder im Ternary – i18n-tasks sieht sie nicht); (4) die Baseline so fein speichern wie verglichen wird (Name+Datei statt nur Name; alle verschachtelten Duplikat-Gruppen, sonst schlägt das Auseinanderentwickeln zweier Kopien als „neue Kopie“ an). Prüffragen: Test auf `main` gemergt laufen lassen? Was passiert, wenn man eine bekannte Kopie ändert, eine neue Datei mit gleichem Methodennamen anlegt, einen Schlüssel per String übergibt? Wer pflegt die Baseline bei jedem Upstream-Sync?

### Nachtrag 07.12. (Fork-PR-Job Gruppe A: Fork 419, 420, 421, Claude-Review)
- **L10 (Fork 421, behoben in facb4e7):** Ein Reparaturlauf (`InvestmentKindReconciler#repair!`) setzte beim Wechsel funds_movement → investment_contribution nur die Art, nicht die Kategorie „Investment Contributions“, die Creator/confirm!/Schalter immer setzen; Konto-Schalter aus→an ließ Beiträge unkategorisiert. Prüffrage: Setzt jeder Weg, der eine Art vergibt, auch deren Begleitwerte (Kategorie) in beide Richtungen? Hin- und Rückweg testen.
- **L1 (Fork 421, behoben in facb4e7):** Neue Kontospalte landete per `as_json` im Export, der Importer las sie nicht → nach Rundreise wieder Standardwert, Überweisungen wurden wieder Beiträge. Prüffrage: Neue Spalte → Exporter UND Importer (mit „fehlt im alten Archiv“-Fall) prüfen.
- **L5 (Fork 419/421):** Zwei offene PRs nutzten dieselbe Migrationsversion 20261205120000 → DuplicateMigrationVersionError, sobald beide gemergt sind. Prüffrage: Migrationsversion gegen offene Fork-PRs prüfen (`gh api .../pulls` Dateien), nicht nur gegen main.
- **L35 (Fork 419, behoben in a3cebcb):** Monatsrate mit `ceil(2)` gerundet, unabhängig von der Budgetwährung (JPY 0 Stellen). Fix: `ceil(Money::Currency.new(currency).default_precision)`.
- **L2/L22 (Fork 420, offen, Owner-Entscheidung):** Kategorie wird beim Bestätigen als Überweisung geleert, aber ein Provider-Resync (`ProviderImportAdapter`, `enrich_attribute(:category_id)`) setzt sie wieder, weil die Sperre mit entfernt wurde. Zudem widerspricht der PR zwei main-Tests („confirming a transfer keeps the outflow category“). Prüffrage: Nach dem Löschen eines Werts alle Schreiber prüfen, die ihn wieder setzen (Sync, Regeln, KI), und vor Verhaltensänderungen nach main-Tests mit gegenteiliger Erwartung suchen.
- **L2 (Fork 290, 07.12., Fork-PR-Job Gruppe D, Fix b2d4af2):** Beim main-Merge kam ein neuer Controller aus main (`PdfImports::AiProcessingsController`), der Importe familienweit plus `viewable_by?` suchte und so die neue Sichtbarkeitsregel des PRs (`viewable_imports`, Importe in nicht geteilte Konten) umging: Mitglied bekam statt 404 eine Weiterleitung aufs fremde Konto. Fix: Lookup über `viewable_imports`, Test. Prüffrage: Nach einem main-Merge alle NEUEN Einstiege aus main nach dem Modell des PRs greppen (`family.imports.find`) – gilt die neue Rechte-/Sichtregel auch dort?
- (6072, PR-Check 07.12.) Wenn zwei Wege dieselbe gierige Zuordnung ergeben sollen (Fenster gegen voller Lauf), braucht das ORDER BY einen eindeutigen Tiebreaker, zum Beispiel die IDs. Sonst wählt Postgres bei Gleichstand zufällig.

## 08.12.2026 – Fork 292 (Enable Banking, gleiche transaction_id ohne entry_reference), vollständiges Review
- **L1/L27 (bekannte Art, Korrektur vs. neue Bewegung):** Neue Unterscheidung per Datum machte aus „Bank korrigiert den Betrag einer Zeile ohne Referenz am selben Tag“ einen zweiten Eintrag, sobald eine Geschwisterzeile schon einen eigenen Eintrag hatte (Besitzer-Auswahl wertete nur Betrag, nicht „gleicher Tag = dieselbe Bewegung“). Behoben in ca82995e6. Prüffrage: Gilt die Korrektur-Regel (gleicher Schlüssel = gleiche Bewegung) auch an JEDER Stelle, die einen gespeicherten Eintrag einer Zeile zuordnet, nicht nur beim Schlüssel selbst?
- **L27 (bekannte Art, Erbe nach schwachem Treffer):** Ein alter Eintrag unter MD5("") ging an eine Zeile, die nur im Betrag passte (anderer Tag = andere Bewegung) und überschrieb ihn; ebenso schrieb eine referenzlose Zeile einen alten Plain-Eintrag um, der einer referenzierten Geschwisterzeile gehörte. Behoben in 42ea649b3 (Datum zuerst, Betrag nur bei gesperrtem Datum; Korrektur-Regel nur in Gruppen ganz ohne Referenz). Prüffrage: Welche schwächste Übereinstimmung reicht, damit eine Zeile einen fremden Eintrag erbt, und ist diese Übereinstimmung mit dem neuen Identitätsbegriff vereinbar?
- **L16/L31 (Grenze, Owner-Entscheidung offen):** Ein ID-Schema mit Datum macht eine nachträgliche Datumskorrektur der Bank zu einem zweiten Eintrag (main behielt still das alte Datum). Prüffrage: Was passiert, wenn sich genau das Feld ändert, das neu in die ID eingeht?

### Nachtrag 08.12. (Fork-PR-Job Gruppe A: Fork 422, Excel-Export, Claude-Review, behoben in 74d3f8c)
- **L37 (Baseline-Tests, Wechselwirkung zwischen PRs):** Ein privater Helfer `def t(key)` in einem PORO (`t("period")`, `t("category")`) wurde von i18n-tasks als Aufruf der Top-Level-Schlüssel `period`/`category` gelesen; zusammen mit dem Unused-Keys-Test (Fork 407) meldete das 37 benutzte Schlüssel (`period.*.label` …) als ungenutzt, mit der Aufforderung, sie zu löschen. Prüffrage: Heißt eine neue Methode `t` (oder ein anderer i18n-Lookup-Name), ohne absolute Schlüssel zu übergeben? Dann umbenennen und den Unused-Keys-Test auf dem Stand mit allen offenen Baseline-PRs laufen lassen.

- 08.12.2026 Wochenauswertung (140 Befunde; Upstream 103 in 19 PRs, Fork 18 in 4 PRs, Bugfix-Rückblick 19; Liste befunde-woche-2026-12-08.md; 83 durchgerutscht, keine neue Lektion):
  - L6/L35 (Geldfeld, Zeitfenster): Was passiert mit Klick, Enter, Einfügen und Absenden, während eine Währungsabfrage läuft oder ein Absenden zurückgestellt ist? Ein zurückgestelltes Absenden nahm ein später gewähltes Konto und einen alten Kurs; ein zurückgestelltes Einfügen verlor den Ausdruck oder war nach Reconnect nicht mehr erkennbar. (upstream PR 5833, 5939, 6035)
  - L28/L10 (Rundlauf): Ergibt Kopieren aus einem Geldfeld und Einfügen in ein gleiches Feld denselben Wert mit Vorzeichen und Rundung? (25), -(-25), (0,125) und JPY (1500.00) kehrten das Vorzeichen um oder wurden zu Tausendern; Klammern um eine Zahl änderten die Rundung; der Formatierer schrieb Text, den die eigene Längengrenze ablehnt; der Höchstwert wurde gegen die gerundete JS-Zahl geprüft. (upstream PR 6032, jjmata zwei Runden)
  - L33: Prüft das Einfügen am Cursor den entstehenden Gesamtwert (zweites Trennzeichen, --12, -(12))? IBAN-Prüfung mit Länderlänge und nur bekannten Ländercodes; Maskenerkennung nicht vor der eigentlichen Formatprüfung. (upstream PR 6035, 3510)
  - L6: Zeigt das Formular nach einem Validierungsfehler die eingegebenen Werte (nicht `_in_database`)? Wird eine Bearbeitung ohne Pflichtfeld sichtbar abgelehnt statt still verworfen? (upstream PR 3510, 3515)
  - L26: Wird bei einer neuen Vorrangregel (Kennung bestätigt) der bestehende Rang (exakter Treffer vor FX) zuerst behalten? Ändert ein Zeitfenster den Vorrang gegenüber dem vollen Lauf? (upstream PR 3516, 6072)
  - L36: Neuer Baustein nur teilweise eingeführt: geteilte Kategorien fehlten in der Vorlage für neue Aktionen, die Hilfe nannte Klammern, die Touch-Leiste bot keine, eine gleiche Zeile blieb unumgestellt. (upstream PR 6016, 6032, 6034)
  - L7: Systemtests nur mit browserunabhängigen Mitteln (WebDriver-Fenstergröße statt CDP), Emulation im Teardown zurücksetzen. (upstream PR 6034)
  - Bugfix-Rückblick: eigene PRs 3246 (CSP-Nonce fehlt ohne _sure_session-Cookie), 4064 (Aktivitäts-Label auf Split-Teilen verloren) und 4013 (N+1 in Regeln) als Verursacher. Prüffrage L2: Gibt es einen zweiten Anmelde- oder Erzeugungsweg (permanentes Cookie, Split), auf dem die neue Annahme nicht gilt?
- 08.12.2026 Maintainer-Reviews fremder Upstream-PRs (193 Befunde aus 101 PRs, 387 Rohzeilen aus 148 PRs; 89 bekannt, 104 durchgerutscht, keine neue Lektion; Abschnitt D):
  - L6 (Lazy Loading): Eingaben, bevor ein JS-Controller geladen ist, gingen verloren oder wirkten falsch (Typwechsel, Enter im Chat, Checkbox, zwei Klicks auf „Split hinzufügen“, Betrag 12,50 ohne Normalisierung, erster Sortierklick). (upstream PR 6151, 6239)
  - L16/L35: Fehlende Bewertung setzte ein verknüpftes Konto auf 0, fehlende Währung wurde USD, eine Berichtswährung wurde aus einer Cash-Währung umgestellt; Ausführungskurs des Trades statt Tageskurs. (upstream PR 6044, 6063)
  - L29: Ungültige Provider-IDs oder ein Fehler bei einem Konto ließen das Pruning ein echtes verknüpftes Konto entfernen. (upstream PR 6044, 6103)
  - L3: Löschrecht getrennt vom Schreibrecht prüfen (full_control-Freigabe darf nicht löschen); Schreibrecht beim Veröffentlichen erneut prüfen. (upstream PR 3548, 6102)
  - L8: Optionaler Nebenabruf (Name, Logo) darf den ganzen Sync nicht abbrechen; Fehlerarten unterscheiden (falsches Passwort gegen Abfragefehler); Deadlocks nicht verschlucken. (upstream PR 6044, 6102, 6139)
  - L9: Cache-Keys enthalten die einbezogenen Konten des Betrachters und alle Währungen, deren Kurse das Ergebnis ändern; Freigabe-Entzug invalidiert. (upstream PR 5829, 4489, 6063, 6153)
  - L17/L19: Hackathon-Welle mit rund 13 unfertigen Zakat-PRs geschlossen; Deploy-Buttons von Drittanbietern ohne Absprache zum Schließen empfohlen.
  - Review-Prompt (Teil D): Owner-Ok 08.12., in REVIEW-PROMPT.md 3.1 eingetragen „Eingaben im Wartezustand: Was passiert mit Klick, Enter, Einfügen und Absenden, solange ein Controller lädt, eine Abfrage läuft oder ein Absenden zurückgestellt ist? Nichts darf verloren gehen oder auf einen veralteten Zustand (anderes Konto, alter Kurs) wirken. Kopieren und Einfügen zwischen zwei gleichen Feldern ergibt denselben Wert mit Vorzeichen und Rundung.“
- Nachtrag 08.12. (upstream PR 4216, CI-Befund): Tests dürfen keine prozessweiten Einstellungen (z. B. ActiveRecord::Migration.verbose, Klassen-Attribute) dauerhaft ändern; im teardown zurücksetzen oder lokal kapseln (suppress_messages). Sonst scheitern fremde Tests je nach Reihenfolge.

## 08.12.2026 – Fork 385 (Eval Händler-Webseiten, upstream issue 6081), vollständiges Review vor dem Upstream-PR
- **L13/L17 (behoben):** Der abgesprochene Basis-Branch (upstream refactor/ai-plumbing) war inzwischen in upstream main aufgegangen und gelöscht (upstream 6123). Der PR hätte gegen einen nicht mehr vorhandenen Branch gezielt. Behoben: auf aktuelles upstream main portiert, eigener libvips-Schritt entfällt (main hat ihn). Prüffrage: Existiert der Basis-Branch upstream noch (`git ls-remote`), und hat main inzwischen Teile des Diffs?
- **L1/L27 (behoben):** Das Eval wertete eine Antwort ohne Domain („https://“) als richtiges null, obwohl die Produktion jede nicht leere Antwort als Webseite speichert. Damit wäre auch ein harter Fehler bei Privatpersonen unsichtbar geblieben. Prüffrage: Bewertet ein Eval eine Antwort genau so, wie die Produktion sie liest (was ist dort null, was wird gespeichert)?
- **L3 (behoben):** Der VCR-Aufnahme-Hook entfernte nur Set-Cookie; OpenAI-Organisation und -Projekt des Aufnehmenden wären bei jeder Neuaufnahme im Repo gelandet. Prüffrage: Welche Antwort-Header einer neuen Anbieter-Aufnahme identifizieren den Aufnehmenden, und filtert der Hook sie für alle künftigen Aufnahmen?
- **L8 (behoben):** Harte Fehler wurden erst nach den Abbrüchen für Schwelle und Regression ausgegeben und fehlten so genau in den schlechtesten Läufen. Prüffrage: Wird jeder Abbruchgrund ausgegeben, bevor der erste `exit 1` greift?
- **L13 (behoben):** Veralteter Kommentar in ai-evals.yml („recorded against Haiku/Kilo“) und Testdatei, die keinem app/-Pfad entsprach.
- **Datenschutz (Owner 05.12.):** Muster aus der eigenen Produktivprüfung (REWE) waren dem Owner zu persönlich. Prüffrage: Stammt ein Testbeispiel aus echten Daten des Owners (Händler, Behörde, Kartenabrechnung, Namensmuster)? Dann vor dem Veröffentlichen einzeln vorlegen.
- Nachtrag 09.12. (upstream PR 5219, CodeRabbit): (a) Formular ohne gebundenes Objekt: Währung eines abgelehnten Werts explizit durchreichen, sonst fällt sie auf die Kontowährung zurück. (b) Neue Provider-Snapshot-Logik dieselben Ausschlüsse wie die bestehende (geschlossene SimpleFIN-Links) nutzen, per gemeinsamem Helfer. (c) Neue Sperren in allen Speicherwegen in derselben Reihenfolge nehmen (Konto vor Buchung), auch im Sammelweg.

### Nachtrag 09.12. (upstream PR 3261, Maintainer-Review jjmata + Review gegen alle Lektionen)
- **L6/L12 (neue Art, behoben in 4c25367c2):** `DS::Button` mit `href:` rendert `button_to`, also ein eigenes `<form>`. Steht der Knopf in einem `form_tag`/`form_with`, verwirft der Browser das innere Form-Tag, schickt aber dessen POST-`authenticity_token` nach dem des äußeren Formulars mit; Rack nimmt den letzten Wert. Mit formularbezogenen CSRF-Tokens (load_defaults 8.1) passt er nicht zur DELETE-Methode → 422 (OAuth-„Ablehnen“). Prüffrage: Steht ein `DS::Button` mit `href:` innerhalb eines Formulars? Dann `type: "submit"` ohne `href`. Test im echten Browser mit `allow_forgery_protection = true`, der das Endergebnis beim Client prüft (L34). Heuristik-Scan über alle Views am 09.12.: keine weitere Stelle.
- **L5 (neue Art, Rolling Deploy bei Token-Laufzeiten, behoben in 780ea48da):** Eine Migration, die „alte“ Tokens widerruft, traf auch Tokens, die ein neues Replica vor der Migration ausgestellt hatte; ein altes Replica konnte nach der Migration weiter 1-Jahres-Tokens ausstellen. Doorkeepers refresh_token-Grant kopiert `expires_in` des alten Tokens, eine Laufzeit-Änderung im Initializer wirkt also nie auf bestehende Ketten. Prüffragen: Bereinigt eine Migration nur, was der alte Release erzeugt hat (hier `expires_in > neue Laufzeit`)? Gilt die neue Regel auch zur Prüfzeit (hier Deckelung in API v1 und MCP über `Oauth::AccessTokenLifetime`), damit Ausstellungen alter Prozesse und Verlängerungen sie nicht umgehen?
- **L18 (bekannte Art, behoben in 2f18a78c4):** Upgrade-Hinweis nannte „mobile Sitzungen bleiben angemeldet“ pauschal; Tokens aus Mobile-Releases vor der Geräte-Bindung (mobile_device_id NULL) werden aber widerrufen. Prüffrage: Für jede Ausnahme im Upgrade-Hinweis die Altdaten früherer Releases prüfen (`git log` der Spalte/Migration), die die Ausnahme nicht tragen.
- **L5 (bekannte Art, zum dritten Mal durchgerutscht, behoben in d291641b3):** Migration mit Zeitstempel vom PR-Start (29.08.) lag drei Monate vor der neuesten main-Migration, schema.rb-Version nicht hochgezählt. Prüffrage bleibt: nach jedem main-Merge `ls db/migrate | tail -3` gegen die eigenen Zeitstempel.
- **L13 (neue Prüffrage, behoben in 780ea48da):** Nach dem main-Merge stand `revoke_previous_refresh_token!` doppelt in API v1 und MCP, weil upstream denselben Fix (aus unserem Review) inzwischen selbst übernommen hatte. Prüffrage: Nach jedem main-Merge den eigenen Diff gegen main lesen und Teile entfernen, die main jetzt selbst enthält.
- **L13 (behoben in ca1a0bbb4):** Initializer-Kommentar nannte den Mobile-SSO-Weg als Nutzer von /oauth/token (tatsächlich MobileDevice#issue_token!) und beschrieb die Änderung statt des Verhaltens; Test-Kommentare verwiesen auf die PR-Beschreibung.
- **Offen, nicht in diesem PR (vorbestehend):** Ein Mobile-Refresh-Token lässt sich auch an /oauth/token einlösen; das neue Token hat keine mobile_device_id, entgeht dem Geräte-Abmelden und erscheint unter Einstellungen > MCP.

### Nachtrag 09.12.2026 – upstream 6330 (Review josh-sanders, 5 Nits)
- Eval-/Job-Runner: nur die erwarteten Fehler retten (hier Ai::Error::Base), nie `rescue => e`. Sonst werden Cassette-Fehler oder Bugs als normale Fehlantworten gezählt und CI meldet eine falsche Ursache.
- Quoten mit leerer Grundmenge geben nil zurück, nicht 100 %. Sonst sieht ein komplett gescheiterter Lauf perfekt aus.
- Header-Redaktion immer ohne Rücksicht auf Groß- und Kleinschreibung. Ein Adapter kann die Namen kleingeschrieben liefern.
- Konsolen-Ausgabe von CI-Gates: erst alle Ergebnisse, dann die Urteile, weil der Text als PR-Kommentar gelesen wird.
- Ein neuer Enum-Wert (eval_type) braucht einen Abgleich mit allen `case`/Ternary-Stellen (Langfuse-Runner). Nicht unterstützte Werte vor externen Aufrufen ablehnen.

### Nachtrag 09.12. (upstream PR 4188, CodeRabbit)
- **L7/L13 (bekannte Art nach main-Merge, behoben in 1e8891dbb):** Der Retry-Test aus main nutzte noch `@scheduled_at`, das der PR im setup durch `@token` ersetzt hatte. Beide Seiten der Assertion waren nil, der Test blieb grün, auch wenn ein Retry den Token verliert (per Mutante nachgewiesen). Prüffrage: Nach jedem main-Merge in Testdateien, deren setup der PR geändert hat, nach Instanzvariablen suchen, die nirgends mehr gesetzt werden (`grep -o '@[a-z_]*'` gegen setup); nil == nil macht Assertions blind.

### Nachtrag 09.12. (Fork 424, Forwarded-Header und Rack::Attack, /code-review high, behoben in ebe4c860)
- **L3 (neu geschärft):** Drossel-Schlüssel `request.ip` ist hinter einem vertrauenswürdigen Proxy vom Client wählbar, solange Rack den RFC-7239-Header `Forwarded` vor `X-Forwarded-For` liest (Rack 3 Standard). Rails' Spoof-Prüfung verwirft Nicht-IP-Einträge (`for=_token`) und lässt das durch. Prüffrage: Woher kommt die IP, die eine Drossel oder ein Audit-Eintrag benutzt, und kann der Client sie über einen Header setzen, den der Proxy nicht überschreibt?
- **L13 (Fork 424):** Doku zu Proxy-Headern muss die echte Folge nennen („Client wählt seine Adresse“, nicht „alle teilen ein Budget“), Anbieter-Aussagen genau (Cloudflare Tunnel vs. Proxy, NGINX nicht ohne proxy_set_header), und Testkommentare beschreiben das Verhalten mit Fix, nicht den alten Stand.

### Nachtrag 09.12. (Voll-Review eigener Upstream-PRs, Stapel 1 + Bot-Runde, upstream 4209/4189/3994)
- L-Sperre (upstream 4209, CodeRabbit/Codex, behoben in 88cada3a3): Statusprüfung nach dem Lock und `start!` ohne Zeilen-Lock lässt einen in der Lücke abgebrochenen Sync trotzdem laufen. Claim immer unter demselben Zeilen-Lock wie Abbruch/Join (`with_lock { may_start? && start! }`); with_lock lädt neu, geladene Assoziationen (Mocks!) danach wiederherstellen.
- L-Sperre (upstream 4209): Aufräumen, das nur beim Zustandswechsel läuft (stale-Übergang), muss wiederholbar sein, solange die Ursache (Sperr-Halter) noch nicht greifbar war; dabei einen inzwischen laufenden Nachfolger nicht treffen.
- L-Sperre (upstream 4209): Prüfen und Handeln (pg_terminate_backend) in EINER Abfrage, nicht PIDs aus einer früheren Abfrage signalisieren.
- L-Sperre (upstream 4209, /code-review high auf den Fix): Neue Zeilen-Locks gegen bestehende Lock-Reihenfolge prüfen (sync_later: Syncable → Sync; finalize: Sync → post-sync → Syncable) – sonst Deadlock.
- L-Migration (upstream 4189, eigenes Review, behoben in 0911e2fe7): Lange offene PRs mit Migration nach jedem main-Merge auf doppelte Migrationsversionen prüfen (`ls db/migrate | cut -d_ -f1 | sort | uniq -d`); grüne CI auf altem main zeigt das nicht.
- L-Sicherheit (upstream 3994, CodeRabbit, eigener PR): `request.ip` in Rack 3 bevorzugt den vom Client fälschbaren `Forwarded`-Header; jede IP-basierte Drosselung mit gefälschtem `Forwarded: for=` testen.
- (09.12., CodeRabbit Major auf 6330) Eine neue Erlaubt-Liste immer gegen ALLE vorhandenen `when`-Zweige abgleichen (grep nach jedem Wert des Enums), sonst sperrt sie bestehende Wege (hier Chat-Experimente). Test: jeder unterstützte Typ wird angenommen.

- **L7/L36 (Fork 425, upstream Issue 6333, /code-review vor dem PR, behoben in 2c3922bc):** (1) Reflection-Tests über `ActiveRecord::Base.descendants` stürzten an namenlosen Wegwerf-Klassen (`Class.new(...)` ohne `self.name`) ab, solange der GC sie nicht geräumt hatte (`const_source_location(nil)` → TypeError, `""` → NameError); nur zufällig rot. Prüffrage: Filtert jede Schleife über descendants/subclasses mit `model.name&.safe_constantize == model`, bevor sie nach Name oder Datei fragt? Regressionstest hält absichtlich eine namenlose Klasse am Leben. (2) `encrypts` auf einer namenlosen Testklasse hängt ein nacktes Attribut (z. B. `user_agent`) dauerhaft an `filter_parameters`; in Tests `self.encrypted_attributes = Set[...]` setzen. (3) Regressionstests für „überspringt X“ prüfen auch das Ergebnis (X nicht enthalten), nicht nur `assert_nothing_raised`. (4) Konstante unter `private` wirkt privat, ist es aber nicht; über `private` stellen.

- **L9 (upstream 4003 / Fork 74, behoben in d997f8a64, 10.12.2026):** Der Ungelesen-Punkt stand im Zeilen-Fragment-Cache (transaction_row_cache_key, 12 h), „gelesen“ schreibt nur EntryRead und ändert den Key nicht → Punkt blieb bis zu 12 h. Controller-Tests liefen gegen :null_store und waren grün. Prüffrage: Hängt eine Anzeige an Zustand aus einer anderen Tabelle (Lese-, Freigabe-, Hinweis-Status)? Dann gehört er in den Cache-Key, und ein Test mit ActionController::Base.cache_store = MemoryStore (Rails.cache allein reicht für Fragmente nicht) muss es zeigen.

- **L-Markierung (Fork 310, /code-review high, behoben in 4e7ba239, 10.12.2026):** (1) Ein neuer Fallback (Näherungskurs statt 1:1) war für den Support unsichtbar: der alte Weg schrieb einen DebugLogEntry, der neue nichts. Prüffrage: Wenn ein Fallback einen bisher geloggten Fehlerweg ersetzt, bekommt er dann eigenen Log-Eintrag (passende Stufe, z. B. info)? (2) Zwei Hinweise, die sich widersprechen („zurückgehalten“ und „Näherungswerte“), standen nebeneinander. Prüffrage: Bei mehreren Hinweisen in einer Warnbox den Fall „beide wahr“ testen und den Vorrang festlegen. (3) Ein Kommentar in einer anderen Klasse (ExchangeRate::BalanceRefresh) beschrieb den alten Fallback weiter. Vor dem PR per grep nach dem alten Verhalten („1:1“, „parity“) in Kommentaren suchen.

- **10.12.2026, L4 (upstream PR 4468, dgilperez CHANGES_REQUESTED 09.12., behoben in cec91ff99, 28de4ee25, bfc551e67):** Eine Sperr-Reihenfolge (Transaktion vor Eintrag), die ein PR einführt, kann durch jeden main-Merge wieder gebrochen werden: Die neue Regel „Notiz anhängen“ (upstream 4346) nahm `entry.lock!` und dann `enrich_attribute`, das mit dem PR die Transaktion sperrt → echter Deadlock (Zwei-Verbindungen-Test: `PG::TRDeadlockDetected`). Die Suche fand fünf weitere Stellen aus main (Wise Aufräumen/Umschlüsseln, Enable Banking Vorgänger-Übernahme/Umschlüsselung, SnapTrade Split-Fill), die erst den Eintrag sperren und dann Buchung/Trade schreiben oder löschen. Prüffrage: Nach JEDEM main-Merge in einen PR mit eigener Sperr-Reihenfolge `grep -rn "lock!\|\.lock\b\|\.lock(" app` erneut gegen die Regel prüfen, nicht nur beim ersten Review. Nachbefund Code-Review: Zwei getrennte Sperr-Statements mit derselben Bedingung (erst Transaktionen per Subquery, dann Einträge) können verschiedene Zeilen treffen; die zweite Sperre auf die IDs der ersten beschränken. Und: Eine Regel, die bei jedem Sync läuft, soll konvergierte Zeilen ohne Zeilensperre überspringen.

### Nachtrag 10.12. (Fork-PR-Job Gruppe A)
- **L10/L28 (Fork 422, CodeRabbit outside-diff, behoben in c2a96c8):** Die Monatsaufstellung für CSV, Excel und Druck entschied Einnahme/Ausgabe nur nach Vorzeichen; eine negativ gebuchte Kreditrate auf dem Kreditkonto erschien als Einnahme, während Income Statement und „größte Ausgaben“ sie als Ausgabe zählen. Prüffrage: Nutzt ein neuer Ausgabeweg (Export, Druck) dieselbe Zuordnung wie die Kennzahlen (`SIGN_AGNOSTIC_EXPENSE_KINDS`), oder erbt er eine alte vorzeichenbasierte Methode?
- **L36 (Fork 347, CodeRabbit, behoben in 0a77d07):** Die Enter-Regel „leere Zeile nur bei exaktem Treffer“ galt für den Rückfall, aber nicht für den Akzent-Schritt („Uncatégorized“ wählte „Uncategorized“ und leerte die Kategorie). Prüffrage: Gilt eine Ausnahme (leere Zeile, Kontext-Zeile) in JEDEM Schritt einer Treffer-Kette, nicht nur im letzten? Die geteilte Regel in Fork 354 (`enterMatch` mit `blank: true`) prüfen, wenn sie 347 ablöst.
- **Kommentarpflege (Fork 210, eigenes Review, behoben in e024338):** Ein Kommentar erklärte `stopPropagation()` noch als das, was den Dialog offen hält, obwohl `shouldCloseOnClick` abgelöste Ziele inzwischen selbst ignoriert. Prüffrage: Nach einer Änderung an gemeinsamer Logik die Kommentare der Aufrufer per grep mitprüfen.
- **L4/L8 (Fork 383, CodeRabbit, behoben in 7dac754):** Ein dauerhafter „not_found“-Vermerk entstand aus drei Wegen, auf denen die KI den Händler gar nicht beurteilt hatte: (1) Reset während ein Lauf auf die KI wartete (Lauf blieb bestehen, Schritt wurde committet), (2) doppelte Antwort-IDs, bei denen das Zusammenführen die Null behielt, (3) fehlendes Feld, das die Coercion zu nil machte. Prüffrage: Wenn ein Zustand „nie wieder fragen“ bedeutet, kann er nur aus einer expliziten Antwort entstehen? Löscht ein Reset auch laufende Läufe, die ihn neu schreiben würden? Test mit Reset INNERHALB des gestubbten KI-Aufrufs, sonst ist der Test ohne Fix grün.

- **10.12.2026, L4/L1 (upstream PR 6349, Codex P2, behoben in 48337c67a):** Ein eigener Code-Review-Fix (zweite Sperre nur auf die in der ersten gesperrten IDs beschränken) ließ einen Eintrag aus, der zwischen den beiden Statements unter der alten ID entstand. Weil im selben Commit der Snapshot ohne die alte Zeile geschrieben wird, war die Zuordnung danach für immer weg → Doppelbuchung beim nächsten Import. Prüffrage: Wenn ein Schritt etwas „für den nächsten Lauf liegen lässt“, gibt es nach dem Commit noch die Daten, mit denen der nächste Lauf es findet? Lieber nachsperren (auch in ungünstiger Reihenfolge für den seltenen Fall) als still überspringen; Test, der die Zeile per SQL-Notification genau zwischen den Statements anlegt.

## 10.12.2026 – upstream 4018 (Untergruppen-Sortierung mit main vereint, /code-review vor Push)
- **L10 (geschärft):** Eine serverseitige Nachbildung der Anzeige-Reihenfolge (hier: „aktuelle Plätze“ für den Untergruppen-Tausch) muss denselben Sortierweg wie die Anzeige nutzen, am besten die gleiche Klasse aufrufen (AccountOrder#sort) statt nachzubauen. Befund: PR sortierte mit name.downcase, main zeigt seit 5405 mit NameSortKey; zweite Lücke: nur die eigene Gruppenliste statt aller gespeicherten Positionen wie AccountOrder. Prüffrage: Rechnet eine Hilfsmethode eine Reihenfolge nach, die woanders angezeigt wird? Dann dieselbe Methode aufrufen.
- **L7:** Controller-Test für den neuen Weg muss einen echten Tausch auslösen (zwei Konten vertauscht), nicht nur ein Konto, das sich nie bewegt.
- **L13:** Wenn main neues Verhalten per Test festschreibt, das der PR umdeutet, lieber einen eigenen Weg (eigene Methode) einführen als main-Semantik zu ändern.

## 10.12.2026 – Fork 427 (Enable Banking: nicht entschlüsselbarer Schlüssel, upstream issue 3392, /code-review vor PR)
- **L8 (geschärft):** Eine Prüfung im rescue-Zweig (hier `Encryptor#encrypted?`) kann selbst eine andere Ausnahme werfen als die, die sie fängt (NoMethodError aus dem Message-Serializer bei JSON mit falschen Headern). Dann ersetzt ein 500 die bisherige Meldung. Prüfungen in Fehlerpfaden immer kapseln und auf den alten Fehler zurückfallen; Test mit gültigem base64-`p`.
- **L2:** Gleiche Ursache, zwei Gestalten: Mit Klartext-Rückfall kommt Chiffrat als Wert zurück, ohne Rückfall wirft Rails `Decryption` schon beim Lesen. Beide Wege und alle Einstiege (Item, Adapter) abdecken, am besten über eine gemeinsame Methode.
- (6072, main-Merge 10.12.) Wird bei einem Konflikt eine Datei ganz von main übernommen (--theirs), danach `git diff <alter PR-Head> -- datei` prüfen, ob eigene Änderungen außerhalb der Konflikt-Hunks verloren gingen. Hier fehlte die Signatur perform_post_sync(_sync = nil). Die Folge waren 7 rote Tests für Syncables, die keine Konten sind. Vor dem Push gehört dazu ein Testlauf über alle *_item- und Provider-Syncer, nicht nur über die geänderten Dateien.

## 10.12.2026 – Fork 429 (Admin-Hinweis Schlüsselprüfung, /code-review vor PR)
- **L2 (geschärft):** „Admin“ ist auf selbst gehosteten Instanzen mit mehreren Familien jeder, der sich registriert. Hinweise oder Aktionen zu instanzweiten Dingen (Server-Befehle, Schlüssel, Settings) mit `manages_instance_settings?` absichern, nicht mit `admin?`. Prüffrage: Kann die Person, die den Hinweis sieht, ihn überhaupt umsetzen?
- **L13 (geschärft):** Ein UI-Hinweis auf einen Befehl muss alle Zustände abdecken, in denen der Befehl verweigert (hier: Schlüsselrotation mit Vorgänger-Schlüsseln). Vor dem Bauen die Abbruchgründe des Befehls durchgehen und den Hinweis dort ausblenden oder anders formulieren.
- **L8:** Eine neue DB-Abfrage nur für einen Hinweis darf die ganze Seite nicht mitreißen: StatementInvalid abfangen und den Hinweis weglassen.
- **L7 (CI an Fork 429/393, 10.12.):** Ein Test mit `Rails.application.load_tasks` lädt alle Rake-Dateien ein zweites Mal; fremde Tasks laufen dann doppelt (rote Tests in rules/data_migration). main hat dafür `RakeTaskTestHelper.load_task`/`prepare` und einen Wächtertest. Prüffrage nach jedem main-Merge: lädt ein eigener Test Tasks anders als über den Helfer?

### Nachtrag 10.12. (Fork 431, EB-Zahlungsreferenzen, /code-review high, behoben in 8574aaa)
- **L1 (Fork 431):** Ein Muster für ein Fremdformat (CZ/SK-Zahlungssymbole) deckte nur die Form aus der Ankündigung ab; leere Werte („/SS//“), Schrägstrich am Ende und geschützte Leerzeichen fielen durch, obwohl der Vergleich daneben schon [[:space:]] nutzte. Prüffrage: Deckt ein Muster alle Schreibweisen, die die Norm (hier CNB) und echte Bankdaten zulassen, und normalisiert es Leerzeichen genauso wie der Vergleich daneben?

## 10.12.2026 – Fork 433 (Enable Banking, Reihenfolge identifizierte Zeile vor kennungslosem Zwilling, upstream issue 3840, /code-review vor PR)
- **L27/L2 (bekannte Art, Reihenfolge als Vorrang):** Erster Entwurf zog ALLE kennungslosen gebuchten Zeilen nach vorn. Damit hätte eine fremde kennungslose Zeile gleichen Betrags eine offene Vormerkung über den Betragsabgleich des Import-Adapters vor der eigentlich abschließenden Zeile übernommen (Notizen/Kategorie auf falscher Buchung). Behoben vor dem PR: nur Zeilen nach vorn, deren Inhalts-ID einer identifizierten Zeile im selben Abruf entspricht. Prüffrage: Wenn eine Änderung die Verarbeitungsreihenfolge umstellt, welche anderen Abgleiche (Vormerkung, Betragsabgleich, Claim) hängen an „wer zuerst kommt“, und betrifft die Umstellung nur die gemeinten Zeilen?
- **Nachtrag 10.12. abends (Fork 433, Review mit allen Lektionen, /code-review max + 2× high auf Fix-Commits, behoben in 4ee1a3e3a, 1eaa94a9c, dc9269bdf, e9be2f599):**
  - L26/L16 (bekannte Art, durchgerutscht trotz eigener Lektion vom Mittag): Die Einschränkung „nur echte Zwillinge vorziehen“ reichte nicht; der Zwilling sprang weiter an den Anfang des Abrufs und überholte gespeicherte Vormerkungszeilen (Vormerkung danach doppelt) und fremde Buchungen gleichen Betrags. Zwei weitere Runden: ein vorn stehender Zwilling rutschte nach hinten, ein Zwilling einer Suffix-Kopie fiel in die Plain-ID-Gruppe. Prüffrage geschärft: Formuliere die Invariante einer Umsortierung zuerst als prüfbaren Satz („der Abruf verarbeitet sich wie ohne die zusätzliche Zeile“) und vergleiche dann alle Anordnungen (davor, dazwischen, danach, gespeicherte Vormerkung, fremde Zeile gleichen Betrags, Gruppenwechsel) gegen main ohne die Zeile, statt einzelne Fälle zu flicken.
  - L7: Ein Test, der unter alter und neuer Regel grün ist, schützt den Fix nicht; Testdaten so wählen, dass die Regel wirklich greift (hier: Kopie mit echter Suffix-ID durch gespeicherten Plain-Eintrag).

### Nachtrag 10.12. (Fork 434, Zahlungsdienst-Präfixe in der EB-Gegenseite, /code-review high, vor dem PR behoben in 6b5aede)
- L1: Erkennung „nur Bestellnummer“ zählte jedes Token mit Ziffer als Zahl („7-ELEVEN“, „1AND1“) und hielt jedes Zwei-Buchstaben-Wort für einen Ländercode („SQ *BP 1234“). Prüffrage geschärft: Heuristiken für Namen/Referenzen mit Markennamen, die Ziffern oder zwei Buchstaben haben, gegenprüfen; Ländercode nur als letztes Token.
- L1: Wortlisten ohne Groß/Klein- und Akzent-Faltung verfehlen Großschreibung mit Sonderzeichen (Türkisch „SİPARİŞ“). Vergleich über NFKD + Akzente entfernen.
- L2: Präfix-Liste wirkt auf zwei Wege (Gegenseite → Händler, Verwendungszweck → Name). Änderung der Liste muss beide Wege prüfen; der Namensweg schrumpfte sonst auf die nackte Bestellnummer.
- Neu (Händler-Rückkopplung): Ein neu erzeugter Händlername wird über Family#known_merchant_names zum Suchwort für fremde Verwendungszwecke. Alltagswörter (Square, Cafe) als Händlername vermeiden, sonst landen fremde Zahlungen beim falschen Händler.

### Nachtrag 10.12. (Fork 437, ITAV und künftig angekündigte Abbuchungen, /code-review medium)
- **L1/L8 (Fork 437, behoben vor dem ersten Push):** `Time.current.in_time_zone(family.timezone)` wirft ArgumentError bei einer unbekannten oder umbenannten Zone (z. B. alte Namen aus einem DB-Dump) und hätte jeden ITAV/XPCD-Saldoabruf scheitern lassen. Prüffrage: Wird die Zeitzone der Familie gelesen, dann über `Family#local_date` / `resolved_time_zone` (mit Rückfall), nie roh mit `in_time_zone(timezone)`.
  - Nachtrag 11.12. (nächtlicher PR-Check, upstream 6349, behoben in c2307cbb2): Der Fix für den übersprungenen Eintrag sperrte dessen Transaktion NACH dem Eintrag, also genau die Reihenfolge, die der PR abschafft. Besser: den ganzen Schritt zurückrollen (Snapshot bleibt), der nächste Sync versucht es mit frischen Sperren. Prüffrage: Führt ein Randfall-Fix die Regel wieder ein, die der PR durchsetzt? Race-Zweige (gelöscht/umbenannt zwischen Finden und Sperren) per SQL-Notification-Hook testen.

### Nachtrag 11.12. (Fork 427, nicht entschlüsselbarer EB-Schlüssel, Fork-PR-Job Gruppe A, behoben in 56467eb)
- L13/L8: Der PR-Text versprach, dass alle Aufrufer mit `rescue EnableBankingError` den neuen Fehler fangen. `revoke_session` baute den Provider aber VOR seinem `begin … rescue`, also endete „Verbindung löschen“ mit genau diesem Schlüssel in einem 500; `select_bank` liest den Schlüssel schon in `credentials_configured?` außerhalb des rescue. Prüffrage: Für jeden neuen Fehlertyp jeden Aufrufer öffnen und prüfen, ob der auslösende Aufruf wirklich INNERHALB des rescue steht (nicht nur, ob es ein rescue gibt); besonders Lösch-/Aufräumwege müssen auch ohne lesbare Zugangsdaten durchlaufen.

### Nachtrag 15.12. (Fork 440, Import-Hinweis auf verworfene Kontonummern, CodeRabbit, behoben in 6a7ce87ba)
- L1: Gezählt wurden nur „ungültig“ und „Kontoart ohne Nummer“. Ein Wert wie „---“ besteht die Validierung, wird aber von der Normalisierung zu nil und still verworfen. Prüffrage: Beim Zählen/Melden verworfener Werte das Ergebnis prüfen (Quelle vorhanden, Ziel danach leer), nicht nur die bekannten Fehlerursachen aufzählen.
- L7: Der Test „kein Hinweis“ prüfte nur den Text mit Anzahl 2 und hätte einen Hinweis mit Anzahl 0 nicht gefangen. Prüffrage: Negativtests auf genau den Fall richten, den die Bedingung verhindert (hier Anzahl 0).

### Nachtrag 15.12. (Fork 424, Proxy-Doku X-Forwarded-Host, CodeRabbit-Nachfrage, Fork-PR-Job Gruppe C, behoben in 4668a6a)
- L13: Die Doku sagte, Caddy/Traefik setzen nur `X-Forwarded-For` und `-Proto` und reichen alle anderen `X-Forwarded-*` durch; beide setzen aber auch `X-Forwarded-Host` und ignorieren den Wert des Clients. Prüffrage: Bei Aussagen „Proxy X setzt/reicht durch“ jede genannte Header-Gruppe gegen die Standardwerte in der Anbieter-Doku prüfen und Ausnahmen einzeln nennen, statt pauschal „alle anderen“.
- **L1/L8 (Fork 439, CodeRabbit, behoben in ec321174b):** Ein importierter Textwert mit NUL-Byte (`\u0000`) lässt `save!` mit `ArgumentError: string contains null byte` scheitern und bricht den ganzen Import ab; `squish`/`first` entfernen NUL nicht. Prüffrage: Kann ein neues Textfeld aus einer Datei/API NUL enthalten? Vor dem Speichern `delete("\u0000")` oder den Wert verwerfen.

- 15.12.2026 Wochenauswertung (90 Befunde; Upstream 67 in 21 PRs, Fork 14 in 10 PRs, Bugfix-Rückblick 9; Liste befunde-woche-2026-12-15.md; 48 durchgerutscht, keine neue Lektion):
  - L4 (Sperr-Reihenfolge): Jeder Speicherweg (Formular, API, Sync, Merge, Bereinigung) sperrte Konto, Eintrag und Trade in eigener Reihenfolge; nach Merge eines Nachbar-PRs kehrte sich die Reihenfolge um (Deadlock). Ein als „stale“ markierter Sync wurde nie aufgeräumt, eine Hung-Lock-Bereinigung beendete eine wieder aufgenommene Sitzung, ein gestoppter Sync schrieb nach Lock-Freigabe Salden. (upstream PR 3340, 4209, 4468, 5219, 5850, 6349)
  - L5 (Rolling Upgrade, Daten-Migration): Laufen alter und neuer Code parallel, trifft eine Bereinigung die falschen Datensätze; eine Deduplizierung löschte Eröffnungs- oder aktuellen Saldo bei gemischten Arten; Index-Prüfung über relname traf ein anderes Schema. (upstream PR 3261, 3340)
  - L35: Betrag und Währung stammen aus derselben Zeile; ein abgelehnter Preis verlor seine Währung und wurde beim Retry als USD gespeichert. (upstream PR 3340, 5219)
  - L33/L6 (Geldfeld): Operator nach Dezimaltrennzeichen, führende Nullen gegen die Längengrenze, Text geprüft ohne und geschrieben mit Vorzeichen; reservierte Vorschauzeile hing von verstecktem Text ab. (upstream PR 6032, 6033, 6035)
  - L30: Neuer Typ in einer Allowlist schloss einen bestehenden aus und fehlte im zweiten Runner. (upstream PR 6330)
  - L26 (Fork): Zwilling ohne Kennung nach vorn sortiert überholte gespeicherte Pending-Zeilen. (Fork 433)
  - Bugfix-Rückblick: Export schreibt Felder (Aktivitäts-Label, Gebühr, Kurs), Import liest sie nicht zurück (L2, 6205/6435); kein eigener Verursacher.
- 15.12.2026 Maintainer-Reviews fremder Upstream-PRs (225 Befunde aus 115 PR-Gruppen, 496 Rohzeilen aus 192 PRs; 106 bekannt, 119 durchgerutscht, keine neue Lektion; Abschnitt D):
  - L10/L31 (Status aus derselben Quelle wie die Zahl): „Bezahlt“ und Fälligkeit aus verschiedenen Rechnungen; Prognose mit zwei Salden für dieselbe Schuld; Warnung über fehlende Kurse prüfte einen anderen Umfang als die Summe. (upstream PR 5991, 5994, 6499, 6450)
  - L4: Zwei Tabs mit verschiedenen Login-Methoden überschrieben sich; Plaid-Sync überschrieb eine Umbenennung, weil die Feldsperre nicht unter dem Lock neu gelesen wurde; Vorkommen vor dem Übernehmen nicht unter Lock geprüft. (upstream PR 6228, 6148, 6371)
  - L16: Mehrere Provider-Links ohne maßgeblichen Snapshot, Importe am selben Tag doppelt gezählt, .compact ließ veraltete Metadaten stehen, Warnung vor Bestätigung gelöscht. (upstream PR 6475, 6428, 6003)
  - L33: „false “ mit Leerzeichen, null/false/[] als „fehlt“, Array statt Skalar, Time.zone.parse ergänzt Datumsteile mit heute. (upstream PR 6148, 6280, 6435, 6461)
  - L21: Provider-spezifisches SQL in providerneutralem Code; zweite Kostenbasis-Engine statt einer. (upstream PR 6475, 6063)
  - L17/L19: Duplikate 6111, 6392/6441 geschlossen; verschachtelte Kategorien (6372) und „traspaso“ (6546) als nicht passend abgelehnt; übernommene Fremdarbeit ohne Nennung (6107) geschlossen.
  - Review-Prompt (Teil D): Owner-Ok 17.12., in REVIEW-PROMPT.md eingetragen: Zeile „Sperr-Reihenfolge …“ schärfen zu „Sperr-Reihenfolge je Speicherweg: Für jeden Weg (Formular, API, Sync, Merge, Bereinigung, Job) aufschreiben, welche Zeilen in welcher Reihenfolge gesperrt werden; alle Wege gleich, auch nach Merge von Nachbar-PRs. Unter dem Lock den geprüften Zustand (Feldsperre, Status, Restbetrag) neu lesen, nicht den Wert von vor dem Lock verwenden.“
