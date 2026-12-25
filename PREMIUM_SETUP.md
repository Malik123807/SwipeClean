# SwipeClean Premium setup

The iOS app target is the SwiftUI app with bundle identifier `com.malik.swipeclean`. The Expo app remains an independent QR testing alternative; Expo Go does not exercise StoreKit purchases.

## Product identifiers

| Product | StoreKit ID | App Store Connect type |
|---|---|---|
| Yearly Premium | `com.malik.swipeclean.premium.yearly` | Auto-renewable subscription |
| Lifetime Premium | `com.malik.swipeclean.premium.lifetime` | Non-consumable |
| Weekly Premium | `com.malik.swipeclean.premium.weekly` | Reserved; disabled in the first release |

Create a subscription group for the yearly plan. The lifetime purchase is a separate non-consumable product; it does not belong inside the subscription group. Set production prices and Turkish/English metadata in App Store Connect. The amounts in `SwipeClean/Resources/Products.storekit` are mock values for local testing only.

## Local StoreKit testing

The shared `SwipeClean` Xcode scheme points to `SwipeClean/Resources/Products.storekit`. Run the app from Xcode to test purchases and refunds without charging an Apple Account. The scheme includes unit tests for the daily usage limiter and entitlement cache.

The same checks run on a hosted Mac with:

```sh
xcodebuild test \
  -project SwipeClean.xcodeproj \
  -scheme SwipeClean \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO
```

## Before App Store submission

- Enroll in the Apple Developer Program and create the App Store Connect app using bundle ID `com.malik.swipeclean`.
- Create the yearly subscription group/product and the lifetime non-consumable using the IDs above, then choose the actual Turkish storefront price tiers.
- Provide a public Privacy Policy URL in App Store Connect. The app contains an in-app privacy explanation, but the store listing still needs a public URL.
- Add the final support email and confirm the privacy and renewal wording before submitting.
- Test purchases, restore, subscription expiry, refunds, and Ask to Buy in Sandbox/TestFlight after the products are available.

