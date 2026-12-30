# BentoVoice development roadmap

The source prototype is independent of the Mac utilities. See [README](README.md) for actual build and demo steps and [product overview](../docs/BentoVoice.md) for current scope.

## Architecture

- `VoiceCore`: Swift package for swipe path ranking, text rules, latest-item storage, and tests using synthetic traces and text. A small portable profile makes learning reviewable, rather than requiring expensive acoustic-model fine-tuning.
- `Keyboard`: independent keyboard UI, controller and optional bounded App Group session exchange.
- `Apps/iOS`: companion editor, local Apple Speech adapter, recording controls, training review and settings.

## Next increments

| Milestone | Evidence required |
| --- | --- |
| Device verification | Permissions, Airplane Mode speech, touch geometry, keyboard switching, protected fields, interruptions and optional linked-session behavior on real hardware. |
| Interchangeable models | Offline local model management, verified downloads and benchmarks for Parakeet and Whisper or other appropriate engines. Keep model weights and licensing separate. |
| Broader learning | Show proposed rule and before/after text; approve, reject, undo or disable; confirm portable profile across engines without retaining audio. |
| Mac | Independent native workflow; compare modern CPU and separately test older Intel hardware. |
| Distribution | Reproducible separate iOS build, verified licensing and signing, actual hardware findings, clear limitations. Never claim app-store release based on an unsigned build. |

Suggested acceptance scenario: dictate a scheduling message, send it, teach a numeric time-range preference, review and approve it, then dictate a new scheduling message. The sent message remains unchanged. Export the profile without the original message and import it into a fresh installation. Confirm future formatting, then undo the rule. Repeat once using a real local recognizer after the synthetic tests pass.
