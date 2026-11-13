import AppKit
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                NocturneModel.emergencyRelease()
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NocturneModel.emergencyRelease()
    }
}

@main
struct NocturneApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = NocturneModel()

    init() {
        guard CommandLine.arguments.contains("--diagnose") else { return }
        let t = System.temperature()
        print("Temperature:   \(t.map { String(format: "%.1f °C (%@)", $0.celsius, $0.sensor) } ?? "unreadable")")
        print("Lid closed:    \(System.lidClosed())")
        print("Thermal state: \(ProcessInfo.processInfo.thermalState.rawValue) (0 nominal … 3 critical)")
        print("sudo rule:     \(FileManager.default.fileExists(atPath: System.sudoersPath) ? "installed" : "missing")")
        exit(0)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView(model: model)
        } label: {
            Image(systemName: model.isActive ? "moon.stars.fill" : "moon")
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuView: View {
    @ObservedObject var model: NocturneModel
    @State private var customDuration = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { model.isActive }, set: { _ in model.toggle() })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nocturne").font(.headline)
                    Text(statusText).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .disabled(model.isBusy)

            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            Picker(L("Duration", "Dauer"), selection: durationSelection) {
                ForEach(NocturneModel.presets, id: \.self) { Text(Self.format(minutes: $0)).tag($0) }
                Text(L("Unlimited", "Unbegrenzt")).tag(0)
                Text(L("Custom …", "Eigene …")).tag(-1)
            }
            if customDuration {
                Stepper(value: $model.durationMinutes, in: 5...1440, step: 5) {
                    Text(Self.format(minutes: model.durationMinutes)).monospacedDigit()
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(L("Sleep at", "Schlafen ab"))
                    Spacer()
                    Text("\(Int(model.thresholdCelsius)) °C").monospacedDigit()
                }
                Slider(value: Binding(get: { model.thresholdCelsius },
                                      set: { model.thresholdCelsius = $0.rounded() }), in: 60...105)
                Text("\(L("Current", "Aktuell")): \(model.temperature.map { "\(Int($0)) °C" } ?? "–")")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }

            Divider()

            Toggle(L("Launch at login", "Beim Anmelden starten"), isOn: Binding(
                get: { launchAtLogin },
                set: { enable in
                    try? enable ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                    launchAtLogin = SMAppService.mainApp.status == .enabled
                }))
                .toggleStyle(.checkbox)

            Button(L("Quit Nocturne", "Nocturne beenden")) { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 270)
        .onAppear {
            model.refresh()
            launchAtLogin = SMAppService.mainApp.status == .enabled
            customDuration = model.durationMinutes != 0 && !NocturneModel.presets.contains(model.durationMinutes)
        }
    }

    private var durationSelection: Binding<Int> {
        Binding(
            get: { customDuration ? -1 : model.durationMinutes },
            set: { value in
                customDuration = value == -1
                if value >= 0 { model.durationMinutes = value }
                else if model.durationMinutes == 0 { model.durationMinutes = 90 }
            })
    }

    private var statusText: String {
        if model.isBusy { return L("Activating …", "Wird aktiviert …") }
        guard model.isActive else { return L("Off – Mac sleeps when the lid closes", "Aus – Mac schläft beim Zuklappen") }
        guard let end = model.endDate else { return L("On – stays awake with the lid closed", "Aktiv – bleibt beim Zuklappen wach") }
        return "\(L("On until", "Aktiv bis")) \(end.formatted(date: .omitted, time: .shortened))"
    }

    static func format(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return m == 1 ? L("1 minute", "1 Minute") : "\(m) \(L("minutes", "Minuten"))" }
        if m == 0 { return h == 1 ? L("1 hour", "1 Stunde") : "\(h) \(L("hours", "Stunden"))" }
        return "\(h) h \(m) min"
    }
}
