import Foundation
import Darwin

// Exercise only a private fixture, never the user's running MCP session.
@main struct ListenerTests {
  static func main() {
    let dir = "/tmp/bento-test-" + UUID().uuidString
    defer { try? FileManager.default.removeItem(atPath: dir) }
    setenv("BENTOCLEAN_TEST_SOCKET", dir + "/control.sock", 1)
    let listener = AgentListener()
    func start() { precondition(listener.start { $0 }) }
    start()
    let idle = socket(AF_UNIX, SOCK_STREAM, 0)
    precondition(Channel.address { Darwin.connect(idle, $0, $1) } == 0)
    usleep(40_000)
    let begin = DispatchTime.now().uptimeNanoseconds
    let value = Channel.call(["probe": 1])
    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - begin)/1e6
    print("Live call behind idle peer, ms:", elapsed)
    close(idle)
    if elapsed > 1000 || value?["probe"] as? Int != 1 { print("FAIL blocked peer"); exit(1) }
    for _ in 0..<20 {
      listener.stop()
      precondition(Channel.call(["off":true]) == nil)
      start()
      DispatchQueue.concurrentPerform(iterations: 8) { worker in
        for i in 0..<25 {
          let n = worker*25+i
          precondition(Channel.call(["n":n])?["n"] as? Int == n)
        }
      }
    }
    listener.stop()
    print("PASS 4000 concurrent requests, 20 restarts, disabled access and idle peer isolation")
  }
}
