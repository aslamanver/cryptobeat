# CryptoBeat — Installation Guide

CryptoBeat shows a live stock or crypto price from Bybit in your menu bar. Click it to search and choose any of Bybit's tokenized stocks (Google, Apple, Tesla, SpaceX…) or cryptocurrencies (Bitcoin, Ethereum…).

It has no window and no Dock icon, and it doesn't appear in Applications, Launchpad or Spotlight. It lives only in the menu bar.

<img src="docs/demo/screenshot-btc.png" width="420" alt="CryptoBeat: live price in the menu bar and the dropdown to search and choose stocks and crypto">

---

[![Download CryptoBeat.dmg](https://img.shields.io/badge/Download-CryptoBeat.dmg-2ea44f?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/aslamanver/cryptobeat/releases/latest/download/CryptoBeat.dmg)
[![Latest release](https://img.shields.io/github/v/release/aslamanver/cryptobeat?style=for-the-badge&label=Latest)](https://github.com/aslamanver/cryptobeat/releases)
[![Build Status](https://img.shields.io/github/actions/workflow/status/aslamanver/cryptobeat/build.yml?branch=main&style=for-the-badge&logo=githubactions&logoColor=white&label=Build)](https://github.com/aslamanver/cryptobeat/actions/workflows/build.yml)
[![GitHub stars](https://img.shields.io/github/stars/aslamanver/cryptobeat?style=for-the-badge&logo=github&label=Stars&color=f7931a)](https://github.com/aslamanver/cryptobeat/stargazers)
[![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-db61a2?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/aslamanver)
[![Donate with PayPal](https://img.shields.io/badge/Donate-PayPal-0070ba?style=for-the-badge&logo=paypal&logoColor=white)](https://www.paypal.com/donate/?hosted_button_id=YH6UDXSUFKAXW)

⭐ **Like CryptoBeat?** [Give it a star on GitHub](https://github.com/aslamanver/cryptobeat) — it's free, takes one click, and helps other people find it. Want to do more? [♡ Sponsor it](https://github.com/sponsors/aslamanver) or [donate with PayPal](https://www.paypal.com/donate/?hosted_button_id=YH6UDXSUFKAXW).

---

## Requirements

- macOS 13 Ventura or later
- An administrator password, only if you install for all users
- Internet connection

---

## Install

### Step 1 — Open the DMG

Download [CryptoBeat.dmg](https://github.com/aslamanver/cryptobeat/releases/latest/download/CryptoBeat.dmg), then double-click it. A window opens with **Install CryptoBeat.pkg** and a **README** link that opens this guide online.

### Step 2 — Run the installer

Double-click **Install CryptoBeat.pkg**.

CryptoBeat is not signed with an Apple Developer certificate, so macOS blocks the installer the first time:

**macOS 15 Sequoia or later**

1. macOS shows *"Install CryptoBeat.pkg" Not Opened*. Click **Done**
2. Open **System Settings → Privacy & Security**
3. Scroll down to the **Security** section
4. Click **Open Anyway** next to "Install CryptoBeat.pkg"
5. Click **Open Anyway** again and enter your password

**macOS 13 Ventura / 14 Sonoma**

1. **Right-click** **Install CryptoBeat.pkg** → **Open**
2. Click **Open** on the warning dialog

### Step 3 — Choose who it's for

Click **Continue**. On the **Installation Type** page, click **Change Install Location…** and choose:

| Option | Password | Notes |
|---|---|---|
| **Install for all users of this computer** | Administrator password | Recommended: the app can't be changed without admin rights |
| **Install for me only** | None | Use this if you don't have an administrator password |

Either way, CryptoBeat only starts for **your** user account (see *Where it's installed*).

### Step 4 — Finish

Click **Continue** → **Install** (enter your administrator password if asked), then click **Close**.

That's it. The price appears in your menu bar within a few seconds:

<img src="docs/demo/screenshot-spcx.png" width="520" alt="Menu bar showing 🚀 SPCX $139.85 😊1.40%">

It starts with SpaceX (SPCX). Click the price to choose something else.

macOS may show a *"Background Items Added"* notification. This is expected.

You can eject and delete the DMG afterwards.

---

## Using CryptoBeat

The menu bar shows the symbol you chose, its price and its 24-hour change. For example, with Bitcoin chosen:

<img src="docs/demo/screenshot-btc.png" width="500" alt="Menu bar showing 🚀 BTC $59,817 😭1.46%">

😊 means the price is up over the last 24 hours, 😭 means it's down. It updates every **10 seconds**.

### Choose a stock or cryptocurrency

Click the price in the menu bar. A dropdown opens:

<img src="docs/demo/screenshot-options.png" width="420" alt="CryptoBeat dropdown: search box, stocks and crypto with prices and 24-hour change">

- **Search**: type a name or code, for example `goo`, `tesla`, `btc` or `bitcoin`
- **Choose**: click a row, or use **↑ ↓** and press **Return**. **Esc** closes the dropdown
- Stocks are listed A–Z. Cryptocurrencies are listed by trading volume, most traded first
- Your choice is remembered, including after a restart
- Search only works while you're online

### Buttons

| Button | What it does |
|---|---|
| **↻** (right of the search box) | Updates the whole list now: all prices and any newly listed stocks or coins. Also checks for a new version of CryptoBeat |
| **🗑** (bottom left) | Uninstalls CryptoBeat (asks first) |
| **⏻** (bottom right) | Quits CryptoBeat until you next log in (asks first) |

### How up to date the prices are

| Where | Updated |
|---|---|
| Menu bar, and your chosen row in the dropdown | Every 10 seconds |
| All other rows in the dropdown | Once every 24 hours, or when you click **↻** |

**"Prices as of"** at the bottom of the dropdown shows when the whole list was last updated. This keeps data use low: about 9 MB a day, mostly for the 10-second update of your chosen symbol.

---

## Start at Login

CryptoBeat starts automatically every time you log in, including after a restart. If it ever crashes, it restarts by itself.

You can see it in **System Settings → General → Login Items & Extensions → Background App Activity**.

- **Don't want it to start at login?** Switch **CryptoBeat** off there.
- **Want it back?** Switch it on again. It starts at your next login.

### After clicking Quit

Clicking **⏻** asks you to confirm first. CryptoBeat then stays closed until you next log in. It isn't in Applications, Launchpad or Spotlight, so use one of these to start it again:

| Way | How |
|---|---|
| **Log out and back in**, or restart | CryptoBeat starts automatically at login |
| **Run the installer again** | Open `CryptoBeat.dmg` → **Install CryptoBeat.pkg**, using the same option as before (all users, or me only) |
| **Finder** | **Go → Go to Folder…** (⇧⌘G), paste the folder below, press Return, then double-click **CryptoBeat** |
| **Terminal** | Run the command below |

Folder for the Finder option:

- Installed for all users: `/Library/Application Support/CryptoBeat.noindex`
- Installed for me only: `~/Library/Application Support/CryptoBeat.noindex`

Terminal command (works for both install types):

```
launchctl kickstart gui/$(id -u)/com.crbeat.CryptoBeat.agent
```

It appears in the menu bar within a few seconds and still starts automatically at every login.

> If you switched CryptoBeat off in **Background App Activity**, switch it on again first. Otherwise only the Finder option and the installer will start it.

---

## Update

CryptoBeat checks for a new version when it starts (for example at login), once a day, and each time you click **↻**. When one is available, the dropdown shows it above the footer:

1. Click the price in the menu bar
2. Click **Update** next to *"CryptoBeat 2.1 is available"*
3. A progress bar shows the download. CryptoBeat then checks that the download is genuine
4. If you installed for all users, enter your administrator password. "Me only" installs don't ask
5. The price disappears from the menu bar for a few seconds and comes back with the new version. Your chosen symbol is kept

There is no Installer window and no "Open Anyway" step. Nothing is downloaded until you click **Update**.

**Is it safe?** Every release is signed with a private key that only the CryptoBeat project has. CryptoBeat installs a download only if its signature matches the public key built into the app, for that exact version. A changed or replaced file is refused with *"The download isn't signed by CryptoBeat"*.

**Updating by hand** works too: download the new `CryptoBeat.dmg` from the [Releases page](https://github.com/aslamanver/cryptobeat/releases/latest), run **Install CryptoBeat.pkg** and choose the same option as before. You don't need to uninstall first.

> **Switching from "all users" to "me only"?** Uninstall first (it needs your administrator password). Otherwise the old all-users copy stays on disk, unused. To remove it afterwards, run the "Installed for all users" command under **Uninstall**. Switching the other way around cleans up automatically.

---

## Uninstall

1. Click the price in the menu bar
2. Click the **🗑** trash icon in the bottom-left corner of the dropdown
3. Click **Uninstall** (and enter your administrator password if you installed for all users)

CryptoBeat disappears from the menu bar and is removed from your Mac. Its entry in Background App Activity disappears after you next log out and back in.

Your settings file (about 64 KB, see *Where it's installed*) is kept, so a reinstall remembers your chosen symbol. To remove it too, run this in Terminal after uninstalling:

```
defaults delete com.crbeat.CryptoBeat
```

**If CryptoBeat isn't running** (for example, you quit it), run this in Terminal:

Installed for all users:
```
sudo "/Library/Application Support/CryptoBeat.noindex/CryptoBeat.app/Contents/Resources/uninstall.sh" $(id -u)
```

Installed for me only:
```
~/Library/Application\ Support/CryptoBeat.noindex/CryptoBeat.app/Contents/Resources/uninstall.sh
```

---

## Troubleshooting

| Problem | Fix |
|---|---|
| "Install CryptoBeat.pkg" Not Opened | System Settings → Privacy & Security → **Open Anyway** (see Step 2) |
| No "Open Anyway" button | Double-click the installer once first, then check Privacy & Security again within an hour |
| No price in the menu bar after installing | Wait up to a minute. If it's still missing, log out and back in |
| Price doesn't appear after login | Check CryptoBeat is switched on in Login Items → Background App Activity |
| Menu bar is full and the price is hidden | Quit some other menu bar apps, or hold ⌘ and drag menu bar icons to make room |
| "🚀 Offline" shown | No internet connection, and no price has been fetched yet |
| ✈ shown before the price | No internet. The last known price is displayed |
| Search box says *"Search is unavailable offline"* | No internet. Search comes back by itself when you're online again |
| Prices in the dropdown look old | Only your chosen symbol updates every 10 seconds. Click **↻** to update the rest (see *How up to date the prices are*) |
| A new coin or stock is missing from the list | The list updates every 24 hours. Click **↻** to update it now |
| A new version is out but **Update** isn't shown | CryptoBeat checks when it starts and once a day. Click **↻** to check now. Versions before 2.1 can't update themselves: install the new version by hand once (see **Update**) |
| *"The update didn't finish"* | Click **Try Again**. Details are in `/var/log/install.log`. If it keeps failing, update by hand (see **Update**) |
| *"The download isn't signed by CryptoBeat"* | The download was changed or damaged on the way, so it wasn't installed. Try again later, or download the DMG from the Releases page |
| Uninstall didn't remove CryptoBeat | Run the Terminal command for your install type (see **Uninstall**). Details of the last attempt are in `/tmp/cryptobeat-uninstall-<number>.log` until the next restart |

---

## Viewing the logs

CryptoBeat records every request it sends to Bybit and GitHub. The messages go to the macOS system log, not to a file, so use the commands below in Terminal.

> Type `/usr/bin/log` in full. In zsh (the default shell), plain `log` is a different command and fails with *"too many arguments"*.

**Watch live** (press Ctrl+C to stop):

```
/usr/bin/log stream --level debug --style compact --predicate 'subsystem == "com.crbeat.CryptoBeat"'
```

Each request appears as one line, for example:

```
2026-12-02 18:35:44.604 Db CryptoBeat[3639:2936b9] [com.crbeat.CryptoBeat:network] GET tickers?category=spot&symbol=NVDAXUSDT
```

**Just the time and the request:**

```
/usr/bin/log stream --level debug --style compact --predicate 'subsystem == "com.crbeat.CryptoBeat"' | awk '/GET/ {print $2, $NF}'
```

**Save to a file** you can open with `cat`, `tail` or any text editor:

```
/usr/bin/log stream --level debug --style compact --predicate 'subsystem == "com.crbeat.CryptoBeat"' > ~/cryptobeat.log &
tail -f ~/cryptobeat.log
```

Press Ctrl+C to stop `tail`, then run `kill %1` in the same window to stop saving. Delete `~/cryptobeat.log` when you no longer need it.

What you should see:

| When | Request |
|---|---|
| Every 10 seconds | `tickers?category=spot&symbol=…` for the selected symbol only |
| Every 24 hours, and each time you click ↻ | `instruments-info?category=spot&limit=1000` then `tickers?category=spot` (all symbols) |
| When you choose a symbol | `tickers?category=spot&symbol=…` for that symbol, straight away |
| When CryptoBeat starts, once a day, and each time you click ↻ | `https://api.github.com/repos/aslamanver/cryptobeat/releases/latest` (new version check) |
| After you click **Update** | The download of `CryptoBeat.pkg` |
| Opening or closing the dropdown, searching | Nothing |

Notes:

- Messages are shown only while a `log stream` command is running. macOS doesn't keep them, so you can't look up past requests afterwards
- Only requests are logged. Clicks, menu bar changes and prices aren't
- The uninstaller has its own log file: see **Troubleshooting**

---

## Where it's installed

| What | Installed for all users | Installed for me only |
|---|---|---|
| App | `/Library/Application Support/CryptoBeat.noindex/CryptoBeat.app` | `~/Library/Application Support/CryptoBeat.noindex/CryptoBeat.app` |
| Owned by | `root` (can't be modified without admin rights) | You |
| Installer receipt | `pkgutil --pkgs` | `pkgutil --volume ~ --pkgs` |
| Background agent | Inside the app, registered for your user account | Same |
| Settings | `~/Library/Preferences/com.crbeat.CryptoBeat.plist`: your chosen symbol and the last downloaded list and prices (about 64 KB) | Same |
| Update download | `~/Library/Caches/com.crbeat.CryptoBeat/Update`, only while updating (deleted afterwards) | Same |

The folder name ends in `.noindex` so Spotlight doesn't index it.

> CryptoBeat is set up for the user who installed it. "All users" only means where the app is stored: other user accounts on the same Mac don't get it automatically.

---

## Data Source

Prices come from the **Bybit Exchange API** (public endpoints, no account or API key needed):

| Request | Used for | Size |
|---|---|---|
| `api.bybit.com/v5/market/tickers?category=spot&symbol=…` | Your chosen symbol, every 10 seconds | ~1 KB |
| `api.bybit.com/v5/market/instruments-info?category=spot` | List of stocks and coins, every 24 hours or on ↻ | ~33 KB |
| `api.bybit.com/v5/market/tickers?category=spot` | All prices, every 24 hours or on ↻ | ~53 KB |

Names such as "Google" or "Bitcoin" come from a small list inside the app, because Bybit only provides codes. Symbols without a known name show their code.

New versions are checked on **GitHub** (no account needed) when CryptoBeat starts, once a day, and each time you click ↻:

| Request | Used for | Size |
|---|---|---|
| `api.github.com/repos/aslamanver/cryptobeat/releases/latest` | New version check: at start, once a day, or on ↻ | ~10 KB |
| `CryptoBeat.pkg` and `CryptoBeat.pkg.sig` from the release | Only after you click **Update** | ~5 MB |

Like Bybit, GitHub sees your IP address. No cookies are stored and nothing about you or your Mac is sent.

---

## Publishing a release

*For maintainers.* Releases are built by GitHub Actions when a version tag is pushed:

```
git tag -m "CryptoBeat 2.1" v2.1
git push origin v2.1
```

The release gets `CryptoBeat.dmg` for new installs, plus `CryptoBeat.pkg` and `CryptoBeat.pkg.sig`, which installed copies update from.

**Signing key (one-time setup).** The app accepts only updates signed with the private key that matches `update-public-key.txt`. The private key is stored as the repository secret `UPDATE_SIGNING_KEY` (Settings → Secrets and variables → Actions). Releases fail without it.

```
gh secret set UPDATE_SIGNING_KEY --repo aslamanver/cryptobeat < ~/.config/cryptobeat/update-signing-key
```

Keep a backup of the private key somewhere safe, such as a password manager. Never commit it. If it's lost, installed copies can't update automatically any more: create a new key pair with `swift scripts/update-signing.swift generate <file>`, commit the new `update-public-key.txt`, and ask users to install the next version by hand once.

---

## Support the project

CryptoBeat is free. If you find it useful, please **[⭐ star it on GitHub](https://github.com/aslamanver/cryptobeat)**. It shows the project is appreciated and helps others discover it.

If CryptoBeat saves you time, you can also **[♡ sponsor it on GitHub](https://github.com/sponsors/aslamanver)** or **[donate with PayPal](https://www.paypal.com/donate/?hosted_button_id=YH6UDXSUFKAXW)**. Sponsorship helps keep it maintained, updated and free for everyone.

---

*CryptoBeat — Built with Swift for macOS*
