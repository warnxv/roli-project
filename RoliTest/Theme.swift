import SwiftUI

/// Monochrome palette. Green and red are used only for value up/down arrows.
enum Theme {
    static let background = Color(red: 0.043, green: 0.043, blue: 0.047)  // near-black
    static let card = Color(red: 0.11, green: 0.11, blue: 0.118)           // slightly lighter gray
    static let cardRaised = Color(red: 0.155, green: 0.155, blue: 0.165)
    static let text = Color(red: 0.93, green: 0.93, blue: 0.91)           // off-white
    static let muted = Color(red: 0.60, green: 0.60, blue: 0.62)          // softer gray
    static let faint = Color(red: 0.42, green: 0.42, blue: 0.44)
    static let divider = Color(white: 1, opacity: 0.07)

    static let up = Color(red: 0.43, green: 0.70, blue: 0.50)     // muted green, arrows only
    static let down = Color(red: 0.80, green: 0.45, blue: 0.45)   // muted red, arrows only

    static let cornerRadius: CGFloat = 14
}
