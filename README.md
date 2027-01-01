<div align="center">

<img src="Resources/Readme/hero.svg" alt="Pineash: a pineapple crowned with flames rises from glowing ashes while embers drift upwards" width="100%">

<br>

[![CI](https://img.shields.io/github/actions/workflow/status/iCosiSenpai/Pineash/ci.yml?branch=main&style=for-the-badge&label=CI&labelColor=22121a&color=ff7a2f)](https://github.com/iCosiSenpai/Pineash/actions/workflows/ci.yml)
[![CodeQL](https://img.shields.io/github/actions/workflow/status/iCosiSenpai/Pineash/codeql.yml?branch=main&style=for-the-badge&label=CodeQL&labelColor=22121a&color=ff7a2f)](https://github.com/iCosiSenpai/Pineash/actions/workflows/codeql.yml)
![iOS 17+](https://img.shields.io/badge/iOS-17%2B-ffb347?style=for-the-badge&logo=apple&logoColor=white&labelColor=22121a)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-ffb347?style=for-the-badge&logo=apple&logoColor=white&labelColor=22121a)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-ffd166?style=for-the-badge&logo=swift&logoColor=white&labelColor=22121a)
[![MIT](https://img.shields.io/badge/License-MIT-ffd166?style=for-the-badge&labelColor=22121a)](LICENSE)

<a href="#-what-it-does"><img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=22&duration=2800&pause=900&color=FF7A2F&center=true&vCenter=true&width=720&height=48&lines=Search+every+country+at+once;One+tap%3A+download%2C+install%2C+open;Sideload+with+your+own+certificate;One+certificate+per+device%2C+never+shared" alt="Search every country at once. One tap: download, install, open. Sideload with your own certificate. One certificate per device, never shared."></a>

**[What it does](#-what-it-does)** · **[See it](#-see-it)** · **[Install](#-install)** · **[How it works](#-how-it-works)** · **[Security](#-security)** · **[FAQ](#-faq)**

</div>

<img src="Resources/Readme/divider.svg" alt="" width="100%">

## 🔥 From the ashes of Asspp

On 20 October 2026 [Asspp](https://github.com/Lakr233/Asspp) was archived. It was the friendliest way to use several App Stores from one device, and it went quiet.

**Pineash is what grew back.** A new pineapple from old roots: a new interface, a certificate that belongs only to your device, installs that check the app really opens, and a Mac companion that signs and renews your own IPA files.

It is for people with more than one Apple Account: the app that only exists in the US store, the one your bank publishes in another country, the version you wish you had never updated.

## ✨ What it does

<table>
<tr>
<td width="33%" valign="top">
<img src="Resources/Readme/icon-globe.svg" width="52" alt=""><br>
<b>Every country at once</b><br>
One search looks in the stores of all your accounts and shows where each app is sold.
</td>
<td width="33%" valign="top">
<img src="Resources/Readme/icon-bolt.svg" width="52" alt=""><br>
<b>One tap to install</b><br>
Pineash picks the right account, adds free apps to it, downloads and installs. Or paste an App Store link.
</td>
<td width="33%" valign="top">
<img src="Resources/Readme/icon-sign.svg" width="52" alt=""><br>
<b>Sideload from the Mac</b><br>
Drop an IPA. Change its name, version or ID, sign it with your certificate, install it over cable or Wi-Fi.
</td>
</tr>
<tr>
<td valign="top">
<img src="Resources/Readme/icon-update.svg" width="52" alt=""><br>
<b>Updates and renewals</b><br>
Update everything together. Sideloaded apps are signed again before they expire.
</td>
<td valign="top">
<img src="Resources/Readme/icon-lock.svg" width="52" alt=""><br>
<b>Private by design</b><br>
Passwords stay in the keychain. Each device makes its own certificate, valid only for itself.
</td>
<td valign="top">
<img src="Resources/Readme/icon-history.svg" width="52" alt=""><br>
<b>Earlier versions</b><br>
Browse an app's history and download the version you liked better.
</td>
</tr>
</table>

And when iOS gets in the way, Pineash says what is missing and shows only the next step, in English, Italian or Simplified Chinese.

<img src="Resources/Readme/divider.svg" alt="" width="100%">

## 👀 See it

<div align="center">

<img src="Resources/Readme/demo.gif" alt="Searching two countries at once on an iPhone and opening an app's page" width="300">
&nbsp;&nbsp;
<img src="Resources/Readme/iphone.png" alt="Pineash on iPhone: home, search results from two countries, an app's page" width="560">

<br><br>

<img src="Resources/Readme/mac.png" alt="Pineash on a Mac: signing and installing an IPA on a connected iPhone" width="820">

</div>

## 📦 Install

> [!IMPORTANT]
> Use a **secondary Apple Account**. Pineash talks to Apple with an unofficial protocol, the same one as [ipatool](https://github.com/majd/ipatool): it can stop working at any time, and Apple does not support apps like this.

### Mac

<details open>
<summary><b>Build it yourself</b> (recommended)</summary>

```sh
git clone https://github.com/iCosiSenpai/Pineash.git
cd Pineash
cp Configuration/Developer.xcconfig.template Configuration/Developer.xcconfig
open Pineash.xcworkspace
```

Put your team ID in `Developer.xcconfig`, choose **My Mac** and press Run. That file never leaves your Mac.

</details>

<details>
<summary><b>Download a build</b></summary>

1. Get `Pineash-macOS.zip` from [Releases](https://github.com/iCosiSenpai/Pineash/releases) and move the app to Applications.
2. It is not notarized, so macOS blocks the first launch. Open **System Settings › Privacy & Security** and click **Open Anyway**.
3. Want proof of where it was built? `gh attestation verify Pineash-macOS.zip --repo iCosiSenpai/Pineash`

</details>

### iPhone and iPad

<details open>
<summary><b>From a Mac</b></summary>

Open the workspace as above, choose your device and press Run. Or drop `Pineash-unsigned.ipa` from [Releases](https://github.com/iCosiSenpai/Pineash/releases) on Pineash for Mac: it signs and installs itself.

</details>

<details>
<summary><b>With another signing tool</b></summary>

`Pineash-unsigned.ipa` works with AltStore, SideStore and similar tools.

</details>

To install apps **directly on the device**, iOS has to trust its certificate once. Pineash walks you through it. Installing from the Mac needs none of this.

## ⚙️ How it works

```mermaid
flowchart TD
    S([🔎 Search, or paste a link]) --> A[Pick the account that sells it<br>and add the free app to it]
    A --> D[⬇️ Download from Apple<br>with its original signature]
    F([📄 Your own IPA]) --> N[🔏 Sign it with<br>your certificate]
    D -- on iPhone --> L[Local server on the device<br>iOS asks to confirm]
    D -- from a Mac --> C[Install over cable or Wi-Fi]
    N --> C
    C --> O{Does it open?}
    O -- yes --> Y([🍍 Done])
    O -- locked, or a new account --> W[Shows the one step left<br>and waits for you]
    W --> O

    classDef ember fill:#ff7a2f,stroke:#22121a,color:#fff
    classDef ash fill:#3a2d2f,stroke:#ffb347,color:#fff
    class S,F,Y ember
    class A,D,N,L,C,O,W ash
```

| | iPhone and iPad | Mac |
|---|:---:|:---:|
| Search every country, paste links | ✅ | ✅ |
| Download, earlier versions | ✅ | ✅ |
| Install from the App Store | ✅ | ✅ on a connected device |
| Check that the app opens | | ✅ |
| Update everything | ✅ iOS confirms each | ✅ |
| Sideload and renew your own IPA files | | ✅ |

## 🔒 Security

- **Passwords** live in the system keychain and only ever travel to Apple.
- **Certificates** are created on each device and limited to `localhost`. Asspp shipped the same one to everybody: Pineash finds it and helps you remove it.
- **The server** that hands apps to iOS listens on the device itself and nowhere else.
- **The Mac app** is sandboxed, and refuses IPA files that try to write outside their folder.
- **Releases** are built in public by GitHub Actions, with checksums and attestations.

Found a hole? [Report it privately](https://github.com/iCosiSenpai/Pineash/security/advisories/new). The details are in [SECURITY.md](SECURITY.md).

> [!NOTE]
> Pineash does **not** remove Apple's DRM. Apps from the App Store keep Apple's signature and only open for the account that got them.

## 💬 FAQ

<details>
<summary><b>An app installs but does not open. Why?</b></summary>

It is the first app you install with that account on this device, and Apple has to authorize it once. In the App Store on the device, sign in with that account and download any free app. From then on its apps open normally, even if you switch back to another account. On a Mac, Pineash notices and continues on its own.

</details>

<details>
<summary><b>I installed the certificate and it still is not trusted.</b></summary>

iOS needs a second switch: **Settings › General › About › Certificate Trust Settings**. Pineash for Mac can open that exact page on your device.

</details>

<details>
<summary><b>Do I need a paid developer account to sideload?</b></summary>

No. With a free one apps work for 7 days, then Xcode has to renew the permission: Pineash prepares that for you. With a paid one they last up to a year and Pineash renews them on its own, while it is open and the device is in reach.

</details>

<details>
<summary><b>I come from Asspp. Do I lose anything?</b></summary>

The bundle ID is new, so Pineash installs next to Asspp. Add your accounts again, then delete Asspp and its old certificate.

</details>

## 🌱 Help it grow

Ideas, translations and fixes are welcome: start from [CONTRIBUTING.md](CONTRIBUTING.md).

<div align="center">

<a href="https://github.com/iCosiSenpai/Pineash/graphs/contributors"><img src="https://contrib.rocks/image?repo=iCosiSenpai/Pineash" alt="Contributors"></a>

<br><br>

<a href="https://star-history.com/#iCosiSenpai/Pineash&Date">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=iCosiSenpai/Pineash&type=Date&theme=dark">
<img src="https://api.star-history.com/svg?repos=iCosiSenpai/Pineash&type=Date" alt="Star history" width="620">
</picture>
</a>

</div>

## 🙏 Thanks

To [Lakr Aream](https://github.com/Lakr233) and everyone who built [Asspp](https://github.com/Lakr233/Asspp) and [ApplePackage](https://github.com/Lakr233/ApplePackage): Pineash stands on their work, and the pineapple was their idea. To [ipatool](https://github.com/majd/ipatool), which opened the road.

The code is under the [MIT License](LICENSE). The logo and the banner were made with [Recraft](https://www.recraft.ai) and have [their own terms](Resources/Readme/ARTWORK.md).

Not affiliated with Apple. App Store, iPhone, iPad and Mac are trademarks of Apple Inc.

<img src="https://capsule-render.vercel.app/api?type=waving&section=footer&height=130&color=0:22121a,50:ff7a2f,100:ffd166" alt="" width="100%">
