# Physical-device acceptance checklist

**Status: NOT YET RUN.** Every result so far comes from the Android 16 emulator and the iOS 26.5 simulators. A team member fills this in on real hardware and commits it through a reviewed PR (`docs/physical-device-results`).

| Field | Value |
|---|---|
| Tester (name, GitHub) | |
| Date | |
| Device 1 (model, OS version, screen size) | |
| Device 2 (optional, e.g. iPhone) | |
| App build (file name and SHA-256) | |
| Backend (`scripts/demo/start-demo.sh`; laptop IP or `adb reverse`) | |

## Connect

- **Android over USB:**

  ```sh
  adb devices
  adb install -r <apk>
  adb reverse tcp:8000 tcp:8000
  adb reverse tcp:9099 tcp:9099
  ```

- **iPhone:** `flutter run --profile -d <device>` with the `--dart-define` values from `DEMO-RUNBOOK.md`. The API must be reachable from the phone.
  - Loopback addresses do **not** work from a physical iPhone; use the laptop's LAN address.
  - The Auth Emulator accepts only loopback, so on an iPhone, sign-in needs the Mac-hosted simulator or a production Firebase project. Record what you did.

## Checks (Pass / Fail / Not run, with notes and a photo or screenshot)

| # | Check | Expected | Result |
|---|---|---|---|
| 1 | Install and launch | App opens; Jamdani icon and the name "Adhyay" on the launcher | |
| 2 | Sign up a throwaway account, sign out, sign in; wrong password | Clear error message for the wrong password | |
| 3 | Close the app fully and reopen | Still signed in (session persistence) | |
| 4 | Forgot password | "Reset link sent" (the emulator does not deliver email; note this) | |
| 5 | Choose Class 6 → English → subject; Home | Home says the books are **self-authored demonstrations, not NCTB textbooks** | |
| 6 | Learn → open a chapter → reader | Text beside or below the original page; pinch-zoom is sharp | |
| 7 | AI Teacher: "Describe the two changes of state." | Answer with [n] marks, a **Demonstration** label, sources | |
| 8 | Tap a source | Original page with printed label, "quote matches" check, highlighted span | |
| 9 | Ask "Why is the sky blue?" | "Your book doesn't answer this", no sources | |
| 10 | Practice: start, answer, submit | Server-graded score, explanations with source pages | |
| 11 | Progress | Recent score and chapter shown | |
| 12 | Learn → Download; then airplane mode or stop the API | Book and original page still open offline | |
| 13 | **Camera:** AI Teacher → camera → take a real photo → save | Photo saved on the device, labelled "awaiting AI image support"; nothing uploaded | |
| 14 | Deny camera permission (system settings), retry | Explanation shown; no crash | |
| 15 | System font size at the largest setting | No clipped text on Home, Teacher, Practice | |
| 16 | Dark mode on and off | Both themes readable | |
| 17 | Screen reader (TalkBack or VoiceOver) on Home and Teacher | Buttons and sources announced; decorative motifs skipped | |
| 18 | Rotate to landscape (phone) | Layout usable | |
| 19 | Bangla interface (Profile → language) | Bangla text renders correctly | |
| 20 | Battery and performance: scroll the reader and the answer | No visible jank or overheating during a 10-minute session | |

**Sign-off:** tester ________ · reviewer (a different member) ________
