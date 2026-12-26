import GestureCore
import SwiftUI

struct HUDView: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        ZStack {
            if let content = model.content {
                view(for: content)
                    .scaleEffect(model.isVisible ? 1 : 0.8)
                    .offset(y: model.isVisible ? 0 : 24)
                    .opacity(model.isVisible ? 1 : 0)
            }
        }
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .foregroundStyle(.white)
        .environment(\.glassTransparency, model.transparency)
    }

    @ViewBuilder
    private func view(for content: HUDModel.Content) -> some View {
        switch content {
        case .level(let function, let value):
            capsule {
                Image(systemName: levelSymbol(function, value))
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 32)
                LevelBar(value: value, tint: function.tint)
                    .frame(width: 210, height: 8)
                number("\(Int((value * 100).rounded()))")
                    .frame(width: 38, alignment: .trailing)
            }
        case .seek(let title, let position, let duration):
            VStack(spacing: 8) {
                if let title, !title.isEmpty {
                    Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                }
                HStack(spacing: 12) {
                    number(Self.time(position))
                    LevelBar(value: duration > 0 ? position / duration : 0, tint: SliderFunction.media.tint)
                        .frame(height: 8)
                    number(Self.time(duration)).opacity(0.65)
                }
            }
            .frame(width: 380)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .floatingGlass(cornerRadius: 28)
        case .skip(let steps):
            capsule {
                Image(systemName: "backward.fill").opacity(steps < 0 ? 1 : 0.35)
                number(steps == 0 ? String(localized: "media.skip", defaultValue: "Skip") : (steps > 0 ? "+\(steps)" : "\(steps)"))
                    .frame(minWidth: 70)
                Image(systemName: "forward.fill").opacity(steps > 0 ? 1 : 0.35)
            }
            .font(.system(size: 18, weight: .semibold))
        case .grid(let layout, let size, let selected, let press):
            let current = layout.fields.first { $0.id == selected }
            let pending = layout.fields.first { $0.id == model.hold?.field }
            GridPopup(
                layout: layout, size: size, feed: model.feed, selected: selected, press: press,
                isConfirming: model.isConfirming, hold: model.hold,
                caption: pending.map { String(localized: "Keep holding for \(title($0, press))") } ?? current.map { caption($0, press) } ?? press.presetName ?? String(localized: "Cancel"),
                isDimmed: current == nil && pending == nil && press.presetName == nil, isChoosing: true)
        case .preset(let name, let layout, let size):
            GridPopup(layout: layout, size: size, feed: model.feed, caption: name)
        case .timer(let hours, let minutes):
            HStack(spacing: 22) {
                Image(systemName: "timer").font(.system(size: 26, weight: .semibold))
                dialValue(hours, unit: "h", symbol: "arrow.up")
                dialValue(minutes, unit: "min", symbol: "arrow.right")
            }
            .padding(.horizontal, 28)
            .frame(height: 84)
            .floatingGlass(cornerRadius: 28)
        case .notice(let symbol, let text):
            capsule {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                Text(text).font(.system(size: 14, weight: .medium))
            }
        }
    }

    /// Was hier käme, auch wenn das Feld beim jetzigen Druck keine eigene Aktion hat.
    private func title(_ field: GridField, _ press: GridPress) -> String {
        field.function == .action ? field.nearestAction(to: press.level).title : field.title
    }

    /// Auf dieser Stufe liegt vielleicht nichts, dann hilft festeres Drücken.
    private func caption(_ field: GridField, _ press: GridPress) -> String {
        if let action = field.action(at: press.level, startsWithClick: press.startsWithClick) { return action.title }
        guard let next = field.usedStages.first(where: { $0 > press.level }) else { return field.title }
        return String(localized: "Press harder for \(field.activeActions[next].title)")
    }

    private func capsule(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 12) { content() }
            .padding(.horizontal, 22)
            .frame(height: 56)
            .floatingGlass(cornerRadius: 28)
    }

    /// Der Pfeil zeigt, in welche Richtung der Wert steigt.
    private func dialValue(_ value: Int, unit: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold)).opacity(0.5)
            Text(verbatim: "\(value)")
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .frame(width: 46, alignment: .trailing)
            Text(unit).font(.system(size: 15, weight: .medium)).opacity(0.65)
        }
        .opacity(value == 0 ? 0.55 : 1)
    }

    private func number(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
    }

    private func levelSymbol(_ function: SliderFunction, _ value: Double) -> String {
        guard function == .volume else { return value < 0.35 ? "sun.min.fill" : "sun.max.fill" }
        switch value {
        case ...0: return "speaker.slash.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    static func time(_ seconds: Double) -> String {
        let total = Int(seconds)
        let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, rest)
            : String(format: "%d:%02d", minutes, rest)
    }
}

private struct LevelBar: View {
    var value: Double
    var tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule()
                    .fill(.white)
                    .frame(width: max(proxy.size.width * min(max(value, 0), 1), value > 0 ? 8 : 0))
                    .shadow(color: tint.opacity(0.9), radius: 6)
            }
        }
    }
}

/// Kleines Abbild des Trackpads: zeigt, wo der Finger liegt und welches Feld er trifft.
private struct GridPopup: View {
    var layout: GridLayout
    var size: TrackpadSize
    var feed: TouchFeed
    var selected: UUID?
    var press = GridPress()
    var isConfirming = false
    var hold: HUDModel.Hold?
    var caption: String
    /// Loslassen tut gerade nichts.
    var isDimmed = false
    /// Es wird gerade gewählt, nicht nur gezeigt.
    var isChoosing = false

