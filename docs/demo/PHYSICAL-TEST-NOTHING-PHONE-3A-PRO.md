# Physical test on a Nothing Phone (3a) Pro

The team-signed academic-demo APK on a real phone, talking to the instructor demo on the Mac over USB. **Not yet performed**: record what you actually see.

The menu names below are those of Nothing OS based on Android 15, as usually found. If a name differs on your phone, use the search box at the top of Settings.

## 1. Prepare the phone (once)

1. **Turn on developer options.** Open Settings → About phone and find **Build number** (on Nothing OS it may be under a "Software info" entry; otherwise search Settings for "Build number"). Tap it seven times and enter your PIN. A message says you are now a developer.
2. **Turn on USB debugging.** Settings → System → Developer options → **USB debugging**: on.
3. **Optional:** in Developer options, turn on **Stay awake**, so the screen stays on while charging during the demonstration.
4. Use a **USB-C data cable** (some charging-only cables carry no data), plugged directly into the Mac, not a hub.

## 2. Connect it to the Mac

```sh
ADB=/opt/homebrew/share/android-commandlinetools/platform-tools/adb
$ADB devices
```

- The phone shows **"Allow USB debugging?"** with the Mac's key fingerprint. Tick "Always allow from this computer", then **Allow**.
- `$ADB devices` must then list the phone's serial as `device`. If it shows `unauthorized`, unlock the phone and accept the prompt.
- If it isn't listed at all, try another cable or port, or set the USB mode to "File transfer" in the notification shade.

## 3. Start the demo and install the APK

1. On the Mac, double-click `~/Adhyay-AI-Instructor-Demo/START_ADHYAY_DEMO.command`. Wait for "API: ready on 8016".
2. Tunnel the ports and install:

   ```sh
   APK=~/Adhyay-AI-Instructor-Demo/builds/adhyay-v1.0.0-2-academic-demo-api8016-signed.apk
   (cd ~/Adhyay-AI-Instructor-Demo/builds && shasum -a 256 -c adhyay-v1.0.0-2-academic-demo-api8016-signed.apk.sha256)
   $ADB -s <serial> reverse tcp:8016 tcp:8016     # demo API
   $ADB -s <serial> reverse tcp:9199 tcp:9199     # Firebase Auth Emulator
   $ADB -s <serial> install -r "$APK"
   ```

3. **If Play Protect** warns about an app from an unknown developer, choose to install anyway. The APK is signed with the team's own upload key, not through Google Play.
4. The tunnel lives over the cable. **Keep it connected.** After a reconnect, run the two `reverse` commands again.

## 4. What to check, and write down

Record the phone model and Android or Nothing OS version (Settings → About phone), the date and the APK SHA-256. Then work through the table:

| # | Step | Pass when |
|---|---|---|
| 1 | Open "Adhyay Academic Demo" | The sign-in screen shows the development (Auth Emulator) notice |
| 2 | Create an account with a synthetic email such as `team.test1@example.test`, never real details | Home opens |
| 3 | Learn → Choose class and subject → Class 6 → English → "Science and Maths (self-authored, not NCTB)" → Open chapter | The reader shows "The water cycle" |
| 4 | "Original page 1" | The PDF page renders |
| 5 | AI Teacher: "What is evaporation?" | An answer labelled "Prepared demonstration answer", with numbered sources |
| 6 | Open a source | The cited passage is highlighted, with "The quote matches this page's text exactly" |
| 7 | "Who won the last cricket world cup?" | "Your book doesn't answer this" |
| 8 | Switch to the **Water changes** book; Practice → Start practice → answer → Review answers → Submit | Result "N of 6 correct", checked on the server |
| 9 | Profile → Dark | Every screen is readable in dark mode |
| 10 | Turn on Airplane mode, then ask a question | "You seem to be offline", with Try again |
| 11 | Profile → Sign out | Returns to Sign in |
| 12 | Large text: phone Settings → Display → font size at maximum | Text wraps; nothing is cut off |

Write the results into `docs/demo/physical-device-checklist.md` and the report's §11 placeholder. Record a failed step as failed, never as passed.

**Afterwards:** `$ADB -s <serial> reverse --remove-all`. The app can stay installed.
