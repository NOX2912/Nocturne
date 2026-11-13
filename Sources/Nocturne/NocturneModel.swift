import Foundation

@MainActor
final class NocturneModel: ObservableObject {
    static let presets = [30, 60, 120, 240, 480] // Minuten
    private static let tickInterval: TimeInterval = 2
    nonisolated private static let wasActiveKey = "wasActive"

    @Published private(set) var isActive = false
    @Published private(set) var isBusy = false
    @Published private(set) var temperature: Double?
    @Published private(set) var endDate: Date?
    @Published private(set) var message: String?

    /// 0 = unbegrenzt
    @Published var durationMinutes: Int { didSet { save("durationMinutes", durationMinutes); rearm() } }
    @Published var thresholdCelsius: Double { didSet { save("thresholdCelsius", thresholdCelsius) } }

    private var timer: Timer?
    private var lidWasClosed = false
    private var activity: NSObjectProtocol?
    private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: ["durationMinutes": 120, "thresholdCelsius": 85.0])
        durationMinutes = defaults.integer(forKey: "durationMinutes")
        thresholdCelsius = defaults.double(forKey: "thresholdCelsius")

        // Nach einem Absturz könnte die Schlafsperre noch gesetzt sein – aufräumen.
        if defaults.bool(forKey: Self.wasActiveKey) {
            _ = System.setSleepDisabled(false)
            defaults.set(false, forKey: Self.wasActiveKey)
        }
        refresh()
    }

    private func save(_ key: String, _ value: Any) { defaults.set(value, forKey: key) }

    func toggle() { isActive ? stop() : start() }

    func start() {
        guard !isActive, !isBusy else { return }
        if let t = System.temperature()?.celsius, t >= thresholdCelsius {
            message = L("Too warm to activate (\(Int(t)) °C).", "Zu warm zum Aktivieren (\(Int(t)) °C).")
            return
        }
        isBusy = true
        message = nil
        Task {
            let ok = await Task.detached {
                System.setSleepDisabled(true) || (System.installSudoRule() && System.setSleepDisabled(true))
            }.value
            isBusy = false
            guard ok else {
                message = L("Activation failed – admin approval required.", "Aktivierung fehlgeschlagen – Admin-Freigabe nötig.")
                return
            }
            defaults.set(true, forKey: Self.wasActiveKey)
            isActive = true
            lidWasClosed = System.lidClosed()
            rearm()
            // Verhindert, dass macOS die App (und damit die Überwachung) per App Nap drosselt.
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleSystemSleepDisabled], reason: "Nocturne keeps the Mac awake")
            let t = Timer(timeInterval: Self.tickInterval, repeats: true) { _ in
                Task { @MainActor in self.tick() }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    /// Beendet den Modus. `sleep: true` schickt den Mac danach sofort in den Ruhezustand.
    func stop(message: String? = nil, sleep: Bool = false) {
        guard isActive else { return }
        timer?.invalidate()
        timer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        isActive = false
        endDate = nil
        self.message = message
        let released = System.setSleepDisabled(false)
        if released { defaults.set(false, forKey: Self.wasActiveKey) }
        else { self.message = L(
            "Could not release the sleep lock! Please run “sudo pmset -a disablesleep 0”.",
            "Schlafsperre konnte nicht gelöst werden! Bitte „sudo pmset -a disablesleep 0“ ausführen.") }
        if sleep { System.sleepNow() }
    }

    /// Wird beim Beenden der App und bei SIGTERM/SIGINT aufgerufen.
    nonisolated static func emergencyRelease() {
        if UserDefaults.standard.bool(forKey: wasActiveKey), System.setSleepDisabled(false) {
            UserDefaults.standard.set(false, forKey: wasActiveKey)
        }
    }

    func refresh() { temperature = System.temperature()?.celsius }

    private func rearm() {
        guard isActive else { return }
        endDate = durationMinutes > 0 ? Date().addingTimeInterval(TimeInterval(durationMinutes * 60)) : nil
    }

    private var overheated: Bool {
        if ProcessInfo.processInfo.thermalState == .critical { return true }
        if let temperature { return temperature >= thresholdCelsius }
        return false
    }

    private func tick() {
        refresh()
        let closed = System.lidClosed()
        defer { lidWasClosed = closed }

        if overheated {
            let t = temperature.map { "\(Int($0)) °C" } ?? L("critical", "kritisch")
            stop(message: L("Overheat protection triggered (\(t)) – Mac was put to sleep.",
                            "Überhitzungsschutz ausgelöst (\(t)) – Mac wurde schlafen gelegt."), sleep: true)
        } else if let endDate, Date() >= endDate {
            // Bei offenem Deckel wird niemand mitten in der Arbeit schlafen gelegt;
            // der Mac folgt dann wieder seinen normalen Energieeinstellungen.
            stop(message: L("Time is up.", "Zeit abgelaufen."), sleep: closed)
        } else if closed && !lidWasClosed {
            System.displaySleepNow()
        }
    }
}
