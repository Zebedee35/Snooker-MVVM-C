# App Store listing text

One file per storefront locale, to be pasted into App Store Connect by hand.
There is no fastlane setup in this project, so nothing here is uploaded
automatically.

Character counts were checked against Apple's limits when these were written.
If you edit a field, re-check it — App Store Connect silently truncates some
fields and rejects others.

| Field            | Limit |
|------------------|-------|
| Name             | 30    |
| Subtitle         | 30    |
| Promotional text | 170   |
| Keywords         | 100   |
| Description      | 4000  |
| What's New       | 4000  |

Keywords are comma-separated with no spaces — a space after a comma costs a
character and buys nothing. Do not repeat words already in the name or
subtitle; Apple indexes those separately.

## Screenshots

`AppStoreSS/` holds the current English screenshots. App Store Connect lets a
localization inherit them, so Turkish and Chinese will show the English shots
unless you upload translated ones. Worth redoing eventually — the app now
renders fully in both languages — but it does not block the release.

## Mainland China

Adding Simplified Chinese does **not** require anything special: the
localization is visible in every storefront, and Chinese speakers in Hong
Kong, Taiwan, Singapore and elsewhere get it immediately.

Distributing in the **mainland China** storefront is a separate matter — Apple
has required an ICP filing (备案) for apps served there since 2023, and the
app's backend sits outside China. Check Apple's current requirements before
ticking that storefront; everything else here works without it.
