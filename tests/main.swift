import Foundation

let suite = "test." + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
defer {
  defaults.removePersistentDomain(forName: suite)
  try? FileManager.default.removeItem(at: dir)
}
let profiles = Profiles(defaults: defaults, directory: dir)
let names = GeminiNames(defaults: defaults)
precondition(profiles.visible == [2])
try FileManager.default.createDirectory(
  at: dir.appendingPathComponent("profile3"), withIntermediateDirectories: true)
names.save("  개인  ", for: 3)
precondition(profiles.visible == [2, 3])
for n in 4...12 { precondition(profiles.add() == n) }
profiles.hide(3)
precondition(!profiles.visible.contains(3))
precondition(profiles.add() == 13)
let reopened = Profiles(defaults: defaults, directory: dir)
precondition(reopened.visible == [2] + Array(4...13))
reopened.restore()
precondition(reopened.visible == Array(2...13) && names.value(3) == "개인")
names.save("", for: 3)
precondition(names.title(3) == "Gemini 2")
print("Profile tests passed")
precondition(profiles.service(2) == .gemini)
for provider in Provider.allCases {
  let id = profiles.create(provider)
  names.save("회사", for: id)
  precondition(reopened.service(id) == provider)
  precondition(reopened.title(id).contains("회사"))
  reopened.hide(id)
  precondition(!profiles.visible.contains(id))
  profiles.restore()
  precondition(profiles.service(id) == provider)
}
print("Provider persistence passed")
