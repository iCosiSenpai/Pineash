# Contributing

Thanks for helping the pineapple grow.

## Getting started

1. Install Xcode 26 or later.
2. Clone the repository and copy the signing template:
   ```sh
   cp Configuration/Developer.xcconfig.template Configuration/Developer.xcconfig
   ```
3. Put your team ID in it. The file is ignored by Git, so it stays on your Mac.
4. Open `Pineash.xcworkspace` (not the `.xcodeproj`) and run.

[AGENTS.md](AGENTS.md) explains how the code is organised.

## Before you open a pull request

```sh
xcodebuild -workspace Pineash.xcworkspace -scheme Pineash -destination 'platform=macOS' test
bash Resources/Scripts/check.downloads.sh
```

- Keep one topic per pull request and say what you tried on a real device.
- Every sentence the user reads goes through `Localizable.xcstrings`, in English, Italian and Simplified Chinese.
- Never commit accounts, device identifiers, certificates, provisioning profiles or IPA files from the App Store.

## What is not accepted

Anything that removes or works around Apple's DRM, shares paid apps, or collects credentials.

By contributing you agree that your work is released under the [MIT License](LICENSE).
