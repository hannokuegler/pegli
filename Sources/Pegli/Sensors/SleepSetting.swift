import Foundation

/// System-Ruhezustand (`pmset -a disablesleep`): aus = der Mac läuft auch zugeklappt weiter.
/// Lesen geht ohne Rechte (`pmset -g`), Umschalten braucht root:
/// zuerst `sudo -n` (klappt nur mit der optionalen Regel aus scripts/sleep-sudoers.sh),
/// sonst der macOS-Passwortdialog über `osascript … with administrator privileges`.
enum SleepSetting {
    static let pmsetPath = "/usr/bin/pmset"

    enum Outcome: Equatable {
        case changed
        case cancelled
        case failed(String)
    }

    // MARK: - Reine Logik (geprüft per --selftest)

    /// true = Ruhezustand aus (`SleepDisabled 1`), false = normal, nil = Ausgabe nicht lesbar.
    /// Fehlt die Zeile, gilt der macOS-Standard (normal).
    static func parse(_ output: String) -> Bool? {
        var recognized = false
        for line in output.split(whereSeparator: \.isNewline) {
            let tokens = line.split(whereSeparator: \.isWhitespace)
            guard let key = tokens.first else { continue }
            if key == "Currently" || key == "System-wide" { recognized = true }
            guard key == "SleepDisabled" else { continue }
            guard tokens.count >= 2, let value = Int(tokens[1]) else { return nil }
            return value != 0
        }
        return recognized ? false : nil
    }

    static func pmsetArguments(sleepDisabled: Bool) -> [String] {
        ["-a", "disablesleep", sleepDisabled ? "1" : "0"]
    }

    /// `-n`: nie nach einem Passwort fragen, sondern sofort scheitern, wenn keine sudoers-Regel greift.
    static func sudoArguments(sleepDisabled: Bool) -> [String] {
        ["-n", pmsetPath] + pmsetArguments(sleepDisabled: sleepDisabled)
    }

    static func appleScript(sleepDisabled: Bool, prompt: String) -> String {
        let command = ([pmsetPath] + pmsetArguments(sleepDisabled: sleepDisabled)).joined(separator: " ")
        return "do shell script \(quoted(command)) with prompt \(quoted(prompt)) with administrator privileges"
    }

    /// osascript meldet „Abbrechen" im Passwortdialog als Fehler -128.
    static func isUserCancel(_ stderr: String) -> Bool {
        stderr.contains("(-128)")
    }

    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    // MARK: - Prozesse (blockierend, nur im Hintergrund aufrufen)

    /// Liest den aktuellen Zustand live aus `pmset -g`.
    static func read() -> Bool? {
        let result = run(pmsetPath, ["-g"])
        return result.status == 0 ? parse(result.stdout) : nil
    }

    /// Schaltet um. Öffnet ohne sudoers-Regel den Passwortdialog von macOS.
    static func apply(sleepDisabled: Bool, prompt: String) -> Outcome {
        if run("/usr/bin/sudo", sudoArguments(sleepDisabled: sleepDisabled)).status == 0 {
            return .changed
        }
        let result = run("/usr/bin/osascript", ["-e", appleScript(sleepDisabled: sleepDisabled, prompt: prompt)])
        if result.status == 0 { return .changed }
        if isUserCancel(result.stderr) { return .cancelled }
        let message = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return .failed(message.isEmpty ? "osascript exit \(result.status)" : message)
    }

    private static func run(_ path: String, _ arguments: [String]) -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }
        // Erst lesen, dann warten – sonst kann ein voller Pipe-Puffer blockieren.
        let stdout = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let stderr = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, stdout, stderr)
    }
}
