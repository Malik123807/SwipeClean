# SwipeClean

An iOS app for cleaning screenshots, albums and videos by swiping. It is built with SwiftUI, PhotoKit and StoreKit 2.

Swipe right to keep an item and left to mark it for deletion. Nothing is deleted while swiping. A review screen lists the marked items, and iOS asks for confirmation before they are removed.

## Features

- Undo for the last 20 swipes.
- Kept items are remembered and skipped next time.
- Free use covers 30 screenshot swipes per day.
- Premium adds user albums, videos and largest-first sorting.
- An album item can be removed from its album only, without deleting it from the library.
- The interface is in Turkish and English.

## Privacy

The app has no backend and no third-party SDK. It does not upload photos. PhotoKit may download an original from the user's own iCloud library to show it, and StoreKit contacts Apple for purchases.

## Build

iOS 17 or newer and Xcode on macOS are required.

1. Open `SwipeClean.xcodeproj` and select the `SwipeClean` scheme.
2. Set your development team and bundle identifier.
3. Build and run. The scheme uses `Products.storekit`, so purchases are simulated locally.

## Tests

```sh
xcodebuild test \
  -project SwipeClean.xcodeproj \
  -scheme SwipeClean \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO
```

The tests cover the daily limit, the entitlement cache, clean sources and the album picker. GitHub Actions builds the app and runs them for each pull request and each push to `main`.

## Layout

| Path | Content |
|---|---|
| `SwipeClean/` | SwiftUI app |
| `Tests/` | Unit tests |
| `expo-alternative/` | Separate Expo version for trying the swipe flow on iPhone or Android, documented in Turkish |
| `PREMIUM_SETUP.md` | StoreKit products and App Store steps |

## Status

The app is not on the App Store. Purchases are not yet tested in Apple's Sandbox or TestFlight.

## License

MIT
