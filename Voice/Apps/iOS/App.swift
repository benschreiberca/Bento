import AVFoundation
import SwiftUI

@main struct BentoVoiceApp: App {
  var body: some Scene { WindowGroup { Desk() } }
}

struct Desk: View {
  @StateObject private var studio = Studio()
  @Environment(\.scenePhase) private var phase
  @Environment(\.verticalSizeClass) private var size
  @AppStorage("previewHeight") private var previewHeight = 92.0
  var wide: Bool { size == .compact }
  var mode: Binding<Int> {
    Binding(
      get: { studio.native ? 1 : (studio.compact ? 2 : 0) },
      set: { studio.switchMode(native: $0 == 1, voiceOnly: $0 == 2) })
  }
  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: wide ? 5 : 13) {
        if !wide {
          HStack(spacing: 10) {
            Image(systemName: "waveform").font(.system(size: 19, weight: .bold))
              .foregroundStyle(.white).frame(width: 36, height: 36)
              .background(
                Color(red: 0.02, green: 0.38, blue: 0.34), in: RoundedRectangle(cornerRadius: 11))
            Text("BentoVoice").font(.title2.bold())
            Spacer()
            Button {
              studio.setup = true
            } label: {
              Image(systemName: "questionmark.circle").font(.title3)
            }
            .accessibilityLabel("Help and setup")
            options
          }
        }
        HStack {
          Picker("Keyboard", selection: mode) {
            Text("Bento").tag(0)
            Text("iPhone").tag(1)
            Text("Voice only").tag(2)
          }.pickerStyle(.segmented)
          if wide { options }
        }
        writing
        if !wide && !studio.working && studio.preview.isEmpty {
          if let item = studio.local.last {
            lastItem(item)
          } else {
            Label(
              "On-device speech. Only your last dictation is saved until you clear or replace it.",
              systemImage: "lock"
            )
            .font(.footnote).foregroundStyle(.secondary).frame(
              maxWidth: .infinity, alignment: .leading
            ).fixedSize(horizontal: false, vertical: true)
          }
        }
        if !studio.notice.isEmpty {
          Button {
            studio.notice = ""
          } label: {
            HStack {
              Text(studio.notice).multilineTextAlignment(.leading)
              Spacer()
              Image(systemName: "xmark")
            }
          }.font(.footnote).foregroundStyle(.secondary)
        }
        if !wide || (studio.native && !studio.working) { actions }
      }
      .padding(.horizontal, wide ? 8 : 16).padding(.vertical, wide ? 3 : 10)
      if !studio.native { BentoBoard(target: studio, landscape: wide) }
    }
    .background(Color(uiColor: .systemGroupedBackground)).tint(
      Color(red: 0.07, green: 0.54, blue: 0.48)
    )
    .overlay {
      if phase != .active {
        Color(uiColor: .systemBackground).ignoresSafeArea().overlay {
          Image(systemName: "waveform").font(.largeTitle).foregroundStyle(.teal)
        }
      }
    }
    .sheet(
      isPresented: $studio.teaching,
      onDismiss: { if studio.trainingAudio { studio.recorder.cancel() } }
    ) {
      Teach(studio: studio, pinned: studio.local.last)
    }
    .sheet(isPresented: $studio.setup) { Setup(studio: studio, previewHeight: $previewHeight) }
    .onChange(of: phase) { _, new in
      if new == .background && !studio.recorder.linked { studio.recorder.cancel() }
      if new == .active { _ = VoiceLink.read() }
    }
    .onReceive(
      NotificationCenter.default.publisher(
        for: UIApplication.protectedDataWillBecomeUnavailableNotification)
    ) { _ in
      studio.recorder.cancel()
      VoiceLink.clear()
    }
    .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) {
      _ in
      studio.recorder.cancel("Audio interrupted. Tap Dictate to try again.")
    }
    .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) {
      n in
      if (n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
        == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
      {
        studio.recorder.cancel("Audio device disconnected.")
      }
    }
  }
  var writing: some View {
    VStack(spacing: 0) {
      ZStack(alignment: .topLeading) {
        PracticeEditor(studio: studio)
        if studio.empty {
          Text(
            studio.native
              ? "Use the globe to select Apple English."
              : (studio.compact
                ? "Tap Dictate, speak, then tap Stop." : "Swipe “hello” then “world” or tap a key.")
          )
          .font(.title3).foregroundStyle(.tertiary).padding(.horizontal, 17).padding(.top, 14)
          .allowsHitTesting(false)
        }
      }.frame(minHeight: 48, maxHeight: .infinity)
      if (studio.working || !studio.preview.isEmpty) && !studio.trainingAudio {
        Divider()
        HStack {
          VStack(alignment: .leading, spacing: 5) {
            Label(
              studio.recording
                ? (studio.recorder.linked ? "Recording for keyboard · 45 sec limit" : "Listening")
                : (studio.working ? "Processing" : "Unsaved text"), systemImage: "waveform"
            )
            .foregroundStyle(studio.recording ? Color.red : Color.secondary).font(.caption.bold())
            ScrollView {
              Text(studio.preview).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(
                .secondary
              ).textSelection(.enabled)
            }
            .defaultScrollAnchor(.bottom)
          }
          if studio.working {
            if wide && studio.native && studio.recording {
              Button("Stop") { studio.recorder.stop() }
            }
            Button("Cancel") { studio.recorder.cancel() }
          } else {
            Button("Insert") {
              studio.commit(studio.preview)
              studio.preview = ""
            }
          }
        }.padding(12).frame(height: wide ? 62 : previewHeight)
      }
    }.background(
      Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
  }
  func lastItem(_ item: LastItem) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack {
        Text(item.revision == 0 ? "Last dictation" : "Updated locally").font(
          .footnote.weight(.semibold)
        ).foregroundStyle(.secondary)
        Spacer()
        Button("Insert") { studio.commit(item.text) }
        Button("Copy") { studio.copy(item.text) }
        Button {
          if studio.update({ $0.last = nil }) { VoiceLink.clear() }
        } label: {
          Image(systemName: "trash")
        }.accessibilityLabel("Clear last dictation")
      }.font(.subheadline.weight(.medium))
      Text(item.text).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
    }.padding(.horizontal, 4)
  }
  var actions: some View {
    HStack(spacing: 16) {
      if !wide {
        Menu {
          Button("English (Canada)") { studio.locale = "en-CA" }
          Button("English (US)") { studio.locale = "en-US" }
        } label: {
          Label("Apple · \(studio.locale.suffix(2))", systemImage: "cpu")
        }.disabled(studio.working)
        Button("Train") { studio.train() }.disabled(studio.working)
      }
      Spacer(minLength: 0)
      if studio.native {
        Button {
          studio.voice()
        } label: {
          Label(studio.voiceLabel, systemImage: studio.recording ? "stop.fill" : "mic.fill")
        }
        .buttonStyle(.borderedProminent).tint(studio.recording ? Color.red : Color.teal)
      } else {
        Button {
          studio.copy(studio.editor.text)
        } label: {
          Label("Copy", systemImage: "doc.on.doc")
        }
        .disabled(studio.empty)
      }
    }.font(.subheadline.weight(.medium)).frame(minHeight: 32)
  }
  var options: some View {
    Menu {
      Button("Help & keyboard setup", systemImage: "questionmark.circle") { studio.setup = true }
      if !studio.native {
        Button("Keyboard height & spacing", systemImage: "slider.horizontal.3") {
          studio.settings = true
        }
      }
      #if LINKED
        Button("Start Link · record across apps", systemImage: "link") {
          studio.recorder.toggle(.linked)
        }.disabled(studio.working)
      #endif
      Button("Train & manage profile", systemImage: "sparkles") { studio.train() }.disabled(
        studio.working)
      Button("Load practice phrase", systemImage: "text.quote") {
        if studio.saveDictation("I'm free from nine to nine thirty.") {
          studio.notice = "Open Train to format this time range."
        }
      }.disabled(studio.working || studio.local.last != nil)
      Button("Clear editor", systemImage: "eraser", role: .destructive) {
        studio.editor.text = ""
        studio.empty = true
        studio.generation += 1
      }
    } label: {
      Image(systemName: "ellipsis.circle").font(.title3).frame(width: 34, height: 34)
    }
    .accessibilityLabel("More options")
  }
}

