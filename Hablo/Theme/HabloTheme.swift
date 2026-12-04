import SwiftUI

struct HabloPalette: Equatable {
    let paper: Color
    let ink: Color
    let muted: Color
    let card: Color
    let line: Color
    let accent: Color
    let accentInk: Color
    let solid: Color
    let shaky: Color
    let getting: Color

    static let light = HabloPalette(
        paper: Color(red: 0.965, green: 0.945, blue: 0.910),
        ink: Color(red: 0.122, green: 0.102, blue: 0.090),
        muted: Color(red: 0.42, green: 0.37, blue: 0.32),
        card: Color(red: 0.992, green: 0.980, blue: 0.957),
        line: Color(red: 0.122, green: 0.102, blue: 0.090).opacity(0.10),
        accent: Color(red: 0.243, green: 0.361, blue: 0.290),
        accentInk: Color(red: 0.965, green: 0.945, blue: 0.910),
        solid: Color(red: 0.243, green: 0.361, blue: 0.290),
        shaky: Color(red: 0.545, green: 0.337, blue: 0.227),
        getting: Color(red: 0.545, green: 0.455, blue: 0.255)
    )

    static let dark = HabloPalette(
        paper: Color(red: 0.11, green: 0.105, blue: 0.098),
        ink: Color(red: 0.95, green: 0.93, blue: 0.89),
        muted: Color(red: 0.72, green: 0.68, blue: 0.62),
        card: Color(red: 0.16, green: 0.155, blue: 0.145),
        line: Color.white.opacity(0.10),
        accent: Color(red: 0.62, green: 0.75, blue: 0.64),
        accentInk: Color(red: 0.10, green: 0.12, blue: 0.10),
        solid: Color(red: 0.62, green: 0.75, blue: 0.64),
        shaky: Color(red: 0.86, green: 0.62, blue: 0.48),
        getting: Color(red: 0.86, green: 0.76, blue: 0.50)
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
    static func title() -> Font { .system(.largeTitle, design: .serif) }
    static func spanish(_ style: Font.TextStyle) -> Font { .system(style, design: .serif) }
    static func body() -> Font { .system(.body, design: .default) }
}
