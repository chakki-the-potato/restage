# Signing and notarization

To let recipients open the app without a warning, sign it with a Developer ID and have Apple notarize it.
This requires a paid Apple Developer Program membership.

The pipeline is already wired up. Once you have an account, you only need to do the two steps below.

## 1. Create a Developer ID certificate

Xcode → Settings → Accounts → select the account → Manage Certificates → `+` → **Developer ID Application**

Check that it was created.

```bash
security find-identity -v -p codesigning | grep "Developer ID"
```

## 2. Store the notarization credentials

Create an app-specific password at [appleid.apple.com](https://appleid.apple.com). It is not your account password.

```bash
xcrun notarytool store-credentials restage \
  --apple-id <Apple account> \
  --team-id <team ID> \
  --password <app-specific password>
```

The team ID is at the top of [developer.apple.com/account](https://developer.apple.com/account).

## After that, the command is the same

```bash
./scripts/make-release.sh 0.3.0
```

`make-release.sh` picks the path on its own.

| State | Result |
|---|---|
| Developer ID present + credentials present | Signed and notarized dmg. **Opens immediately** |
| Developer ID present | Signed only. Right-click Open required |
| Neither | Ad hoc. Right-click Open required |

Notarization is processed on Apple's servers and takes a few minutes.

## Why staple the ticket into the app

`stapler staple` embeds the notarization result in the app. It has two benefits.

- Recipients can verify the app without an internet connection.
- **Apps already downloaded keep opening after the certificate expires.**

The second one matters. The signature carries a timestamp, so released versions stay valid even if
you do not renew the account later. If you do not renew, you just **cannot ship new versions**.

## Why the app is signed with an entitlement

Release builds use the hardened runtime, which notarization requires. Under it, macOS blocks Apple Events
unless the app has the `com.apple.security.automation.apple-events` entitlement. Without it, restage can't
read or open browser tabs, and macOS never shows the automation prompt. `scripts/make-app.sh` signs every
build with `scripts/restage.entitlements`.

## What changes once you have an account

Change the README install instructions to put the dmg first.

```
1. Download the dmg from Releases
2. Open it and drag to Applications
3. Launch and turn on the Accessibility permission
```

No terminal and no Xcode command line tools are needed. The current method requires the Swift compiler,
so anyone who is not a developer can hardly use it. That is the biggest thing the account buys.

Uploading `Casks/restage.rb` to the tap repository also opens the `brew install --cask` path.
