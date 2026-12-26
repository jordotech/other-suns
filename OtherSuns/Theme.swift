import SwiftUI

/// The colors of everything the app draws over the sky, whichever sky (`Look`) is under it.
enum Controls: String, CaseIterable {
    case midnight, mono

    var label: String { self == .midnight ? "Midnight" : "Mono" }
    var blurb: String {
        self == .midnight ? "Purple and pink buttons and menus." : "Black and white buttons and menus. The stars and planets keep their colors."
    }
}

/// The controls' colors: Midnight Neon, from Orrery/index.html, or black and white. Only colors differ between the two.
/// Views that read one are redrawn when `controls` changes. What is in the sky itself is `World`.
@MainActor
enum Theme {
    @Observable @MainActor
    final class Choice {
        static let key = "controls"
        var controls = Controls(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .midnight {
            didSet { UserDefaults.standard.set(controls.rawValue, forKey: Self.key) }
        }
    }
    static let choice = Choice()
    static var mono: Bool { choice.controls == .mono }

    static var void: Color { pick(0x0E0A1F, 0x000000) }
    static var surface: Color { pick(0x181230, 0x111111) }
    static var ink: Color { pick(0xF4F0FF, 0xFFFFFF) }
    static var dim: Color { pick(0xA79DCC, 0xC5C5C5) }
    static var pink: Color { pick(0xFF2E93, 0xFFFFFF) }
    static var turquoise: Color { pick(0x19E3D0, 0xFFFFFF) }
    static var purple: Color { pick(0x8B5CF6, 0xFFFFFF) }
    static var orbit: Color { pick(0x4A3A8C, 0x7C7C7C) }
    /// Buttons over the sky: a quiet purple tint, as the web's pill buttons.
    static var button: Color { purple.opacity(0.15) }

    private static func pick(_ midnight: UInt32, _ mono: UInt32) -> Color { Color(hex: self.mono ? mono : midnight) }
}

/// Colors of things in the sky, the same under any controls.
enum World {
    static let light = Color(hex: 0xF4F0FF)
    static let dim = Color(hex: 0xA79DCC)
    static let pink = Color(hex: 0xFF2E93)
    static let turquoise = Color(hex: 0x19E3D0)
    static let purple = Color(hex: 0x8B5CF6)
    static let zone = Color(hex: 0x19E3D0, opacity: 0x22 / 255)
}

/// The app's switches. White on would hide the system's white knob, so in Mono the knob is black.
struct ControlsToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        if Theme.mono {
            HStack {
                configuration.label
                Spacer()
                MonoSwitch(isOn: configuration.$isOn).fixedSize()
                    .padding(.vertical, -6) // so the row is as tall as with the system's own
            }
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        } else {
            Toggle(configuration).toggleStyle(.switch).tint(Theme.pink)
        }
    }
}

private struct MonoSwitch: UIViewRepresentable {
    @Binding var isOn: Bool

    func makeUIView(context: Context) -> UISwitch {
        let view = UISwitch()
        view.onTintColor = .white
        view.addAction(UIAction { [coordinator = context.coordinator] action in
            coordinator.isOn.wrappedValue = (action.sender as! UISwitch).isOn
        }, for: .valueChanged)
        return view
    }

    func updateUIView(_ view: UISwitch, context: Context) {
        context.coordinator.isOn = $isOn
        if view.isOn != isOn { view.setOn(isOn, animated: true) }
        view.thumbTintColor = isOn ? .black : nil
    }

    func makeCoordinator() -> Coordinator { Coordinator(isOn: $isOn) }

    @MainActor final class Coordinator {
        var isOn: Binding<Bool>
        init(isOn: Binding<Bool>) { self.isOn = isOn }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}
