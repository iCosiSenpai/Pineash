# Security

## Reporting a vulnerability

Please use [private vulnerability reporting](https://github.com/iCosiSenpai/Pineash/security/advisories/new) and never a public issue. Say what an attacker could do, on which platform, and how to reproduce it. Do not include real Apple Account credentials.

You can expect a first answer within a week. Only the latest release is supported.

## What Pineash protects, and how

| | |
|---|---|
| **Apple Account passwords and tokens** | Kept in the system keychain only. They are sent to Apple's servers and nowhere else. Saved downloads carry no credentials, and logs never contain them. |
| **Local certificate** | Every device creates its own. Name constraints limit it to `localhost`, so even a stolen key cannot impersonate a website. Details in [LOCAL_CERTIFICATES.md](Resources/Document/LOCAL_CERTIFICATES.md). |
| **Local server** | Listens on `127.0.0.1` only. Other devices on the network cannot reach it. |
| **Files you open** | The Mac app is sandboxed. IPA entries and links that lead outside their own folder are refused. |
| **Releases** | Built by GitHub Actions from public code, with checksums and a build attestation. |

## Verifying a download

```sh
shasum -a 256 -c SHA256SUMS
gh attestation verify Pineash-macOS.zip --repo iCosiSenpai/Pineash
```

## Out of scope

Pineash does not remove or bypass Apple's DRM. Requests for that, and reports that it refuses to do it, are closed.
