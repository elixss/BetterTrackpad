import AppKit
import GestureCore
import SwiftUI

extension SliderFunction {
    var title: String {
        switch self {
        case .volume: return String(localized: "Volume")
        case .brightness: return String(localized: "Brightness")
        case .media: return String(localized: "Media")
        }
    }

    var symbol: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .media: return "forward.fill"
        }
    }

    var tint: Color {
        switch self {
        case .volume: return Color(red: 0.25, green: 0.88, blue: 0.82)
        case .brightness: return Color(red: 1.0, green: 0.82, blue: 0.2)
        case .media: return Color(red: 0.3, green: 0.85, blue: 0.4)
        }
    }
}

extension GridField.Function {
    var title: String {
        switch self {
        case .action: return String(localized: "Action")
        case .timer: return String(localized: "Timer")
        case .volume, .brightness, .media: return slider?.title ?? ""
        }
    }

    var symbol: String {
        switch self {
        case .action: return "bolt.fill"
        case .timer: return "timer"
        case .volume, .brightness, .media: return slider?.symbol ?? ""
        }
    }

    var tint: Color {
        switch self {
        case .action: return Color(red: 1.0, green: 0.48, blue: 0.2)
        case .timer: return Color(red: 0.72, green: 0.5, blue: 1.0)
        case .volume, .brightness, .media: return slider?.tint ?? .gray
        }
    }
}

extension GridField {
    var title: String { function == .action ? mainAction.title : function.title }

    var accessibilityTitle: String {
        activeLevels.isEmpty ? title : usedStages.map { activeActions[$0].title }.formatted(.list(type: .and))
    }
}

/// Zeigt, wie ausgereift etwas ist.
struct MaturityBadge: View {
    var text: LocalizedStringKey
    var tint: Color

    var body: some View {
        Text(text).font(.caption.bold()).textCase(.uppercase)
            .foregroundStyle(.white)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(tint.opacity(0.45), in: Capsule())
            .fixedSize()
    }
}

/// Symbol einer Aktion; bei „App öffnen“ das echte App-Symbol.
struct MacroIcon: View {
    var macro: MacroAction
    var size: CGFloat

    var body: some View {
        if macro.kind == .openApp, !macro.parameter.isEmpty {
            Image(nsImage: NSWorkspace.shared.icon(forFile: macro.parameter))
                .resizable()
                .frame(width: size * 1.3, height: size * 1.3)
        } else {
            Image(systemName: macro.kind.symbol).font(.system(size: size, weight: .semibold))
        }
    }
}
