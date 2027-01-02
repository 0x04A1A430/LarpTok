import SwiftUI

private enum LTTabOrder {
    static let types = ["0", "6", "2", "3", "4"]
    static let initial = types.joined(separator: ",")

    static func indices(_ order: String) -> [Int] {
        let keys = order.components(separatedBy: ",")
        guard keys.count == types.count, Set(keys) == Set(types) else { return Array(types.indices) }
        return keys.compactMap { types.firstIndex(of: $0) }
    }
}

struct LTTabItems: View {
    let options: [LTOption]
    let text: LTLabels
    @AppStorage("larptok.glass.order") private var order = LTTabOrder.initial

    private func move(_ indices: [Int], from position: Int, to target: Int) {
        guard indices.indices.contains(target), position != target else { return }
        var reordered = indices
        let item = reordered.remove(at: position)
        reordered.insert(item, at: target)
        order = reordered.map { LTTabOrder.types[$0] }.joined(separator: ",")
    }

    private func row(_ option: LTOption, position: Int, indices: [Int]) -> some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(indices.indices, id: \.self) { target in
                    Button(text("Позиция ", "Position ") + String(target + 1)) {
                        move(indices, from: position, to: target)
                    }
                    .disabled(target == position)
                }
            } label: {
                Text(String(position + 1)).font(.body.weight(.semibold)).monospacedDigit()
                    .frame(width: 44, height: 44)
                    .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(text("Изменить позицию", "Change position") + " · " + option.title)
            .accessibilityValue(String(position + 1))
            LTOptionSwitch(option: option)
        }
    }

    var body: some View {
        let indices = LTTabOrder.indices(order)
        return Section(header: LTSectionHeading(title: text("Порядок вкладок", "Tab order")),
                       footer: Text(text("Нажмите номер и выберите новое место. Скрытые вкладки сохраняют свою позицию.",
                                         "Tap a number to choose a new position. Hidden tabs keep their place."))) {
            ForEach(indices, id: \.self) { index in
                if options.indices.contains(index), let position = indices.firstIndex(of: index) {
                    row(options[index], position: position, indices: indices)
                }
            }
            Button(text("Вернуть исходный порядок", "Restore default order")) {
                order = LTTabOrder.initial
            }
            .disabled(order == LTTabOrder.initial)
        }
        .onChange(of: order) { _ in
            NotificationCenter.default.post(name: Notification.Name("LarpTokGlassStyleChanged"), object: nil)
        }
    }
}

private struct LTBarStyle: Equatable {
    var width = 0.766
    var height = 50.0
    var lift = 0.0
    var fade = 0.85
    var tint = 0.18
    var highlight = 0.24
    var border = true
    var compact = true

    func capsuleWidth(_ available: CGFloat, count: Int) -> CGFloat {
        let slots = CGFloat(count)
        let inset = min(4, max(0, (available - 44 * slots) / 2))
        let limit = compact && count < 5 ? slots * 62 + 2 * inset : 390
        let desired = min(available - 12, limit, available * CGFloat(width))
        return max(0, min(available, max(slots * 44 + 2 * inset, desired)))
    }
}

struct LTTabEditor: View {
    let text: LTLabels
    @AppStorage("larptok.glass.width") private var width = 0.766
    @AppStorage("larptok.glass.height") private var height = 50.0
    @AppStorage("larptok.glass.lift") private var lift = 0.0
    @AppStorage("larptok.glass.fade") private var fade = 0.85
    @AppStorage("larptok.glass.tint") private var tint = 0.18
    @AppStorage("larptok.glass.highlight") private var highlight = 0.24
    @AppStorage("larptok.glass.border") private var border = true
    @AppStorage("larptok.glass.compact") private var compact = true
    @AppStorage("larptok.glass.enabled") private var enabled = true
    @AppStorage("larptok.glass.color") private var color = 0xffffff
    @Environment(\.verticalSizeClass) private var verticalSize

    private var style: LTBarStyle {
        LTBarStyle(width: width, height: height, lift: lift, fade: fade, tint: tint, highlight: highlight,
                   border: border, compact: compact)
    }

