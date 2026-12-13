<img src="icon.png" width="88" alt="AI Usage gauge">

# AI Usage

Check Claude Code, Codex and multiple Antigravity Gemini profiles from one macOS menu bar icon. See the percentage **remaining** for each five-hour and weekly window, along with the reset time and the age of the reading. The current interface is in Korean.

[한국어 사용법](#한국어-사용법) · [Report a problem](https://github.com/Givpic/AI-Usage/issues)

## Build on your Mac

Apple Silicon, macOS 14 or later. Install Apple's Command Line Tools with `xcode-select --install` if needed. The app uses SwiftUI and the system Python 3. No package manager or API key is required.

```sh
git clone https://github.com/Givpic/AI-Usage.git
cd AI-Usage
zsh test.sh
zsh build.sh
open build
```

Quit any running copy, then drag **AI Usage.app** into Applications and launch it. This is a locally signed build, not notarized by Apple. The app lives in the menu bar. To update, run `git pull --ff-only`, repeat the tests and build, then replace the app after quitting.

## What the numbers mean

| Source | Setup | Limitations |
|---|---|---|
| Claude Code | Choose 연결 and confirm 백업 후 연결. Restart the terminal client and start a conversation. | One default profile. Adds a status line only if none is configured. A local settings backup is kept. |
| Codex | Use Codex with local session logging enabled. | Reads recent quota events from ~/.codex/sessions. The latest event can belong to a previous account. |
| Antigravity Gemini | Install [agy](https://antigravity.google/docs/cli/commands/usage/) with usage support, then select 로그인 for each profile. | Runs agy login and agy usage --json in separate HOME directories. Requires Google sign-in per profile. The report does not verify account identity. |

Click **+ Gemini 계정 추가** to add a profile. Use **로그인** to sign in through Terminal, then refresh. Click the pencil to name or hide a profile. **숨김 복원** restores all hidden profiles. The arrows page through two Gemini profiles at a time. Labels belong to local profiles, so check them after switching Google accounts.

The app checks every five minutes. Claude and Codex readings only change when the clients write new data. Times are local. Missing or expired readings are not estimates. CLI output and quota formats can change.

## Privacy and removal

- No telemetry or hosted backend. Google sign-in and quota checks use the installed agy client. Claude's status line stores percentages and reset times. Codex session files are read locally.
- Treat `~/Library/Application Support/QuotaPeek` as sensitive. It contains profile data, settings backups and local usage records. Never upload it, your session logs or unredacted screenshots to issues.
- Hiding a profile stops future scheduled checks and keeps local authentication. It does not sign out. For removal, disable login at startup, quit the app, remove only the QuotaPeek statusLine entry from ~/.claude/settings.json if enabled, then remove the app. Review local data and revoke account access as needed before deleting the data folder.

## 한국어 사용법

Apple Silicon Mac에서 위 명령으로 앱을 만든 뒤 응용 프로그램 폴더로 옮겨 실행하세요. 메뉴 막대의 계기판을 누르면 5시간·주간 **잔여량**과 초기화 시각이 보입니다.

1. Claude Code는 연결을 누르고 백업 후 연결을 선택하세요. 터미널에서 Claude Code를 다시 시작하고 대화하면 기록이 생깁니다. 기존 상태줄은 덮어쓰지 않습니다.
2. Codex는 최근 로컬 기록을 읽습니다. 마지막 사용 계정과 기록 시각을 확인하세요.
3. Antigravity는 agy 설치 후 로그인하세요. **+ Gemini 계정 추가**를 누르면 새 칸이 생깁니다. 해당 칸의 로그인 버튼으로 Google 계정을 연결하고 새로고침하세요.
4. 연필로 이름을 바꾸거나 목록에서 숨길 수 있습니다. 숨겨도 로그인 정보는 유지됩니다. **숨김 복원**은 모든 숨긴 계정을 다시 표시합니다.

오류를 제보할 때는 macOS 버전, 앱 버전, 재현 순서를 적어 주세요. 인증 정보와 대화 기록은 공유하지 마세요.

Independent community project. Not affiliated with Anthropic, OpenAI or Google. [MIT License](LICENSE).
