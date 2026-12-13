import SwiftUI

/// Schalter „Zugeklappt wach bleiben" = System-Ruhezustand aus (`pmset -a disablesleep 1`).
/// Zustand kommt live aus `pmset -g` (PanelState.sleepDisabled), nie nur aus dem Schalter.
struct SleepSection: View {
    @ObservedObject var state: PanelState
    /// false beim Rendern (ImageRenderer zeichnet keinen nativen Schalter) → statisches Abbild.
    var interactive = true
    /// Aktueller Verbrauch des Macs (aus dem Akku-Sensor) – zeigt, was „wach bleiben" gerade kostet.
    var watts: Double? = nil
    @Environment(\.palette) private var palette

    var body: some View {
        let off = state.sleepDisabled == true
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    RingBadge(icon: off ? "sun.max.fill" : "moon.zzz.fill",
                              tint: off ? palette.orange : palette.indigo, value: nil)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: tr("Zugeklappt wach bleiben", "Stay awake when closed")).font(Fonts.title)
                        Text(verbatim: subtitle)
                            .font(Fonts.small)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 4)
                    if state.sleepBusy {
                        ProgressView().controlSize(.small)
                    }
                    toggle(isOn: off)
                }
                if off {
                    Label {
                        Text(verbatim: tr("Läuft auch im Rucksack weiter – Hitze! Vor dem Einpacken ausschalten.",
                                          "Keeps running in your bag too – it gets hot! Turn off before packing."))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.orange)
                    }
                    .font(Fonts.small)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                if let error = state.sleepError {
                    Text(verbatim: error)
                        .font(Fonts.small)
                        .foregroundStyle(palette.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .help(tr("Schaltet den Ruhezustand des Macs um (pmset disablesleep). Fragt nach dem Admin-Passwort.",
                 "Toggles the Mac’s system sleep (pmset disablesleep). Asks for your admin password."))
    }

    @ViewBuilder
    private func toggle(isOn: Bool) -> some View {
        if interactive {
            Toggle(isOn: Binding(get: { isOn }, set: { state.onSetSleepDisabled($0) })) {
                Text(verbatim: tr("Zugeklappt wach bleiben", "Stay awake when closed"))
            }
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(palette.orange)
            .disabled(state.sleepBusy || state.sleepDisabled == nil)
        } else {
            // Abbild des kleinen macOS-Schalters für --render.
            Capsule()
                .fill(isOn ? AnyShapeStyle(palette.orange) : AnyShapeStyle(palette.track))
                .frame(width: 26, height: 15)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(Color.white).shadow(radius: 0.5).padding(1.5)
                }
        }
    }

    private var subtitle: String {
        switch state.sleepDisabled {
        case true?:
            let off = tr("Ruhezustand aus", "System sleep off")
            guard let watts else { return off }
            return off + " · " + tr("zieht \(Format.watts(watts))", "drawing \(Format.watts(watts))")
        case false?: return tr("Ruhezustand normal", "System sleep normal")
        case nil: return tr("Zustand unbekannt", "State unknown")
        }
    }
}
