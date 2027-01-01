# Local installation certificates

iOS installs apps through `itms-services://` only from an HTTPS server it
trusts. Each copy of Pineash creates its own certificate authority the first time
it is needed. Nothing is shared between devices and no key is in this repository.

- The authority is stored in the keychain of that device only and is never
  synced or backed up to another one.
- Name constraints limit it to `localhost`, `localhost.qaq.wiki` and
  `127.0.0.1`. Even a stolen key could not impersonate a real website.
- The server certificate lasts 397 days and renews itself from the same
  authority, so the user trusts the certificate once.
- The server listens on `127.0.0.1` only, so other devices on the network cannot
  reach it.

`app.localhost.qaq.wiki` is a public name that resolves to `127.0.0.1`. When a
network drops that answer, Pineash uses `localhost` instead.

## Two steps on the device

iOS installs a certificate without trusting it for HTTPS. That takes a second
switch, in Settings › General › About › Certificate Trust Settings. Pineash tells
the two cases apart and shows only the step that is missing.

Since iOS 18 an app can only open Settings on its Apps page, so the steps name
the way from there. A Mac can open the exact page on a connected device.

## Certificates from Asspp

Up to Asspp 4.2.2 every copy shared one authority. The private key of the one
used until 4.2.1 is in Asspp's public Git history, so a device that still trusts
it can be deceived by anyone on the same network. Pineash detects both shared
authorities and helps remove them: one click on a Mac, or guided steps on the
device itself, where iOS lets nobody but the user do it.
