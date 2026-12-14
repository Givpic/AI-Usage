import Foundation

struct GeminiNames {
  let defaults: UserDefaults
  func key(_ i: Int) -> String { "nickname.profile\(i)" }
  func value(_ i: Int) -> String { defaults.string(forKey: key(i)) ?? "" }
  func title(_ i: Int) -> String {
    let name = value(i)
    return name.isEmpty ? "Gemini " + String(i - 1) : "Gemini · " + name
  }
  func save(_ text: String, for i: Int) {
    let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty {
      defaults.removeObject(forKey: key(i))
    } else {
      defaults.set(clean, forKey: key(i))
    }
  }
}

struct Profiles {
  let defaults: UserDefaults
  let directory: URL
  var all: [Int] {
    let known = defaults.array(forKey: "profiles.v1") as? [Int] ?? []
    let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    let found = files.compactMap { name -> Int? in
      guard name.hasPrefix("profile"), let id = Int(name.dropFirst(7)),
        name == "profile" + String(id), id >= 2, id < 1_000_000
      else { return nil }
      return id
    }
    return Set(known + found + [2]).sorted()
  }
  var hidden: [Int] { defaults.array(forKey: "hidden.v1") as? [Int] ?? [] }
  var visible: [Int] { all.filter { !hidden.contains($0) } }
  func add() -> Int {
    let ids = all
    let id = (ids.last ?? 1) + 1
    defaults.set(ids + [id], forKey: "profiles.v1")
    return id
  }
  func hide(_ id: Int) { defaults.set(Array(Set(hidden + [id])), forKey: "hidden.v1") }
  func restore() { defaults.removeObject(forKey: "hidden.v1") }
}

enum Provider: String, CaseIterable {
  case gemini = "Gemini (Antigravity)"
  case higgs = "Higgsfield"
  case claude = "Claude Code"
  case codex = "Codex"
  case custom = "기타 AI · 직접 입력"
  var title: String { self == .gemini ? "Gemini" : rawValue }
  var command: String {
    switch self {
    case .gemini: return "agy"
    case .higgs: return "higgs"
    case .claude: return "claude"
    case .codex: return "codex"
    case .custom: return "manual"
    }
  }
}
extension Profiles {
  func service(_ i: Int) -> Provider {
    if i == 0 { return .claude }
    if i == 1 { return .codex }
    return Provider(rawValue: defaults.string(forKey: "service.\(i)") ?? "") ?? .gemini
  }
  func create(_ provider: Provider) -> Int {
    let id = add()
    defaults.set(provider.rawValue, forKey: "service.\(id)")
    return id
  }
  func title(_ i: Int) -> String {
    let name = GeminiNames(defaults: defaults).value(i)
    let p = service(i)
    if i < 2 { return p.title }
    if p == .custom { return name.isEmpty ? "기타 AI \(i-1)" : name }
    if !name.isEmpty { return p.title + " · " + name }
    return p.title + " "
      + String(
        all.filter { $0 <= i && service($0) == p }.count + ((p == .claude || p == .codex) ? 1 : 0))
  }
}

extension Provider {
  var usesLogin: Bool { self == .gemini || self == .higgs }
  func button(id: Int, auth: String?, connect: Bool, known: Bool) -> String? {
    if id < 2 { return connect ? "연결" : nil }
    if self == .custom { return nil }
    if !usesLogin { return "실행" }
    switch auth {
    case "expired": return "다시 로그인"
    case "required": return known ? "다시 로그인" : "로그인"
    case "workspace": return "워크스페이스 선택"
    default: return nil
    }
  }
}

enum ListLayout {
  static func accounts(_ ids: [Int]) -> [Int] { [0, 1] + ids }
  static func height(count: Int, available: CGFloat) -> CGFloat {
    min(available - 40, 170 + 100 * CGFloat(min(count, 5)))
  }
}

extension Profiles {
  func usesWeb(_ id: Int) -> Bool {
    service(id) == .gemini && defaults.bool(forKey: "geminiApp.\(id)")
  }
  func selectWeb(_ web: Bool, _ id: Int) {
    guard service(id) == .gemini else { return }
    defaults.set(web, forKey: "geminiApp.\(id)")
  }
  func webStore(_ id: Int) -> UUID {
    let key = "geminiStore.\(id)"
    if let raw = defaults.string(forKey: key), let uuid = UUID(uuidString: raw) { return uuid }
    let uuid = UUID()
    defaults.set(uuid.uuidString, forKey: key)
    return uuid
  }
}
