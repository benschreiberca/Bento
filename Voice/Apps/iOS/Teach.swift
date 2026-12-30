import SwiftUI
import UniformTypeIdentifiers

struct ProfileDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.json] }
  var profile: VoiceProfile
  init(profile: VoiceProfile) { self.profile = profile }
  init(configuration: ReadConfiguration) throws {
    profile = try VoiceProfile.decode(configuration.file.regularFileContents ?? Data())
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: try JSONEncoder().encode(profile))
  }
}

struct Teach: View {
  @ObservedObject var studio: Studio
  let pinned: LastItem?
  @Environment(\.dismiss) var dismiss
  @Local private var times = true
  @Local private var heard = ""
  @Local private var preferred = ""
  @Local private var importing = false
  @Local private var exporting = false
  @Local private var candidate: VoiceProfile?
  @Local private var warning = ""
  var proposed: VoiceProfile? {
    if let candidate { return candidate }
    var p = studio.local.profile
    if times { p.teachTimes() } else { do { try p.teach(heard, preferred) } catch { return nil } }
    return p
  }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Button {
            studio.recorder.toggle(.train)
          } label: {
            Label(
              studio.working
                ? (studio.recording ? "Stop training" : "Processing…") : "Speak a correction",
              systemImage: studio.recording ? "stop.fill" : "mic.fill")
          }
          if studio.working {
            Text(studio.preview).foregroundStyle(.secondary)
          } else if !studio.instruction.isEmpty {
            Text(studio.instruction)
          }
        } header: {
          Text("Private training")
        } footer: {
          Text(
            "Try “Use numbers for time ranges” or “When I say Tess write Tessa”. Nothing is inserted or sent."
          )
        }
        if let candidate {
          Section("Review import") {
            Text(
              "Replace the current profile with \(candidate.spellings.count) spellings. Numeric ranges are \(candidate.weights.isEmpty ? "off" : "on")."
            )
            Button("Discard import") { self.candidate = nil }
          }
        } else {
          Section {
            Picker("Correction", selection: $times) {
              Text("Time ranges").tag(true)
              Text("Spelling").tag(false)
            }.pickerStyle(.segmented)
            if !times {
              TextField("Word you said", text: $heard).autocorrectionDisabled()
                .textInputAutocapitalization(.never)
              TextField("Preferred spelling", text: $preferred).autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            }
          }
        }
        Section {
          if let pinned {
            Text(pinned.text).foregroundStyle(.secondary)
            if let p = proposed { Text(p.render(pinned.source)).fontWeight(.medium) }
          }
          if let p = proposed {
            let sample = times ? "Meet from ten to ten thirty." : "Try \(heard) next time."
            Label(p.render(sample), systemImage: "arrow.turn.down.right")
            Button(candidate == nil ? "Learn & update" : "Apply imported profile") {
              if studio.update({ try $0.approve(p, pinned: pinned) }) { dismiss() }
            }.fontWeight(.semibold).disabled(studio.working)
          } else {
            Text("Enter a single word and its replacement.")
          }
        } header: {
          Text("Review")
        } footer: {
          Text(
            "Updates the local copy and future dictations. Existing messages and editor text stay as they are."
          )
        }
        if !warning.isEmpty || !studio.notice.isEmpty {
          Text(warning.isEmpty ? studio.notice : warning).foregroundStyle(.orange)
        }
        Section("Saved preferences") {
          if !studio.local.profile.weights.isEmpty {
            Button("Remove numeric time ranges") { remove(nil) }
          }
          ForEach(studio.local.profile.spellings.keys.sorted(), id: \.self) { key in
            HStack {
              Text("\(key) → \(studio.local.profile.spellings[key] ?? "")")
              Spacer()
              Button("Remove") { remove(key) }
            }
          }
          Button("Undo last profile change") { if studio.update({ $0.undo() }) { dismiss() } }
            .disabled(studio.local.previous == nil)
          Button("Export preferences") { exporting = true }
          Button("Import preferences") { importing = true }
        }.disabled(studio.working)
      }
      .navigationTitle("Train").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        Button("Close") {
          studio.recorder.cancel()
          dismiss()
        }
      }
      .onChange(of: studio.instruction) { _, s in parse(s) }
      .fileExporter(
        isPresented: $exporting, document: ProfileDocument(profile: studio.local.profile),
        contentType: .json, defaultFilename: "BentoVoice-profile"
      ) { result in
        if case .failure(let error) = result { warning = error.localizedDescription }
      }
      .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
        do {
          let url = try result.get()
          let access = url.startAccessingSecurityScopedResource()
          defer { if access { url.stopAccessingSecurityScopedResource() } }
          let file = try FileHandle(forReadingFrom: url)
          defer { try? file.close() }
          candidate = try VoiceProfile.decode(file.read(upToCount: 100001) ?? Data())
          warning = ""
        } catch { warning = error.localizedDescription }
      }
    }
  }
  func remove(_ key: String?) {
    var p = studio.local.profile
    if let key { p.spellings.removeValue(forKey: key) } else { p.weights = [:] }
    if studio.update({ try $0.approve(p, pinned: pinned) }) { dismiss() }
  }
  func parse(_ s: String) {
    candidate = nil
    let lower = s.lowercased()
    if lower.contains("time") && (lower.contains("digit") || lower.contains("number"))
      && !lower.contains("don't")
    {
      times = true
      return
    }
    times = false
    heard = ""
    preferred = ""
    guard let start = s.range(of: "when i say ", options: .caseInsensitive),
      let end = s.range(of: " write ", options: .caseInsensitive), start.upperBound < end.lowerBound
    else { return }
    let trim = CharacterSet.punctuationCharacters.union(.whitespaces)
    heard = String(s[start.upperBound..<end.lowerBound]).trimmingCharacters(in: trim)
    preferred = String(s[end.upperBound...]).trimmingCharacters(in: trim)
  }
}
