#if !TESTING
  import SwiftUI

  extension Session {
    func setAgent(_ enabled: Bool) {
      agentEpoch = UUID()
      guard enabled else {
        agentEnabled = false
        agent.stop()
        return
      }
      let epoch = agentEpoch
      agentEnabled = agent.start { [weak self] input in
        let denied: Object = ["error": "Agent access is off."]
        let target: Product? = DispatchQueue.main.sync {
          guard let self, self.agentEnabled, self.agentEpoch == epoch,
            input["name"] as? String == "bentoclean_scan",
            let args = input["arguments"] as? Object, let id = args["bundleID"] as? String
          else { return nil }
          return self.uniqueApp(id)
        }
        if let target {
          guard let current = try? Product(target.url), current.bundleID == target.bundleID,
            current.stamp == target.stamp
          else { return ["error": "Refresh apps before scanning."] }
          let scan = ScannerEngine.local.scan(current)
          return DispatchQueue.main.sync {
            guard let self, self.agentEnabled, self.agentEpoch == epoch else { return denied }
            return self.agentRows(scan, selection: [])
          }
        }
        return DispatchQueue.main.sync {
          guard let self, self.agentEnabled, self.agentEpoch == epoch else { return denied }
          return self.handleAgent(input)
        }
      }
      if !agentEnabled {
        message =
          "Couldn’t start local agent access. Check for another active copy of BentoClean or an unavailable private socket directory."
      }
    }
    private func uniqueApp(_ id: String) -> Product? {
      let matches = products.filter { $0.bundleID == id }
      return matches.count == 1 ? matches.first : nil
    }
    private func agentRows(_ report: Report, selection: Set<String>) -> Object {
      let rows: [Object] = report.rows.enumerated().map { i, row in
        [
          "index": i, "name": row.url.lastPathComponent, "category": FileCategory.of(row).rawValue,
          "selected": selection.contains(row.id), "suggested": row.suggested,
          "requiresReview": !row.suggested,
          "locked": row.locked,
        ]
      }
      return ["bundleID": report.app.bundleID, "items": rows, "skippedCount": report.skipped.count]
    }
    func handleAgent(_ request: Object) -> Object {
      guard agentEnabled else { return ["error": "Agent access is off."] }
      let args = request["arguments"] as? Object ?? [:]
      let name = request["name"] as? String ?? ""
      if name == "bentoclean_status" {
        var state: Object = [
          "diskAccessEstimate": access.rawValue, "agentAccess": true, "runningOnly": runningOnly,
          "sort": order.rawValue, "busy": busy || scanning != nil, "loading": loading,
          "sharedSelection": includeShared,
          "awaitingConfirmation": confirmation || agentUndo || agentOpen != nil,
          "undoAvailable": !last.isEmpty,
        ]
        if let report {
          state["reviewID"] = reviewID.uuidString
          state["review"] = agentRows(report, selection: selected)
        }
        return state
      }
      if name == "bentoclean_apps" {
        updateRunning()
        let term = args["search"] as? String ?? ""
        let date = ISO8601DateFormatter()
        let apps: [Object] = products.filter {
          term.isEmpty || $0.name.localizedCaseInsensitiveContains(term)
            || $0.bundleID.localizedCaseInsensitiveContains(term)
        }.map { app in
          [
            "name": app.name, "bundleID": app.bundleID, "running": livePaths.contains(app.id),
            "lastUsed": usage[app.id].map(date.string) ?? "unknown",
          ]
        }
        return ["apps": apps, "loading": loading]
      }
      guard !busy, !confirmation, !agentUndo, agentOpen == nil, !resetting, !confirmRevoke,
        !askShared, !showSkipped, !showHelp, !showAgents, !revokeFallback, message == nil,
        scanning == nil, NSApp?.modalWindow == nil
      else {
        return ["error": "Finish the current operation or prompt first."]
      }
      switch name {
      case "bentoclean_refresh":
        refresh()
        return ["result": "Refresh requested. Check status for completion."]
      case "bentoclean_request_open":
        guard let id = args["bundleID"] as? String, let app = uniqueApp(id) else {
          return ["error": "No unique installed app for that bundle ID."]
        }
        showWindow?()
        NSApp.activate(ignoringOtherApps: true)
        agentOpen = app
        return ["result": "Waiting for local confirmation. No app launched."]
      case "bentoclean_settings":
        if let sort = args["sort"] as? String {
          guard
            let order = ["name": UsageOrder.alphabetical, "newest": .newest, "oldest": .oldest][
              sort]
          else { return ["error": "Invalid sort."] }
          self.order = order
        }
        if let flag = args["runningOnly"] as? Bool { runningOnly = flag }
        return ["sort": order.rawValue, "runningOnly": runningOnly]
      case "bentoclean_review":
        guard let id = args["bundleID"] as? String, let app = uniqueApp(id) else {
          return ["error": "No unique installed app for that bundle ID."]
        }
        showWindow?()
        scan(app.url)
        return ["result": "Review requested. Read status for the current review ID and items."]
      case "bentoclean_select", "bentoclean_request_trash":
        guard let report, args["reviewID"] as? String == reviewID.uuidString else {
          return ["error": "Review changed. Read status again."]
        }
        if name == "bentoclean_request_trash" {
          guard !selected.isEmpty, !report.app.running, selected.isSubset(of: report.selectable())
          else { return ["error": "Quit the target and select only non-shared rows."] }
          showWindow?()
          NSApp.activate(ignoringOtherApps: true)
          agentRequested = true
          self.request()
          return ["result": "Waiting for the user in BentoClean. Nothing moved."]
        }
        guard let input = args["selection"] as? String else {
          return ["error": "Missing selection."]
        }
        switch input {
        case "all": selected = report.selectable()
        case "none": selected = []
        case "defaults": defaults()
        default:
          var chosen = Set<String>()
          for field in input.components(separatedBy: ",") {
            guard let index = Int(field.trimmingCharacters(in: .whitespaces)),
              report.rows.indices.contains(index), !report.rows[index].locked
            else { return ["error": "Invalid or protected row."] }
            chosen.insert(report.rows[index].id)
          }
          selected = chosen
        }
        return ["selectedCount": selected.count]
      case "bentoclean_permissions":
        showWindow?()
        NSApp.activate(ignoringOtherApps: true)
        showSkipped = true
        return ["result": "Permissions panel opened. Only the user can change permissions."]
      case "bentoclean_request_undo":
        guard !last.isEmpty else { return ["error": "No batch to restore."] }
        showWindow?()
        NSApp.activate(ignoringOtherApps: true)
        agentUndo = true
        return ["result": "Waiting for the user in BentoClean. Nothing restored."]
      default: return ["error": "Unavailable tool or ambiguous application. Refresh the app list."]
      }
    }
  }

  struct AgentPanel: View {
    @ObservedObject var model: Session
    var command: String {
      Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/bentoclean-mcp").path
    }
    var body: some View {
      VStack(alignment: .leading, spacing: 15) {
        Label("Local agent access", systemImage: "point.3.connected.trianglepath.dotted").font(
          .title2.bold())
        Text(
          "An enabled session lets local processes running as you list apps and usage dates, inspect matches, change sorting and selection, and request a launch, removal or undo. Your agent may send results to its provider."
        ).fixedSize(horizontal: false, vertical: true)
        Text(
          "Only you can confirm a move or restore, unlock shared data, or change permissions. Access ends when BentoClean quits."
        ).fixedSize(horizontal: false, vertical: true)
        Divider()
        Text("MCP server command").font(.headline)
        Text(command).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("Copy Command") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
          }
          Spacer()
          Button("Cancel") { model.showAgents = false }.keyboardShortcut(.cancelAction)
          Button(model.agentEnabled ? "Turn Off" : "Enable for This Session") {
            model.showAgents = false
            model.setAgent(!model.agentEnabled)
          }.buttonStyle(.borderedProminent)
        }
      }.padding(24).frame(width: 525)
    }
  }
#endif
