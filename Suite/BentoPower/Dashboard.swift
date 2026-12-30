import AppKit
import Combine
import SwiftUI

enum PowerPage: String, CaseIterable {
  case plan = "Battery Management"
  case keep = "Keep Awake"
  case health = "Battery health"
  case history = "Charge history"
  case linux = "Linux server"
  case agents = "Agent access"
  var icon: String {
    switch self {
    case .plan: return "battery.100"
    case .keep: return "cup.and.saucer.fill"
    case .health: return "heart"
    case .history: return "chart.xyaxis.line"
    case .linux: return "terminal"
    case .agents: return "lock.shield"
    }
  }
  var subtitle: String {
    switch self {
    case .plan: return ""
    case .keep: return "Choose a task. When it ends, your Mac can sleep again."
    case .health: return "Live readings and battery condition reported by this Mac."
    case .history: return "See when your Mac used the adapter or ran on battery."
    case .linux: return "For a laptop running Linux directly, including a Tailscale host."
    case .agents: return "Choose when a local client can read your power status."
    }
  }
}

@MainActor final class PowerModel: ObservableObject {
  @Published var page: PowerPage = .plan
  @Published var reading = Reading()
  @Published var history = History()
  @Published var profile: Profile = .everyday
  @Published var awake = false
  @Published var error: String?
  @Published var updated = Date()
  private var sampledAt = Date.distantPast
  private let timeFormatter = ISO8601DateFormatter()
  @Published var loading = false
  @Published var clearPrompt = false
  let hold = IdleHold()
  @Published var draft = AwakeConfig(mode: .download)
  @Published var pickingDownload = false
  var watchedDownload: PartialDownload?
  var fileEvents: DispatchSourceFileSystemObject?
  @Published var session: AwakeSession?
  @Published var sessionNote: String?
  var deadlineTimer: Timer?
  var observations = Set<AnyCancellable>()
  var powerSource: CFRunLoopSource?
  var isMonitoring = false
  private var lastHealth = Date.distantPast
  private var health: (Int?, Int?, String?) = (nil, nil, nil)
  private let storage = UserDefaults.standard
  init() {
    profile = Profile(rawValue: storage.string(forKey: "usage") ?? "") ?? .everyday
    if let data = storage.data(forKey: "batteryHistory"),
      let h = try? JSONDecoder().decode(History.self, from: data)
    {
      history = h
    }
    refresh()
  }
  func select(_ p: Profile) {
    if p != profile {
      profile = p
      storage.set(p.rawValue, forKey: "usage")
    }
  }
  func refresh(force: Bool = false) {
    let now = Date()
    var r = Sensors.sample()
    r.cycles = health.0 ?? r.cycles
    if let maximum = health.1 {
      r.health = maximum
      r.estimated = false
    }
    if !r.needsService { r.condition = health.2 ?? r.condition }
    sampledAt = now
    if reading != r { reading = r }
    if force || !Calendar.current.isDate(updated, equalTo: now, toGranularity: .minute) {
      updated = now
    }
    if let session { reconcile(session, now: now) }
    if let percent = r.charge, let ac = r.ac {
      var next = history
      next.add(percent, ac, now)
      if next.values.last?.time != history.values.last?.time || next.values.count != history.values.count {
        history = next
        storage.set(try? JSONEncoder().encode(history), forKey: "batteryHistory")
      }
    }
    if !loading && (force || now.timeIntervalSince(lastHealth) > 1800) {
      loading = true
      Task {
        health = await Task.detached(priority: .utility) { Sensors.health() }.value
        lastHealth = Date()
        loading = false
        refresh()
      }
    }
  }
  func clear() {
    history = History()
    storage.removeObject(forKey: "batteryHistory")
  }
  func handle(_ name: String, _ args: Object) -> Object {
    if name == "bentopower_profiles" {
      return [
        "profiles": Profile.allCases.map {
          [
            "profile": $0.rawValue, "guide": $0.guidance, "charging": reading.advice($0),
            "recommendations": reading.plan($0).steps.map {
              ["setting": $0.title, "reason": $0.reason]
            },
          ] as Object
        }
      ]
    }
    guard name == "bentopower_status" else { return ["error": "Unknown command"] }
    // Coalesce bursts from concurrent clients. Hardware notifications, deadlines
    // and session safeguards always refresh independently of this cache.
    let age = Date().timeIntervalSince(sampledAt)
    if age < 0 || age >= 1 { refresh() }
    var data: Object = [
      "profile": profile.rawValue, "power": reading.power, "thermal": reading.thermal,
      "idleHold": awake, "chargeControl": "Managed by macOS",
      "sampleTime": timeFormatter.string(from: sampledAt),
    ]
    data["sessionMode"] = session?.config.mode.rawValue
    data["sessionArmed"] = session != nil
    data["displayHold"] = awake && session?.config.displayOn == true
    data["chargePercent"] = reading.charge
    data["cycles"] = reading.cycles
    data["maximumCapacityPercent"] = reading.health
    data["condition"] = reading.condition
    data["capacityIsEstimate"] = reading.estimated
    return data
  }
}