    private func preset(_ name: String, _ value: LTBarStyle) -> some View {
        let selected = style == value
        return Button {
            width = value.width
            height = value.height
            lift = value.lift
            fade = value.fade
            tint = value.tint
            highlight = value.highlight
            border = value.border
            compact = value.compact
        } label: {
            Text(name).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Color.primary.opacity(selected ? 0.11 : 0.045), in: Capsule())
                .frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func adjustment(_ title: String, _ binding: Binding<Double>, in range: ClosedRange<Double>,
                            step: Double, percent: Bool = false) -> some View {
        let value = binding.wrappedValue
        let label = percent ? value.formatted(.percent.precision(.fractionLength(0...1))) :
            value.formatted(.number.precision(.fractionLength(0))) + text(" пт", " pt")
        return VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer()
                Text(label).font(.subheadline.weight(.medium)).monospacedDigit()
                    .foregroundColor(.secondary).fixedSize(horizontal: true, vertical: false)
            }
            .accessibilityHidden(true)
            Slider(value: binding, in: range, step: step)
                .accessibilityLabel(title).accessibilityValue(label)
        }
        .padding(.vertical, 5)
    }

    var body: some View {
        VStack(spacing: 0) {
            LTBarSample(text: text, style: style)
                .frame(height: verticalSize == .compact ? 136 : 162)
                .padding(.horizontal, 16).padding(.top, 8)
            Form {
                Section(header: LTSectionHeading(title: text("Стиль", "Style"))) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            preset(text("Классика", "Classic"), LTBarStyle())
                            preset(text("Мини", "Mini"), LTBarStyle(width: 0.64, height: 44, lift: -4,
                                                                    tint: 0.12, border: false))
                            preset(text("Контраст", "Contrast"), LTBarStyle(width: 0.9, height: 56, lift: 4,
                                                                             tint: 0.55, highlight: 0.4,
                                                                             compact: false))
                        }
                    }
                    if !enabled {
                        Text(text("Чтобы увидеть изменения в ленте, включите плавающую панель.",
                                  "Turn on the floating bar to see these changes in the feed."))
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }
                Section(header: LTSectionHeading(title: text("Размер и положение", "Size and position")),
                        footer: Text(text("При четырёх вкладках или меньше компактная панель сужается. Для каждой кнопки остаётся не менее 44 пт.",
                                          "With four tabs or fewer, the compact bar narrows. Each button keeps at least 44 pt."))) {
                    adjustment(text("Ширина", "Width"), $width, in: 0.62...0.95, step: 0.001, percent: true)
                    adjustment(text("Высота", "Height"), $height, in: 44...60, step: 1)
                    adjustment(text("Сдвиг вверх", "Vertical offset"), $lift, in: -8...12, step: 1)
                    Toggle(text("Компактная панель", "Compact bar"), isOn: $compact)
                }
                Section(header: LTSectionHeading(title: text("Стекло", "Glass"))) {
                    ColorPicker(text("Цвет подсветки", "Highlight color"), selection: Binding(
                        get: { LTPalette.rgb(color) },
                        set: { if let rgb = LTPalette.components($0) { color = rgb } }
                    ), supportsOpacity: false)
                    adjustment(text("Размытие к нижнему краю", "Bottom blur"), $fade, in: 0...1, step: 0.05, percent: true)
                    adjustment(text("Затемнение", "Dimming"), $tint, in: 0...0.75, step: 0.01, percent: true)
                    adjustment(text("Подсветка вкладки", "Tab highlight"), $highlight, in: 0...0.5, step: 0.01, percent: true)
                    Toggle(text("Контур", "Outline"), isOn: $border)
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(text("Вид панели", "Bar appearance"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: style) { _ in
            NotificationCenter.default.post(name: Notification.Name("LarpTokGlassStyleChanged"), object: nil)
        }
        .onChange(of: color) { _ in
            NotificationCenter.default.post(name: Notification.Name("LarpTokGlassStyleChanged"), object: nil)
        }
    }
}

private struct LTBarSample: View {
    let text: LTLabels
    let style: LTBarStyle
    @AppStorage("larptok.tabs.home") private var hideHome = false
    @AppStorage("larptok.tabs.friends") private var hideFriends = false
    @AppStorage("larptok.tabs.create") private var hideCreate = false
    @AppStorage("larptok.tabs.inbox") private var hideInbox = false
    @AppStorage("larptok.tabs.profile") private var hideProfile = false
    @AppStorage("larptok.glass.order") private var order = LTTabOrder.initial
    @AppStorage("larptok.glass.color") private var color = 0xffffff
    @AppStorage("larptok.glass.light") private var light = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected = 0
    @Namespace private var selection

    private var names: [String] {
        [text("Лента", "Feed"), text("Друзья", "Friends"), text("Пост", "Post"),
         text("Чаты", "Inbox"), text("Я", "Me")]
    }

    private var visibility: [Binding<Bool>] {
        [$hideHome, $hideFriends, $hideCreate, $hideInbox, $hideProfile]
    }

    private func restore(_ indices: [Int]) {
        let bindings = visibility
        for index in indices { bindings[index].wrappedValue = false }
        NotificationCenter.default.post(name: Notification.Name("LarpTokGlassChanged"), object: nil)
    }

    private var tabs: [Int] {
        let hidden = [hideHome, hideFriends, hideCreate, hideInbox, hideProfile]
        return LTTabOrder.indices(order).filter { !hidden[$0] }
    }

    private func header(_ indices: [Int]) -> some View {
        let hidden = LTTabOrder.indices(order).filter { !indices.contains($0) }
        let titles = names
        return HStack {
            Text(text("Вкладки", "Tabs") + "  " + String(indices.count) + " / 5")
                .font(.subheadline.weight(.semibold)).monospacedDigit()
            Spacer()
            if !hidden.isEmpty {
                Menu {
                    ForEach(hidden, id: \.self) { index in
                        Button(titles[index]) { restore([index]) }
                    }
                    if hidden.count > 1 {
                        Button(text("Вернуть все", "Restore all")) { restore(hidden) }
                    }
                } label: {
                    Text(text("Вернуть", "Restore")).font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.white.opacity(0.16), in: Capsule())
                        .frame(minHeight: 44)
                }
            }
        }
        .foregroundColor(.white).frame(minHeight: 44).padding(.horizontal, 16).padding(.top, 6)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var lowPower: Bool {
        let process = ProcessInfo.processInfo
        return light || process.isLowPowerModeEnabled ||
            process.thermalState == .serious || process.thermalState == .critical
    }

    private var usesNativeGlass: Bool {
        if lowPower || reduceTransparency { return false }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    private var legacyBackdrop: some View {
        let opacity = contrast == .increased ? max(0.58, style.tint) : style.tint
        return Capsule().fill(.ultraThinMaterial)
            .environment(\.colorScheme, .dark)
            .overlay(Capsule().fill(Color(white: 0.08).opacity(opacity)))
    }

    @ViewBuilder private var glassBackdrop: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let effect: Glass = style.tint > 0.001 ? .regular.tint(Color.black.opacity(style.tint)) : .regular
            Color.clear.glassEffect(effect, in: Capsule())
        } else {
            legacyBackdrop
        }
        #else
        legacyBackdrop
        #endif
    }

    @ViewBuilder private var backdrop: some View {
        if usesNativeGlass {
            glassBackdrop
        } else if lowPower || reduceTransparency {
            Capsule().fill(Color(white: 0.08))
        } else {
            legacyBackdrop
        }
    }

    private func bar(_ indices: [Int], width: CGFloat) -> some View {
        let titles = names
        let active = indices.contains(selected) ? selected : (indices.first ?? 0)
        let highlight = contrast == .increased ? max(0.3, style.highlight) : style.highlight
        return HStack(spacing: 0) {
            ForEach(indices, id: \.self) { index in
                Button {
                    withAnimation(reduceMotion || lowPower ? nil : .easeInOut(duration: 0.18)) { selected = index }
                } label: {
                    Text(titles[index]).font(.caption.weight(active == index ? .bold : .medium))
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .foregroundColor(.white.opacity(active == index ? 1 : 0.88))
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .frame(maxWidth: 60, maxHeight: .infinity)
                        .background {
                            if active == index {
                                Capsule().fill(LTPalette.rgb(color).opacity(highlight))
                                    .matchedGeometryEffect(id: "selection", in: selection)
                            }
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active == index ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(width: style.capsuleWidth(width, count: indices.count), height: CGFloat(style.height))
        .background(backdrop)
        .overlay {
            if (style.border && !usesNativeGlass) || contrast == .increased {
                Capsule().strokeBorder(Color.white.opacity(contrast == .increased ? 0.55 : 0.23),
                                       lineWidth: contrast == .increased ? 1 : 0.8)
            }
        }
        // Same 83 pt host and 34 pt bottom safe area as the reference layout.
        .padding(.bottom, CGFloat(min(83 - style.height, 49 + style.lift - style.height / 2)))
    }

    var body: some View {
        let indices = tabs
        return GeometryReader { bounds in
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color(red: 0.04, green: 0.25, blue: 0.30),
                                        Color(red: 0.06, green: 0.07, blue: 0.12),
                                        Color(red: 0.49, green: 0.09, blue: 0.22)],
                               startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.black.opacity(0.48), .clear, .black.opacity(0.25)],
                               startPoint: .top, endPoint: .bottom)
                if !lowPower && !reduceTransparency && !usesNativeGlass && style.fade > 0 && !indices.isEmpty {
                    Rectangle().fill(.ultraThinMaterial)
                        .mask(LinearGradient(colors: [.clear, .black.opacity(style.fade)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(height: 83).allowsHitTesting(false)
                }
                header(indices)
                if indices.isEmpty {
                    Button(text("Показать все вкладки", "Show all tabs")) {
                        restore(Array(LTTabOrder.types.indices))
                    }
                    .buttonStyle(.borderedProminent).padding(.bottom, 26)
                } else {
                    bar(indices, width: bounds.size.width)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(text("Предпросмотр панели", "Bar preview"))
        }
    }
}
