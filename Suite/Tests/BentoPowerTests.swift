import Foundation

@main struct PowerTests {
  static func main() {
    let now = Date()
    var r = Reading()
    precondition(!r.canHold(.server) && r.charge == nil && r.cycles == nil)
    r.charge = 100
    r.ac = true
    r.thermal = "Nominal"
    precondition(r.canHold(.server) && r.canHold(.headless))
    precondition(!r.canHold(.travel) && !r.canHold(.everyday))
    precondition(r.advice(.desk).contains("limit") || r.advice(.desk).contains("Charging"))
    for profile in Profile.allCases {
      let plan = r.plan(profile)
      precondition(plan.steps.count == 3 && plan.steps.allSatisfy { !$0.reason.isEmpty })
      precondition(!plan.steps[0].title.contains("80%"))
      precondition(
        plan.steps.contains { $0.action == .hold } == (profile == .headless || profile == .server))
    }
    r.supportsLimit = true
    precondition(r.plan(.server).steps[0].title.contains("80%"))
    precondition(!r.plan(.travel).steps[0].title.contains("80%"))
    r.thermal = "Serious"
    precondition(r.plan(.server).warning != nil)
    precondition(!r.plan(.server).steps.contains { $0.action == .hold })
    precondition(!r.canHold(.server))
    r.thermal = "Nominal"
    r.ac = false
    precondition(!r.canHold(.headless))
    r.ac = true
    r.condition = "Service Recommended"
    precondition(!r.canHold(.server))
    precondition(Reading.percent(50, 100) == 50 && Reading.percent(4000, 5000) == 80)
    precondition(Reading.percent(0, 0) == nil && Reading.percent(120, 100) == nil)
    var h = History()
    h.add(100, true, now.addingTimeInterval(-90000))
    h.add(80, false, now)
    h.add(79, false, now.addingTimeInterval(1))
    precondition(h.values.count == 1)
    h.add(82, true, now.addingTimeInterval(330))
    precondition(h.values.count == 2)
    var pattern = History()
    for n in 0...23 { pattern.add(90, true, now.addingTimeInterval(Double(n - 24) * 300)) }
    precondition(pattern.deskSuggestion(at: now) == nil)
    pattern.add(90, true, now)
    precondition(pattern.deskSuggestion(at: now) == 100)
    precondition(pattern.deskSuggestion(at: now.addingTimeInterval(87000)) == nil)
    var sparse = History()
    sparse.add(90, true, now.addingTimeInterval(-20000))
    sparse.add(90, true, now)
    precondition(sparse.deskSuggestion(at: now) == nil)
    print("PASS profile explanations, Mac capabilities, safety warnings and usage suggestions")
    print("PASS power profiles, AC loss, thermal protection, service, unit conversion and history")
  }
}
