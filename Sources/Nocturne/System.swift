import CSensors
import Foundation
import IOKit

/// Dünne Hülle um alles, was mit dem System spricht: pmset, Deckel, Sensoren.
enum System {
    static let sudoersPath = "/etc/sudoers.d/nocturne"

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    // MARK: Schlafsperre

    /// Setzt `pmset -a disablesleep`. Das ist der einzige Schalter, der den Mac auch
    /// bei zugeklapptem Deckel im Akkubetrieb wach hält – und er braucht root.
    /// Dafür gibt es eine eng gefasste sudoers-Regel (siehe `installSudoRule`).
    static func setSleepDisabled(_ disabled: Bool) -> Bool {
        run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", disabled ? "1" : "0"]) == 0
    }

    /// Fragt einmalig das Admin-Passwort ab und erlaubt dem aktuellen Benutzer genau
    /// zwei Befehle ohne Passwort: `pmset -a disablesleep 0` und `… 1`.
    static func installSudoRule() -> Bool {
        let user = NSUserName()
        guard user.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else { return false }
        let rule = "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
        let shell = "f=$(mktemp) && printf '%s\\n' '\(rule)' > \"$f\" && visudo -cf \"$f\" "
            + "&& install -m 0440 -o root -g wheel \"$f\" \(sudoersPath); r=$?; rm -f \"$f\"; exit $r"
        let escaped = shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let prompt = L("Nocturne sets up a one-time permission to turn sleep on and off.",
                       "Nocturne richtet einmalig die Berechtigung ein, den Ruhezustand ein- und auszuschalten.")
        let script = "do shell script \"\(escaped)\" with prompt \"\(prompt)\" with administrator privileges"
        return run("/usr/bin/osascript", ["-e", script]) == 0
    }

    static func sleepNow() { run("/usr/bin/pmset", ["sleepnow"]) }

    /// Schaltet das Display (und damit die Tastaturbeleuchtung) sofort aus.
    static func displaySleepNow() { run("/usr/bin/pmset", ["displaysleepnow"]) }

    // MARK: Sensoren

    static func lidClosed() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return value?.takeRetainedValue() as? Bool ?? false
    }

    static func temperature() -> (celsius: Double, sensor: String)? {
        var name = [CChar](repeating: 0, count: 128)
        let t = nocturne_max_temperature(&name, Int32(name.count))
        return t > 0 ? (t, String(cString: name)) : nil
    }
}
