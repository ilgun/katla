import SwiftUI

/// What the reader is told before the site's page.
struct SignInSheet: View {
    /// Set when the reader tapped to follow this topic: the sheet then says why that needs signing in.
    var following: SitePath?

    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                // These sentences are promises to the reader.
                VStack(alignment: .leading, spacing: 16) {
                    if following != nil {
                        Text("Takip ettiğin başlıklar sitedeki hesabında durur. Okumak için hesap gerekmez.")
                    }
                    Text("Şifreni sitenin kendi sayfasına yazarsın. Katla onu görmez ve saklamaz.")
                    if following == nil {
                        Text("Katla yalnızca oturumu bu telefonda tutar, tarayıcı gibi.")
                    }
                }
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    // White, as drawn: the usual text colour is too faint on this green.
                    button("Siteye geç", text: .white, fill: Palette.accentFill) {
                        dismiss()
                        account.openSignInPage(following: following)
                    }
                    button(following == nil ? "Vazgeç" : "Şimdi değil", fill: Palette.control) { dismiss() }
                }
                .padding(20)
            }
            .background(Palette.surface)
            .navigationTitle(following == nil ? Text("Siteye giriş") : Text("Takip için giriş gerek"))
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Kapat", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }

    private func button(
        _ title: LocalizedStringKey, text: Color = Palette.textPrimary, fill: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typeface.button)
                .foregroundStyle(text)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