struct Dashboard: View {
  @ObservedObject var model: PowerModel
  @ObservedObject var agent: SuiteAgent

  private var r: Reading { model.reading }
  private var mint: Color { Color(nsColor: .systemTeal) }
  private var profile: Profile { model.profile }
  @Environment(\.colorScheme) private var scheme
  private var accent: Color {
    scheme == .dark
      ? Color(red: 0.36, green: 0.87, blue: 0.77) : Color(red: 0, green: 0.42, blue: 0.36)
  }
  private var page: PowerPage { model.page }
  private var cardColor: Color { scheme == .dark ? Color(white: 0.16) : .white }
  private var laptop: String {
    switch r.model {
    case "MacBookPro12,1": return "13″ MacBook Pro · Early 2015"
    case "Mac16,12": return "13″ MacBook Air"
    default: return r.model
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        sidebar
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center) {
              VStack(alignment: .leading, spacing: 4) {
                Text(page == .plan ? "How do you use this Mac?" : page.rawValue).font(
                  .system(size: 25, weight: .bold, design: .rounded))
                Text(
                  page == .plan
                    ? "Choose what fits your day to see the settings we recommend." : page.subtitle
                ).font(.system(size: 13)).foregroundColor(.secondary).fixedSize(
                  horizontal: false, vertical: true)
              }
              Spacer(minLength: 8)
              if model.loading { ProgressView().controlSize(.small) }
              Button {
                model.page = .health
              } label: {
                HStack(spacing: 6) {
                  Image(systemName: r.ac == true ? "bolt.fill" : "battery.50").foregroundColor(
                    accent)
                  Text(r.charge.map { "\($0)%" } ?? "—").fontWeight(.semibold)
                  Text(r.ac == true ? "Plugged in" : r.ac == false ? "On battery" : "Unknown")
                    .foregroundColor(.secondary)
                }.font(.system(size: 12)).padding(.horizontal, 11).padding(.vertical, 7).background(
                  Capsule().fill(accent.opacity(0.08)))
              }.buttonStyle(.plain).help("View battery health")
            }
            switch page {
            case .plan: planPage
            case .keep: KeepAwakePage(model: model)
            case .health: healthPage
            case .history:
              graph
              note(
                "clock", "How to read this chart",
                "Each point is a local reading taken about every five minutes while BentoPower is open. Gaps mean there were no readings. The last 24 hours stay on this Mac."
              )
            case .linux: linuxPage
            case .agents: agentPage
            }
          }.frame(maxWidth: 960, alignment: .leading).padding(26).frame(maxWidth: .infinity)
        }.id(page).background(
          scheme == .dark ? Color(white: 0.115) : Color(red: 0.971, green: 0.976, blue: 0.981))
      }
      Divider()
      SuiteAgentFooter(agent: agent) {
        Label("Battery · Read only", systemImage: "lock.shield")
        Divider().frame(height: 13)
        Text(
          model.awake
            ? (model.session?.config.displayOn == true ? "Mac and display awake" : "Mac kept awake")
            : model.session == nil ? "Keep Awake off" : "Keep Awake waiting")
        if model.session != nil { Button("Stop") { model.stopSession() } }
        Spacer()
        Text(model.updated, style: .time).foregroundColor(.secondary)
      }
    }.frame(minWidth: 870, minHeight: 645).background(Color(nsColor: .windowBackgroundColor))
      .alert("Clear battery history?", isPresented: $model.clearPrompt) {
        Button("Clear", role: .destructive) { model.clear() }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text("New samples will be recorded while BentoPower is open.")
      }
  }
  private func stat(_ title: String, _ value: String, _ icon: String) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Label(title, systemImage: icon).font(.caption).foregroundColor(.secondary)
      Text(value).font(.system(size: 17, weight: .semibold, design: .rounded)).minimumScaleFactor(
        0.7
      ).lineLimit(2)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private var metrics: some View {
    HStack(spacing: 21) {
      ZStack {
        Circle().stroke(Color.secondary.opacity(0.12), lineWidth: 12)
        Circle().trim(from: 0, to: CGFloat(r.charge ?? 0) / 100)
          .stroke(
            AngularGradient(colors: [.blue, mint, .green, mint, .blue], center: .center),
            style: StrokeStyle(lineWidth: 12, lineCap: .round)
          ).rotationEffect(.degrees(-90))
        VStack(spacing: 0) {
          Text(r.charge.map { "\($0)%" } ?? "—").font(
            .system(size: 31, weight: .bold, design: .rounded))
          Text("Charge").font(.caption).foregroundColor(.secondary)
        }
      }.frame(width: 118, height: 118).padding(6)
      VStack(alignment: .leading, spacing: 13) {
        Label(r.power, systemImage: r.ac == true ? "bolt.fill" : "battery.75").font(.headline)
          .foregroundColor(.primary)
        Divider()
        HStack {
          stat(
            r.estimated ? "Est. capacity" : "Max capacity",
            r.health.map { "\($0)%" } ?? "Unavailable", "heart")
          stat("Cycles", r.cycles.map(String.init) ?? "Unavailable", "arrow.triangle.2.circlepath")
        }
        HStack {
          stat("Condition", r.condition ?? "Unavailable", "stethoscope")
          stat("System thermal", r.thermal, "thermometer")
        }
      }
    }.padding(18).modifier(SuiteSurface())
  }
  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 4) {
      BentoHomeButton().padding(.leading, 9).padding(.bottom, 10)
      HStack(spacing: 7) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 39, height: 39)
        Text("BentoPower").font(.system(size: 18, weight: .bold, design: .rounded))
      }.padding(.bottom, 22).padding(.leading, 3)
      ForEach(PowerPage.allCases, id: \.self) { item in
        let primary = item == .plan || item == .keep
        let active = item == page
        if item == .health { Divider().padding(.horizontal, 10).padding(.vertical, 13) }
        if item == .linux { Divider().padding(.horizontal, 10).padding(.vertical, 10) }
        Button {
          model.page = item
        } label: {
          HStack(spacing: 9) {
            if primary {
              Image(systemName: item.icon).font(.system(size: 14, weight: .semibold))
                .frame(width: 27, height: 27).foregroundColor(.white)
                .background(
                  RoundedRectangle(cornerRadius: 8).fill(
                    item == .plan
                      ? Color(red: 0.02, green: 0.56, blue: 0.46)
                      : Color(red: 0.34, green: 0.34, blue: 0.78)))
            } else {
              Image(systemName: item.icon).font(.system(size: 15, weight: .medium)).frame(width: 27)
            }
            Text(item.rawValue).font(
              .system(size: primary ? 14 : 13, weight: primary || active ? .semibold : .regular)
            ).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            if item == .keep && model.session != nil {
              Circle().fill(model.awake ? Color.green : Color.orange).frame(width: 8, height: 8)
                .accessibilityLabel(model.awake ? "Active" : "Waiting")
            }
          }.padding(.horizontal, 10).frame(height: primary ? 46 : 36)
            .foregroundColor(active && !primary ? accent : .primary)
            .background(
              RoundedRectangle(cornerRadius: 10).fill(
                active ? (item == .keep ? Color.indigo : accent).opacity(0.13) : .clear)
            )
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
      }
      Spacer()
    }.padding(.horizontal, 12).padding(.top, 21).frame(width: 229).background(.regularMaterial)
  }
  private var planPage: some View {
    let plan = r.plan(profile)
    return VStack(alignment: .leading, spacing: 20) {
      HStack(spacing: 10) {
        ForEach(Profile.allCases, id: \.self) { choice in
          let chosen = choice == profile
          Button {
            model.select(choice)
          } label: {
            VStack(spacing: 4) {
              ProfileArt(profile: choice)
              Text(choice.rawValue).font(.system(size: 13, weight: .semibold)).minimumScaleFactor(
                0.85
              ).lineLimit(1)
              Text(choice.detail).font(.system(size: 11)).foregroundColor(.secondary)
                .minimumScaleFactor(0.85).lineLimit(1)
            }.padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 121)
              .background(
                RoundedRectangle(cornerRadius: 13).fill(chosen ? accent.opacity(0.07) : cardColor)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 13).stroke(
                  chosen ? accent : .secondary.opacity(0.2), lineWidth: chosen ? 1.8 : 1)
              )
              .overlay(alignment: .topTrailing) {
                if chosen {
                  Image(systemName: "checkmark.circle.fill").foregroundColor(accent).font(
                    .system(size: 15)
                  ).padding(7)
                }
              }
              .contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
        }
      }
      if let percent = model.history.deskSuggestion(at: model.updated), profile == .everyday,
        plan.warning == nil
      {
        HStack {
          Image(systemName: "lightbulb").foregroundColor(accent)
          Text("Your Mac was plugged in \(percent)% of the time we measured. Try the desk plan.")
            .fixedSize(horizontal: false, vertical: true)
          Spacer()
          Button("See desk plan") { model.select(.desk) }.buttonStyle(.link)
        }.font(.callout)
      }
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 6) {
          Label(
            plan.warning == nil ? profile.recommendationTitle : "Battery alert",
            systemImage: plan.warning == nil ? "sparkles" : "exclamationmark.triangle.fill"
          )
          .font(.system(size: 13, weight: .semibold)).foregroundColor(
            plan.warning == nil ? accent : .orange)
          Text(plan.goal).font(.system(size: 19, weight: .semibold, design: .rounded)).fixedSize(
            horizontal: false, vertical: true)
        }.padding(.horizontal, 20).padding(.vertical, 17).frame(
          maxWidth: .infinity, alignment: .leading
        )
        .background((plan.warning == nil ? accent : Color.orange).opacity(0.065))
        ForEach(plan.steps.indices, id: \.self) { index in
          if index > 0 { Divider().padding(.leading, 66).padding(.trailing, 20) }
          stepRow(plan.steps[index])
        }
      }.background(cardColor).clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(
          RoundedRectangle(cornerRadius: 15).stroke(Color.secondary.opacity(0.20), lineWidth: 1))
      if let error = model.error { Text(error).foregroundColor(.orange) }
      if profile == .desk && plan.warning == nil {
        HStack {
          Label("Running a long task at your desk?", systemImage: "clock")
          Spacer()
          holdButton
        }.font(.callout)
      }
      if profile.allowsHold && plan.warning == nil {
        Text(
          "Keep Awake has its own timer and power rules. Switching battery profiles leaves your session running."
        ).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      Button {
        model.page = .health
      } label: {
        HStack(spacing: 9) {
          Image(systemName: "heart").foregroundColor(accent)
          Text("Battery health").fontWeight(.medium)
          Text(r.condition ?? "Unavailable")
          if let health = r.health {
            Text("·")
            Text("\(health)% \(r.estimated ? "estimated capacity" : "maximum capacity")")
          }
          if let cycles = r.cycles {
            Text("·")
            Text("\(cycles) cycles")
          }
          Spacer()
          Image(systemName: "chevron.right")
        }.foregroundColor(.primary.opacity(0.75)).font(.system(size: 12)).contentShape(Rectangle())
      }.buttonStyle(.plain).help("View battery health")
    }
  }
  private func stepRow(_ step: PlanStep) -> some View {
    HStack(alignment: .center, spacing: 13) {
      Image(systemName: step.symbol).font(.system(size: 16, weight: .medium)).foregroundColor(
        accent
      ).frame(width: 34, height: 34).background(
        RoundedRectangle(cornerRadius: 9).fill(accent.opacity(0.09)))
      VStack(alignment: .leading, spacing: 4) {
        Text(step.title).font(.system(size: 14, weight: .semibold))
        Text(step.reason).font(.system(size: 13)).foregroundColor(.primary.opacity(0.72)).fixedSize(
          horizontal: false, vertical: true
        ).lineSpacing(1)
      }
      Spacer(minLength: 3)
      switch step.action {
      case .settings:
        Button {
          openSettings()
        } label: {
          Label("Battery settings", systemImage: "arrow.up.forward.square")
        }.help("Review charging in macOS Battery settings")
      case .hold: holdButton
      case .guide: Button("Linux guide") { model.page = .linux }.buttonStyle(.link)
      case .health: Button("Check health") { model.page = .health }
      case .none: EmptyView()
      }
    }.padding(.horizontal, 19).padding(.vertical, 16)
  }
  private var holdButton: some View {
    Button(model.session == nil ? "Keep Awake…" : "View session") {
      if model.session == nil && (profile == .server || profile == .headless) {
        model.draft = AwakeConfig(mode: .unlimited)
      }
      model.page = .keep
    }.buttonStyle(.borderedProminent).tint(Color(red: 0, green: 0.43, blue: 0.37))
  }
  private func openSettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.battery")!)
  }
  private func note(_ icon: String, _ title: String, _ detail: String) -> some View {
    HStack(alignment: .top, spacing: 14) {
      Image(systemName: icon).foregroundColor(accent).font(.system(size: 18)).frame(width: 25)
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.headline)
        Text(detail).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
          .lineSpacing(2)
      }
      Spacer(minLength: 0)
    }.padding(18).modifier(SuiteSurface())
  }
  private var healthPage: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack {
        Text(laptop).font(.headline)
        Spacer()
        Button("Refresh") { model.refresh(force: true) }.disabled(model.loading)
      }
      metrics
      note(
        "heart", "Charge and capacity",
        "Charge shows how much power is available now. Maximum capacity compares a full charge today with the battery when new. Cycles count cumulative use equivalent to a full charge."
      )
      note(
        "thermometer", "System thermal pressure",
        r.heatRisk || r.needsService
          ? r.advice(profile)
          : "This describes heat across the Mac. It is not a battery temperature reading. Leave vents clear during long tasks."
      )
      Button("Open Battery settings…") { openSettings() }
    }
  }
  private var linuxPage: some View {
    VStack(alignment: .leading, spacing: 14) {
      note(
        "terminal", "Check the laptop first",
        "Copy the Linux folder to your server. Run python3 bentopower.py there to see which charging limits the driver reports. You can do this over an existing Tailscale SSH connection."
      )
      note(
        "battery.75", "Keep a reserve for outages",
        "If both controls are supported, the server profile suggests resuming below 60% and stopping at 70%. The adapter powers the laptop between those levels. There’s no forced discharge."
      )
      note(
        "laptopcomputer", "Test lid behavior separately",
        "The optional Linux lid rule applies on external power. Test cooling, network access and safe low-battery shutdown before leaving the laptop unattended."
      )
      Button("Show Linux files in Finder…") {
        if let url = Bundle.main.url(forResource: "Linux", withExtension: nil) {
          NSWorkspace.shared.open(url)
        }
      }
      Text("This Mac does not control the Linux host remotely.").font(.caption).foregroundColor(
        .secondary)
    }
  }
  private var agentPage: some View {
    VStack(alignment: .leading, spacing: 14) {
      note(
        "lock.shield", agent.enabled ? "MCP is on for this session" : "MCP is off",
        "Local clients can read battery status and recommendations when enabled. They can’t change power settings or read history. Any process running as your Mac user can use the enabled connection."
      )
      ForEach(utilityTools, id: \.name) { tool in note("doc.text", tool.name, tool.description) }
      if agent.enabled {
        Button("Turn off access") { agent.stop() }
      } else {
        Button("Set up MCP…") { agent.setup = true }
      }
    }
  }
  private var graph: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Text("Charge · Last 24 hours").font(.headline)
        Spacer()
        Label("AC", systemImage: "bolt.fill").foregroundColor(mint)
        Label("Battery", systemImage: "battery.50").foregroundColor(.blue)
        Button("Clear…") { model.clearPrompt = true }.buttonStyle(.link).disabled(
          model.history.values.isEmpty)
      }
      Canvas { ctx, size in
        for n in 0...2 {
          var guide = Path()
          let y = CGFloat(n) * size.height / 2
          guide.move(to: .init(x: 0, y: y))
          guide.addLine(to: .init(x: size.width, y: y))
          ctx.stroke(guide, with: .color(.secondary.opacity(0.16)), lineWidth: 1)
        }
        var previous: (CGPoint, Date)?
        for v in model.history.values {
          let age = model.updated.timeIntervalSince(v.time)
          guard (0...86400).contains(age) else { continue }
          let pt = CGPoint(
            x: 3 + (1 - age / 86400) * (size.width - 6),
            y: 3 + (1 - Double(v.percent) / 100) * (size.height - 6))
          let color: Color = v.ac ? mint : .blue
          if let prev = previous, v.time.timeIntervalSince(prev.1) < 660 {
            var line = Path()
            line.move(to: prev.0)
            line.addLine(to: pt)
            ctx.stroke(line, with: .color(color), lineWidth: 2.5)
          }
          ctx.fill(
            Path(ellipseIn: CGRect(x: pt.x - 2.5, y: pt.y - 2.5, width: 5, height: 5)),
            with: .color(color))
          previous = (pt, v.time)
        }
      }.frame(height: 178).padding(.horizontal, 3).padding(.vertical, 4)
      HStack {
        Text("24h ago")
        Spacer()
        Text(model.history.values.count < 2 ? "Samples every 5 minutes while open" : "12h ago")
        Spacer()
        Text("Now")
      }.font(.caption).foregroundColor(.secondary)
    }.padding(16).modifier(SuiteSurface())
  }
}
