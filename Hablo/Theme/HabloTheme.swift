import SwiftUI

struct HabloPalette: Equatable {
    let paper: Color
    let ink: Color
    let muted: Color
    let card: Color
    let line: Color
    let accent: Color
    let accentInk: Color
    let bright: Color
    let yellow: Color
    let solid: Color
    let shaky: Color
    let getting: Color

    static let light = HabloPalette(
        paper: Color(red: 0.984, green: 0.957, blue: 0.910),
        ink: Color(red: 0.478, green: 0.0, blue: 0.063),
        muted: Color(red: 0.45, green: 0.28, blue: 0.24),
        card: Color(red: 1.0, green: 0.976, blue: 0.941),
        line: Color(red: 0.478, green: 0.0, blue: 0.063).opacity(0.12),
        accent: Color(red: 0.478, green: 0.0, blue: 0.063),
        accentInk: Color(red: 0.984, green: 0.957, blue: 0.910),
        bright: Color(red: 0.843, green: 0.149, blue: 0.118),
        yellow: Color(red: 0.969, green: 0.710, blue: 0.0),
        solid: Color(red: 0.545, green: 0.039, blue: 0.071),
        shaky: Color(red: 0.843, green: 0.149, blue: 0.118),
        getting: Color(red: 0.72, green: 0.48, blue: 0.0)
    )

    static let dark = HabloPalette(
        paper: Color(red: 0.14, green: 0.07, blue: 0.07),
        ink: Color(red: 0.984, green: 0.957, blue: 0.910),
        muted: Color(red: 0.86, green: 0.75, blue: 0.68),
        card: Color(red: 0.24, green: 0.11, blue: 0.11),
        line: Color(red: 0.984, green: 0.957, blue: 0.910).opacity(0.14),
        accent: Color(red: 0.843, green: 0.149, blue: 0.118),
        accentInk: Color(red: 0.984, green: 0.957, blue: 0.910),
        bright: Color(red: 0.93, green: 0.28, blue: 0.22),
        yellow: Color(red: 0.969, green: 0.710, blue: 0.0),
        solid: Color(red: 0.984, green: 0.957, blue: 0.910),
        shaky: Color(red: 0.93, green: 0.28, blue: 0.22),
        getting: Color(red: 0.969, green: 0.710, blue: 0.0)
    )

    static func resolve(_ scheme: ColorScheme) -> HabloPalette {
        scheme == .dark ? .dark : .light
    }
}

private struct HabloPaletteKey: EnvironmentKey {
    static let defaultValue = HabloPalette.light
}

extension EnvironmentValues {
    var hablo: HabloPalette {
        get { self[HabloPaletteKey.self] }
        set { self[HabloPaletteKey.self] = newValue }
    }
}

enum HabloFont {
    static func title() -> Font { .system(.largeTitle, design: .rounded) }
    static func spanish(_ style: Font.TextStyle) -> Font { .system(style, design: .rounded) }
    static func body() -> Font { .system(.body, design: .rounded) }
}
