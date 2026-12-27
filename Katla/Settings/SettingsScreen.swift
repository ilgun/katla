import SwiftUI

/// The account, size, typeface and the way to the blocked authors.
struct SettingsScreen: View {
    @Environment(\.isOpenLayout) private var isOpen
    @Environment(ReaderState.self) private var reader
    @Bindable private var settings = TextSettings.shared

    private var sizes: [DynamicTypeSize] { DynamicTypeSize.allCases }

    private var sizeIndex: Binding<Double> {
        Binding(
            get: { Double(sizes.firstIndex(of: settings.followsSystem ? settings.inEffect : settings.size) ?? 0) },
            set: { settings.size = sizes[Int($0.rounded())] })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                label("Hesap")
                AccountSection()
                // Open, the topic beside this is the preview.
                if !isOpen {
                    Text("açınca iki sayfa, kapatınca cep kitabı.")
                        .font(Typeface.entry)
                        .foregroundStyle(Palette.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                        .padding(.top, 20)
                }
                label("Yazı boyutu")
                Toggle("Sistem boyutunu kullan", isOn: $settings.followsSystem)
                    .font(Typeface.topicRow)
                    .foregroundStyle(Palette.text)
                    .tint(Palette.accentFill)
                    .frame(minHeight: 44)
                HStack(spacing: 16) {
                    Text(verbatim: "a").font(.footnote).accessibilityHidden(true)
                    Slider(value: sizeIndex, in: 0...Double(sizes.count - 1), step: 1) {
                        Text("Yazı boyutu")
                    }
                    Text(verbatim: "a").font(.title).accessibilityHidden(true)
                }
                .foregroundStyle(Palette.textSecondary)
                .dynamicTypeSize(.large)
                .disabled(settings.followsSystem)
                .frame(minHeight: 44)

                label("Yazı tipi")
                ForEach(TypeFamily.allCases) { family in
                    row(family)
                }

                label("Gizlilik")
                // Not a link: this screen is on either of two stacks, and ReaderState knows which.
                Button {
                    reader.show(.blocked)
                } label: {
                    HStack {
                        Text("Engellenen yazarlar")
                            .font(Typeface.topicRow)
                            .foregroundStyle(Palette.text)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 514, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
        .background(Palette.background)
        .navigationTitle("Ayarlar")
        .toolbarTitleDisplayMode(isOpen ? .inline : .inlineLarge)
    }

    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(Typeface.meta)
            .foregroundStyle(Palette.textSecondary)
            .padding(.top, 20)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ family: TypeFamily) -> some View {
        let isChosen = settings.family == family
        return Button {
            settings.family = family
        } label: {
            HStack(spacing: 14) {
                Image(systemName: isChosen ? "record.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChosen ? Palette.link : Palette.textSecondary)
                    .accessibilityHidden(true)
                // Each name in its own face.
                Text(verbatim: family.title)
                    .font(Typeface.sample(family))
                    .foregroundStyle(isChosen ? Palette.textPrimary : Palette.text)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
