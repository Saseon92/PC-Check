# PC-Check (PC 진단)

**윈도우 PC가 제 성능을 내고 있는지 무료로 점검해 주는 도구입니다.** 설치 없이 실행하고, 결과를 쉬운 말로 알려 줍니다.

### ⬇ [내려받기 (PC-Check.zip)](https://github.com/Saseon92/PC-Check/releases/latest/download/PC-Check.zip)

[English below](#english)

![보고서 예시 (예시 데이터)](docs/report-ko.jpg)

*(위 사진은 예시 데이터로 만든 보고서입니다.)*

## 이런 걸 찾아 줍니다

- 165Hz 모니터를 **60Hz로 쓰고 있는** 경우
- 램이 **제 속도(XMP)로 안 돌거나**, 한쪽에만 꽂혀 **싱글 채널**인 경우
- 그래픽카드·SSD가 **느린 슬롯(PCIe 배속)** 에 꽂힌 경우
- SSD 수명·온도, 디스크 오류
- 전원 옵션, 게임 모드, 마우스 가속, 무거운 상주 프로그램
- 랜카드 절전, 와이파이 대역, **공유기까지 핑(끊김·흔들림)**
- 최근 30일 **블루스크린·갑자기 꺼짐·그래픽 드라이버 멈춤** 기록
- 은행·관공서 보안 프로그램 목록, **해킹에 악용된 MagicLine4NX 옛 버전** 경고
- **지난번 점검과 비교**해서 무엇이 좋아지고 나빠졌는지

## 사용 방법

1. 위의 **PC-Check.zip** 을 받아 **압축을 풉니다** (오른쪽 클릭 → 모두 압축 풀기).
2. `PC-Check-Start.bat` 을 더블클릭합니다.
3. 파란 "Windows의 PC 보호" 창이 뜨면 **[추가 정보] → [실행]** 을 누릅니다. (서명 비용이 드는 인증서가 없는 무료 프로그램이라 뜨는 창입니다.)
4. "사용자 계정 컨트롤" 창에서 **[예]** 를 누르면 더 많은 항목을 볼 수 있습니다. [아니요]여도 점검은 됩니다.
5. 보고서가 브라우저로 열립니다. 이어서 뜨는 "고치기" 창에서 **[닫기]** 를 누르면 아무것도 바뀌지 않습니다.

궁금한 점은 보고서 위의 **[요약 복사]** 를 눌러 AI(ChatGPT, Claude 등)나 커뮤니티에 붙여넣으면 됩니다.

## 안전한가요?

- **점검은 읽기만 합니다.** 점검하는 동안 PC 설정을 하나도 바꾸지 않습니다.
- 설정은 "고치기" 창에서 **직접 고른 항목만** 바뀝니다. 바꾸기 전 원래 값을 저장해 **되돌릴 수 있고**, 복원 지점도 만들어 봅니다.
- 화면(해상도·주사율)은 바꾼 뒤 15초 안에 [유지]를 누르지 않으면 **원래대로 돌아갑니다.**
- **BIOS는 절대 건드리지 않고**, 드라이버도 설치하지 않습니다(공식 페이지만 열어 줌). 다른 프로그램을 설치하지 않습니다.
- 결과 파일에 **와이파이 이름, 시리얼 번호, 사용자 이름, 컴퓨터 이름을 넣지 않습니다.** 인터넷으로 아무것도 보내지 않습니다.
- 확실하지 않은 판단은 **"(추정)"** 이라고 표시합니다.
- 코드가 전부 공개되어 있습니다: [`pc-check.ps1`](pc-check.ps1) (PowerShell 스크립트 하나)
- 화면(창)을 그리려고 실행할 때 윈도우에 들어 있는 C# 컴파일러로 작은 코드를 만듭니다. 드물게 백신(V3·알약 등)이 이것을 의심해 막을 수 있습니다. 막히면 백신 기록에서 "PC-Check" 폴더를 확인하세요.

필요 환경: Windows 10/11 (기본으로 들어 있는 Windows PowerShell 5.1)

화면과 보고서는 한국어·영어를 지원합니다. 고치기 창의 [Language / 언어] 버튼으로 바꿀 수 있습니다.

---

<a id="english"></a>
## English

A free Windows PC health check tool written in PowerShell. No installation needed.
It reads the state of your PC, writes a plain report, and lets you pick settings to fix, with backup and undo.

### ⬇ [Download (PC-Check.zip)](https://github.com/Saseon92/PC-Check/releases/latest/download/PC-Check.zip)

![Report example (sample data)](docs/report-en.jpg)

### Features

- **Read-only diagnosis.** Checking never changes any setting.
- Checks hardware and settings: CPU, RAM (speed, dual channel), GPU and PCIe link, disks (health, PCIe link, TRIM), display (resolution, refresh rate, color depth), power plan, game mode, network adapter and more.
- Measures ping, jitter and packet loss from the PC to the router (the router address is not saved).
- Lists Korean banking/government security programs that are running, and warns about MagicLine4NX versions 1.0.0.1–1.0.0.26, which have a known exploited vulnerability (reads the file version only).
- HTML report in the browser plus a TXT result file.
  - **Show only problems** button, and a **Copy summary** button for pasting a short summary to an AI or a community.
- **Compares with the last run** and shows what changed (better / worse).
- **Fix window**: choose items yourself, or use "auto optimize" for safe items only.
  - Original values are backed up before any change, and every change can be undone.
  - A Windows restore point is attempted before system changes.
  - Display changes are tested first and revert after 15 seconds unless you press "Keep".
- **Privacy**: result files never contain Wi-Fi names, serial numbers, user name or computer name. Nothing is sent over the internet.
- No kernel drivers, no external programs, never touches the BIOS.
- Guesses are marked as "(estimated)" / "(추정)".

### How to run

1. Download **PC-Check.zip** and extract it.
2. Double-click `PC-Check-Start.bat`.
3. If a blue "Windows protected your PC" window appears, click **More info → Run anyway** (the tool is not code-signed).
4. Click **Yes** on the User Account Control prompt for full checks (or **No** for limited checks).
5. The report opens in your browser. The fix window opens afterwards; click **Close** to change nothing.

Requirements: Windows 10/11, Windows PowerShell 5.1 (built into Windows).

**Languages: English and Korean.** The language follows Windows at first. To change it, press **Language / 언어** at the bottom of the fix window (saved for the next run). You can also start it with `-Lang en` or `-Lang ko`.

### Files

| File | Role |
|---|---|
| `PC-Check-Start.bat` | Launcher |
| `pc-check.ps1` | Main script |
| `README.txt` | Quick guide (Korean, with a short English part) |

License: MIT
