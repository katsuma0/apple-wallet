# Signing service

Wallet won't open a pass unless it's signed with a Pass Type ID certificate from a paid Apple Developer account. Your users won't have one, so this small service signs passes for them with yours.

It only ever sees `manifest.json`: file names and their fingerprints. Photos and pass text stay on the phone.

It runs on Cloudflare Workers. The free plan covers 100,000 requests a day, which is plenty.

## Set it up

You need Node.js and a free Cloudflare account. Run these from this `server` folder on your Mac.

### 1. Turn your certificate into the two files the service needs

Export your Pass Type ID certificate from Keychain Access as `pass.p12` (you did this already for the app), then:

```bash
openssl pkcs12 -legacy -in pass.p12 -clcerts -nokeys -out signer-cert.pem
```

```bash
openssl pkcs12 -legacy -in pass.p12 -nocerts -nodes | openssl pkcs8 -topk8 -nocrypt -out signer-key.pem
```

If `-legacy` gives an error, run the same commands without it.

### 2. Get Apple's intermediate certificate

```bash
curl -sO https://www.apple.com/certificateauthority/AppleWWDRCAG4.cer && openssl x509 -inform DER -in AppleWWDRCAG4.cer -out wwdr.pem
```

### 3. Log in to Cloudflare and store the secrets

```bash
npx wrangler login
```

```bash
npx wrangler secret put SIGNER_CERT < signer-cert.pem
```

```bash
npx wrangler secret put SIGNER_KEY < signer-key.pem
```

```bash
npx wrangler secret put WWDR_CERT < wwdr.pem
```

Pick any long random string as an app key, so random visitors can't use your service:

```bash
openssl rand -hex 24 | tee app-key.txt | npx wrangler secret put APP_KEY
```

### 4. Deploy

```bash
npx wrangler deploy
```

It prints a URL like `https://wallet-maker-signer.yourname.workers.dev`.

### 5. Point the app at it

In `WalletMaker/AppConfig.swift`, set `signingServiceURL` to that URL and `signingServiceKey` to the contents of `app-key.txt`.

Then delete `signer-key.pem`, `pass.p12` and `app-key.txt` from your Mac, or move them somewhere safe. Never commit them.

### Check it works

```bash
curl -H "x-app-key: $(cat app-key.txt)" https://wallet-maker-signer.yourname.workers.dev/config
```

You should see your pass type ID and team ID.

## Be aware

- **Anyone with your app can sign passes as you.** The app key stops casual abuse, but it ships inside the app, so a determined person can pull it out. Passes signed this way carry your team ID. If you ever see abuse, add rate limiting in the Cloudflare dashboard or rotate the key.
- **Your certificate expires after a year.** Make a new one at developer.apple.com, repeat steps 1 and 3, and you're done. Users don't need an app update.

## Tests

```bash
npm test
```

The tests make a throwaway certificate, sign a manifest, and have OpenSSL check the signature.
