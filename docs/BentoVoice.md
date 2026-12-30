# BentoVoice: voice dictation that learns your writing style

**0.2 source prototype · iPhone (iOS 18+)**. See [build and try it](../Voice/README.md). It is not part of the Mac suite installer or an App Store release.

## The problem

Speech-to-text often understands the words but not the writer's preferences. Someone may say “nine to nine thirty” and expect `9:00–9:30`, teach punctuation or repeatedly correct a name. Most dictation tools require the same correction again after the next message. BentoVoice explores a different workflow: teach once, inspect the rule and apply it to subsequent dictations, even if the original message is already sent.

## What this prototype demonstrates

- Custom swipe keyboard with customizable height, plus actual system keyboard comparison and a compact voice-only mode in the companion editor.
- Apple Speech recognition with on-device processing required, when supported. No network fallback or raw audio archive implemented.
- A local protected last-dictation field, training review, approval/undo, and import/export of the small JSON personalization file. The exported profile excludes the last dictation.
- Rules for simple time ranges and single-word spelling corrections initially. The original sent text is not retroactively changed.
- Separate keyboard extension. Standard voice handoff is explicit copy/paste from the companion. The optional linked scheme is experimental, uses App Groups and Full Access, and requires a recently started bounded companion recording session.

## Roadmap

1. Validate the standard keyboard, permissions, offline speech, real swipe accuracy, and handoff on physical iPhone across common text fields.
2. Add interchangeable local Parakeet and Whisper adapters and portable personalization across engines. Compare speed, quality and power independently per device. No claim of model-weight fine-tuning in this prototype.
3. Expand training to context-aware punctuation, local vocabulary, uncertain-word alternatives and reviewable style; remain conservative around times, numbers, proper names and negation.
4. Explore a native Mac client independently, and separately evaluate older Intel hardware without limiting modern devices.

See [public implementation plan](../Voice/Handoff.md). Privacy remains a product constraint, not an optional toggle: use local processing, avoid background clipboard collection, let the user inspect/delete learned preferences, and distinguish simulated, compiled and physical-device results.
