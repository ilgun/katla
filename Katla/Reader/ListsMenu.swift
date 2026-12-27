import SwiftUI

/// The last button of the list switch: the pinned channels, all of them, and the app's own screens.
/// One view for the strip, the bottom bar and the line above the list.
struct ListsMenu: View {
    /// In a bar the system draws the button; above the list the app does.
    let isInBar: Bool

    @Environment(ReaderState.self) private var reader
    @Environment(PinList.self) private var pins

    private var channel: Channel? { reader.list.channel }

    var body: some View {
        Menu {
            // The first is the one nearest the button, so upwards the menu reads from the bottom.
            Section {
                ForEach(pins.channels) { pinned in
                    let listing = Listing.channel(pinned)
                    // A toggle, for the system's check mark.
                    Toggle(pinned.name, isOn: Binding(get: { reader.list == listing }, set: { _ in reader.list = listing }))
                }
                Button("Tüm kanallar") { reader.show(.channels) }
            }
            if let channel {
                Section {
                    if pins.contains(channel) {
                        Button("Sabitlemeyi kaldır") { pins.unpin(channel) }
                    } else {
                        Button("Sabitle") { pins.pin(channel) }
                    }
                }
            }
            Section {
                Button("Kaydedilenler") { reader.show(.saved) }
                Button("Ayarlar") { reader.show(.settings) }
            }
        } label: {
            label
        }
        .menuOrder(.priority)
        .accessibilityAddTraits(channel != nil ? .isSelected : [])
    }

    /// A bar passes on neither a trait nor a value of a menu, so there the name says where one is.
    @ViewBuilder
    private var label: some View {
        if isInBar, let channel {
            Label { Text("Listeler, \(channel.name)") } icon: { Image(uiImage: Self.disc) }
        } else if isInBar {
            Label("Listeler", systemImage: "list.bullet")
        } else {
            Label("Listeler", systemImage: "list.bullet")
                .labelStyle(.iconOnly)
                .foregroundStyle(channel != nil ? Palette.textPrimary : Palette.text)
                .frame(width: 44, height: 44)
                // The grey of the picker's chosen segment, so that both look chosen the same way.
                .background { if channel != nil { Circle().fill(Color(.systemGray2)) } }
                .contentShape(Rectangle())
                .accessibilityValue(channel?.name ?? "")
        }
    }

    /// The system draws a chosen tab as a disc with the symbol cut out of it, and has no such state
    /// for a menu. So the disc is drawn here, to be tinted like theirs.
    private static let disc: UIImage = {
        let size = CGSize(width: 38, height: 38)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            context.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
            guard let symbol = UIImage(
                systemName: "list.bullet", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium))
            else { return }
            symbol.draw(at: CGPoint(x: (size.width - symbol.size.width) / 2, y: (size.height - symbol.size.height) / 2),
                        blendMode: .destinationOut, alpha: 1)
        }
        // Else the bar makes the button 2 points wider than the symbol's, and it moves as one looks.
        return image.withAlignmentRectInsets(UIEdgeInsets(top: 0, left: 1, bottom: 0, right: 1))
            .withRenderingMode(.alwaysTemplate)
    }()
}
