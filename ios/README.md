# Who Knows for iPhone

SwiftUI, iOS 17 and later, no outside packages. The backend is Supabase (`../supabase`).

## Set up, once

1. **Supabase:** run `supabase/migrations/*.sql` in the project, add blocked words to `wk.blocked_terms`, and deploy the `apple-revoke` function.
2. **`WhoKnows/Config.swift`:** already points at the `who-knows` Supabase project. The support email there and in `privacy.html` should match.
3. **Xcode:** open `WhoKnows.xcodeproj`, choose your team under Signing & Capabilities, and check the bundle ID (`com.willluik.whoknows`) is one you can use.
4. **Sign in with Apple:** in Supabase, open Authentication > Sign In / Providers > Apple, turn it on, and add the bundle ID as a client ID. The native app needs no secret key there.
5. **Apple key, for notifications and account deletion:** in the Apple developer site, under Certificates, Identifiers & Profiles > Keys, make one key with **Apple Push Notifications service** and **Sign in with Apple** both turned on. Save `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_BUNDLE_ID` and `APPLE_PRIVATE_KEY` (the whole text of the `.p8` file) as Supabase Edge Function secrets. Never commit the `.p8` file. Deploy the functions `push` and `apple-revoke`, both without JWT verification (`push` takes no input, and `apple-revoke` checks the sign-in itself).
6. **Reviewer login:** in Supabase, Authentication > Users > Add user, with an email and password you choose. Then in the SQL editor: `select wk.seed_demo('that@email');`

## Look at screens without a server

Run a Debug build with the launch arguments `-mock -screen thread -tab question`, or `-mock -screen welcome` to walk through signing up. See `Mock.swift` for the names.

## Handling reports

Check at least once a day while testers are using it. In the Supabase SQL editor:

```sql
select * from wk.open_reports;
select wk.resolve_report('<report_id>', remove_content => true, ban_user => true);
```

## Beta App Review notes, to paste into TestFlight

**Beta description:** Ask anything, and someone on Who Knows will know. Your name stays hidden until you open an answer. React to an answer to see who wrote it.

**Review notes:**

> Who Knows is a question and answer app. Questions go to everyone signed in, and close after two days. There is no chat: one question, one answer per person, one reaction. Names are hidden only at first. Opening an answer shows its author who asked, and reacting shows the asker who answered. Every post is tied to a Sign in with Apple account that we can identify and suspend.
>
> To sign in, tap "Sign in with email" and use the login provided. This demo account sees only sample people, who reply and react automatically so you can try everything alone.
>
> Try it: Answer tab, pick a topic, answer, and see who asked. Question tab > Yours, open an answer, react, and see who wrote it. Community, accept a friend request.
>
> Safety (guideline 1.2): people confirm they are 18 or older. A word filter runs on the server for all posts and profiles. Report and Block are in the "..." menu on every question, opened answer and profile. Reported content is hidden from the reporter at once and reviewed within 24 hours. People agree to the rules before posting. Contact details, account deletion and the privacy policy are at Community > profile picture > Account.

In App Store Connect, set the age rating to 18+.

Also needed in App Store Connect: the demo login, your contact details, a feedback email, and the privacy policy link.
