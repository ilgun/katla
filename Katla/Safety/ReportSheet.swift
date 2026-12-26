import SwiftUI

/// One reason, whether to block the author too, and then the truth about what happened.
struct ReportSheet: View {
    let entry: Entry.ID
    let author: String
    var sender: any ReportSender = UndecidedReportSender()

    @Environment(ReaderState.self) private var reader
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason?
    @State private var alsoBlocks = false
    @State private var isSending = false
    /// Set once Gönder has been pressed: whether the author was blocked with it.
    @State private var result: (outcome: ReportOutcome, blocked: Bool)?

    var body: some View {
        NavigationStack {
            Group {
                if let result {
                    afterwards(blocked: result.blocked)
                } else {
                    form
                }
            }
            .background(Palette.surface)
            .navigationTitle("Entry'yi şikâyet et")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Kapat", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(ReportReason.allCases) { choice in
                    row(choice)
                }
                Palette.entryLine
                    .frame(height: 1)
                    .padding(.vertical, 8)
                Toggle("Yazarı da engelle", isOn: $alsoBlocks)
                    .font(Typeface.topicRow)
                    .foregroundStyle(Palette.text)
                    .tint(Palette.accentFill)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 20)
        }
        .safeAreaInset(edge: .bottom) {
            filled("Gönder") { send() }
                .disabled(reason == nil || isSending)
                .opacity(reason == nil || isSending ? 0.4 : 1)
                .padding(20)
        }
    }

    private func row(_ choice: ReportReason) -> some View {
        Button {
            reason = choice
        } label: {
            HStack(spacing: 14) {
                Image(systemName: reason == choice ? "record.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(reason == choice ? Palette.link : Palette.textSecondary)
                    .accessibilityHidden(true)
                Text(choice.title)
                    .font(Typeface.topicRow)
                    .foregroundStyle(reason == choice ? Palette.textPrimary : Palette.text)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(reason == choice ? .isSelected : [])
    }

    private func afterwards(blocked: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Şikâyet gönderilmedi")
                    .font(Typeface.button)
                    .foregroundStyle(Palette.textPrimary)
                Text("Uygulamada şikâyetleri gönderecek bir yer henüz yok. Hiçbir şey gönderilmedi.")
                Text(blocked
                    ? "\(author) engellendi: entry'leri bu cihazda gizli. Ayarlar, Engellenen yazarlar'dan geri alabilirsin."
                    : "\(author) engellenmedi.")
            }
            .font(Typeface.topicRow)
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .safeAreaInset(edge: .bottom) {
            filled("Tamam") { dismiss() }
                .padding(20)
        }
    }

    private func filled(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Palette.accentFill, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func send() {
        guard let reason, !isSending else { return }
        isSending = true
        let report = Report(entry: entry, author: author, reason: reason)
        let blocks = alsoBlocks
        Task {
            let outcome = await sender.send(report)
            // The block is the reader's own and does not depend on the report.
            if blocks { reader.blocks.block(author) }
            result = (outcome, blocks)
        }
    }
}
