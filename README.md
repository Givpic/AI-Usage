<img src="icon.png" width="88" alt="AI Usage gauge">

# AI Usage

[![Download for Mac](https://img.shields.io/badge/Download_for_Mac-Apple_Silicon-222222?style=for-the-badge&logo=apple)](https://github.com/Givpic/AI-Usage/releases/latest/download/AI-Usage.dmg)

**[최신 DMG 다운로드](https://github.com/Givpic/AI-Usage/releases/latest/download/AI-Usage.dmg)** · Apple Silicon (M 시리즈) · macOS 14 이상

기존 앱을 종료하고 DMG를 열어 **AI Usage**를 **Applications** 폴더로 드래그하세요. 실행 후 메뉴 막대의 계기판을 누르세요. 사용량 조회에 필요한 Apple 명령줄 도구가 없다면 터미널에서 `xcode-select --install`을 실행하세요. Apple 공증을 받지 않아 macOS에서 실행이 차단될 수 있습니다.

Open the DMG and drag AI Usage into Applications. Quit the previous copy before updating. Requires Apple Command Line Tools for Python 3. Ad hoc signed and not notarized.

Check Claude Code, Codex, Antigravity Gemini and Higgsfield profiles from one macOS menu bar icon. See the percentage **remaining** for each five-hour and weekly window, along with the reset time and the age of the reading. The current interface is in Korean.

[한국어 사용법](#한국어-사용법) · [Report a problem](https://github.com/Givpic/AI-Usage/issues)

## Releases

GitHub Actions runs tests, builds and verifies the DMG, and publishes a new build on pushes to main except documentation-only changes. The download link always points to the latest release. Installed copies require manual replacement. Run `zsh dmg.sh` to package locally.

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
| Claude Code | Sign in to Claude Code CLI. The primary profile runs the built-in /usage command in safe mode from an existing trusted folder. | Requires a compatible English CLI screen and an already trusted local project. No trust prompts are accepted. Optional status line fallback. A local settings backup is kept. |
| Codex | Use Codex with local session logging enabled. | Reads recent quota events from ~/.codex/sessions. The latest event can belong to a previous account. |
| Gemini App (experimental) | Select Gemini App on the appropriate row, click 연결, sign into one Google account in its dedicated WebKit window and press 사용량 확인. | Each row has a separate persistent site data store. Check the default Google account yourself. Google may restrict embedded sign-in or change the [usage page](https://gemini.google.com/usage). |
| Antigravity Gemini | Install [agy](https://antigravity.google/docs/cli/commands/usage/) with usage support, then select 로그인 for each profile. | Runs agy login and agy usage --json in separate HOME directories. Requires Google sign-in per profile. The report does not verify account identity. |
| Higgsfield (experimental) | Install the [official CLI](https://github.com/higgsfield-ai/cli), then choose 로그인 and refresh. If several workspaces exist, select one when prompted. | Reads workspace credits, not the developer API balance. A sole workspace is used without changing CLI settings. |
| Other AI | Choose 기타 AI and enter the service name and a note. | Manual only. No automatic connection. |

Click **+ 계정 추가**, choose the provider, and add a label. For Gemini and Higgsfield use **로그인**, then refresh. For extra Claude Code and Codex profiles use **실행** to start a terminal session with an isolated configuration directory. Sign in and use that session to produce readings. Check the signed-in account before use. CLI versions may share system credentials. These profiles do not automatically import other existing sessions. Click the pencil to name or hide a profile. **숨김 복원** restores all hidden profiles. Scroll the account list with a mouse wheel or trackpad. The header and controls stay in place. Labels belong to local profiles, so check them after switching Google accounts.

The app checks every five minutes. The primary Claude reading uses a short-lived terminal process every five minutes. It requires no conversation. 이전 기록 indicates an older reading after a failed lookup. Extra Claude profiles and Codex still depend on client activity. Times are local. Missing or expired readings are not estimates. CLI output and quota formats can change.

## Privacy and removal

- No telemetry or hosted backend. External clients handle their own authentication, usage queries and session data. No generation requests are made by the quota monitor. Claude's status line stores percentages and reset times. Codex session files are read locally.
- Treat `~/Library/Application Support/QuotaPeek` as sensitive. It contains profile data, settings backups and local usage records. Never upload it, your session logs or unredacted screenshots to issues.
- Hiding a profile stops future scheduled checks and keeps local authentication. It does not sign out. For removal, disable login at startup, quit the app, remove only the QuotaPeek statusLine entry from ~/.claude/settings.json if enabled, then remove the app. Review local data and revoke account access as needed before deleting the data folder.

## 한국어 사용법

Apple Silicon Mac에서 위 명령으로 앱을 만든 뒤 응용 프로그램 폴더로 옮겨 실행하세요. 메뉴 막대의 계기판을 누르면 5시간·주간 **잔여량**과 초기화 시각이 보입니다.

1. 기본 Claude 계정은 로그인된 Claude Code의 /usage 화면을 5분마다 조회합니다. 이미 신뢰한 로컬 작업 폴더와 영어 화면이 필요합니다. 실패하면 이전 기록을 표시합니다. 상태줄 연결은 선택 사항입니다. 기존 상태줄은 덮어쓰지 않습니다.
2. Codex는 최근 로컬 기록을 읽습니다. 마지막 사용 계정과 기록 시각을 확인하세요.
3. 각 Gemini 항목의 Antigravity / Gemini App 선택은 개별 저장됩니다. Gemini App은 연결을 누르고 해당 Google 계정 하나로 로그인한 후 사용량 확인을 누르세요. 앱과 Antigravity는 별도 인증이며 계정 일치 여부는 직접 확인해 주세요.

   Antigravity는 agy 설치 후 로그인하세요. **+ 계정 추가**에서 원하는 서비스를 선택하고 별명을 입력하세요.
4. 추가 Claude Code·Codex 계정은 실행 버튼으로 별도 환경을 열고 로그인한 뒤 사용하세요. Higgsfield는 공식 CLI를 설치하고 로그인 후 새로고침하세요. 워크스페이스가 하나면 자동으로 표시됩니다. 기타 AI는 잔여량·갱신일을 직접 메모합니다.
5. 연필로 이름을 바꾸거나 목록에서 숨길 수 있습니다. 숨겨도 로그인 정보는 유지됩니다. **숨김 복원**은 모든 숨긴 계정을 다시 표시합니다.

오류를 제보할 때는 macOS 버전, 앱 버전, 재현 순서를 적어 주세요. 인증 정보와 대화 기록은 공유하지 마세요.

Independent community project. Not affiliated with Anthropic, OpenAI or Google. [MIT License](LICENSE).

## Optional CLI installation and authentication

When an extra profile needs a missing command, **CLI 설치** downloads its pinned Apple Silicon release over HTTPS, verifies its SHA-256 digest and installs it in the app's private tools directory. No global package installation or shell configuration change is required. Sign-in remains a separate step. See installer.py for versions and official download URLs. CLI software is distributed under each vendor's own terms.

For Antigravity profiles, the app restricts the child process with macOS sandbox-exec to prevent launching /usr/bin/security from a separate HOME. This relies on agy's file storage fallback. Existing Keychain-only profiles may require a new login. If sandbox-exec is unavailable, do not run an unrestricted fallback. The local last-check.json records time and success/auth state only. Protect the entire QuotaPeek directory, including profile files containing local credentials.

추가 계정에 도구가 없으면 **CLI 설치**를 누르세요. 검증된 도구는 앱 전용 폴더에만 설치됩니다. 설치 후 로그인은 별도입니다. Gemini는 각 계정의 로컬 인증 파일을 사용하며 Mac의 키체인 설정은 변경하지 않습니다.

Gemini App reads the default account in each isolated WebKit store using the usage page query described in [CodexBar’s integration notes](https://github.com/steipete/CodexBar/blob/main/docs/gemini.md). The web query is unofficial. Switching tabs or hiding a profile does not log out. To sign out, open the profile’s Google page and sign out there.
