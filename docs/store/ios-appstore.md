# iOS: from Jubaer's Mac to TestFlight and the App Store

Written 5 Dec 2026 for version 0.2.0. For **Jubaer** (builds and checks on a Mac and an iPhone) and the **owner** (the Apple account). CI builds iOS without signing on every pull request (`ios-build.yml`), so the code compiles; nobody has run it on an iPhone yet.

## 1. The owner: Apple Developer account

1. Enrol in the **Apple Developer Program** as an **organisation** (US$99 a year). Like Google, Apple asks for a **D-U-N-S number** for organisations; the same number works for both stores.
2. In App Store Connect → Users and Access, invite Jubaer with the **App Manager** role (or Developer + Access to Certificates). He can then sign and upload; the owner keeps the account.
3. Agreements, Tax and Banking: the owner accepts the **Free Apps** agreement. No paid agreement is needed; the app sells nothing.

## 2. Jubaer: signing (one time)

1. Xcode → Settings → Accounts → add the Apple ID the owner invited.
2. Open `ios/Runner.xcworkspace`. Target **Runner** → Signing & Capabilities:
   - Team: the organisation's team.
   - **Automatically manage signing**: on.
   - Bundle identifier: `academy.instructor.app` (already set; it must match the App Store Connect app).
3. Xcode makes the certificate and provisioning profile. They stay in Jubaer's keychain and Apple's portal. **Never commit certificates, `.p12`, `.mobileprovision` files or `GoogleService-Info.plist`** (the repository is public).

## 3. Check it on an iPhone first

```
flutter run --release --dart-define=APP_ENV=beta -d <iPhone>
```

Walk these with the demo accounts on beta (password from the team's own records, never in the repository):

- [ ] Sign in by email and by phone; sign out.
- [ ] Every pushed page has a way back. The app relies on the system back gesture: check that swiping from the left edge goes back on the pages opened from a list (class attendance, fee sheets, delete account).
- [ ] Teacher: Attendance → a roll-call class → both ways to take the roll call.
- [ ] Owner, admin or staff: Fees → pay in full, a part payment, void, discount.
- [ ] Student: Check in (allow location once), a test, homework with a photo (camera and photo library prompts show our texts).
- [ ] IELTS student: Speaking recording (microphone prompt).
- [ ] Account → Delete account opens, explains, and asks for a password or code (**don't** delete a shared demo account; use the throwaway account delete.test2@yopmail.com, made for this in [tes-taker#374](https://github.com/Sadiquzzaman/tes-taker/issues/374)).
- [ ] Bangla and English; a small iPhone (SE size) and an iPad.
- [ ] Help opens the website's help in the browser.

Report problems as GitHub issues in this repository.

## 4. TestFlight

1. App Store Connect → My Apps → **+ New App**: platform iOS, name **Instructor**, primary language English (add Bangla), bundle ID `academy.instructor.app`, SKU `instructor-app`.
2. On the Mac:

   ```
   flutter build ipa --release --dart-define=APP_ENV=beta
   ```

   Open `build/ios/archive/Runner.xcarchive` in Xcode → **Distribute App → App Store Connect → Upload**.
3. In App Store Connect → TestFlight: answer **Export compliance** = uses only standard encryption (HTTPS) → exempt. To skip the question next time, add `ITSAppUsesNonExemptEncryption = NO` to `Info.plist` in a pull request.
4. **Internal testers** (up to 100 people on the team) get it at once. **External testers** need a short Beta App Review; give the beta demo login (§6).

Version and build: the version name comes from `pubspec.yaml` (`version: 0.2.0+1`). Every upload needs a build number Apple hasn't seen, so give it on the command line and raise it each time: `flutter build ipa --release --dart-define=APP_ENV=beta --build-number=2` (then 3, 4, …). No commit is needed for this.

## 5. App Store privacy and review answers

- **App Privacy:** copy from [data-safety.md](data-safety.md) §3. Tracking: **No**.
- **Privacy policy URL:** the approved policy's public page ([tes-taker#359](https://github.com/Sadiquzzaman/tes-taker/issues/359)).
- **Account deletion (guideline 5.1.1(v)):** done in the app: **Account → Delete account**. Mention it in the review notes.
- **Age rating:** fill the questionnaire; class chat is user-generated content, moderated by the school. Category **Education**, not Kids (see [data-safety.md](data-safety.md) §4).
- **Payments (guideline 3.1):** the app sells nothing and links to no purchase. Fees are records of money a school took in person; say so in the review notes if asked.
- **Sign in with Apple (guideline 4.8):** not needed today, because the app only has its own email/phone sign-in. **If Google (or any other social) sign-in is ever added, Sign in with Apple must be added at the same time.**

## 6. Review demo account

- Use a demo account on **beta** (for example the demo teacher), not an owner or platform admin.
- Put its email and password in **App Review Information → Sign-in required**. The password comes from the owner's records; it is never written in this repository, in pull requests or in chat.
- Notes for the reviewer: "Connected to our test server. Sign in with email and password. Attendance check-in needs a class in progress; other pages work at any time. Account → Delete account shows in-app deletion; please don't delete the demo account."

## 7. Who does what

| Step | Who |
|---|---|
| Apple Developer account (organisation, D-U-N-S), Free Apps agreement, invite Jubaer | Owner |
| Signing on the Mac, iPhone walk, TestFlight uploads | Jubaer |
| Privacy policy text and URL | Owner (+ [tes-taker#359](https://github.com/Sadiquzzaman/tes-taker/issues/359)) |
| Review demo login | Owner gives Jubaer the password privately |
| Fixes found on the iPhone | Issues here; the app team |
