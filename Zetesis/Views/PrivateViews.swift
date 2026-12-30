import SwiftUI

/// The private collection in the … menu.
struct PrivateButtons: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        if model.privacy.isOpen {
            Button("Private Collection", systemImage: "books.vertical") { model.showPrivate() }.disabled(model.privateIDs.isEmpty)
            Button("Lock the Private Collection", systemImage: "lock") { model.lockPrivate() }
        } else {
            Button("Private Collection…", systemImage: "lock") { model.showPrivate() }.disabled(model.library == nil)
        }
    }
}

/// Asks for the password, or for a new one.
struct PrivateSheet: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let request: PrivateDesk.Request
    @State private var current = ""
    @State private var typed = ""
    @State private var again = ""
    @State private var isWorking = false
    @State private var trouble: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: "lock.fill").font(.headline)
            Text(explanation).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if asksCurrent { SecureField("Password", text: $current) }
            if asksNew {
                SecureField("New password", text: $typed)
                SecureField("The same again", text: $again)
                Text("At least \(PrivatePassword.shortest) characters.").font(.callout).foregroundStyle(.secondary)
            }
            if let trouble { Label(trouble, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            buttons
        }
        .textFieldStyle(.roundedBorder)
        .disabled(isWorking)
        .padding(20)
        .frame(width: 400)
    }

    private var buttons: some View {
        HStack {
            if asksCurrent { Button("Forgot Password…", action: forgot).buttonStyle(.link) }
            Spacer()
            if isWorking { ProgressView().controlSize(.small) }
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button(asksNew ? "Set Password" : "Open") { Task { await go() } }
                .keyboardShortcut(.defaultAction)
                .disabled(!isReady)
        }
    }

    private var title: LocalizedStringKey {
        switch request {
        case .make: "Make a Private Collection"
        case .open: "Private Collection"
        case .change, .replace: "A New Password"
        }
    }

    private var explanation: LocalizedStringKey {
        switch request {
        case .make: "Its books leave the shelves and the search, and come back only with this password. The files stay in their folder, where Finder still shows them."
        case .open: "Give the password to see its books."
        case .change: "Give the password you have now, and the new one twice."
        case .replace: "The books of the collection stay in it."
        }
    }

    private var asksCurrent: Bool {
        switch request {
        case .open, .change: true
        case .make, .replace: false
        }
    }

    private var asksNew: Bool { if case .open = request { false } else { true } }

    private var isReady: Bool {
        !isWorking && (!asksCurrent || !current.isEmpty) && (!asksNew || (typed.count >= PrivatePassword.shortest && !again.isEmpty))
    }

    private func go() async {
        trouble = nil
        guard !asksNew || typed == again else { return trouble = "The two are not the same." }
        isWorking = true
        defer { isWorking = false }
        if asksCurrent, !(await model.privacy.isRight(current)) {
            current = ""
            return trouble = "That is not the password."
        }
        // The sheet may have been put away meanwhile, as it is when the screen is locked.
        guard model.privacy.request != nil else { return }
        if asksNew, !(await model.privacy.setPassword(typed)) { return trouble = "The password could not be set." }
        guard model.privacy.request != nil else { return }
        dismiss()
        switch request {
        case .make(let books): model.makePrivate(books)
        case .open: model.openPrivate()
        case .change, .replace: break
        }
    }

    private func forgot() {
        Task {
            if await model.privacy.isOwner() { model.privacy.request = .replace }
        }
    }
}
