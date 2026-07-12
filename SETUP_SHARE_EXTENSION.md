# Share to Sophie — iOS Share Extension setup

This makes **Sophie appear in the iOS Share Sheet**, so you can share a photo,
video, or file from any app (Photos, Files, Safari…) straight into your Archive.

**Already done (in code):**
- `receive_sharing_intent` package added.
- App-side receiver ([share_receiver.dart](lib/features/archive/data/share_receiver.dart))
  wired into the shell — incoming shares are saved to the Archive automatically.
- Native source + entitlements provided under `ios/Share Extension/` and
  `ios/Runner/Runner.entitlements` (App Group `group.com.sophie.sophie`).

**What you do in Xcode (~10 min, one-time).** Creating a target must be done in
Xcode — hand-editing the project file risks breaking the build.

## Steps

### 1. Create the extension target
```bash
open ios/Runner.xcworkspace
```
- **File → New → Target… → Share Extension** → **Next**.
- Product Name: **`Share Extension`** (exactly). Language: **Swift**. → **Finish**.
- If asked "Activate scheme?", either is fine.

### 2. Use the provided source
Xcode generates `ShareViewController.swift`, `Info.plist`, and
`MainInterface.storyboard` in the new **Share Extension** group.
- Open the generated **`ShareViewController.swift`** and replace its contents with
  [ios/Share Extension/ShareViewController.swift](ios/Share%20Extension/ShareViewController.swift)
  (subclass of `RSIShareViewController`).
- Replace the generated **`Info.plist`** contents with
  [ios/Share Extension/Info.plist](ios/Share%20Extension/Info.plist) (accepts
  images/videos/files). Keep `MainInterface.storyboard`.

### 3. App Group on BOTH targets
Add the same App Group to Runner and the extension so they share a container:
- Select the **Runner** target → **Signing & Capabilities → ＋ Capability → App
  Groups** → add **`group.com.sophie.sophie`**.
- Select the **Share Extension** target → same → add **`group.com.sophie.sophie`**.
- (Provided entitlements files match this id; let Xcode manage them or point
  `CODE_SIGN_ENTITLEMENTS` at the provided files.)

### 4. Give the extension the plugin pod
Add to `ios/Podfile` (at the bottom, outside the Runner target):
```ruby
target 'Share Extension' do
  inherit! :search_paths
  pod 'receive_sharing_intent', :path => '.symlinks/plugins/receive_sharing_intent/ios'
end
```
Then:
```bash
cd ios && LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 pod install && cd ..
```

### 5. Match settings & build
- Share Extension target → **General**: iOS Deployment Target = 12.0 (same as
  Runner); bundle id `com.sophie.sophie.ShareExtension`; signing Team = same as
  Runner.
- Rebuild: `flutter build ipa` (bump the build number first).

## Test
On the device: open **Photos → pick an item → Share → Sophie**. Sophie opens and
the item appears in **Archive**. Same from **Files** and other apps.

## Notes
- Sharing **text/URLs** is ignored (Archive is for media/files).
- Until these Xcode steps are done, the app runs fine — sharing just won't route
  in (the receiver no-ops safely).
