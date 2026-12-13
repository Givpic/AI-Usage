import ServiceManagement
import SwiftUI

struct Limit: Decodable {
  var pct: Double?
  var reset: Double?
}
struct Report: Decodable {
  var rows: [Limit]?
  var at: Double?
  var msg: String?
  var connect: Bool?
}
func fmt(_ date: Double) -> String {
  let f = DateFormatter()
  f.dateFormat = "MM/dd HH:mm"
  return f.string(from: Date(timeIntervalSince1970: date))
}
class Reader: ObservableObject {
  let names = GeminiNames(defaults: .standard)
  let profiles = Profiles(defaults: .standard, directory: lockDir)
  @Published var ids: [Int] = []
  @Published var page = 0
  var pages: Int { max(1, (ids.count + 1) / 2) }
  var displayed: [Int] { [0, 1] + Array(ids.dropFirst(page * 2).prefix(2)) }
  let workers: OperationQueue = {
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = 3
    return queue
  }()
  init() { ids = profiles.visible }
  func add() {
    let id = profiles.add()
    ids = profiles.visible
    page = pages - 1
    read(id)
  }
  func restore() {
    profiles.restore()
    ids = profiles.visible
    page = 0
    refresh()
  }
  @MainActor func rename(_ i: Int) {
    (NSApp.delegate as? Delegate)?.menu.cancelTracking()
    DispatchQueue.main.async { [self] in
      let dialog = NSAlert()
      dialog.messageText = "계정 이름 변경 · " + names.title(i)
      dialog.informativeText =
        "이 Mac의 Antigravity 계정에 표시할 이름입니다. 비우면 기본 이름으로 돌아갑니다. 숨기면 조회를 멈추고 로그인 정보는 유지합니다."
      let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 310, height: 26))
      field.placeholderString = "예: 개인용, 회사용"
      field.stringValue = names.value(i)
      field.usesSingleLineMode = true
      dialog.accessoryView = field
      dialog.addButton(withTitle: "저장")
      dialog.addButton(withTitle: "취소").keyEquivalent = "\u{1b}"
      dialog.addButton(withTitle: "목록에서 숨기기")
      dialog.window.initialFirstResponder = field
      NSApp.activate(ignoringOtherApps: true)
      let choice = dialog.runModal()
      if choice == .alertThirdButtonReturn {
        profiles.hide(i)
        ids = profiles.visible
        page = min(page, pages - 1)
      } else if choice == .alertFirstButtonReturn {
        objectWillChange.send()
        names.save(field.stringValue, for: i)
      }
    }
  }
  @Published var data = [Int: Report]()
  @Published var busy = Set<Int>()
  func refresh() { for i in [0, 1] + ids { read(i) } }
  func read(_ i: Int, _ action: String? = nil) {
    guard !busy.contains(i) else { return }
    busy.insert(i)
    workers.addOperation {
      let p = Process()
      let pipe = Pipe()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
      p.arguments = [
        "-I", Bundle.main.path(forResource: "read", ofType: "py")!, action ?? String(i),
      ]
      p.standardOutput = pipe
      p.standardError = FileHandle.nullDevice
      var result = Report(msg: "실행 실패 · Python 3 확인")
      do {
        try p.run()
        result = try JSONDecoder().decode(
          Report.self, from: pipe.fileHandleForReading.readDataToEndOfFile())
      } catch {}
      let value = result
      DispatchQueue.main.async {
        self.data[i] = value
        self.busy.remove(i)
      }
    }
  }
}
struct Panel: View {
  @ObservedObject var reader: Reader
  @State var confirm = false
  @State var warning = false
  @State var startup = SMAppService.mainApp.status == .enabled
  var body: some View {
    VStack(spacing: 13) {
      HStack {
        Text("AI Usage").font(.title2.bold())
        Spacer()
        Text("남은 한도  /  초기화").foregroundStyle(.secondary).font(.caption)
        Button {
          reader.refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.disabled(!reader.busy.isEmpty).help("새로고침")
      }
      TimelineView(.periodic(from: .now, by: 30)) { time in
        VStack(spacing: 12) {
          ForEach(reader.displayed, id: \.self) { i in
            let d = reader.data[i] ?? Report(msg: "조회 중")
            Divider()
            VStack(spacing: 7) {
              HStack {
                if i > 1 {
                  let title = reader.names.title(i)
                  Button {
                    reader.rename(i)
                  } label: {
                    HStack(spacing: 5) {
                      Text(title).font(.headline).lineLimit(1).truncationMode(.tail)
                      Image(systemName: "pencil").foregroundStyle(.secondary)
                    }
                  }.buttonStyle(.plain).help("Antigravity · " + title + " 이름 변경")
                    .accessibilityLabel(title + " 이름 변경")
                } else {
                  Text(i == 0 ? "Claude Code" : "Codex").font(.headline)
                }
                Spacer()
                if reader.busy.contains(i) {
                  Text("조회 중").font(.caption)
                } else if let at = d.at {
                  Text(fmt(at) + " 기록").font(.caption).foregroundStyle(.secondary).fixedSize()
                }
                if i > 1 || d.connect == true {
                  Button(i == 0 ? "연결" : "로그인") {
                    if i == 0 { confirm = true } else { reader.read(i, "login" + String(i)) }
                  }.controlSize(.small).disabled(reader.busy.contains(i))
                }
              }
              if i == 0 && confirm {
                VStack(alignment: .leading) {
                  Text("Claude 설정을 백업하고 상태줄을 추가합니다.").font(.caption)
                  HStack {
                    Button("취소") { confirm = false }
                    Button("백업 후 연결") {
                      confirm = false
                      reader.read(0, "setup")
                    }
                  }
                }
              } else if let msg = d.msg {
                Text(msg).font(.callout).foregroundStyle(.secondary).frame(
                  maxWidth: .infinity, alignment: .leading
                ).frame(height: 39)
              } else {
                ForEach(0..<2) { j in
                  let r = d.rows?[j]
                  let delta = (r?.reset ?? .infinity) - time.date.timeIntervalSince1970
                  let pct = delta > 0 ? r?.pct : nil
                  HStack(spacing: 8) {
                    Text(j == 0 ? "5시간" : "주간").frame(width: 34, alignment: .leading)
                    ProgressView(value: max(0, min(100, pct ?? 0)), total: 100).tint(.primary)
                      .frame(width: 88)
                    Text(pct.map { String(format: "%.0f%%", $0) } ?? "—").bold().frame(
                      width: 42, alignment: .trailing)
                    Spacer()
                    if let t = r?.reset, delta > 0 {
                      let m = Int(ceil(delta / 60))
                      Text(
                        fmt(t) + "  ·  "
                          + (m >= 1440 ? "\(m/1440)일 \(m%1440/60)시간" : "\(m/60)시간 \(m%60)분")
                      ).font(.caption)
                    } else {
                      Text(delta <= 0 ? "초기화 지남 · 갱신 대기" : "시각 미제공").font(.caption)
                    }
                  }.monospacedDigit()
                }
              }
            }
          }
        }
      }
      Divider()
      HStack {
        Button("+ Gemini 계정 추가") { reader.add() }
        if !reader.profiles.hidden.isEmpty { Button("숨김 복원") { reader.restore() } }
        Spacer()
        if reader.pages > 1 {
          Button("‹") { reader.page -= 1 }.disabled(reader.page == 0)
          Text("\(reader.page+1) / \(reader.pages)").monospacedDigit()
          Button("›") { reader.page += 1 }.disabled(reader.page + 1 >= reader.pages)
        }
      }.controlSize(.small)
      HStack {
        Toggle("로그인 시 실행", isOn: $startup).onChange(of: startup) { _, v in
          do {
            if v {
              try SMAppService.mainApp.register()
            } else {
              try SMAppService.mainApp.unregister()
            }
          } catch { warning = true }
          if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
          }
        }
        Spacer()
        Text("5분마다 확인").foregroundStyle(.secondary)
        Button("종료") { NSApp.terminate(nil) }
      }.font(.caption)
      if warning { Text("시스템 설정에서 로그인 항목을 확인하세요.") }
    }.padding(18).frame(width: 410)
  }
}
final class MenuContent: NSHostingView<Panel> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
final class Delegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  let reader = Reader()
  let menu = NSMenu()
  func applicationDidFinishLaunching(_ notification: Notification) {
    let icon =
      NSImage(
        systemSymbolName: "gauge.with.dots.needle.50percent", accessibilityDescription: "AI Usage")
      ?? NSImage(systemSymbolName: "chart.bar", accessibilityDescription: "AI Usage")
    icon?.isTemplate = true
    item.button?.image = icon
    let host = MenuContent(rootView: Panel(reader: reader))
    host.sizingOptions = []
    host.frame = NSRect(x: 0, y: 0, width: 410, height: 570)
    let content = NSMenuItem()
    content.view = host
    menu.autoenablesItems = false
    menu.addItem(content)
    menu.delegate = self
    item.menu = menu
    reader.refresh()
    Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in self.reader.refresh() }
  }
  func menuWillOpen(_ menu: NSMenu) {
    reader.read(0)
    reader.read(1)
  }
}
// Hold the advisory lock until this process exits, even across app copies.
let lockDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Application Support/QuotaPeek")
try FileManager.default.createDirectory(
  at: lockDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
let lockFD = open(
  lockDir.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW,
  0o600)
guard lockFD >= 0 else { exit(1) }
guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { exit(errno == EWOULDBLOCK ? 0 : 1) }
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
