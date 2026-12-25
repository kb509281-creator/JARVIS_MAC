# Private GitHub releases

Jarvis checks GitHub when launched and every 15 minutes. A valid newer release
appears in the menu; installation only starts after the user's confirmation.

## First setup (one time, Mac with Xcode Command Line Tools)

The original 1.2 app does not contain the secure updater. Install the new
bootstrap build once from a trusted source you control. No GitHub token is
bundled. The owner's 1.3 bootstrap already pins a key. On a fresh independent project only, create a signing key outside the repository:

```bash
umask 077
mkdir -p "$HOME/Library/Application Support/JarvisReleaseSigning"
swift scripts/sign-release.swift keygen "$HOME/Library/Application Support/JarvisReleaseSigning/ed25519.key"
```

The command prints the public key only. Put that base64 string in Info.plist
under the string key `JarvisUpdatePublicKey` before building the bootstrap.
Keep the signing key private, backed up securely, and never upload it. If the
key is lost, the app cannot trust future updates; bootstrap again with a new
key using a separate trusted channel. A signed patch may not change the pinned
key.

In GitHub, create a **fine-grained personal access token** restricted to
`kb509281-creator/JARVIS_MAC`, with **Contents: Read-only**, no extra permissions.
The token expires according to the policy selected on GitHub. From the Jarvis
menu, select “Настроить GitHub…” and paste the token into the secure input.
The token is stored in the user's Keychain. It is not a signing key. If GitHub
permissions change, replace the token using the same menu.

## Release procedure

1. Increase `CFBundleShortVersionString` and `CFBundleVersion` in Info.plist;
   the build must always increase; the marketing version can stay 1.4. Use tag v1.4-b6 for build 6 and so on. Keep the pinned release public key unchanged.
2. Run the existing local build and self-tests; verify the macOS binary.
3. Create the three deterministic release files (no ZIP extraction):

```bash
python3 scripts/package-release.py --key "$HOME/Library/Application Support/JarvisReleaseSigning/ed25519.key" --out /tmp/jarvis-release-v1.4
```

4. Publish a non-draft, non-prerelease GitHub Release with tag `v<CFBundleShortVersionString>` for the first build, or `v1.4-b6` for subsequent builds. Attach all three files from the output
   directory: `Jarvis-Update.jarvisupdate`, `Jarvis-Update.manifest.json`,
   `Jarvis-Update.manifest.sig`. Publish only known, reviewed, tested source.
5. The client verifies Ed25519 signature, tag/version/build, package byte
   count and SHA-256, exact signed file list, safe simple source names, key
   pinning and app identifier before running the installer. No GitHub
   Authorization header is sent to CDN redirects.
6. Install with the explicit menu button. The signed installer builds and
   tests in a temporary directory, replaces the single Jarvis.app after keeping a backup outside Applications, and launches
   the new version only after success. Shared JarvisLocal data is not deleted.

A failed download or signature never launches an installer. A local
`.jarvisupdate` from an unverified folder cannot execute through the new
updater. The SHA-256 hash is not a substitute for the pinned signing key.

No paid services are required. The signing key and read-only download token
are separate, and neither belongs in Git, release assets, logs or chat.
