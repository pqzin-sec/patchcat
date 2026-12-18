# patchcat 👄

Decode, rebuild, zipalign and sign an APK in one go, to make your life easier. Builds the debug keystore on its own. Made for smali patching / repacking APKs (Android application package).

**English** · [Português](README.pt-br.md)

## What you need
- `apktool`: on your `$PATH`, or point `$APKTOOL` at an `apktool.jar`
- Android build-tools (`zipalign`, `apksigner`): on `$PATH`, or via `$ANDROID_HOME` / `$ANDROID_SDK_ROOT`
- A JDK (`java`, `keytool`)

## Using it
```sh
./patchcat.sh decode app.apk      # -> app/              then go edit the smali
./patchcat.sh build  app          # -> app-patched.apk   build + align + sign
./patchcat.sh build  app out.apk  # custom output name
```
The signature won't match the original, so swap it out:
```sh
adb uninstall <package> && adb install app-patched.apk
```

## Knobs (env vars, all optional)
| Var | Default | What it is |
|-----|---------|------------|
| `$APKTOOL` | `apktool` on `$PATH` | the `apktool` command, or a path to `apktool.jar` |
| `$ANDROID_HOME` / `$ANDROID_SDK_ROOT` | autodetected | Android SDK, to find `zipalign`/`apksigner` |
| `$PATCHCAT_KEYSTORE` | `./patchcat.keystore` | signing keystore |
| `$PATCHCAT_KEYSTORE_PASS` | `android` | store/key password |
| `$PATCHCAT_KEYSTORE_ALIAS` | `patchcat` | key alias |

The first time it can't find apktool or the SDK, it just asks, and saves your answer in a `.env`
next to the script, so you're not exporting stuff every time. `patchcat.sh config` shows what it saved. 👍

## The keystore
A throwaway debug key, created where you run the command (never in `$HOME`) and reused so rebuilds
keep the same signature.

## Warning
Runs on my machine = ❤️ I'm allowed to touch it :)

Runs on someone else's server = 🫪 nope dog :(
