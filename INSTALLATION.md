# CryptoBeat — Installation Guide

CryptoBeat shows a live crypto price from Bybit in your menu bar.

It has no window and no Dock icon, and it doesn't appear in Applications, Launchpad or Spotlight. It lives only in the menu bar.

---

## Requirements

- macOS 13 Ventura or later
- An administrator password, only if you install for all users
- Internet connection

---

## Install

### Step 1 — Open the DMG

Double-click `CryptoBeat.dmg`. A window opens with **Install CryptoBeat.pkg** and this guide.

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

```
🚀 $67,432  😊2.31%
```

macOS may show a *"Background Items Added"* notification. This is expected.

You can eject and delete the DMG afterwards.

---

## Using CryptoBeat

- The price updates every **10 seconds**
- Click the price in the menu bar for options:

| Option | Description |
|---|---|
| CryptoBeat vX.Y (N) | Installed version (not clickable) |
| Refresh | Fetch the latest price now |
| Uninstall CryptoBeat… | Remove CryptoBeat from your Mac |
| Quit | Close CryptoBeat until you next log in |

---

## Start at Login

CryptoBeat starts automatically every time you log in, including after a restart. If it ever crashes, it restarts by itself.

You can see it in **System Settings → General → Login Items & Extensions → Background App Activity**.

- **Don't want it to start at login?** Switch **CryptoBeat** off there.
- **Want it back?** Switch it on again. It starts at your next login.

### After clicking Quit

CryptoBeat stays closed until you next log in. To start it right away, log out and back in, or run the installer again.

---

## Update

Run the new **Install CryptoBeat.pkg** and choose the same option as before (all users, or me only). It replaces the old version and starts the new one. You don't need to uninstall first.

> **Switching from "all users" to "me only"?** Uninstall first (it needs your administrator password). Otherwise the old all-users copy stays on disk, unused. To remove it afterwards, run the "Installed for all users" command under **Uninstall**. Switching the other way around cleans up automatically.

---

## Uninstall

1. Click the price in the menu bar
2. Choose **Uninstall CryptoBeat…**
3. Click **Uninstall** (and enter your administrator password if you installed for all users)

CryptoBeat disappears from the menu bar and is removed from your Mac. Its entry in Background App Activity disappears after you next log out and back in.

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
| Uninstall didn't remove CryptoBeat | Run the Terminal command for your install type (see **Uninstall**). Details of the last attempt are in `/tmp/cryptobeat-uninstall-<number>.log` until the next restart |

---

## Where it's installed

| What | Installed for all users | Installed for me only |
|---|---|---|
| App | `/Library/Application Support/CryptoBeat.noindex/CryptoBeat.app` | `~/Library/Application Support/CryptoBeat.noindex/CryptoBeat.app` |
| Owned by | `root` (can't be modified without admin rights) | You |
| Installer receipt | `pkgutil --pkgs` | `pkgutil --volume ~ --pkgs` |
| Background agent | Inside the app, registered for your user account | Same |

The folder name ends in `.noindex` so Spotlight doesn't index it.

> CryptoBeat is set up for the user who installed it. "All users" only means where the app is stored: other user accounts on the same Mac don't get it automatically.

---

## Data Source

Prices come from the **Bybit Exchange API** (public endpoint, no account needed).

---

*CryptoBeat — Built with Swift for macOS*
