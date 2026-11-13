import Foundation

/// Zwei Sprachen, eine Zeile pro Text: Deutsch, wenn die bevorzugte Systemsprache
/// Deutsch ist, sonst Englisch.
let isGerman = Locale.preferredLanguages.first?.hasPrefix("de") ?? false

func L(_ en: String, _ de: String) -> String { isGerman ? de : en }
