# PC-Check

A Windows PC health check tool written in PowerShell. No installation needed.
It reads the state of your PC, writes a plain report, and lets you pick settings to fix, with backup and undo.

윈도우 PC 상태를 점검하는 PowerShell 도구입니다. 설치 없이 실행합니다.
PC 상태를 읽어 쉬운 말로 보고서를 만들고, 원하는 설정만 골라 고칠 수 있습니다(백업·되돌리기 지원).

## Features

- **Read-only diagnosis.** Checking never changes any setting.
- Checks hardware and settings: CPU, RAM (speed, dual channel), GPU and PCIe link, disks (health, PCIe link, TRIM), display (resolution, refresh rate, color depth), power plan, game mode, network adapter and more.
- HTML report in the browser plus a TXT result file.
  - **Show only problems** button, and a **Copy summary** button for pasting a short summary to an AI or a community.
- Measures ping, jitter and packet loss from the PC to the router (the router address is not saved).
- Lists Korean banking/government security programs that are running, and warns about MagicLine4NX versions 1.0.0.1–1.0.0.26, which have a known exploited vulnerability (reads the file version only).
- **Compares with the last run** and shows what changed (better / worse).
- **Fix window**: choose items yourself, or use "auto optimize" for safe items only.
  - Original values are backed up before any change, and every change can be undone.
  - A Windows restore point is attempted before system changes.
  - Display changes are tested first and revert after 15 seconds unless you press "Keep".
- **Privacy**: result files never contain Wi-Fi names, serial numbers, user name or computer name.
- No kernel drivers, no external programs, never touches the BIOS.
- Guesses are marked as "(estimated)" / "(추정)".

## How to run

1. Download the files and keep them in one folder.
2. Double-click `PC-Check-Start.bat`.
3. Click **Yes** on the User Account Control prompt for full checks (or **No** for limited checks).
4. The report opens in your browser. The fix window opens afterwards; click **Close** to change nothing.

Requirements: Windows 10/11, Windows PowerShell 5.1 (built into Windows).

**Languages: English and Korean.** The language follows Windows at first. To change it, press **Language / 언어** at the bottom of the fix window (saved for the next run). You can also start it with `-Lang en` or `-Lang ko`.

화면과 보고서는 한국어·영어를 지원합니다. 고치기 창의 [Language / 언어] 버튼으로 바꿀 수 있습니다.

## Files

| File | Role |
|---|---|
| `PC-Check-Start.bat` | Launcher |
| `pc-check.ps1` | Main script |
| `README.txt` | Quick guide (Korean, with a short English part) |
