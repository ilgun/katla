import SwiftUI

/// All of the site's channels, the pinned ones first.
struct ChannelsScreen: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(PinList.self) private var pins
    @Environment(ChannelList.self) private var list
    @Environment(\.isOpenLayout) private var isOpen

    var body: some View {
        @Bindable var list = list
        Group {
            if reader.isSortingPins {
                PinOrder()
            } else {
                AllChannels()
            }
        }
        .background(Palette.background)
        .navigationTitle("Kanallar")
        .toolbarTitleDisplayMode(isOpen ? .inline : .inlineLarge)
        // A bar that shrinks as the screen scrolls would take the rows with it.
        .toolbarMinimizationBehavior(.never, for: .navigationBar)
        .alert("Liste yenilenemedi", isPresented: $list.isRefreshFailed) {} message: { Text(list.failure ?? "") }
        .task {
            if list.channels == nil, list.failure == nil { await list.load(from: library, pins: pins) }
        }
        // There is nothing to put in order.
        .onChange(of: pins.channels.count, initial: true) {
            if pins.channels.count < 2 { reader.isSortingPins = false }
        }
    }
}

/// The screen as it usually is. A scroll view and not a list: a list cannot be told where to put a
/// row to the point, and a pinned row must not push the others around.
private struct AllChannels: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(PinList.self) private var pins
    @Environment(ChannelList.self) private var list
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rows = Rows()

    /// Not view state: nothing is drawn differently as these change.
    private final class Rows {
        /// Each channel's row within the content.
        var frames: [Channel.ID: CGRect] = [:]
        /// How far down the screen is, and how much of the content it shows.
        var offset: CGFloat = 0
        var height: CGFloat = 0
        /// The row below the pin just tapped, and the point of the screen it has to stay at.
        var still: (channel: Channel.ID, point: UnitPoint)?
        /// A pinned row is on its way. The row now under the finger is not the one that was aimed at.
        var isMoving = false
    }

    private enum Item: Identifiable {
        case hint, pinnedLabel, othersLabel
        case channel(Channel, isPinned: Bool)

        var id: AnyHashable {
            switch self {
            case .hint: "hint"
            case .pinnedLabel: "pinned"
            case .othersLabel: "others"
            case .channel(let channel, _): channel.id
            }
        }
    }

    private static let space = "channels"

    var body: some View {
        let ordered = Channel.ordered(pinned: pins.channels, listed: list.channels ?? [])
        // One list of everything, so that a row keeps its identity, and moves, when it is pinned.
        var items: [Item] = []
        if !ordered.pinned.isEmpty {
            items.append(.pinnedLabel)
            items += ordered.pinned.map { .channel($0, isPinned: true) }
            if !ordered.others.isEmpty { items.append(.othersLabel) }
        } else if list.channels != nil {
            items.append(.hint)
        }
        items += ordered.others.map { .channel($0, isPinned: false) }
        let channels = ordered.pinned + ordered.others
        let failure = list.channels == nil ? list.failure : nil

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(items) { item in
                        switch item {
                        case .hint:
                            Text("Sık okuduklarını sabitle, listeler menüsünde hep yanında olsun.")
                                .font(Typeface.count)
                                .foregroundStyle(Palette.textSecondary)
                                .padding(.vertical, 6)
                        case .pinnedLabel:
                            PinnedLabel {
                                // As the design has it, not while the channels cannot be had.
                                if pins.channels.count > 1, failure == nil {
                                    LabelButton("Sırala") { reader.isSortingPins = true }
                                }
                            }
                        case .othersLabel:
                            SectionLabel("diğer kanallar")
                        case .channel(let channel, let isPinned):
                            ChannelRow(channel: channel, isPinned: isPinned) {
                                if !rows.isMoving { reader.showChannel(channel) }
                            } pin: {
                                toggle(channel, in: channels)
                            }
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frame in
                                rows.frames[channel.id] = frame
                            }
                        }
                    }
                    if list.channels == nil {
                        if let failure, !pins.channels.isEmpty {
                            failed(failure + " " + String(localized: "Sabitlediklerin çalışır."))
                                .padding(.top, 40)
                        } else if failure == nil {
                            Skeleton(groups: Self.bars, spacing: 10, gap: 30)
                                .padding(.top, 10)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .coordinateSpace(.named(Self.space))
            }
                // The container's size is already without the bars.
                .onScrollGeometryChange(for: [CGFloat].self) { geometry in
                    [geometry.contentOffset.y + geometry.contentInsets.top, geometry.containerSize.height]
                } action: { _, new in
                    rows.offset = new[0]
                    rows.height = new[1]
                }
                // Only the reader's own scrolling: the place must outlast a width where it cannot be kept.
                .onScrollPhaseChange { old, phase in
                    if phase == .idle, old != .animating { remember() }
                }
                // After the rows have their new places, and in the same animation.
                .onChange(of: pins.channels) {
                    if let still = rows.still { proxy.scrollTo(still.channel, anchor: still.point) }
                    rows.still = nil
                }
                .refreshable { await list.load(from: library, pins: pins) }
                .overlay {
                    if let failure, pins.channels.isEmpty { failed(failure) }
                }
                // Back to where the reader was: after Sırala, and when a fold changes the width, whether
                // or not it makes the screen anew.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                    if let place = list.place { proxy.scrollTo(place.channel, anchor: place.point) }
                }
        }
    }

    /// Pairs of a name and a description.
    private static let bars = [
        [0.25, 0.62], [0.33, 0.46], [0.29, 0.54], [0.27, 0.42], [0.35, 0.6], [0.23, 0.5], [0.31, 0.44]
    ]

    private func failed(_ message: String) -> some View {
        FailureView(title: "Kanallar açılamadı", message: message) {
            Task { await list.load(from: library, pins: pins) }
        }
    }

    /// Pins or unpins, and notes where the row below is, which has to stay there.
    private func toggle(_ channel: Channel, in channels: [Channel]) {
        guard !rows.isMoving else { return }
        rows.isMoving = true
        if let index = channels.firstIndex(where: { $0.id == channel.id }), channels.indices.contains(index + 1),
           let point = point(of: channels[index + 1].id) {
            rows.still = (channels[index + 1].id, point)
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            if pins.contains(channel) { pins.unpin(channel) } else { pins.pin(channel) }
        }
        Task {
            try? await Task.sleep(for: .seconds(0.4))
            rows.isMoving = false
            remember()
        }
    }

    /// Where a row is on the screen, in the form a scroll view takes it: scrolled to a unit point,
    /// that share of the row and of the screen line up.
    private func point(of channel: Channel.ID) -> UnitPoint? {
        guard let frame = rows.frames[channel], rows.height > frame.height else { return nil }
        return UnitPoint(x: 0, y: (frame.minY - rows.offset) / (rows.height - frame.height))
    }

    private func remember() {
        let whole = rows.frames.filter { $0.value.minY >= rows.offset }
        let first = whole.min { $0.value.minY < $1.value.minY }?.key
        // At the very top there is no place to go back to.
        list.place = rows.offset > 1 ? first.flatMap { id in point(of: id).map { (id, $0) } } : nil
    }
}

