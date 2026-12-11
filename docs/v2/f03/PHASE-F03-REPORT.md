# Phase F-03: AI Teacher (implementation report)

## Built
| Capability | Where | Evidence |
|---|---|---|
| Multilingual grounded answers, follow-ups, page/chapter/highlight questions | `services/api/tutor.py`, `multilingual_rag.py` | F-02 evaluations; live run below |
| Misconception correction (evidence-grounded, no generation) | `multilingual_rag.py`; [integration changes](../f02/MISCONCEPTION-INTEGRATION.md) | dev4 false corrections 11.1% → 0; holdout4 Bangla detection still weak (20%) |
| Live generation over the V2 retrieval (opt-in, gated) | `scripts/eval/f03_live_generation.py`; settings allow OpenAI over multilingual retrieval | [results](LIVE-AI-AND-VISION-RESULTS.md): citation validity 100%, no unsupported or contradicted sentence shown; useful 37/69 vs extractive 41/69 (**A4 failed**) |
| Safe step-by-step maths | `math_solver.py`, `POST /v1/math/solve`, app screen | Unit tests; the AI Teacher now offers the solver when it abstains on a maths question |
| Photo questions: Bangla+English OCR, editable text, solve or ask | `study_tools.py`, app photo screen | 60-image study; body-limit bug fixed (`b334373`): real phone photos had been rejected |
| Vision fallback for weak OCR (consent, disabled by default) | `POST /v1/photo/vision`, `ADHYAY_PHOTO_VISION=approved` + live gate | Frozen rule adopted: hybrid cut CER from 73.4% to 9.4% on synthetic images |
| Voice input (Bangla/English) and read-aloud | `lib/core/voice/voice.dart`, `voice_widgets.dart`; `speech_to_text` 7.5, `flutter_tts` 4.2.5 | 6 unit tests with a fake engine; native builds; iOS and Android journeys reach the system permission prompts |

## Voice: behaviour and privacy
- Dictation uses the phone's recogniser, on-device first (`onDevice: true`). If the phone cannot recognise the language offline, the learner is told that audio would go to Google or Apple. Online recognition is used only after the learner allows it; the choice is remembered on the device.
- iOS's own permission prompt states that speech data is sent to Apple (screenshot in `../device/ios/loop-09-voice.png`). Adhyay never receives audio. Only the edited text is sent, when the learner presses Send.
- The transcription is always editable before use. Cancel and retry are available; recording and speech stop when the app leaves the foreground.
- Read-aloud uses voices installed on the phone (`bn-BD`, then `bn-IN`; `en-GB`, then `en-US`) with a slower option. If no voice is installed, the app says so.
- **Not verified:** recognition quality, Bangla availability on real phones, and on-device support for Bangla. Simulators have no speech input, and system permission prompts need a person. These are on the [device checklist](../device/V2-DEVICE-TEST-PACKAGE.md).

## Spend (approved experiments only)
Reported to the owner in chat, per project rule.

## Limitations
- Developer-authored evaluation sets.
- No teacher review.
- Live generation is not better than extractive answers yet (multi-page retrieval).
- No real photos or real handwriting.
- Learner-facing live AI is not activated.
