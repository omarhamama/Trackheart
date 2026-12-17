import SwiftUI

extension Locale {
    /// The user's own locale, but always with the digits 0 to 9. Arabic would otherwise get ٠ to ٩ in
    /// many regions.
    static let app: Locale = {
        var components = Locale.Components(locale: .current)
        components.numberingSystem = Locale.NumberingSystem("latn")
        return Locale(components: components)
    }()
}

extension View {
    /// Sets the app's digits and direction. Sheets do not inherit them, so each one needs this too.
    func appLanguage() -> some View {
        environment(\.locale, .app).environment(\.layoutDirection, .app)
    }
}

extension LayoutDirection {
    /// The direction of the language the app is showing. macOS does not flip the layout by itself when
    /// only this app, and not the whole system, is set to Arabic.
    static let app: LayoutDirection = {
        let language = Locale.Language(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        return language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }()
}
