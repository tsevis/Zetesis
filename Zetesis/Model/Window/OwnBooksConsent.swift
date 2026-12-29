/// Whether Open Library may be asked about the library's own books: nil until the person was asked.
enum OwnBooksConsent {
    /// Given with the internet switch, whose text says so, and gone with it. Setting the switch to what it is already
    /// says nothing: other buttons do that, and a refusal stays.
    static func after(switching isOnline: Bool, from before: Bool, consent: Bool?) -> Bool? {
        isOnline == before ? consent : (isOnline ? true : nil)
    }
}
