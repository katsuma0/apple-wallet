# Getting Wallet Maker onto the App Store

Everything that can be done in code is done. What's left needs your accounts, so it's on you. Work through it top to bottom.

## Already handled in the project

- App icon (1024 by 1024, no transparency). Regenerate it with `python3 tools/make_icon.py WalletMaker/Assets.xcassets/AppIcon.appiconset/AppIcon.png` if you tweak the design.
- Privacy manifest (`WalletMaker/PrivacyInfo.xcprivacy`). It declares no tracking and no collected data.
- Plain-language permission prompts for the camera and location.
- A signing service so people without a developer account can add passes (see `server/README.md`).
- First-launch welcome screen, simpler editor, and advanced options tucked away.

## 1. Deploy the signing service

Follow `server/README.md`. Without it, App Review can't add a pass and will reject the app for not working.

## 2. Fill in `WalletMaker/AppConfig.swift`

- `signingServiceURL`: the Worker URL from step 1.
- `signingServiceKey`: the app key from step 1.
- `privacyPolicyURL` and `supportURL`: where you host the two pages in `docs/`. A free GitHub Pages site, Notion page or Carrd page all work. Apple just needs a public link.

## 3. Set up the project in Xcode

1. Select the WalletMaker target, then **Signing & Capabilities**. Pick your team.
2. Set the **Bundle Identifier** to something you own, like `com.yourname.walletmaker`. You can't change it after the first upload.
3. Under **General**, check the version is `1.0` and the build is `1`. Bump the build number for every upload.

## 4. Test on your iPhone

Before you upload, make sure on a real phone that:

- A brand new pass from each template adds to Wallet.
- Photo Poster adds and the photo shows (iOS 27).
- Scanning a barcode works.
- Removing your own certificate in Settings still lets you add passes through the signing service.
- Turning on Airplane Mode and tapping Add gives a clear "couldn't reach" message instead of a crash.

## 5. Create the app in App Store Connect

Go to appstoreconnect.apple.com, then **Apps**, then **+**, then **New App**.

- **Name**: Wallet Maker. If it's taken, try "Pass Maker: Custom Wallet Cards". Don't lead with "Apple" or "Wallet" alone.
- **Primary language**: English.
- **Bundle ID**: the one from step 3.
- **SKU**: anything, like `walletmaker1`.

### App information

- **Category**: Utilities. Secondary: Lifestyle.
- **Age rating**: answer No to everything. It comes out 4+.
- **Content rights**: you don't use third-party content.

### App Privacy

Answer **"No, we don't collect data from this app."** That's accurate: photos, words and locations stay on the phone, and the signing service only receives file fingerprints, which can't identify anyone.

### Export compliance

When asked about encryption, say the app uses encryption, then pick the exemption for authentication and digital signatures only. To skip the question on every upload, add `ITSAppUsesNonExemptEncryption` set to `NO` under the target's **Info** tab.

### Store listing text

**Subtitle** (30 characters max):

> Custom passes for Apple Wallet

**Promotional text**:

> Put a favorite photo, a loyalty card or a ticket in your Wallet in under a minute.

**Description**:

> Your Wallet, your way. Wallet Maker turns photos, loyalty cards and just about anything else into passes that sit right next to your other cards in Apple Wallet.
>
> Pick a starting point, add a photo and some words, and tap Add to Apple Wallet. That's it.
>
> WHAT YOU CAN MAKE
> - Photo passes: a favorite picture, your pet, a moment you want close by
> - Loyalty and membership cards: scan the barcode on the plastic one and leave it at home
> - Coupons, tickets and passes for your own events
> - Contact cards and Wi-Fi logins your friends can scan
>
> MAKE IT YOURS
> - Zoom, move, brighten and recolor photos and see exactly how they'll look
> - Design It Yourself: put text and photos anywhere, at any angle, in dozens of fonts
> - Match colors to your photo in one tap
> - QR codes, barcodes and Aztec codes, typed in or scanned with your camera
>
> HANDY EXTRAS
> - Have a pass pop up on your lock screen when you get to the gym or your favorite cafe
> - Get a reminder the day before a coupon expires
> - Make a whole batch from a spreadsheet, like tickets for a party
> - Back up a design or send it to a friend
>
> PRIVATE BY DESIGN
> Your photos and words never leave your iPhone. No accounts, no tracking, no ads.
>
> Wallet Maker isn't made by or affiliated with Apple. Passes you make are for your own use and can't stand in for real airline, event or ID documents.

**Keywords** (100 characters max):

> pass,wallet,card,loyalty,photo,qr,barcode,ticket,coupon,membership,custom,maker,pkpass

### Screenshots

App Store Connect needs at least one set at the 6.9 inch size (1320 by 2868). The simplest way: run the app on an iPhone 16 Pro Max or 17 Pro Max simulator, press Cmd-S in the simulator to save a screenshot, and upload 3 to 5 of them:

1. The template picker
2. The editor with a photo pass
3. The photo editor or Design It Yourself
4. A pass in Wallet (take this one on your phone)

### App Review notes

Paste this into **App Review Information, Notes**:

> Wallet Maker lets people design their own Apple Wallet passes on the device. Passes are signed by our signing service with our Pass Type ID certificate. Only a manifest of file hashes is sent to it, never user content.
>
> To test: tap Make a Pass, pick Photo Card, choose any photo under Photos, Banner, then tap Add to Apple Wallet. No login is needed.
>
> The camera is used only to scan barcodes on cards the user owns. Location is used only when the user taps "Add Where I Am Right Now" to pin a pass to a place.

No demo account is needed.

## 6. Upload

1. In Xcode, set the run destination to **Any iOS Device (arm64)**.
2. **Product**, then **Archive**.
3. In the Organizer window, click **Distribute App**, then **App Store Connect**, then **Upload**.
4. Back in App Store Connect, pick the build on your version page, then **Add for Review**.

Review usually takes a day or two.

## Things App Review might push back on

- **Fake tickets**: the boarding pass and event ticket templates use made-up names on purpose, and the template picker warns people not to copy real tickets. If a reviewer still objects, removing the Boarding Pass template is the quickest fix.
- **"Wallet" in the name**: if they flag it, rename to something like "Pass Maker".
- **iOS 27 features** (Photo Poster, action buttons, Codabar): they're labeled as iOS 27 and fall back gracefully on older systems.
