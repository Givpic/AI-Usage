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
  var source: String?
  var connect: Bool?
  var auth: String?
  var install: Bool?
  var installed: Bool?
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
  var displayed: [Int] { ListLayout.accounts(ids) }
  let workers: OperationQueue = {
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = 3
    return queue
  }()
  init() { ids = profiles.visible }
  @MainActor func edit(_ existing: Int? = nil) {
    (NSApp.delegate as? Delegate)?.menu.cancelTracking()
    DispatchQueue.main.async { [self] in
      let dialog = NSAlert()
      dialog.messageText = existing == nil ? "AI 계정 추가" : "계정 편집"
      dialog.informativeText = "서비스와 별명을 선택하세요. 기타 AI는 잔여량과 갱신일을 직접 기록합니다. 비밀번호나 API 키는 입력하지 마세요."
      let box = NSView(frame: NSRect(x: 0, y: 0, width: 330, height: 106))
      let picker = NSPopUpButton(frame: NSRect(x: 0, y: 74, width: 330, height: 28))
      picker.addItems(withTitles: Provider.allCases.map { $0.rawValue })
      let field = NSTextField(frame: NSRect(x: 0, y: 39, width: 330, height: 26))
      field.placeholderString = "별명 또는 기타 AI 서비스 이름"
      let note = NSTextField(frame: NSRect(x: 0, y: 4, width: 330, height: 26))
      note.placeholderString = "메모 (예: 240 크레딧 남음 · 1/15 갱신)"
      for f in [field, note] { f.usesSingleLineMode = true }
      if let id = existing {
        picker.selectItem(withTitle: profiles.service(id).rawValue)
        picker.isEnabled = false
        field.stringValue = names.value(id)
        note.stringValue = profiles.defaults.string(forKey: "note.\(id)") ?? ""
      }
      box.addSubview(picker)
      box.addSubview(field)
      box.addSubview(note)
      dialog.accessoryView = box
      dialog.addButton(withTitle: existing == nil ? "추가" : "저장")
      dialog.addButton(withTitle: "취소").keyEquivalent = "\u{1b}"
      if existing != nil { dialog.addButton(withTitle: "목록에서 숨기기") }
      if let id = existing, profiles.service(id).usesLogin {
        dialog.addButton(withTitle: "계정 변경").isEnabled = !busy.contains(id)
      }
      dialog.window.initialFirstResponder = field
      NSApp.activate(ignoringOtherApps: true)
      let choice = dialog.runModal()
      if choice.rawValue == NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + 3,
        let id = existing
      {
        if profiles.usesWeb(id) { connectWeb(id) } else { read(id, "login") }
      } else if choice == .alertThirdButtonReturn, let id = existing {
        profiles.hide(id)
        ids = profiles.visible
      } else if choice == .alertFirstButtonReturn {
        let provider = Provider.allCases[picker.indexOfSelectedItem]
        let id = existing ?? profiles.create(provider)
        names.save(field.stringValue, for: id)
        profiles.defaults.set(note.stringValue, forKey: "note.\(id)")
        profiles.defaults.set(Date().timeIntervalSince1970, forKey: "edited.\(id)")
        ids = profiles.visible
        read(id)
      }
    }
  }
  func restore() {
    profiles.restore()
    ids = profiles.visible
    refresh()
  }
  @Published var data = [Int: Report]()
  @Published var installing = Set<Int>()
  @Published var busy = Set<Int>()
  @Published var webData = [Int: Report]()
  @Published var webBusy = Set<Int>()
  private var webClients = [Int: GeminiWeb]()
  @MainActor func client(_ i: Int) -> GeminiWeb {
    if let web = webClients[i] { return web }
    let web = GeminiWeb(store: profiles.webStore(i))
    webClients[i] = web
    return web
  }
  @MainActor func connectWeb(_ i: Int) {
    (NSApp.delegate as? Delegate)?.menu.cancelTracking()
    DispatchQueue.main.async { [self] in
      client(i).show(profiles.title(i)) { [weak self] in
        guard let self else { return }
        self.profiles.defaults.set(true, forKey: "webEnabled.\(i)")
        self.webData[i] = nil
        self.readWeb(i)
      }
    }
  }
  @MainActor func readWeb(_ i: Int) {
    guard profiles.defaults.bool(forKey: "webEnabled.\(i)"), !webBusy.contains(i) else { return }
    webBusy.insert(i)
    client(i).read { [weak self] result in
      self?.webData[i] = result
      self?.webBusy.remove(i)
    }
  }
  @MainActor func select(_ i: Int, web: Bool) {
    objectWillChange.send()
    profiles.selectWeb(web, i)
    if web { readWeb(i) } else { read(i) }
  }
  func refresh() {
    for i in [0, 1] + ids {
      if profiles.usesWeb(i) { DispatchQueue.main.async { self.readWeb(i) } } else { read(i) }
    }
  }
  func read(_ i: Int, _ action: String? = nil) {
    guard !busy.contains(i) else { return }
    let service = profiles.service(i)
    if service == .custom {
      data[i] = Report(
        at: profiles.defaults.double(forKey: "edited.\(i)"),
        msg: "직접 입력 · "
          + (profiles.defaults.string(forKey: "note.\(i)").flatMap { $0.isEmpty ? nil : $0 }
            ?? "연필을 눌러 잔여량을 기록하세요"))
      return
    }
    let installingCLI = action == "install"
    if installingCLI { installing.insert(i) }
    let command: String
    if installingCLI {
      command = "install:" + service.command
    } else if i < 2 {
      command = action ?? String(i)
    } else {
      let mode = action == "choose" ? "choose" : (action == nil ? "read" : "open")
      command = [service.command, mode, String(i)].joined(separator: ":")
    }
    busy.insert(i)
    workers.addOperation {
      let p = Process()
      let pipe = Pipe()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
      p.arguments = [
        "-I", Bundle.main.path(forResource: "read", ofType: "py")!, command,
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
        if service.usesLogin && value.at != nil {
          self.profiles.defaults.set(true, forKey: "connected.\(i)")
        }
        self.installing.remove(i)
        self.busy.remove(i)
        if value.installed == true {
          self.read(i)
        } else {
          self.data[i] = value
        }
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
      ScrollView(.vertical, showsIndicators: true) {
        TimelineView(.periodic(from: .now, by: 30)) { time in
          VStack(spacing: 12) {
            ForEach(reader.displayed, id: \.self) { i in
              let web = reader.profiles.usesWeb(i)
              let d =
                web
                ? (reader.webData[i]
                  ?? Report(msg: reader.webBusy.contains(i) ? "조회 중" : "이 계정의 Gemini App을 연결하세요"))
                : (reader.data[i] ?? Report(msg: "조회 중"))
              Divider()
              VStack(spacing: 7) {
                HStack {
                  if i > 1 {
                    let title = reader.profiles.title(i)
                    Button {
                      reader.edit(i)
                    } label: {
                      HStack(spacing: 5) {
                        Text(title).font(.headline).lineLimit(1).truncationMode(.tail)
                        Image(systemName: "pencil").foregroundStyle(.secondary)
                      }
                    }.buttonStyle(.plain).help(
                      title + " 편집 · 목록에서 숨기기 "
                        + (reader.profiles.defaults.string(forKey: "note.\(i)") ?? "")
                    )
                    .accessibilityLabel(title + " 이름 변경")
                  } else {
                    Text(i == 0 ? "Claude Code" : "Codex").font(.headline)
                  }
                  Spacer()
                  if web ? reader.webBusy.contains(i) : reader.busy.contains(i) {
                    Text(reader.installing.contains(i) ? "설치 중" : "조회 중").font(.caption)
                  } else if let at = d.at {
                    Text(fmt(at) + (d.source == "cached" ? " 이전 기록" : " 기록")).font(.caption).foregroundStyle(.secondary).fixedSize()
                  }
                  if web {
                    Button(d.rows == nil ? "연결" : "웹 열기") { reader.connectWeb(i) }.controlSize(
                      .small
                    ).disabled(reader.webBusy.contains(i))
                  } else if d.install == true {
                    Button("CLI 설치") { reader.read(i, "install") }.controlSize(.small).disabled(
                      reader.busy.contains(i)
                    ).help("공식 배포본을 검증한 뒤 AI Usage 전용 폴더에 설치합니다")
                  } else if let label = reader.profiles.service(i).button(
                    id: i, auth: d.auth, connect: d.connect == true,
                    known: reader.profiles.defaults.bool(forKey: "connected.\(i)"))
                  {
                    Button(label) {
                      if i == 0 {
                        confirm = true
                      } else {
                        reader.read(i, d.auth == "workspace" ? "choose" : "login")
                      }
                    }.controlSize(.small).disabled(reader.busy.contains(i))
                  }
                }
                if reader.profiles.service(i) == .gemini {
                  Picker(
                    "사용량",
                    selection: Binding(
                      get: { reader.profiles.usesWeb(i) }, set: { reader.select(i, web: $0) })
                  ) {
                    Text("Antigravity").tag(false)
                    Text("Gemini App").tag(true)
                  }.pickerStyle(.segmented).labelsHidden().controlSize(.small)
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
                  Text(msg).lineLimit(2).help(msg).font(.callout).foregroundStyle(.secondary).frame(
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
      }.frame(maxHeight: .infinity)
      Divider()
      HStack {
        Button("+ 계정 추가") { reader.edit() }
        if !reader.profiles.hidden.isEmpty { Button("숨김 복원") { reader.restore() } }
        Spacer()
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
    host.frame = NSRect(x: 0, y: 0, width: 410, height: menuHeight)
    let content = NSMenuItem()
    content.view = host
    menu.autoenablesItems = false
    menu.addItem(content)
    menu.delegate = self
    item.menu = menu
    reader.refresh()
    Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in self.reader.refresh() }
  }
  private var menuHeight: CGFloat {
    let point = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? item.button?.window?.screen
    return ListLayout.height(
      count: reader.displayed.count, available: screen?.visibleFrame.height ?? 720)
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.items.first?.view?.setFrameSize(NSSize(width: 410, height: menuHeight))
  }
  func menuWillOpen(_ menu: NSMenu) {
    if Date().timeIntervalSince1970 - (reader.data[0]?.at ?? 0) > 60 { reader.read(0) }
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