/// Only the pinned channels, with the system's handles to move them.
private struct PinOrder: View {
    @Environment(ReaderState.self) private var reader
    @Environment(PinList.self) private var pins

    var body: some View {
        List {
            ForEach(pins.channels) { channel in
                ChannelText(channel: channel)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("channel:\(channel.name)")
                    .accessibilityActions {
                        if channel.id != pins.channels.first?.id {
                            Button("Yukarı taşı") { pins.moveUp(channel) }
                        }
                        if channel.id != pins.channels.last?.id {
                            Button("Aşağı taşı") { pins.moveDown(channel) }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                    .listRowSeparator(.hidden)
                    // Here and not in the row, where it would change the row's outline for VoiceOver.
                    .listRowBackground(Palette.background.overlay { MovesItsOwnRows() })
            }
            .onMove { pins.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.plain)
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        // The system puts its handles at the list's own edge; this brings them in line with the rest.
        .padding(.trailing, 20)
        // Not a row, above which a channel cannot be let go, and not a header, which stands lower than
        // Sırala does: nothing may move when the sorting starts.
        .safeAreaInset(edge: .top, spacing: 0) {
            PinnedLabel {
                LabelButton("Bitti") { reader.isSortingPins = false }
            }
            .padding(.horizontal, 20)
            .background(Palette.background)
        }
    }
}

/// In the background of a row. Lets the list move its rows itself, up and down only, and gives the
/// row that is being moved its surface.
///
/// Otherwise a handle asks the system's drag and drop as well. That runs in a process of its own, and
/// where it had to start first, it took the finger away from the list halfway: the channel jumped
/// back. It also jumped back when it was let go far above the list. `dragInteractionEnabled` does not
/// reach the handles.
private struct MovesItsOwnRows: UIViewRepresentable {
    func makeUIView(context: Context) -> Inside { Inside() }
    func updateUIView(_ view: Inside, context: Context) {}

    final class Inside: UIView {
        private let surface = UIView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            surface.backgroundColor = UIColor(Palette.selection)
            surface.layer.cornerRadius = 12
            surface.layer.cornerCurve = .continuous
            surface.alpha = 0
            addSubview(surface)
        }

        required init?(coder: NSCoder) { nil }

        /// 12 points past the text and past the handle, which ends with the list.
        override func layoutSubviews() {
            super.layoutSubviews()
            surface.frame = bounds.inset(by: UIEdgeInsets(top: 0, left: 8, bottom: 0, right: -12))
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            var view = superview
            while let outer = view, !(outer is UICollectionView) {
                (outer as? UICollectionViewCell)?.configurationUpdateHandler = { [weak surface] _, state in
                    UIView.animate(withDuration: 0.2) { surface?.alpha = state.isReordering ? 1 : 0 }
                }
                view = outer.superview
            }
            let list = view as? UICollectionView
            list?.dragDelegate = nil
            list?.clipsToBounds = false
        }
    }
}

/// "sabitlenenler", with Sırala or Bitti at its right.
private struct PinnedLabel<Action: View>: View {
    @ViewBuilder let action: Action

    var body: some View {
        HStack {
            SectionLabel("sabitlenenler")
            action
        }
    }
}

private struct SectionLabel: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(Typeface.meta)
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct LabelButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typeface.meta)
                .foregroundStyle(Palette.link)
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The word ends where the counts of the topic list end; what can be tapped goes past it.
        .padding(.trailing, -12)
    }
}

private struct ChannelText: View {
    let channel: Channel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(channel.name)
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.text)
            if !channel.description.isEmpty {
                Text(channel.description)
                    .font(Typeface.meta)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
    }
}

/// The channel, which opens it, and its pin.
private struct ChannelRow: View {
    let channel: Channel
    let isPinned: Bool
    let open: () -> Void
    let pin: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Under the words where they need the whole width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            // Not a button: a button would take a finger that moved sideways, a swipe back too many,
            // for a tap.
            ChannelText(channel: channel)
                .contentShape(Rectangle())
                .onTapGesture(perform: open)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, open)
                .accessibilityIdentifier("channel:\(channel.name)")
            Button(action: pin) {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(Typeface.topicRow)
                    .foregroundStyle(isPinned ? Palette.textPrimary : Palette.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // As texts: a choice between two bare literals would not be looked up in the catalog.
            .accessibilityLabel(
                isPinned ? Text("Sabitlemeyi kaldır, \(channel.name)") : Text("Sabitle, \(channel.name)"))
            .accessibilityIdentifier("pin:\(channel.name)")
            // The symbol stands just inside the line the counts end on, as drawn.
            .padding(.trailing, typeSize.isAccessibilitySize ? 0 : -14)
        }
    }
}