    /// Viele Spalten brauchen mehr Platz, sonst passen die Symbole nicht.
    private var width: CGFloat { layout.columns > 6 || layout.rows > 5 ? 320 : 230 }

    var body: some View {
        let board = CGSize(width: width, height: width * size.height / size.width)
        let metrics = GridMetrics(layout: layout, size: board)
        VStack(spacing: 8) {
            ZStack(alignment: .topLeading) {
                ForEach(layout.fields) { field in
                    let frame = metrics.frame(of: field.area)
                    let isSelected = field.id == selected
                    ZStack {
                        if isSelected {
                            SelectionLens(cornerRadius: 11)
                            if let hold, hold.field == nil { HoldProgress(duration: hold.duration).id(hold.id) }
                        } else {
                            background(isDirect: isDirect(field))
                            if let hold, hold.field == field.id {
                                HoldProgress(duration: hold.duration).id(hold.id)
                            }
                        }
                        icon(field).opacity(opacity(field))
                    }
                    .frame(width: frame.width, height: frame.height)
                    .scaleEffect(isSelected && isConfirming ? 1.1 : 1)
                    .offset(x: frame.minX, y: frame.minY)
                }
            }
            .frame(width: board.width, height: board.height, alignment: .topLeading)
            .overlay { TouchDots(feed: feed, style: .ring) }
            // Der Platz bleibt auch bei Feldern ohne Stufen, sonst springt die Höhe.
            if press.mode != .off, press.presetName == nil,
               layout.fields.contains(where: { !$0.activeLevels.isEmpty }) {
                levels.frame(height: 24)
            }
            let marks = press.marks(for: selected, in: layout)
            if press.mode == .clicks, marks.count > 1 {
                ClickStageBar(feed: feed).frame(width: width - 12, height: ClickStageBar.height)
            } else if press.mode == .grams, !marks.isEmpty {
                PressureMeter(feed: feed, thresholds: marks, maximum: GridField.maximumLevelPressure)
                    .frame(width: width - 12, height: PressureMeter.height)
            }
            Text(caption)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: width)
                .opacity(isDimmed ? 0.6 : 1)
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .floatingGlass(cornerRadius: 26)
    }

    /// Ob Loslassen hier etwas auslöst. Regler, Timer und Felder ohne Aktion bei diesem Druck
    /// beginnen erst, wenn man auf ihnen bleibt.
    private func isDirect(_ field: GridField) -> Bool {
        guard isChoosing else { return true }
        guard field.function == .action else { return false }
        return press.presetName == nil
            || field.action(at: press.level, startsWithClick: press.startsWithClick) != nil
    }

    @ViewBuilder
    private func background(isDirect: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        if isDirect {
            shape.fill(.white.opacity(0.14))
        } else {
            shape.strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
    }

    @ViewBuilder
    private func icon(_ field: GridField) -> some View {
        // Das gewählte Feld zeigt, was beim jetzigen Druck käme.
        if press.presetName != nil || field.id == selected,
           let action = field.action(at: press.level, startsWithClick: press.startsWithClick) {
            MacroIcon(macro: action, size: 13)
                .id(action.id)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
        } else {
            FieldIcon(field: field, size: 13)
        }
    }

    private func opacity(_ field: GridField) -> Double {
        if field.id == selected, field.function == .action,
           field.action(at: press.level, startsWithClick: press.startsWithClick) == nil { return 0.45 }
        if field.id == selected || field.id == hold?.field { return 1 }
        guard isDirect(field) else { return 0.4 }
        return press.presetName != nil || selected == nil && !isDimmed ? 1 : 0.65
    }

    /// Was auf dem gewählten Feld bei anderem Druck käme.
    private var levels: some View {
        let field = layout.fields.first { $0.id == selected }
        let actions = field.map { $0.activeLevels.isEmpty ? [] : $0.activeActions } ?? []
        return HStack(spacing: 6) {
            // Was sich gerade nicht auslösen lässt, fehlt.
            ForEach(
                Array(actions.enumerated()).filter { $0.element.kind != .nothing && !(press.startsWithClick && $0.offset == 0) },
                id: \.offset
            ) { index, action in
                MacroIcon(macro: action, size: 12)
                    .opacity(index == press.level ? 1 : 0.55)
                    .frame(width: 38, height: 24)
                    .background(
                        index == press.level ? Color.accentColor : .white.opacity(0.1), in: Capsule())
            }
        }
    }
}

/// Füllt das Feld, bis Halten seine Aktion auslöst.
private struct HoldProgress: View {
    var duration: Double
    @State private var isFull = false

    var body: some View {
        Rectangle().fill(.white.opacity(0.35))
            .scaleEffect(x: isFull ? 1 : 0, anchor: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .onAppear { withAnimation(.linear(duration: duration)) { isFull = true } }
    }
}

struct SelectionLens: View {
    /// Konzentrisch zur Fläche darum: deren Radius minus Abstand.
    var cornerRadius: CGFloat = 22

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(LinearGradient(
                colors: [.accentColor, .accentColor.opacity(0.75)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.65), .white.opacity(0.1)],
                    startPoint: .top, endPoint: .bottom)))
            .shadow(color: .accentColor.opacity(0.6), radius: 12)
    }
}
