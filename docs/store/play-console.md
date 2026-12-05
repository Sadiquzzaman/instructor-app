# Google Play: from account to closed testing

Written 5 Dec 2026 for version 0.2.0. Only the owner can do these steps: they need the owner's Google account, payment and legal details. Nothing here has been done yet. Claude does not create accounts, pay, accept terms or type the owner's passwords.

## 1. Which developer account: organisation (recommended)

| | Personal account | Organisation account |
|---|---|---|
| Who it is for | One person | A company or registered organisation |
| Needs | ID check | A **D-U-N-S number** (free from Dun & Bradstreet; it can take 1–4 weeks), the organisation's website and contact details, ID check of the person who sets it up |
| Testing before production | **New personal accounts must run a closed test with at least 12 testers who stay opted in for 14 days in a row** before Google lets them apply for production | No 12-tester rule |
| Name on the store | The person's legal name | The organisation's name |
| Fee | US$25 once | US$25 once |

**Recommendation: an organisation account for Instructor Academy.** Schools and coaching centres are trusting the app with students' data. The store page should show the organisation, not a person. It also avoids the 12 testers × 14 days wait. Start the D-U-N-S request first, because it is the slow part: look up or request the number on Dun & Bradstreet's site with the business's exact legal name and address, as on its trade licence.

If a personal account is used anyway, plan the closed test from day one: 12 or more real people (Gmail addresses), all opted in on the testing link, for 14 days without a break. Teachers and staff of Demo School are the obvious testers.

## 2. Create the app

1. play.google.com/console → **Create app**. Name: **Instructor**. Default language: English (United States); add **Bangla** under translations. App, not game. Free.
2. Accept the declarations (the owner reads and accepts them).
3. **Play App Signing:** keep it on (the default). The first upload sets our upload key; compare its SHA-256 with the fingerprint in [RELEASING.md](../RELEASING.md) §2.

## 3. The upload key and the build

Done once, by the owner, on the development computer (see [RELEASING.md](../RELEASING.md) §2 for the exact PowerShell lines):

1. Back up `E:\Instructor-academy\.local-secrets\android-upload-signing\` to two safe places off this computer.
2. Add the four GitHub secrets (`ANDROID_UPLOAD_KEYSTORE_BASE64`, `ANDROID_UPLOAD_KEYSTORE_PASSWORD`, `ANDROID_UPLOAD_KEY_PASSWORD`, `ANDROID_UPLOAD_KEY_ALIAS`). `gh secret list` shows their names only.
3. GitHub → **Actions → Store release → Run workflow** on `main`. Download the artifact `instructor-beta-<code>`; it holds `app-release.aab`.

The repository variable `APP_ENV` stays unset (beta) until production is live. Do not change it for these tests.

## 4. Internal testing first

1. **Testing → Internal testing → Create new release**, upload the `.aab`.
2. Release name: `0.2.0 (<code>)`. Release notes: paste from [release-notes.md](release-notes.md) (English and Bangla).
3. **Testers:** make an email list (up to 100) of the team. Share the opt-in link. Internal tests appear within minutes and need no review.
4. Testers sign in on **beta** with the demo accounts. The app talks to beta only (APP_ENV=beta).

## 5. The forms Play needs before closed testing

Under **Policy → App content** (each is a short form):

| Form | What to answer | Source |
|---|---|---|
| Privacy policy | The public URL of the approved policy | Waits on the owner approving [PRIVACY-DRAFT.md](../PRIVACY-DRAFT.md) and on [tes-taker#359](https://github.com/Sadiquzzaman/tes-taker/issues/359) publishing it |
| App access | "All or some functionality is restricted" → give reviewer instructions and a demo login on **beta** (see §7) | |
| Ads | No ads | |
| Content rating | Fill the IARC questionnaire: Education/reference, no violence, user-to-user chat **yes** (class chat; moderated by the school) | |
| Target audience | Recommended **13 and over**; schools add younger students and handle consent ([data-safety.md](data-safety.md) §4). Owner decides | |
| Data safety | Copy from [data-safety.md](data-safety.md) §2 | |
| Account deletion | In-app path: **Account → Delete account**. Web link: the deletion page from [tes-taker#359](https://github.com/Sadiquzzaman/tes-taker/issues/359) | **Required; can't be submitted until #359 is live** |
| Government apps / financial features / health | No / No / No (fees are records only: no payments in the app) | |
| News app | No | |

## 6. Closed testing

1. **Testing → Closed testing → Create track** (or use "Alpha"). Promote the internal release, or upload the same `.aab`.
2. Countries: Bangladesh (add others if needed).
3. Testers: a Google Group or email list. With a **personal** account this is where the 12 testers × 14 days count.
4. Closed tests go through Google's review (usually hours to a few days). The review uses the App access login.
5. Watch **Pre-launch report** for crashes on Google's test phones.

## 7. Reviewer access (beta only)

The reviewer needs a working login that is not a real person's:

- Use a demo account on **beta**, for example the demo teacher or demo student. Give its email in the App access form and the password from the owner's own records. **The password is never written in this repository, in pull requests or in chat.**
- Say in the instructions: "The app is connected to our test server. Sign in with email and password. Attendance check-in needs a class in progress; other pages work at any time."
- Don't give owner or platform admin accounts to reviewers.

## 8. Still needed from the owner

- [ ] Organisation developer account (D-U-N-S) and the US$25 fee.
- [ ] Upload key backed up; four GitHub secrets added.
- [ ] Privacy policy approved: company address, support email, hosting company and country, SMS provider, retention period ([PRIVACY-DRAFT.md](../PRIVACY-DRAFT.md) notes).
- [ ] [tes-taker#359](https://github.com/Sadiquzzaman/tes-taker/issues/359): public privacy and account-deletion pages.
- [ ] Target age decision.
- [ ] Tester list (12+ if the account is personal).
- [ ] A walk on a real Android phone with the Play build.
- [ ] Payments: no buying in the app and no links to buy elsewhere until the owner decides (Play's payments policy). The app shows plans and limits only.
