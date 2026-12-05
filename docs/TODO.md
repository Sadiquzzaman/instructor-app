# To do later

Each item: what, and why it waits.

- **iOS-style text menus in Bangla on iOS** are covered by `cupertino_ui`; check them on Jubaer's Mac at the end of Stage 0 (they cannot be seen on Android).
- **The rest of the web's account page** (plan and billing summary, level-labels card, profile photo): notification channels and the "become a teacher" request are in the app since 24 Nov; billing shows the plan only (owner); there is no profile-photo endpoint in the API.
- Rich text: homework instructions (and later resource notes, discussions) come from the web editor as HTML; the app shows them as plain paragraphs and lists (`core/text/html_text.dart`). Bold, links and tables need an HTML renderer package (owner's approval).
- Homework photos: the web combines several photos into one PDF before handing in; the app uploads each photo (up to the homework's file limit). Combining needs a PDF package (owner's approval).
- Class discussions: a teacher-side view (start a conversation with a student) comes with Stage 2. (Editing posts and comments, and deleting comments, are in the app since 24 Nov.)
- Chat: teachers deleting other people's comments inside a post's thread is on the web only; it waits for a second pass on chat after Stage 2.
- Test authoring: tests made with the IELTS category in the academic wizard still open read-only for editing ("Edit on the website"); the IELTS builder is the main way to make IELTS tests.
- Test authoring: passage images and audio, images on matching items, and option reordering are on the web only; a test that has them opens with "Edit on the website" so nothing is lost.
- Fees: the web's "Download CSV" of a month's sheet is not in the app; it needs a file-sharing package (owner's approval), and staff usually download from the website.
- Feature requests: the app can't show whether a request was granted or rejected, because there is no "my feature requests" endpoint ([tes-taker#373](https://github.com/Sadiquzzaman/tes-taker/issues/373)). Until then the plan is read again when a `/features` notice is opened, so a granted feature appears.
- Account deletion: tested only on the fake server. A beta check needs throwaway accounts, never the shared demo ones ([tes-taker#374](https://github.com/Sadiquzzaman/tes-taker/issues/374)).
- iPhone: pushed pages (class attendance, delete account) rely on the system back gesture; check on Jubaer's iPhone that every one can be left.
