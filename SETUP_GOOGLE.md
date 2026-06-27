# Connecting Sophie to Google — Setup Checklist

The app code for Google Sign-In + Calendar is **done and compiles**. To make it
actually connect, you must provision a Firebase project and Google OAuth credentials.
These steps require your Google account and can't be automated. ~15 minutes.

**Your iOS bundle ID is:** `com.sophie.sophie` (use it everywhere below).

---

## 1. Create the Firebase project

1. Go to https://console.firebase.google.com → **Add project** → name it `Sophie`.
2. You can disable Google Analytics for now.

## 2. Register the iOS app

1. In the project, click the **iOS** icon ("Add app").
2. **Apple bundle ID:** `com.sophie.sophie`
3. Register, then **Download `GoogleService-Info.plist`**.
4. Place that file at: `ios/Runner/GoogleService-Info.plist`
   (then in Xcode drag it into the `Runner` target so it's bundled, or it'll be
   picked up by the build — easiest is to open `ios/Runner.xcworkspace` and drag it
   into the Runner group, "Copy if needed", target = Runner).

## 3. Enable Google as a sign-in provider

1. Firebase console → **Authentication** → **Get started**.
2. **Sign-in method** tab → enable **Google** → save.

## 4. Enable the Google APIs

This Firebase project is also a Google Cloud project. Open
https://console.cloud.google.com (top-left project picker → select **Sophie**), then
**APIs & Services → Enable APIs and Services**, and enable:

- **Google Calendar API**
- **Google Drive API**
- **Google Docs API**

## 5. Configure the OAuth consent screen

1. **APIs & Services → OAuth consent screen**.
2. User type: **External** → create.
3. Fill app name (`Sophie`), support email, developer email.
4. **Scopes** → Add: `.../auth/calendar`, `.../auth/drive.file`, `.../auth/documents`.
5. **Test users** → add your own Google email (required while the app is unverified).

## 6. Add the iOS URL scheme (so Google Sign-In can redirect back)

1. Open `ios/Runner/GoogleService-Info.plist` and copy the value of **`REVERSED_CLIENT_ID`**
   (looks like `com.googleusercontent.apps.1234567890-abcdef`).
2. Open `ios/Runner/Info.plist` and add this block inside the top-level `<dict>`
   (replace the placeholder with your reversed client ID):

   ```xml
   <key>CFBundleURLTypes</key>
   <array>
     <dict>
       <key>CFBundleURLSchemes</key>
       <array>
         <string>com.googleusercontent.apps.PASTE-YOUR-REVERSED-CLIENT-ID</string>
       </array>
     </dict>
   </array>
   ```

   (Tell me when you've got the plist and I can wire this into Info.plist for you.)

## 7. Build & run

```bash
cd ios && pod install && cd ..
flutter run            # on an iOS simulator or device
```

Expected: sign-in screen → "Continue with Google" → account picker → consent →
**Home screen listing your next 10 Google Calendar events.**

---

## What the code already does
- `AuthService` / `AuthServiceImpl` — Google Sign-In → Firebase Auth, typed Result.
- `GoogleApiClient` — authenticated googleapis client from the signed-in session.
- `GoogleCalendarGateway` / `CalendarService` — lists upcoming primary-calendar events.
- Riverpod wiring, auth-gated routing, sign-in & home screens.

## Troubleshooting
- **App crashes on launch / "FirebaseApp not configured"** → `GoogleService-Info.plist`
  is missing or not added to the Runner target (step 2.4).
- **Sign-in dialog opens then immediately closes** → URL scheme missing (step 6).
- **403 / insufficient scopes when loading events** → API not enabled (step 4) or your
  email isn't a test user (step 5.5); sign out and back in after fixing.
- **`pod install` fails on deployment target** → Podfile is set to iOS 15 already; run
  `cd ios && pod repo update && pod install`.
