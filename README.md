# Wallet Maker

An iPhone app that builds your own Apple Wallet passes and signs them right on the phone. No server, no subscription, no pass-builder website holding your certificate hostage.

## What you can customize

- **Style**: generic, store card, coupon, event ticket, boarding pass (air, train, bus, boat).
- **Colors**: background, text and labels.
- **Images**: icon, logo, strip, thumbnail, background and footer, from Photos or Files. The app cuts the @1x, @2x and @3x sizes for you.
- **Barcodes**: QR, PDF417, Aztec and Code 128. You can scan a card you already own with the camera and the code drops straight in.
- **Fields**: header, primary, secondary, auxiliary and back. Text, dates, numbers or currency, with alignment and change messages.
- **Lock screen triggers**: up to 10 locations (including "where I'm standing right now"), iBeacons, a relevant date and an expiry date.
- **Extras**: block sharing, void a pass, group tickets, serial numbers, an update server URL, and the NFC payload block.
- **Photo passes**: Photo Card, Photo Ticket and an experimental full-card Photo Poster for iOS 27.
- **Templates**: loyalty card, membership, event ticket, boarding pass, coupon, contact card and Wi-Fi login.
- **Updates**: edit a pass you already added and tap Add again. The copy in Wallet gets replaced.

## What you can't do, and why

Apple sets these rules, not this app.

- **You need a paid Apple Developer account.** Wallet only opens passes signed with a Pass Type ID certificate, and only paid accounts can create one. You can design passes without it, but you can't add them.
- **NFC is locked down.** The app writes the NFC block if you ask, but Wallet rejects it unless Apple has approved your account for NFC passes. Individuals rarely get that.
- **You can't clone a door fob, hotel key, transit card or payment card.** Those live in the Secure Element and Apple hands that access to partners only.
- **Four barcode types, that's it.** EAN, UPC and Code 39 cards get re-encoded as Code 128. Most scanners don't care.
- **Layout belongs to Wallet.** You pick the style and fill the slots. You don't get free-form positioning or custom fonts.
- **Poster-style event tickets aren't in here yet.** They need a pile of semantic tags and only apply to sports and live shows.

## Setup

1. Open `WalletMaker.xcodeproj` in Xcode 16 or newer.
2. Pick your team under Signing & Capabilities and change the bundle identifier to something of yours.
3. Run it on your iPhone.
4. In the app, open Settings (the gear) and follow the five steps to import your Pass Type ID certificate as a `.p12`.

The certificate sits in the phone's keychain. The only network call the app makes is a one-time download of Apple's public WWDR intermediate certificate.

## How it's built

- `PassCore/` is a dependency-free Swift package: the pass model, `pass.json` writer, SHA-1 and SHA-256, a DER encoder, the PKCS#7 detached signature, and a zip writer. Its tests sign a pass with a throwaway certificate chain and have OpenSSL verify it.
- `WalletMaker/` is the SwiftUI app: editor, live preview, image rendering, barcode scanner, certificate import and the Add to Wallet sheet.

## Tests

```bash
swift test --package-path PassCore
```
