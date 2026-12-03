import SwiftUI

/// Restrained dark palette: off-white and grays, one violet accent.
/// Green and red are used only for value up/down arrows.
enum Theme {
    static let background = Color(red: 0.043, green: 0.043, blue: 0.050)  // near-black
    static let backgroundTop = Color(red: 0.067, green: 0.066, blue: 0.080)
    static let card = Color(red: 0.090, green: 0.090, blue: 0.100)
    static let cardRaised = Color(red: 0.140, green: 0.140, blue: 0.155)
    static let text = Color(red: 0.93, green: 0.93, blue: 0.91)            // off-white
    static let muted = Color(red: 0.60, green: 0.60, blue: 0.63)           // softer gray
    static let faint = Color(red: 0.40, green: 0.40, blue: 0.43)
    static let divider = Color(white: 1, opacity: 0.07)
    /// 1 px borders on cards.
    static let hairline = Color(white: 1, opacity: 0.08)

    /// Soft violet #9B8CFF: key numbers, "new" badges, active states, icons.
    static let accent = Color(red: 155 / 255, green: 140 / 255, blue: 1)

    static let up = Color(red: 0.43, green: 0.70, blue: 0.50)     // muted green, arrows only
    static let down = Color(red: 0.80, green: 0.45, blue: 0.45)   // muted red, arrows only

    static let cornerRadius: CGFloat = 16

    /// Very subtle top-to-bottom gradient behind every screen.
    static let backgroundGradient = LinearGradient(colors: [backgroundTop, background],
                                                   startPoint: .top, endPoint: .center)
}
