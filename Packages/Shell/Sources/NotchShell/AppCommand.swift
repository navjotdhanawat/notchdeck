/// A command of the app that has nothing to do with the deck. In the menu and in Settings, because on a
/// full menu bar the notch hides the menu's icon.
public struct AppCommand {
    let title: String, run: () -> Void
    public init(_ title: String, run: @escaping () -> Void) { self.title = title; self.run = run }
}