struct Setup: View {
  @ObservedObject var studio: Studio
  @Binding var previewHeight: Double
  @Environment(\.dismiss) var dismiss
  var body: some View {
    NavigationStack {
      List {
        Section("Try it here") {
          Text(
            "In Bento, slide through a word and lift. Slide the next word without a space. Tap a suggestion to replace it or backspace once to undo it."
          )
          Text(
            "Drag the spacebar to move the cursor. Slide left from delete to remove a word. Double-tap space for a period."
          )
          Text(
            "Use iPhone for the system keyboard. Select English with the globe and enable Slide to Type in Settings to compare Apple QuickPath."
          )
          Text(
            "Voice only hides the keys. Tap the sliders to resize either layout. Landscape limits the height to keep your draft visible."
          )
        }
        Section("Dictation") {
          Text(
            "Tap Dictate, then Stop within 45 seconds. The app requests local English speech and never falls back to a cloud recognizer. If unavailable, try the other English region."
          )
          Text(
            "BentoVoice keeps one private dictation on this phone. Clearing it leaves any text you already inserted untouched."
          )
          Slider(value: $previewHeight, in: 76...148, step: 4)
          Text("Live preview · \(Int(previewHeight)) pt")
        }
        Section("Other apps") {
          Text(
            "Go to Settings → General → Keyboard → Keyboards → Add New Keyboard → BentoVoice. Hold the globe in a text field to select it. The extension has its own height settings."
          )
          #if LINKED
            Text(
              "Experimental Link needs Full Access. In BentoVoice, choose Start Link from the menu. Recording starts immediately. Switch apps, then tap Stop and Insert on the BentoVoice keyboard. The result expires in one minute. Copy from the app if the handoff fails."
            )
          #else
            Text(
              "This build supports typing in other apps without Full Access. Record in BentoVoice, tap Copy and paste into your destination. The Linked build adds an experimental handoff."
            )
          #endif
        }
      }.navigationTitle("Try BentoVoice").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Done") { dismiss() } }
    }
  }
}
