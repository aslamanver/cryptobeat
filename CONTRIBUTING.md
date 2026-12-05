# Contributing to CryptoBeat

Thanks for helping! This guide covers building CryptoBeat, testing changes and publishing a release.
For installing and using the app, see the [README](README.md).

---

## What's where

| Path | What it is |
|---|---|
| `CryptoBeat.swift` | The whole app: menu bar price, dropdown, Bybit requests, updater, uninstaller |
| `build.sh` | Builds the app, the installer (`.pkg`) and `CryptoBeat.dmg` |
| `icon.png` | App icon (1024 × 1024) |
| `update-public-key.txt` | Public key the app uses to check that updates are genuine |
| `scripts/update-signing.swift` | Creates the signing key pair, signs and checks installers |
| `scripts/dmg-background.swift` | Draws the background of the DMG window (run by `build.sh`) |
| `docs/` | The website, [aslamanver.github.io/cryptobeat](https://aslamanver.github.io/cryptobeat/), plus the screenshots used by the README |
| `.github/workflows/build.yml` | GitHub Actions: compile check on commits, full build and release on version tags |

---

## Building

You need macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```
./build.sh                  # app, installer and DMG -> build/CryptoBeat.dmg
./build.sh --compile-only   # only compile the Swift code (quick check)
```

- The app is built for both Apple Silicon and Intel and runs on macOS 13 or later.
- Local builds are version 2.0 unless you set one: `VERSION=2.4 ./build.sh`.
- The designed DMG window needs `python3` and internet on the first build: `build.sh` installs [dmgbuild](https://github.com/dmgbuild/dmgbuild) into `.build-tools/` (ignored by git). Without it, local builds make a plain DMG.
- Without `UPDATE_SIGNING_KEY`, the installer isn't signed for updates. That's fine for local testing.

To try your build, open `build/CryptoBeat.dmg` and run the installer. It replaces the installed copy.

---

## Testing updates

Installed copies check GitHub for a newer release. To test the updater without publishing a release, serve a folder with a `release.json` file in GitHub's [latest release](https://api.github.com/repos/aslamanver/cryptobeat/releases/latest) format, next to the `CryptoBeat.pkg` and `CryptoBeat.pkg.sig` it links to. Give it a higher `tag_name` than the installed version. Then point the app at it:

```
cd test-feed && python3 -m http.server 8000
defaults write com.crbeat.CryptoBeat updateFeedURL "http://localhost:8000/release.json"
```

Click **↻** in the dropdown to check straight away. Updates must still be signed with the real key, so the test installer has to be signed too. Remove the override afterwards:

```
defaults delete com.crbeat.CryptoBeat updateFeedURL
```

To check a signature by hand:

```
swift scripts/update-signing.swift verify CryptoBeat.pkg 2.4 CryptoBeat.pkg.sig update-public-key.txt
```

---

## Making changes

1. Fork the repository and create a branch
2. Make your change and build it with `./build.sh`
3. Install and try it: check the menu bar price, the dropdown, search and ↻
4. Open a pull request describing what changed and why

GitHub Actions compiles the Swift code for every pull request that changes a `.swift` or `.sh` file. Other changes, such as the README or the website, don't run a build.

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/): `feat: …`, `fix: …`, `docs: …`, `chore: …`.

### The website

The website is a single page, [`docs/index.html`](docs/index.html), using Tailwind CSS from a CDN. There's no build step: open the file in a browser to preview it. GitHub Pages publishes the `docs/` folder of `main`.

Format it with Prettier before committing:

```
npx -y prettier@3 --write docs/index.html --print-width 120
```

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
