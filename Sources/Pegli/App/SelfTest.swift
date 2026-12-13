import Foundation

/// `--selftest`: prüft die reine Logik ohne Menüleiste und ohne root. Exit 0 = alles grün.
/// Eigenes Flag statt `swift test`: mit den Command Line Tools fehlen XCTest und Swift Testing.
enum SelfTest {
    private static var failures = 0
    private static var checks = 0

    private static func check(_ condition: Bool, _ name: String, file: String = #fileID, line: Int = #line) {
        checks += 1
        if !condition {
            failures += 1
            print("✖ \(name)  (\(file):\(line))")
        }
    }

    static func run() -> Never {
        sleepSettingParser()
        sleepSettingCommands()
        print(failures == 0 ? "✔ \(checks) Prüfungen grün" : "✖ \(failures) von \(checks) Prüfungen rot")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: - Ruhezustand

    /// Echte `pmset -g`-Ausgabe (M1, macOS 27): SleepDisabled steht zweimal, mit Tabs, und es gibt
    /// eine kleingeschriebene `sleep`-Zeile, die nicht mitzählen darf.
    static let pmsetDisabled = """
    System-wide power settings:
     SleepDisabled\t\t1
    Currently in use:
     standby              1
     Sleep On Power Button 1
     hibernatefile        /var/vm/sleepimage
     powernap             1
     networkoversleep     0
     disksleep            10
     sleep                1 (sleep prevented by powerd, caffeinate, sharingd)
     hibernatemode        3
     ttyskeepawake        1
     displaysleep         0
     tcpkeepalive         1
     lowpowermode         0
     womp                 0
     SleepDisabled\t\t1
    """

    private static func sleepSettingParser() {
        check(SleepSetting.parse(pmsetDisabled) == true, "SleepDisabled 1 → Ruhezustand aus")
        check(SleepSetting.parse(pmsetDisabled.replacingOccurrences(of: "SleepDisabled\t\t1", with: "SleepDisabled\t\t0")) == false,
              "SleepDisabled 0 → Ruhezustand normal")
        let withoutKey = pmsetDisabled.split(separator: "\n").filter { !$0.contains("SleepDisabled") }.joined(separator: "\n")
        check(SleepSetting.parse(withoutKey) == false, "ohne SleepDisabled-Zeile → normal (macOS-Standard)")
        check(SleepSetting.parse("") == nil, "leere Ausgabe → unbekannt")
        check(SleepSetting.parse("pmset: command not found") == nil, "fremde Ausgabe → unbekannt")
        check(SleepSetting.parse("Currently in use:\n SleepDisabled 1\n") == true, "Leerzeichen statt Tabs")
        check(SleepSetting.parse("Currently in use:\n sleep 1 (sleep prevented by caffeinate)\n") == false,
              "kleines sleep zählt nicht")
        check(SleepSetting.parse("Currently in use:\n SleepDisabled\t\tx\n") == nil, "unlesbarer Wert → unbekannt")
    }

    private static func sleepSettingCommands() {
        check(SleepSetting.pmsetPath == "/usr/bin/pmset", "pmset mit absolutem Pfad")
        check(SleepSetting.pmsetArguments(sleepDisabled: true) == ["-a", "disablesleep", "1"], "pmset-Argumente aus")
        check(SleepSetting.pmsetArguments(sleepDisabled: false) == ["-a", "disablesleep", "0"], "pmset-Argumente normal")
        // Muss Wort für Wort zur sudoers-Regel aus scripts/sleep-sudoers.sh passen.
        check(SleepSetting.sudoArguments(sleepDisabled: true) == ["-n", "/usr/bin/pmset", "-a", "disablesleep", "1"],
              "sudo -n ohne Passwortabfrage")
        check(SleepSetting.appleScript(sleepDisabled: false, prompt: "Pegli")
              == #"do shell script "/usr/bin/pmset -a disablesleep 0" with prompt "Pegli" with administrator privileges"#,
              "AppleScript mit Admin-Rechten")
        check(SleepSetting.appleScript(sleepDisabled: true, prompt: #"Sag "hi" \ ok"#)
              .contains(#"with prompt "Sag \"hi\" \\ ok""#), "Prompt wird für AppleScript escaped")
        check(SleepSetting.isUserCancel("execution error: User canceled. (-128)"), "Abbrechen im Passwortdialog erkannt")
        check(!SleepSetting.isUserCancel("execution error: pmset: error (1)"), "echter Fehler ist kein Abbrechen")
    }
}
