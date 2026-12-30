# BentoVoice • iPhone demo

Start with **BentoVoice** in Xcode. The app and keyboard build with the iOS SDK and require no downloaded Swift dependencies. This is a private device demo for iOS 18 and later.

## First run

1. Open BentoVoice.xcodeproj on the Mac. Connect and unlock the iPhone. Choose the BentoVoice scheme and that phone as the destination. Press ⌘R.
2. If Xcode asks, select the same development team under Signing & Capabilities for BentoVoice and BentoVoiceKeys. Use an ignored Local.xcconfig for your own development team and unique bundle identifier. No signing identities or provisioning profiles are included. Signing.xcconfig has a single BENTO_ID for both targets and the optional group. For a bundle identifier collision, override BENTO_ID with a unique reverse-DNS name in Local.xcconfig.
3. Respond to any trust or Developer Mode prompts on the device. After a restart, unlock the device and run again. No keyboard setup or Full Access is needed to try the in-app editor.
4. Try the three modes below. The question mark opens setup and a slider for preview height.

| Test | Expected result |
| --- | --- |
| Bento | Slide through “hello”, lift, then “world”. A space separates the words. Pick an alternative. Backspace should undo the latest slide. |
| iPhone | Select the Apple English keyboard using the globe if needed. This uses the actual system keyboard. Try the same words with Slide to Type enabled. |
| Voice only | The letters disappear. Tap Dictate, allow microphone and speech access and tap Stop. Final text is added once. Switch English region from the Apple menu if the selected recognizer is unavailable. |
| Resize | Tap the sliders on the strip, change Height, tap Done. Full height is 212–340 pt and voice height is 56–128 pt. Reopen the app and rotate the phone. Landscape limits the full height to preserve editing space. |
| Editing | Drag the spacebar to move the cursor. Swipe left from backspace to delete a word. Hold delete to repeat. Double-tap space for a period. Double-tap Shift for caps lock. |
| Learning | Before the first dictation or after clearing the saved item, use the ellipsis menu to load the practice phrase. Open Train, select Time ranges and review the change. Approve, then test “ten to ten thirty”. Try Undo in Train. The existing editor text stays unchanged. |

The practice phrase is a local text fixture. Recognition may already return numbers. The example helps test the formatting rule independently of speech quality. Spoken training supports simple numeric time preferences and single-word spelling corrections such as “When I say Tess write Tessa”. Train can also be used by tapping. Approvals update the saved copy and future results. The app has a one-step profile undo and JSON import and export. The JSON excludes the last dictation.

## Test in Notes

Add BentoVoice from Settings → General → Keyboard → Keyboards → Add New Keyboard. Use the globe in Notes to switch. The extension stores layout preferences separately. Typing uses the embedded offline lexicon. Secure fields and apps that exclude third-party keyboards may use the system keyboard.

The standard build uses explicit copy and paste from the companion app for voice in other apps. There is no microphone in the extension.

**BentoVoice Linked** is an optional experimental configuration of the same app. Use only after testing the standard build. It requires App Groups signing and Full Access for the extension. In the app, choose Start Link from the ellipsis menu. Recording starts immediately, with a 45-second limit. Switch to Notes, select the BentoVoice keyboard, tap Stop and wait for Insert. The extension cannot start recording. An app-group file holds a single response with a 60-second validity window. The file is removed after use or on expiry check. Suspension can defer cleanup. Check interruption, lock, denial, timeout and stale results on real hardware. Return to the companion and copy the result if needed.

## Local checks

Run from the Voice directory on a Mac with Xcode installed.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./check.sh
xcodebuild -project BentoVoice.xcodeproj -scheme BentoVoice -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath /tmp/BentoVoiceBuild CODE_SIGNING_ALLOWED=NO build
xcodebuild -project BentoVoice.xcodeproj -scheme 'BentoVoice Linked' -configuration Linked -destination 'generic/platform=iOS' -derivedDataPath /tmp/BentoVoiceBuild CODE_SIGNING_ALLOWED=NO build
xcodebuild -project BentoVoice.xcodeproj -scheme BentoVoice -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/BentoVoiceBuild CODE_SIGNING_ALLOWED=NO build
```

On 28 December 2026, Xcode 27.3 built both unsigned arm64 device variants and the standard simulator target. The phone and simulator services were unavailable for launch. The test runner uses Swift Package Manager and the selected full Xcode SDK to build VoiceCore and run its XCTest suite. Five tests passed. The deterministic swipe fixture scored 54 first choices and 58 top-three matches over 59 synthetic traces. The missed word was “meetings”. Geometry checks covered 20 width and height combinations. These results do not measure real gestures, speech or performance on an iPhone.

A clean iPhone 17 Pro simulator ran the generic public build on December 30; [actual interface screenshot](../docs/images/bentovoice-0.2-simulator.png). The core checks and unsigned standard, linked and simulator builds also passed again. This is not a real-device speech/gesture benchmark.

## Scope

- VoiceCore contains the swipe decoder, text insertion rules, protected last-item store and small profile ranker. Keyboard contains the reusable SwiftUI keyboard, input controller and optional session exchange. Apps/iOS contains the editor, Apple Speech adapter, training review and setup.
- The custom decoder is independent of QuickPath. It ranks normalized paths using trajectory, timing, common words, limited preceding-word context and in-app vocabulary. The iPhone mode uses the selected system input method at its system height.
- Apple English recognition checks on-device support and requires local processing. Audio goes directly to Speech. No network fallback or raw audio files are implemented. The app requests permission when dictation or spoken training starts. This demo keeps one protected item, retained until replaced or cleared. The editor is separate.
- Device installation of the signed original development build was reported on December 29. Functional device permissions, Airplane Mode speech recognition, real touch accuracy, keyboard switching and the experimental background handoff still require physical validation. The generic public source build is separate. System keyboard suggestions can differ. Downloadable Parakeet and Whisper models, speech confidence editing, general language understanding and Mac clients are outside this iPhone demo.
- This source is based on the private development snapshot 6a7f09d (branched from Bento revision cef20c2), with generic signing settings and a public roadmap. No history, personal configuration, signing profiles, credentials or recordings are included. Handoff.md describes the broader development plan. The in-app microphone is the first hardware test.
