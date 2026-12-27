import SwiftUI

/// What the reader is told before the site's page.
struct SignInSheet: View {
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                // These sentences are promises to the reader.
                VStack(alignment: .leading, spacing: 16) {
                    Text("Şifreni sitenin kendi sayfasına yazarsın. Katla onu görmez ve saklamaz.")
                    Text("Katla yalnızca oturumu bu telefonda tutar, tarayıcı gibi.")
                }
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    button("Siteye geç", fill: Palette.accentFill) {
                        dismiss()
                        account.openSignInPage()
                    }
                    button("Vazgeç", fill: Palette.control) { dismiss() }
                }
                .padding(20)
            }
            .background(Palette.surface)
            .navigationTitle("Siteye giriş")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Kapat", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }

    private func button(_ title: LocalizedStringKey, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
