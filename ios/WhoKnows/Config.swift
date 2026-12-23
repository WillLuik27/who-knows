import Foundation

/// The few things to fill in before a build goes to testers. See ios/README.md.
enum Config {
    /// From Supabase > Project Settings > API. The publishable key is meant to be public.
    static let supabaseURL = "https://sqhxaxcjlfzriyyeysxo.supabase.co"
    static let supabaseKey = "sb_publishable_f8ZDHpm3WOe6UUlja0Kc1w_CPHcBb_e"

    /// Shown in the app and in the privacy policy. Apple requires a working contact.
    static let supportEmail = "will.luik@gmail.com"

    /// Must open without a sign-in.
    static let privacyURL = "https://willluik27.github.io/who-knows/privacy.html"

    /// The TestFlight public link, once there is one. Adds an "Invite a friend" button.
    static let inviteURL = ""
}
