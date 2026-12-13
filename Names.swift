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
