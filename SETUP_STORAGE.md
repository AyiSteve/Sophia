# Archive cloud backup — Google Drive

The Archive stores files **on-device** by default. Each item has a **"Save to
Drive"** button that uploads it into a **"Sophie"** folder in the user's Google
Drive.

## Setup

**None required.** It reuses the Drive access Sophie already has:
- The Drive API is already enabled for the project.
- The `drive.file` scope (already granted at sign-in) lets Sophie create the
  "Sophie" folder and upload files into it. `drive.file` is least-privilege —
  Sophie can only see/manage files it created, not the user's whole Drive.

## How it works

- First "Save to Drive" creates a folder named **Sophie** at the root of the
  user's Drive (reused on every subsequent save).
- The file is uploaded into that folder; the item is marked **In Drive ☁️** and
  links to `drive.google.com`.
- On-device storage is the source of truth; Drive is an optional backup/share
  copy per item.

## Notes

- Because of `drive.file`, the app finds the **Sophie** folder it created. If the
  user deletes that folder in Drive, the next save recreates it.
- No Firebase Storage is used for the Archive (that approach was dropped in favor
  of Drive). `firebase_storage` remains a dependency but is currently unused —
  safe to remove later.
