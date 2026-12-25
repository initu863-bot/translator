import SwiftUI
import TranslatorCore

/// A flat button that shows a soft background under the pointer and while pressed.
struct FlatButtonStyle: ButtonStyle {
    var radius: CGFloat = 7

    func makeBody(configuration: Configuration) -> some View { HoverLabel(configuration: configuration, radius: radius) }

    private struct HoverLabel: View {
        let configuration: Configuration
        let radius: CGFloat
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Theme.ink)
                        .opacity(configuration.isPressed ? 0.12 : isHovered && isEnabled ? 0.06 : 0))
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovered = $0 }
        }
    }
}

struct IconButton: View {
    let icon: Icon
    let label: String
    var color = Theme.secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            IconView(icon: icon).frame(width: 30, height: 30)
        }
        .buttonStyle(FlatButtonStyle())
        .foregroundStyle(color)
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Filled while the window is pinned.
struct PinButton: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button { model.isPinned.toggle() } label: {
            IconView(icon: .pin)
                .frame(width: 30, height: 30)
                .background {
                    if model.isPinned { RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.ink) }
                }
        }
        .buttonStyle(FlatButtonStyle())
        .foregroundStyle(model.isPinned ? Theme.window : Theme.secondary)
        .keyboardShortcut("p", modifiers: .command)
        .accessibilityLabel("Keep on screen")
        .accessibilityValue(model.isPinned ? "On" : "Off")
        .help(model.isPinned ? "Unpin (⌘P)" : "Keep on screen (⌘P)")
    }
}

struct SpeakerButton: View {
    @ObservedObject var model: AppModel
    let language: Language

    var body: some View {
        let isSpeaking = model.speaking == language
        IconButton(
            icon: isSpeaking ? .stop : .speaker,
            label: isSpeaking ? "Stop" : "Play \(language.name)",
            color: Theme.accent(language)
        ) { model.toggleSpeech(language) }
    }
}

struct CopyButton: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button { model.copy() } label: {
            HStack(spacing: 5) {
                IconView(icon: model.showsCopied ? .check : .copy)
                // Both words, so the button keeps its width.
                ZStack(alignment: .leading) {
                    Text("Copied").opacity(model.showsCopied ? 1 : 0)
                    Text("Copy").opacity(model.showsCopied ? 0 : 1)
                }
                .font(Typeface.sansMedium(15))
            }
            .padding(.leading, 6)
            .padding(.trailing, 8)
            .frame(height: 30)
        }
        .buttonStyle(FlatButtonStyle())
        .foregroundStyle(Theme.accent(model.target))
        .keyboardShortcut("c", modifiers: [.command, .shift])
        .accessibilityLabel(model.showsCopied ? "Copied" : "Copy translation")
        .help("Copy translation (⇧⌘C)")
    }
}

/// The direction switch. The names stay put, and the line points to the target language.
struct DirectionSwitch: View {
    let source: Language
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                name(.indonesian)
                DirectionLine(progress: source == .indonesian ? 1 : 0)
                    .frame(height: 22)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: source)
                name(.english)
            }
            .frame(height: 40)
        }
        .buttonStyle(DirectionStyle())
        .keyboardShortcut("d", modifiers: .command)
        .accessibilityLabel("\(source.name) to \(source.other.name). Switch direction")
        .help("Switch direction (⌘D)")
    }

    private func name(_ language: Language) -> some View {
        ZStack {
            Text(language.name).font(Typeface.sansBold(17)).opacity(language == source ? 0 : 1)
            Text(language.name).font(Typeface.sansMedium(17)).opacity(language == source ? 1 : 0)
        }
        .foregroundStyle(Theme.accent(language))
        .fixedSize()
    }

    private struct DirectionStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .contentShape(Rectangle())
                .opacity(configuration.isPressed ? 0.6 : 1)
        }
    }
}

/// 0 points left to Indonesian, 1 points right to English.
struct DirectionLine: View, Animatable {
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let target: Language = progress >= 0.5 ? .english : .indonesian
        Canvas { context, size in
            let middle = size.height / 2
            let radius: CGFloat = 3.5
            let ring = (size.width - 5) + (5 - (size.width - 5)) * progress
            let tip = 2 + (size.width - 4) * progress
            let direction: CGFloat = tip >= ring ? 1 : -1
            let style = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)

            context.stroke(
                Path(ellipseIn: CGRect(x: ring - radius, y: middle - radius, width: radius * 2, height: radius * 2)),
                with: .color(Theme.accent(target.other)), style: style)

            guard abs(tip - ring) > radius else { return }
            let head = min(6, abs(tip - ring) - radius)
            var arrow = Path()
            arrow.move(to: CGPoint(x: ring + direction * radius, y: middle))
            arrow.addLine(to: CGPoint(x: tip, y: middle))
            arrow.move(to: CGPoint(x: tip - direction * head, y: middle - head))
            arrow.addLine(to: CGPoint(x: tip, y: middle))
            arrow.addLine(to: CGPoint(x: tip - direction * head, y: middle + head))
            context.stroke(arrow, with: .color(Theme.accent(target)), style: style)
        }
        .accessibilityHidden(true)
    }
}

/// Auto paste and Auto copy in the footer. Says "on" or "off" as well as showing it.
struct AutoButton: View {
    let name: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 6) {
                ZStack {
                    if isOn {
                        Circle().fill(Theme.ink)
                        Path { path in
                            path.move(to: CGPoint(x: 4.3, y: 7.2))
                            path.addLine(to: CGPoint(x: 6.2, y: 9.1))
                            path.addLine(to: CGPoint(x: 9.8, y: 5.1))
                        }
                        .stroke(Theme.window, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    } else {
                        Circle().inset(by: 1).stroke(Theme.secondary, lineWidth: 1.2)
                    }
                }
                .frame(width: 14, height: 14)
                Text("\(name) \(isOn ? "on" : "off")")
                    .font(isOn ? Typeface.sansBold(14) : Typeface.sans(14))
                    .foregroundStyle(isOn ? Theme.ink : Theme.secondary)
            }
            .padding(.horizontal, 6)
            .frame(height: 30)
        }
        .buttonStyle(FlatButtonStyle())
        .accessibilityLabel(name)
        .accessibilityValue(isOn ? "On" : "Off")
        .help("Turn \(name.lowercased()) \(isOn ? "off" : "on")")
    }
}

struct LinkButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typeface.sansMedium(15))
                .foregroundStyle(Theme.ink)
                .underline(true, color: Theme.secondary)
                .frame(height: 28)
        }
        .buttonStyle(FlatButtonStyle())
    }
}

/// As tall as its content, up to a limit, then it scrolls.
struct CappedScroll<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 1

    var body: some View {
        ScrollView(.vertical) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(max(height, 1), maxHeight))
    }
}

struct Rule: View {
    var body: some View { Theme.line.frame(height: 1) }
}

/// The top of History, Settings and the full dictionary entry.
struct ViewHeader<Trailing: View>: View {
    let title: String
    let back: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                IconButton(icon: .back, label: "Back to translation (⌘[)", color: Theme.ink, action: back)
                    .keyboardShortcut("[", modifiers: .command)
                Text(title)
                    .font(Typeface.sansBold(18))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                trailing
            }
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .padding(.vertical, 10)
            Rule()
        }
    }
}
