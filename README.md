# Wallet Maker

An iPhone app that builds your own Apple Wallet passes and signs them right on the phone. No server, no subscription, no pass-builder website holding your certificate hostage.

## What you can customize

- **Style**: generic, store card, coupon, event ticket, boarding pass (air, train, bus, boat). The style also sets the outline: coupons get torn edges, event tickets get a notch.
- **Photos**: icon, logo, strip, thumbnail, background and footer, from Photos, the camera or Files. A built-in editor lets you zoom, drag, brighten and recolor each photo while the pass preview updates live.
- **Free-form canvas**: start from the Design Your Own template and place text and photos anywhere on the strip (or the poster background), at any angle, in 21 fonts, with circle and rounded crops. It gets flattened into the pass image.
- **Photo passes**: Photo Card, Photo Ticket, and Photo Poster for iOS 27, which puts your photo across the top three quarters of the card.
- **Colors**: background, text and labels, or one tap to match them to your photo.
- **Barcodes**: QR, PDF417, Aztec, Code 128, and Codabar on iOS 27. Scan a card you already own and the code drops straight in.
- **Text**: header, primary, secondary, auxiliary and back fields.
- **Lock screen**: up to 10 places (search by name, or "where I'm standing"), plus an expiry date with a reminder the day before.
- **Card photos**: keep a picture of the real card's front and back with the design.
- **Backups**: press and hold a pass to export its design, and import it on another phone.
- **Templates**: loyalty card, membership, event ticket, boarding pass, coupon, contact card and Wi-Fi login.
- **Updates**: edit a pass you already added and tap Add again. The copy in Wallet gets replaced.

Flip **Show advanced features** at the bottom of the editor for the rest: field types and alignment, iBeacons, a relevant date, iOS 27 action buttons, batch-making passes from a spreadsheet, sharing and void switches, grouping, serial numbers, an update server and the NFC block.

## What you can't do, and why

Apple sets these rules, not this app.

- **Somebody needs a paid Apple Developer account.** Wallet only opens passes signed with a Pass Type ID certificate. The signing service lets your account sign for everyone.
- **NFC is locked down.** The app writes the NFC block if you ask, but Wallet rejects it unless Apple has approved your account for NFC passes. Individuals rarely get that.
- **You can't clone a door fob, hotel key, transit card or payment card.** Those live in the Secure Element and Apple hands that access to partners only.
- **A short list of barcode types.** EAN, UPC and Code 39 cards get re-encoded as Code 128. Most scanners don't care.
- **You can't pick the outline.** Wallet draws the shape from the style. There's no way to ship your own cutouts or stamp edges.
- **Wallet's own fields don't move.** The logo, fields and barcode sit where Wallet puts them, in Wallet's font. The free-form canvas only covers the image area, and text on it is a picture, so VoiceOver can't read it.
- **Poster-style event tickets aren't in here yet.** They need a pile of semantic tags and only apply to sports and live shows.

## Setup

1. Open `WalletMaker.xcodeproj` in Xcode 16 or newer.
2. Pick your team under Signing & Capabilities and change the bundle identifier to something of yours.
3. Run it on your iPhone.

To let anyone add passes without their own developer account, deploy the signing service in `server/` and fill in `WalletMaker/AppConfig.swift`. Until then, you can import your own Pass Type ID certificate in the app's Settings.

Shipping it? Follow `docs/APP_STORE.md`.

## How it's built

- `PassCore/` is a dependency-free Swift package: the pass model, `pass.json` writer, SHA-1 and SHA-256, a DER encoder, the PKCS#7 detached signature, and a zip writer. Its tests sign a pass with a throwaway certificate chain and have OpenSSL verify it.
- `server/` is the signing service, a Cloudflare Worker. It signs the manifest with your certificate so users don't need their own.
- `WalletMaker/` is the SwiftUI app: editor, live preview, image rendering, barcode scanner, certificate import and the Add to Wallet sheet.

## Tests

```bash
swift test --package-path PassCore
```

```bash
cd server && npm test
```
