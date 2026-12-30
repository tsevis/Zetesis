import SwiftUI

/// How books are kept from other eyes, and what that does not cover. The Help menu opens the guide here.
struct GuidePrivacy: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            GuideTitle(title: "Books that are not for everyone",
                       text: "Put the books your children should not see in the private collection. It opens only with your password.")
            HStack(alignment: .top, spacing: 14) {
                GuideNote(icon: "lock", title: "1. Put books in",
                          text: "Right-click a book, or several chosen ones, and choose Move to the Private Collection. The first time, you make a password.")
                GuideNote(icon: "key", title: "2. See them",
                          text: "Choose Private Collection… in the … menu, or press ⇧⌘L, and give the password.")
                GuideNote(icon: "lock.rotation", title: "3. Lock it again",
                          text: "Press ⇧⌘L. It also locks when you quit Zetesis, and when the screen sleeps or is locked.")
            }
            .fixedSize(horizontal: false, vertical: true)
            GuideRow(icon: "eye.slash", title: Text("While it is locked"),
                     text: Text("Its books are on no shelf, in no search and in no other room of Zetesis.")) { action }
            GuideRow(icon: "exclamationmark.triangle", title: Text("What it does not hide"),
                     text: Text("The files stay in their folder as they are: they can be opened from Finder, and AnaZetesis still reads them. For complete privacy, give your children their own user account on the Mac."),
                     isMarked: true) {}
            GuideRow(icon: "questionmark.circle", title: Text("If you forget the password"),
                     text: Text("Press Forgot Password… and set a new one with Touch ID or the password of your Mac. Whoever knows that one can do it too.")) {}
        }
    }

    @ViewBuilder private var action: some View {
        if model.library != nil, !model.privacy.hasPassword {
            Button("Make a Password…") { model.privacy.request = .make([]) }.fixedSize()
        }
    }
}
