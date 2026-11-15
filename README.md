# Church App

Flutter app for everyone at the church: members, leaders and staff.

## Signing in
- **Members** sign in with their **membership number, pledge number, username or email** and the same password they
  use on the church website.
- **Staff and leaders without a member record** sign in with their website **username or email** and password, then enter
  a **6-digit code emailed to them** (the same check as the website).
- Sign-in is locked for 15 minutes after 5 failed attempts for the same details (or 20 from one IP address).
- "Forgot password" works for every account: a code goes to the phone and email on file (15 minutes, 5 tries;
  3 codes an hour per account, 10 per IP address). A reset signs the account out of the app on every device.
- Sign-in tokens last 90 days; deactivating the login (or the member) ends app access immediately.

## What people see
The app shows what each account is allowed to do, using the permissions set on the website (Users > Permissions).
Admins see everything.

- **Home:** welcome, daily Bible verse, announcements and programs; members see their pledge summary, staff see
  "My work" (pledges paid this month, outstanding balance, offertory this month) with quick actions.
- **Giving** (members): their own pledges with payment history, tithe, thanksgiving and contributions.
- **Work** (anyone with a staff permission):
  - **Pledges** (`pledges.view`): all pledges with totals that follow the filters (pledged, paid, balance, paid this
    month, this year, open/overdue); search by name, member number or **exact pledge number** (12 finds P-012, not
    P-120); filter by status, type, year, **church zone**, **service** and overdue; pledge details with payments;
    **Paid this month** by month, zone and service; **record a new pledge** (Annual Pledge for this year is
    preselected; the pledge number comes from the member record).
  - **Collections:** offertory (`offertory.view`, with **Counted by / Witnessed by picked from the website users**
    and the signed-in user saved as `recorded_by`), tithe, thanksgiving, pledge payments, contributions and Good
    Samaritan, each with its website permission. Member, pledge and user lists are searchable.
- **Worship:** Order of Service (with links to songs) and church songs.
- **Church:** announcements, upcoming programs, Health and Education tips.
- **Profile:** members see their details, photo, edit profile and notification settings; staff see their username,
  role and contact details. Everyone can change their password and sign out.

Members get a Home, Giving, Worship, Church and Profile bar; members with staff work get Work in place of Worship
(still in the menu); staff without a member record get Home, Work, Worship, Church and Profile.

## Server
The app talks to the API in the church website repository (`api/member/`), by default
`https://church.kemmytech.com/api/member/`. Before the app is used:
1. Deploy the website code that contains `api/member/`.
2. Run on the database: `database/member_mobile_api.sql`, `database/mobile_app_staff.sql` (staff sign-in codes,
   password resets and offertory `recorded_by`), `database/member_content.sql` (verses, songs, Order of Service and
   tips) and `database/member_notifications.sql` (notifications).
3. For notifications, run `cron/member_notifications.php` every 10-15 minutes.

Sending codes uses the website's SMTP settings and the active `sms_settings` row.

## Development
```
flutter pub get
flutter run                                   # uses https://church.kemmytech.com/api/member/
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/member/   # local server from the Android emulator
flutter analyze
flutter test                                  # widget tests (the live API test is skipped)
```

To test against a running API:
```
flutter test test/live_api_test.dart --dart-define=LIVE_API_URL=http://127.0.0.1:8000/api/member/ \
  --dart-define=LIVE_MEMBER_NO=<member no> --dart-define=LIVE_PLEDGE_NO=<pledge no> --dart-define=LIVE_PASSWORD=<password>
```

## Releasing
- Set the name shown before the church name loads with `--dart-define=APP_NAME="St Paul Kyebando"`; point a build
  at another church website with `--dart-define=API_BASE_URL=https://<site>/api/member/`.
- Android package / iOS bundle id: `stpaulskyebando.app`.
- Release builds are signed with the keystore named in `android/key.properties` (kept out of git); without that
  file they fall back to the debug key, which Google Play will not accept.
- Firebase uses the `stpaulskyebando.app` Android registration (`android/app/google-services.json`). For iOS push,
  register `stpaulskyebando.app` in Firebase and add `GoogleService-Info.plist`.
