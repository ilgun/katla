import SwiftUI

/// Hesap in the settings: the only place in the app that offers signing in.
struct AccountSection: View {
    @Environment(Account.self) private var account
    @Environment(ReaderState.self) private var reader

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch account.state {
            case .signedIn(let name):
                HStack(spacing: 12) {
                    Text(verbatim: name)
                        .font(Typeface.topicRow)
                        .foregroundStyle(Palette.text)
                    Spacer()
                    Button {
                        reader.signOutAsked = true
                    } label: {
                        Text("Çıkış yap")
                            .font(Typeface.topicRow)
                            .foregroundStyle(Palette.link)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(minHeight: 48)
                note("Oturum yalnızca bu telefonda.")
            case .signedOut, .ended:
                Button(action: signIn) {
                    HStack {
                        Text("Giriş yap")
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
                note("İsteğe bağlı. Katla hesapsız da çalışır.")
            }
        }
    }

    private func signIn() {
        // A reader whose session has ended has read the promises already.
        if case .ended = account.state {
            account.openSignInPage()
        } else {
            reader.keepOpen()
            reader.sheet = .signIn
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(Typeface.meta)
            .foregroundStyle(Palette.textSecondary)
    }
}
