import Foundation

/// What the clipboard holds, reduced to what the rules need.
public struct ClipboardContents {
    public let changeCount: Int
    public let types: Set<String>

    public init(changeCount: Int, types: Set<String>) {
        self.changeCount = changeCount
        self.types = types
    }
}

public enum ClipboardRules {
    /// Added to everything this app copies, so it can recognise its own text.
    public static let ownType = "local.translator.copied"
    /// The marker password managers use, see nspasteboard.org, and an older one from 1Password.
    public static let concealedTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "com.agilebits.onepassword",
    ]

    public static func isConcealed(_ contents: ClipboardContents) -> Bool {
        !contents.types.isDisjoint(with: concealedTypes)
    }

    /// Auto paste takes each clipboard item once, and never a concealed one or the app's own.
    public static func shouldAutoPaste(_ contents: ClipboardContents, lastSeen: Int?) -> Bool {
        contents.changeCount != lastSeen
            && !isConcealed(contents)
            && !contents.types.contains(ownType)
    }
}
