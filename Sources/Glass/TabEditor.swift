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

    private func move(_ indices: [Int], from position: Int, by offset: Int) {
        let target = position + offset
        guard indices.indices.contains(target) else { return }
        var reordered = indices
        reordered.swapAt(position, target)
        order = reordered.map { LTTabOrder.types[$0] }.joined(separator: ",")
    }

    private func row(_ option: LTOption, position: Int, indices: [Int]) -> some View {
        HStack(spacing: 10) {
            Menu {
                Button(text("Выше", "Move up")) { move(indices, from: position, by: -1) }
                    .disabled(position == 0)
                Button(text("Ниже", "Move down")) { move(indices, from: position, by: 1) }
                    .disabled(position == indices.count - 1)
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
                       footer: Text(text("Нажмите номер, чтобы сдвинуть вкладку. Переключатель скрывает её с панели.",
                                         "Tap a number to move a tab. Turn on its switch to hide it."))) {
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
    var tint = 0.18
    var highlight = 0.24
    var border = true
    var compact = true

    func capsuleWidth(_ available: CGFloat, count: Int) -> CGFloat {
        let slots = CGFloat(count)
        let limit = compact && count < 5 ? slots * 62 + 8 : 390
        let desired = min(available - 12, limit, available * CGFloat(width))
        return max(0, min(available, max(slots * 44 + 8, desired)))
    }
}

struct LTTabEditor: View {
    let text: LTLabels
    @AppStorage("larptok.glass.width") private var width = 0.766
    @AppStorage("larptok.glass.height") private var height = 50.0
    @AppStorage("larptok.glass.lift") private var lift = 0.0
    @AppStorage("larptok.glass.tint") private var tint = 0.18
    @AppStorage("larptok.glass.highlight") private var highlight = 0.24
    @AppStorage("larptok.glass.border") private var border = true
    @AppStorage("larptok.glass.compact") private var compact = true
    @AppStorage("larptok.glass.enabled") private var enabled = true
    @Environment(\.verticalSizeClass) private var verticalSize

    private var style: LTBarStyle {
        LTBarStyle(width: width, height: height, lift: lift, tint: tint, highlight: highlight,
                   border: border, compact: compact)
    }

    private func preset(_ name: String, _ value: LTBarStyle) -> some View {
        let selected = style == value
        return Button {
            width = value.width
            height = value.height
            lift = value.lift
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
                Text(label).monospacedDigit().foregroundColor(.secondary)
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
                .frame(height: verticalSize == .compact ? 100 : 128)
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

    private var tabs: [Int] {
        let hidden = [hideHome, hideFriends, hideCreate, hideInbox, hideProfile]
        return LTTabOrder.indices(order).filter { !hidden[$0] }
    }

    private var highlightColor: Color {
        Color(.sRGB, red: Double((color >> 16) & 255) / 255,
              green: Double((color >> 8) & 255) / 255, blue: Double(color & 255) / 255)
    }

    private var lowPower: Bool {
        let process = ProcessInfo.processInfo
        return light || process.isLowPowerModeEnabled ||
            process.thermalState == .serious || process.thermalState == .critical
    }

    @ViewBuilder private var backdrop: some View {
        if lowPower || reduceTransparency {
            Capsule().fill(Color(white: 0.08))
        } else {
            let opacity = contrast == .increased ? max(0.58, style.tint) : style.tint
            Capsule().fill(.ultraThinMaterial)
                .overlay(Capsule().fill(Color(white: 0.08).opacity(opacity)))
        }
    }

    private func bar(_ indices: [Int], width: CGFloat) -> some View {
        let names = [text("Лента", "Feed"), text("Друзья", "Friends"), text("Пост", "Post"),
                     text("Чаты", "Inbox"), text("Я", "Me")]
        let active = indices.contains(selected) ? selected : (indices.first ?? 0)
        let highlight = contrast == .increased ? max(0.3, style.highlight) : style.highlight
        return HStack(spacing: 0) {
            ForEach(indices, id: \.self) { index in
                Button {
                    withAnimation(reduceMotion || lowPower ? nil : .easeInOut(duration: 0.18)) { selected = index }
                } label: {
                    Text(names[index]).font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(maxWidth: 60, maxHeight: .infinity)
                        .background(highlightColor.opacity(active == index ? highlight : 0), in: Capsule())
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
            if style.border || contrast == .increased {
                Capsule().strokeBorder(Color.white.opacity(contrast == .increased ? 0.55 : 0.23),
                                       lineWidth: contrast == .increased ? 1 : 0.8)
            }
        }
        .padding(.bottom, 49 + CGFloat(style.lift) - CGFloat(style.height) / 2)
    }

    var body: some View {
        let indices = tabs
        return GeometryReader { bounds in
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color(red: 0.08, green: 0.46, blue: 0.48),
                                        Color(red: 0.12, green: 0.11, blue: 0.18),
                                        Color(red: 0.64, green: 0.18, blue: 0.30)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if indices.isEmpty {
                    Text(text("Все вкладки скрыты", "All tabs are hidden"))
                        .font(.subheadline).foregroundColor(.white).frame(maxHeight: .infinity)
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
