<#
  PC 진단 (PC Check)  v0.4

  - 화면·보고서는 한국어 또는 영어로 나옵니다. 처음에는 윈도우 언어를 따르고, 고치기 창의 [Language / 언어] 버튼으로 바꿀 수 있습니다.
    (직접 정하기: -Lang ko 또는 -Lang en)

  - 점검(진단)은 PC 설정을 하나도 바꾸지 않습니다. 정보를 읽기만 합니다.
  - 점검이 끝나면 '고치기' 창이 열립니다. 거기서 직접 고르거나 [자동 최적화]를 누른 항목만 바뀝니다.
    [자동 최적화]는 윈도우 기본값으로 되돌리는 안전한 항목만 바꿉니다.
  - 바꾸기 전 원래 값을 %LOCALAPPDATA%\PC-Check\fix-backup-*.json 에 먼저 저장하므로
    다음 실행 때 [지난번 변경 되돌리기]로 되돌릴 수 있습니다.
  - BIOS와 드라이버는 절대 직접 바꾸지 않습니다. 공식 페이지를 열어 주기만 합니다.
  - 실행 방법: 같은 폴더의 'PC-Check-Start.bat' 을 더블클릭하세요.
  - 결과: 화면에 표시되고, 같은 폴더에 HTML 보고서와 TXT 결과 파일로 저장됩니다.
  - 다음 실행 때 '지난번과 비교'를 보여 주려고 결과 요약 파일 1개를
    %LOCALAPPDATA%\PC-Check\last-result.json 에 저장합니다. (지워도 문제없습니다.)
  - TXT/HTML/JSON 파일에는 와이파이 이름, 시리얼 번호, 사용자 이름, 컴퓨터 이름을 넣지 않습니다.
#>
param([switch]$NoElevate, [string]$Lang = '', [switch]$SetLanguage)

$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'
$ScriptVersion         = '0.4.3'
$RunTime               = Get-Date -Format 'yyyy-MM-dd HH:mm'

# ============================================================
# 언어 (Language)
#   - 화면·보고서 글자는 한국어(ko) 또는 영어(en)로 나옵니다.
#   - 정하는 순서: -Lang ko|en  →  %LOCALAPPDATA%\PC-Check\settings.json 의 Language(auto/ko/en)  →  윈도우 표시 언어
#   - 고치기 창의 [Language / 언어] 버튼으로 바꿀 수 있습니다(다음 점검부터 적용).
#   - 내부 판정 값(상태·분류·항목 이름)은 한국어 그대로 두고, 보여 줄 때만 Tk 로 바꿉니다(지난번 비교·테스트용).
# ============================================================
function Get-SettingsPath {
  if (-not $env:LOCALAPPDATA) { return $null }
  return (Join-Path (Join-Path $env:LOCALAPPDATA 'PC-Check') 'settings.json')
}

function Get-LangSetting {
  $p = Get-SettingsPath
  if (-not $p -or -not (Test-Path -LiteralPath $p)) { return 'auto' }
  try {
    $v = [string](([System.IO.File]::ReadAllText($p) | ConvertFrom-Json).Language)
    if ($v -eq 'ko' -or $v -eq 'en') { return $v }
  } catch { }
  return 'auto'
}

function Save-LangSetting([string]$Value) {
  $p = Get-SettingsPath
  if (-not $p) { return $false }
  try {
    $dir = Split-Path -Parent $p
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null }
    $obj = [ordered]@{ Language = $Value }
    [System.IO.File]::WriteAllText($p, ($obj | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($true)))
    return $true
  } catch { return $false }
}

function Resolve-Lang([string]$Arg) {
  if ($Arg -eq 'ko' -or $Arg -eq 'en') { return $Arg }
  if ($env:PCDIAG_TESTMODE -eq '1') {
    if ($env:PCDIAG_LANG -eq 'en') { return 'en' }
    return 'ko'
  }
  $s = Get-LangSetting
  if ($s -ne 'auto') { return $s }
  try { if ([System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'ko') { return 'ko' } } catch { return 'ko' }
  return 'en'
}

$UiLang = Resolve-Lang $Lang
$LangChanged = $false

# 글자 고르기: (Txt '한국어' 'English')
function Txt([string]$Ko, [string]$En) {
  if ($script:UiLang -eq 'en') { return $En }
  return $Ko
}

# 내부 값(상태·분류·항목 이름 등)을 화면용 글자로 바꿉니다. 영어일 때만 바뀝니다.
$EnKeys = @{
  '정상' = 'OK'; '확인 필요' = 'Check'; '문제' = 'Problem'; '정보' = 'Info'; '확인 불가' = 'N/A'
  '좋아짐' = 'Better'; '나빠짐' = 'Worse'; '바뀜' = 'Changed'
  '기본 정보' = 'Basic info'; '모니터' = 'Monitor'; '메모리(램)' = 'Memory (RAM)'; '그래픽카드' = 'Graphics card'
  '저장장치(SSD/HDD)' = 'Storage (SSD/HDD)'; '전원·게임 설정' = 'Power & gaming'; '백그라운드 프로그램' = 'Background programs'
  '네트워크' = 'Network'; '보안·BIOS' = 'Security & BIOS'; '안정성 기록' = 'Stability records'; '장치 상태' = 'Device status'
  '램' = 'RAM'; '메인보드' = 'Motherboard'; '운영체제' = 'Operating system'; '기기 형태' = 'Device type'
  '최고 성능' = 'Best performance'; '효율 우선' = 'Best power efficiency'; '균형' = 'Balanced'
  '관리되는 PC' = 'Managed PC'; '실행 계정' = 'Running account'; 'BIOS 버전' = 'BIOS version'
  '메인보드 PCIe 지원(추정)' = 'Motherboard PCIe support (estimated)'; '배터리 상태' = 'Battery health'
  '모니터 케이블 연결 위치' = 'Monitor cable position'; '가상 메모리(페이지 파일)' = 'Virtual memory (page file)'
  '램 정보' = 'RAM info'; '구성' = 'Configuration'; '용량' = 'Capacity'; '채널(싱글/듀얼)' = 'Channel (single/dual)'
  '램 혼용' = 'Mixed RAM'; '램 속도(XMP/EXPO)' = 'RAM speed (XMP/EXPO)'; '램 속도' = 'RAM speed'
  '그래픽 드라이버' = 'Graphics driver'; '스팀 게임 위치' = 'Steam game location'; '드라이브 최적화 예약' = 'Scheduled drive optimization'
  '전원 관리 옵션' = 'Power plan'; '게임 모드' = 'Game Mode'; 'Xbox 백그라운드 녹화' = 'Xbox background recording'
  '하드웨어 가속 GPU 예약(HAGS)' = 'Hardware-accelerated GPU scheduling (HAGS)'; '창 모드 게임 최적화' = 'Optimizations for windowed games'
  '가변 주사율(VRR) 최적화' = 'Variable refresh rate (VRR) optimization'; '마우스 가속(포인터 정확도 향상)' = 'Mouse acceleration (Enhance pointer precision)'
  '알려진 상주 프로그램' = 'Known background programs'; '지금 CPU 사용량' = 'CPU usage now'; '지금 램 사용량' = 'RAM usage now'
  '시작 프로그램' = 'Startup programs'; '네트워크 어댑터' = 'Network adapter'; '부팅 방식' = 'Boot mode'
  '보안 부팅(Secure Boot)' = 'Secure Boot'; '메모리 무결성(HVCI)' = 'Memory integrity (HVCI)'; '백신 프로그램' = 'Antivirus'
  '블루스크린(최근 30일)' = 'Blue screens (last 30 days)'; '갑자기 꺼짐(최근 30일)' = 'Unexpected shutdowns (last 30 days)'
  '하드웨어 오류 기록(WHEA)' = 'Hardware error records (WHEA)'; '그래픽 드라이버 멈춤(최근 30일)' = 'Graphics driver hangs (last 30 days)'
  '부팅 시간' = 'Boot time'; '부팅을 늦춘 프로그램' = 'Programs that slowed boot'; '장치 관리자' = 'Device Manager'
  '재시작 대기 중인 업데이트' = 'Updates waiting for restart'; '마지막 재시작' = 'Last restart'
  '공유기까지 핑' = 'Ping to router'; '은행·공공기관 보안 프로그램' = 'Korean banking/government security programs'
  'MagicLine4NX 버전' = 'MagicLine4NX version'
}
$EnKeyRules = @(
  @('^모니터 (\d+): (.+)$', 'Monitor $1: $2'),
  @('^(.+)에 연결된 화면$', 'Display on $1'),
  @('^SSD PCIe 연결: (.+)$', 'SSD PCIe link: $1'),
  @('^PCIe 연결: (.+)$', 'PCIe link: $1'),
  @('^여유 공간 (.+)$', 'Free space $1'),
  @('^드라이버: (.+)$', 'Driver: $1'),
  @('^유선 연결 속도: (.+)$', 'Wired link speed: $1'),
  @('^와이파이: (.+)$', 'Wi-Fi: $1'),
  @('^유선 랜: (.+)$', 'Ethernet: $1')
)

function Tk([string]$s) {
  if ($script:UiLang -ne 'en' -or -not $s) { return $s }
  if ($EnKeys.ContainsKey($s)) { return $EnKeys[$s] }
  if ($s.EndsWith(' 전체')) { return ((Tk $s.Substring(0, $s.Length - 3)) + ' (all)') }
  foreach ($r in $EnKeyRules) {
    if ($s -match $r[0]) { return (($s -replace $r[0], $r[1]) -replace '모니터 (\d+)', 'Monitor $1') }
  }
  return $s
}

$S_OK   = '정상'
$S_WARN = '확인 필요'
$S_BAD  = '문제'
$S_INFO = '정보'
$S_NA   = '확인 불가'

$CategoryOrder = @('기본 정보', '모니터', '메모리(램)', '그래픽카드', '저장장치(SSD/HDD)', '전원·게임 설정', '백그라운드 프로그램', '네트워크', '보안·BIOS', '안정성 기록', '장치 상태')

$Results = New-Object System.Collections.Generic.List[object]
$RawLog  = New-Object System.Collections.Generic.List[string]
$Sys = [ordered]@{
  'CPU'        = '-'
  '그래픽카드' = '-'
  '램'         = '-'
  '메인보드'   = '-'
  'BIOS'       = '-'
  '운영체제'   = '-'
  '기기 형태'  = '-'
}

$IsAdmin        = $false
$IsLaptop       = $false
$OnAC           = $true
$CpuName        = ''
$IsDualCcdX3D   = $false
$BoardMaker     = ''
$BoardProduct   = ''
$Platform       = @{ Chipset = ''; Vendor = ''; BoardCpuGen = $null; CpuLimit = $null; CpuGen = $null; ChipGen = $null }
$NvSmi          = $null
$GpuNames       = @()
$GpuLaneSharers = @{}
$DiskMap        = @{}
$SystemDiskMedia = ''   # 윈도우가 설치된 디스크 종류: 'SSD' / 'HDD' / '' (모름)
$PciPathMap     = $null
$AllPnp         = @()
$PciDevices     = @()
$Baseline       = $null
$Changes        = New-Object System.Collections.Generic.List[object]
$FixItems       = New-Object System.Collections.Generic.List[object]
$OpenLinks      = New-Object System.Collections.Generic.List[object]
$FixNeedAdmin   = 0
$HkcuOk         = $true
$IsManagedPc    = $false
$WinBuild       = 0
$MaxMonitorHz   = 0
$BiosInfo       = $null
$FixUiMode      = 'console'
$FixSummaryText = ''
$Relaunched     = $false

$PowerGuidBalanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
$DxPrefPath        = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$DxPrefName        = 'DirectXUserGlobalSettings'
$PagingPath        = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'

# BIOS 주의사항 (보고서·고치기 창에 그대로 표시). 함수라서 부를 때의 언어를 따름
function Get-BiosCaution { @(
  (Txt 'BIOS는 PC에서 가장 민감한 부분입니다. 이 프로그램은 BIOS를 절대 직접 바꾸지 않고, 확인과 안내만 합니다.' 'BIOS is the most sensitive part of a PC. This program never changes the BIOS itself; it only checks and gives guidance.'),
  (Txt 'BIOS 업데이트 중에 전원이 꺼지거나 다른 모델용 파일을 쓰면 PC가 아예 켜지지 않을 수 있습니다(수리 필요).' 'If the power goes off during a BIOS update, or you use a file made for another model, the PC may not start at all (repair needed).'),
  (Txt '지금 문제없이 잘 쓰고 있다면 꼭 업데이트할 필요는 없습니다. 새 CPU 지원이나 보안·안정성 수정이 필요할 때만 하세요.' 'If everything works fine now, you do not have to update. Update only when you need new CPU support or security/stability fixes.'),
  (Txt '업데이트할 때는 메인보드·노트북의 정확한 모델명(Rev. 포함)을 확인하고, 제조사 공식 사이트에서만 받고, 설명서 순서대로 진행하고, 끝날 때까지 절대 끄지 마세요. 노트북은 충전기를 꽂은 상태에서 하세요.' 'When updating, check the exact model name of the motherboard or laptop (including Rev.), download only from the maker''s official site, follow the manual step by step, and never turn the PC off until it finishes. Keep a laptop plugged in.'),
  (Txt 'BIOS 설정(XMP·D.O.C.P., 보안 부팅, Resizable BAR 등)을 바꿀 때도 모르는 항목은 건드리지 마세요. 이상해지면 BIOS의 "Load Optimized Defaults(기본값 불러오기)"로 되돌릴 수 있고, BIOS를 업데이트하면 설정이 초기화되어 XMP 등을 다시 켜야 할 수 있습니다.' 'When changing BIOS settings (XMP/D.O.C.P., Secure Boot, Resizable BAR, etc.), do not touch items you do not understand. If something goes wrong, "Load Optimized Defaults" in the BIOS restores the defaults. A BIOS update also resets settings, so you may need to turn XMP etc. on again.')
) }
$BiosCaution = Get-BiosCaution
$BiosTail = (Txt ' (BIOS를 만지기 전에 보고서 아래쪽의 "BIOS 주의사항"을 먼저 읽어 주세요.)' ' (Before touching the BIOS, please read "BIOS cautions" at the bottom of the report first.)')

# 끄면 안 되는 시작 프로그램 (보안·드라이버·은행 보안·동기화) - 고치기 목록에 올리지 않음
$StartupProtect = '(?i)SecurityHealth|Defender|Realtek|RtkAud|RTHDVCPL|Waves|MaxxAudio|Nahimic|Dolby|igfx|Intel|NVIDIA|NvBackend|AMD|Radeon|Synaptics|ETDCtrl|Elan|Touchpad|ctfmon|Bluetooth|AhnLab|V3|ALYac|ESTsoft|Avast|AVG|Kaspersky|Norton|McAfee|Bitdefender|ESET|Malwarebytes|nProtect|TouchEn|AnySign|Veraport|INISAFE|Delfino|IPinside|KeySharp|MagicLine|CrossEX|ASTx|Wizvera|OneDrive'

# ============================================================
# 공통 함수
# ============================================================
function Add-Result {
  param(
    [string]$Category,
    [string]$Item,
    [string]$Status,
    [string]$Found,
    [string]$Advice = ''
  )
  $Results.Add([pscustomobject]@{
    Category = $Category
    Item     = $Item
    Status   = $Status
    Found    = $Found
    Advice   = $Advice
  })
}

function Add-Raw {
  param([string]$Title, $Data)
  $RawLog.Add("### $Title")
  if ($null -eq $Data -or ($Data -is [string] -and -not $Data.Trim())) {
    $RawLog.Add((Txt '(없음)' '(none)'))
  } elseif ($Data -is [string]) {
    $RawLog.Add($Data.Trim())
  } else {
    $RawLog.Add((($Data | Format-List | Out-String -Width 250).Trim()))
  }
  $RawLog.Add('')
}

function Test-IsAdmin {
  try {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  } catch {
    return $false
  }
}

function HtmlEnc([string]$s) {
  return [System.Net.WebUtility]::HtmlEncode($s)
}

# ------------------------------------------------------------
# 고칠 수 있는 항목 등록 (점검 중에는 목록에 올리기만 하고 아무것도 바꾸지 않음)
#   -Safe      : 자동 최적화에 포함 (윈도우 기본값으로 되돌리거나 명백히 잘못된 설정만)
#   -Reboot    : PC를 다시 시작해야 적용됨
#   -NeedAdmin : 관리자 권한이 있어야 바꿀 수 있음
#   -UsesHkcu  : 로그인한 사용자 설정을 바꿈
#   -System    : 시스템 설정을 바꿈 (적용 전에 복원 지점을 만들어 봄)
# ------------------------------------------------------------
function Add-Fix {
  param(
    [string]$Id, [string]$Category, [string]$Title, [string]$From, [string]$To,
    [string]$Kind, [hashtable]$Params, [string]$Note = '',
    [switch]$Safe, [switch]$Reboot, [switch]$NeedAdmin, [switch]$UsesHkcu, [switch]$System
  )
  if ($NeedAdmin -and -not $IsAdmin) { $script:FixNeedAdmin++; return }
  if ($UsesHkcu -and -not $HkcuOk) { return }
  foreach ($f in $FixItems) { if ($f.Id -eq $Id) { return } }
  if ($null -eq $Params) { $Params = @{} }
  $FixItems.Add([pscustomobject]@{
    Id       = $Id
    Category = $Category
    Title    = $Title
    From     = $From
    To       = $To
    Kind     = $Kind
    Params   = $Params
    Note     = $Note
    Safe     = [bool]$Safe
    Reboot   = [bool]$Reboot
    System   = [bool]$System
  })
}

# 공식 페이지·윈도우 설정 화면 열기 버튼 (드라이버·BIOS는 직접 설치하지 않음)
function Add-Link([string]$Id, [string]$Title, [string]$Target, [string]$Note = '', [string]$Caution = '') {
  foreach ($l in $OpenLinks) { if ($l.Id -eq $Id) { return } }
  $OpenLinks.Add([pscustomobject]@{ Id = $Id; Title = $Title; Target = $Target; Note = $Note; Caution = $Caution })
}

# 레지스트리 값 1개의 현재 상태 (값이 없으면 Exists = $false)
function Get-RegState([string]$Path, [string]$Name) {
  $st = [ordered]@{ Path = $Path; Name = $Name; Exists = $false; Type = ''; Value = $null }
  try {
    $k = Get-Item -LiteralPath $Path -ErrorAction Stop
    if (@($k.GetValueNames()) -contains $Name) {
      $kind = [string]$k.GetValueKind($Name)
      $v = $k.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
      $st.Exists = $true
      $st.Type = $kind
      if ($kind -eq 'Binary') { $st.Value = [Convert]::ToBase64String([byte[]]$v) }
      elseif ($kind -eq 'MultiString') { $st.Value = @([string[]]$v) }
      elseif ($kind -eq 'DWord') { $st.Value = [int]$v }
      elseif ($kind -eq 'QWord') { $st.Value = [long]$v }
      else { $st.Value = [string]$v }
    }
  } catch { }
  return $st
}

# 윈도우 그래픽 설정(창 모드 게임 최적화·가변 주사율): "키=값;키=값;" 형식의 문자열
function ConvertFrom-DxString([string]$s) {
  $m = [ordered]@{}
  foreach ($part in ([string]$s -split ';')) {
    $kv = $part.Split('=', 2)
    if ($kv.Count -eq 2 -and $kv[0].Trim()) { $m[$kv[0].Trim()] = $kv[1].Trim() }
  }
  return $m
}

function ConvertTo-DxString($m) {
  return ((@($m.Keys) | ForEach-Object { "{0}={1};" -f $_, $m[$_] }) -join '')
}

function Get-DxUserSettings {
  $st = Get-RegState $DxPrefPath $DxPrefName
  return @{ Exists = [bool]$st.Exists; Raw = [string]$st.Value; Map = (ConvertFrom-DxString ([string]$st.Value)) }
}

# 관리자 권한을 다른 계정으로 받았는지 (그러면 HKCU가 로그인한 사람 것이 아님)
function Test-HkcuIsDesktopUser {
  try {
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $other = $null
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" -ErrorAction Stop)) {
      try {
        $o = Invoke-CimMethod -InputObject $p -MethodName GetOwnerSid -ErrorAction Stop
        if ([string]$o.Sid -eq $me) { return $true }
        if ($o.Sid) { $other = [string]$o.Sid }
      } catch { }
    }
    if ($other) { return $false }
  } catch { }
  return $true
}

# --- BIOS·드라이버 공식 페이지 ---
function Get-MakerShort([string]$m) {
  if ($m -match 'ASUS') { return 'ASUS' }
  if ($m -match 'Micro-Star|MSI') { return 'MSI' }
  if ($m -match 'Gigabyte') { return 'GIGABYTE' }
  if ($m -match 'ASRock') { return 'ASRock' }
  if ($m -match 'Biostar') { return 'BIOSTAR' }
  if ($m -match 'Samsung') { return (Txt '삼성' 'Samsung') }
  if ($m -match '^LG') { return 'LG' }
  if ($m -match 'Lenovo') { return 'Lenovo' }
  if ($m -match '\bHP\b|Hewlett') { return 'HP' }
  if ($m -match 'Dell') { return 'Dell' }
  if ($m -match 'Acer') { return 'Acer' }
  if ($m -match 'Microsoft') { return 'Microsoft' }
  if ($m -match 'Razer') { return 'Razer' }
  return (($m -replace '(?i)\s*(Co\.,?\s*Ltd\.?|Inc\.?|Corporation|Corp\.?|Technology|COMPUTER)\s*', ' ') -replace '\s+', ' ').Trim()
}

function Get-SupportDomain([string]$m) {
  if ($m -match 'ASUS') { return 'asus.com' }
  if ($m -match 'Micro-Star|MSI') { return 'msi.com' }
  if ($m -match 'Gigabyte') { return 'gigabyte.com' }
  if ($m -match 'ASRock') { return 'asrock.com' }
  if ($m -match 'Biostar') { return 'biostar.com.tw' }
  if ($m -match 'Samsung') { return 'samsung.com' }
  if ($m -match '^LG') { return 'lge.co.kr' }
  if ($m -match 'Lenovo') { return 'lenovo.com' }
  if ($m -match '\bHP\b|Hewlett') { return 'hp.com' }
  if ($m -match 'Dell') { return 'dell.com' }
  if ($m -match 'Acer') { return 'acer.com' }
  if ($m -match 'Microsoft') { return 'microsoft.com' }
  if ($m -match 'Razer') { return 'razer.com' }
  return ''
}

# BIOS를 찾을 때 쓸 모델명: 노트북·완제품 PC는 제품 모델, 조립 PC는 메인보드 모델
function Get-SupportTarget($Cs, $Csp) {
  $generic = '^(System manufacturer|System Product Name|To Be Filled By O\.E\.M\.|Default string|Not Applicable|None|O\.E\.M\.|Type1ProductConfigId|All Series)?$'
  $sysMk    = ([string]$Cs.Manufacturer).Trim()
  $sysModel = ([string]$Cs.Model).Trim()
  if ($sysMk -match 'Lenovo' -and $Csp -and ([string]$Csp.Version).Trim()) { $sysModel = ([string]$Csp.Version).Trim() }
  $oem = 'Dell|\bHP\b|Hewlett|Lenovo|Samsung|^LG|Acer|Microsoft|Fujitsu|Razer|Toshiba|Dynabook|Huawei|Xiaomi|Medion|Hansung|Intel'
  if ($sysModel -notmatch $generic -and $sysMk -notmatch $generic -and ($IsLaptop -or $sysMk -match $oem)) {
    return @{ Maker = $sysMk; Model = $sysModel; Kind = 'system' }
  }
  if ($BoardProduct -and $BoardProduct -notmatch $generic) {
    return @{ Maker = $BoardMaker; Model = $BoardProduct; Kind = 'board' }
  }
  return $null
}

function Get-GpuVendor([string]$Name) {
  if ($Name -match 'NVIDIA|GeForce|Quadro') { return 'NVIDIA' }
  if ($Name -match 'AMD|Radeon') { return 'AMD' }
  if ($Name -match 'Intel') { return 'Intel' }
  return ''
}

# 윈도우 드라이버 버전(32.0.16.2101) → NVIDIA 표기(621.01)
function Convert-NvidiaDriverVersion([string]$v) {
  $p = $v.Split('.')
  if ($p.Count -lt 4) { return '' }
  $digits = ($p[2] + $p[3].PadLeft(4, '0'))
  if ($digits -notmatch '^\d{5,}$') { return '' }
  $last5 = $digits.Substring($digits.Length - 5)
  return ($last5.Substring(0, 3) + '.' + $last5.Substring(3))
}

# AMD Software(아드레날린) 버전 (예: 24.12.1)
function Get-AmdSoftwareVersion([string]$GpuName) {
  $base = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
  foreach ($k in @(Get-ChildItem -LiteralPath $base -ErrorAction SilentlyContinue)) {
    if ($k.PSChildName -notmatch '^\d{4}$') { continue }
    try {
      $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop
      if ([string]$p.DriverDesc -eq $GpuName -and $p.RadeonSoftwareVersion) { return [string]$p.RadeonSoftwareVersion }
    } catch { }
  }
  return ''
}

function Get-DriverLink([string]$Vendor) {
  switch ($Vendor) {
    'NVIDIA' { return @{ Title = (Txt '그래픽 드라이버 확인 (NVIDIA)' 'Check graphics driver (NVIDIA)'); Url = 'https://www.nvidia.com/ko-kr/geforce/drivers/'; Note = (Txt 'NVIDIA 공식 드라이버 페이지를 엽니다. NVIDIA 앱이 설치되어 있으면 앱에서 업데이트해도 됩니다.' 'Opens the official NVIDIA driver page. If the NVIDIA app is installed, you can also update from the app.') } }
    'AMD'    { return @{ Title = (Txt '그래픽 드라이버 확인 (AMD)' 'Check graphics driver (AMD)'); Url = 'https://www.amd.com/ko/support/download/drivers.html'; Note = (Txt 'AMD 공식 드라이버 페이지를 엽니다. AMD Software(아드레날린)가 설치되어 있으면 앱에서 업데이트해도 됩니다.' 'Opens the official AMD driver page. If AMD Software (Adrenalin) is installed, you can also update from the app.') } }
    'Intel'  { return @{ Title = (Txt '그래픽 드라이버 확인 (인텔)' 'Check graphics driver (Intel)'); Url = 'https://www.intel.co.kr/content/www/kr/ko/support/detect.html'; Note = (Txt '인텔 드라이버 및 지원 도우미 페이지를 엽니다.' 'Opens the Intel Driver & Support Assistant page.') } }
  }
  return $null
}

function Get-DriverHowText([string]$Vendor) {
  $t = ''
  switch ($Vendor) {
    'NVIDIA' { $t = (Txt 'NVIDIA 앱(또는 GeForce Experience)에서 업데이트하거나, 고치기 창의 [그래픽 드라이버 확인] 버튼으로 NVIDIA 공식 페이지를 여세요.' 'Update in the NVIDIA app (or GeForce Experience), or open the official NVIDIA page with the [Check graphics driver] button in the fix window.') }
    'AMD'    { $t = (Txt 'AMD Software(아드레날린)에서 업데이트하거나, 고치기 창의 [그래픽 드라이버 확인] 버튼으로 AMD 공식 페이지를 여세요.' 'Update in AMD Software (Adrenalin), or open the official AMD page with the [Check graphics driver] button in the fix window.') }
    'Intel'  { $t = (Txt '인텔 드라이버 및 지원 도우미로 업데이트하거나, 고치기 창의 [그래픽 드라이버 확인] 버튼으로 인텔 공식 페이지를 여세요.' 'Update with Intel Driver & Support Assistant, or open the official Intel page with the [Check graphics driver] button in the fix window.') }
    default  { $t = (Txt '그래픽카드 제조사 공식 홈페이지에서 최신 드라이버를 확인하세요.' 'Check for the latest driver on the graphics card maker''s official website.') }
  }
  if ($IsLaptop) { $t += (Txt ' 노트북은 제조사(삼성·LG·레노버 등)가 주는 드라이버를 쓰는 게 더 안전한 경우가 있습니다.' ' On laptops, the driver provided by the laptop maker (Samsung, LG, Lenovo, etc.) is sometimes the safer choice.') }
  $t += (Txt ' 이 프로그램은 드라이버를 직접 설치하지 않습니다.' ' This program does not install drivers itself.')
  return $t
}

# 작업 관리자에서 [사용 안 함]을 누를 때 기록되는 값과 같은 형식 (첫 바이트 03 + 시각)
function Get-StartupOffValue {
  $b = New-Object byte[] 12
  $b[0] = 3
  $ft = [BitConverter]::GetBytes([DateTime]::Now.ToFileTime())
  [Array]::Copy($ft, 0, $b, 4, 8)
  return [Convert]::ToBase64String($b)
}

function Get-MemTypeName([int]$t) {
  switch ($t) {
    20 { return 'DDR' }
    21 { return 'DDR2' }
    24 { return 'DDR3' }
    26 { return 'DDR4' }
    27 { return 'LPDDR' }
    28 { return 'LPDDR2' }
    29 { return 'LPDDR3' }
    30 { return 'LPDDR4' }
    34 { return 'DDR5' }
    35 { return 'LPDDR5' }
    default { return '' }
  }
}

# 램 슬롯 이름(DeviceLocator, BankLabel)에서 채널을 추정합니다.
# 제조사마다 표기가 달라서 '추정'일 뿐입니다. 판별할 수 없으면 $null.
function Get-MemChannelKey([string]$Locator, [string]$Bank) {
  $s = ("{0} {1}" -f $Locator, $Bank)
  $ctrl = ''
  if ($s -match '(?i)Controller\s*(\d)') { $ctrl = 'C' + $Matches[1] + '-' }
  if ($s -match '(?i)CHANNEL\s*-?\s*([A-H])(?![A-Z])') { return $ctrl + $Matches[1].ToUpper() }
  if ($s -match '(?i)DIMM[_\s-]?([A-H])\d') { return $ctrl + $Matches[1].ToUpper() }
  if ($s -match '(?i)(?:^|[\s_-])([A-H])\d(?:$|[\s_-])') { return $ctrl + $Matches[1].ToUpper() }
  return $null
}

# 'DIMM_A1' 같은 슬롯 이름에서 'A1' 만 꺼냅니다. 모르면 ''.
function Get-SlotShortName([string]$Locator) {
  if ($Locator -match '(?i)DIMM[_\s-]?([A-H])(\d)') { return ($Matches[1].ToUpper() + $Matches[2]) }
  if ($Locator -match '(?i)(?:^|[\s_-])([A-H])(\d)(?:$|[\s_-])') { return ($Matches[1].ToUpper() + $Matches[2]) }
  return ''
}

function Convert-TwoDigitSpeed([int]$n) {
  switch ($n) {
    21 { return 2133 }
    26 { return 2666 }
    29 { return 2933 }
    default { return $n * 100 }
  }
}

# 램 제품번호(PartNumber)에서 포장에 적힌 정격 속도를 추정합니다.
# Kind = 'OC'    : XMP/EXPO 지원 제품(정격 속도 Speed)
# Kind = 'JEDEC' : 제조사 기본형(XMP 없음)
function Get-RamRatedSpeed([string]$PartNumber) {
  $p = ($PartNumber -replace '\s', '').ToUpper()
  if (-not $p) { return $null }
  if ($p -match '^F[345]-(\d{4})')                     { return @{ Kind = 'OC'; Speed = [int]$Matches[1]; Brand = 'G.SKILL' } }
  if ($p -match '^CM[A-Z0-9]*?[MX]\d[A-Z](\d{4})[CZ]') { return @{ Kind = 'OC'; Speed = [int]$Matches[1]; Brand = 'CORSAIR' } }
  if ($p -match '^(?:KF|HX)(\d{4})C')                  { return @{ Kind = 'OC'; Speed = [int]$Matches[1]; Brand = 'Kingston FURY' } }
  if ($p -match '^(?:KF|HX)[345](\d{2})C')             { return @{ Kind = 'OC'; Speed = (Convert-TwoDigitSpeed ([int]$Matches[1])); Brand = 'Kingston FURY' } }
  if ($p -match '^(?:BL|CP)(?:\d+K)?\d+G(\d{2})C')     { return @{ Kind = 'OC'; Speed = (Convert-TwoDigitSpeed ([int]$Matches[1])); Brand = 'Crucial' } }
  if ($p -match '^AX[45]U(\d{4})')                     { return @{ Kind = 'OC'; Speed = [int]$Matches[1]; Brand = 'ADATA XPG' } }
  if ($p -match '^PV[A-Z]*[45]\d+G(\d{3})C')           { return @{ Kind = 'OC'; Speed = ([int]$Matches[1] * 10); Brand = 'Patriot' } }
  if ($p -match 'UD[45]-(\d{4})')                      { return @{ Kind = 'OC'; Speed = [int]$Matches[1]; Brand = 'TEAMGROUP' } }
  if ($p -match '(\d{4})HC\d')                         { return @{ Kind = 'OC'; Speed = [int]$Matches[1]; Brand = 'TEAMGROUP' } }
  if ($p -match '^(M3\d\d|M4\d\d|HMA|HMC|HMT|MTA|MTC|KVR|KCP|CT\d+G\d)') { return @{ Kind = 'JEDEC'; Speed = $null; Brand = '' } }
  return $null
}

# 메인보드 회사·CPU 종류에 맞는 램 고속 설정(XMP 등) 이름과 켜는 방법
function Get-MemProfileInfo([string]$Type) {
  $amd = ($CpuName -match 'AMD|Ryzen')
  $mk  = [string]$BoardMaker
  $tail = (Txt ' 켠 뒤 부팅이 안 되면 보통 몇 번 재시작하면서 원래 설정으로 돌아오고, 그래도 안 되면 CMOS 초기화로 되돌릴 수 있습니다.' ' If the PC does not boot after turning it on, it usually returns to the original settings after a few restarts; if not, a CMOS reset restores them.') + $BiosTail
  if (-not $amd) {
    return @{ Name = 'XMP'; How = ((Txt 'PC를 켤 때 Del(또는 F2) 키를 눌러 BIOS에 들어가 XMP 프로필을 켜고 저장하세요.' 'When the PC starts, press Del (or F2) to enter the BIOS, turn on the XMP profile and save.') + $tail) }
  }
  if ($Type -eq 'DDR5') {
    return @{ Name = 'EXPO'; How = ((Txt 'PC를 켤 때 Del(또는 F2) 키를 눌러 BIOS에 들어가 EXPO(또는 XMP) 프로필을 켜고 저장하세요.' 'When the PC starts, press Del (or F2) to enter the BIOS, turn on the EXPO (or XMP) profile and save.') + $tail) }
  }
  if ($mk -match 'ASUS') {
    return @{ Name = 'D.O.C.P.'; How = ((Txt 'PC를 켤 때 Del 키를 눌러 BIOS에 들어가, 첫 화면(EZ Mode)의 D.O.C.P. 항목을 켜거나 F7(Advanced Mode) → Ai Tweaker → Ai Overclock Tuner를 D.O.C.P.로 바꾼 뒤 F10으로 저장하세요. (ASUS의 AMD용 보드는 XMP를 D.O.C.P.라고 부릅니다.)' 'When the PC starts, press Del to enter the BIOS, then turn on D.O.C.P. on the first screen (EZ Mode), or press F7 (Advanced Mode) → Ai Tweaker → set Ai Overclock Tuner to D.O.C.P., and save with F10. (ASUS boards for AMD call XMP "D.O.C.P.")') + $tail) }
  }
  if ($mk -match 'Micro-Star|MSI') {
    return @{ Name = 'A-XMP'; How = ((Txt 'PC를 켤 때 Del 키를 눌러 BIOS에 들어가, 화면 위쪽의 A-XMP를 켜고 F10으로 저장하세요.' 'When the PC starts, press Del to enter the BIOS, turn on A-XMP at the top of the screen and save with F10.') + $tail) }
  }
  if ($mk -match 'Gigabyte') {
    return @{ Name = 'XMP'; How = ((Txt 'PC를 켤 때 Del 키를 눌러 BIOS에 들어가, Tweaker(또는 M.I.T.) 메뉴의 Extreme Memory Profile(X.M.P.)을 Profile1로 바꾸고 F10으로 저장하세요.' 'When the PC starts, press Del to enter the BIOS, set Extreme Memory Profile (X.M.P.) in the Tweaker (or M.I.T.) menu to Profile1 and save with F10.') + $tail) }
  }
  return @{ Name = 'XMP(D.O.C.P.)'; How = ((Txt 'PC를 켤 때 Del(또는 F2) 키를 눌러 BIOS에 들어가 XMP 프로필(메인보드에 따라 D.O.C.P. 또는 A-XMP라고 표시)을 켜고 저장하세요.' 'When the PC starts, press Del (or F2) to enter the BIOS, turn on the XMP profile (shown as D.O.C.P. or A-XMP depending on the motherboard) and save.') + $tail) }
}

# ------------------------------------------------------------
# 메인보드 칩셋·CPU별 PCIe 세대 한계 (추정)
#   Cpu  : 그래픽카드 슬롯·CPU 쪽 M.2 슬롯이 지원하는 최대 세대
#   Chip : 칩셋 쪽 슬롯(보통 아래쪽 슬롯, 두 번째 M.2)이 지원하는 최대 세대
#   $null 은 '보드마다 달라서 판단하지 않음' (AM5·인텔 600번대 이후는 그래픽카드 슬롯과 M.2 세대가 달라 대부분 $null)
# ------------------------------------------------------------
function Get-ChipsetLimits([string]$Chip) {
  switch -Regex ($Chip) {
    '^(A320|B350|X370|B450|X470)$' { return @{ Vendor = 'AMD'; Cpu = 3; Chip = 2 } }
    '^A520$'                       { return @{ Vendor = 'AMD'; Cpu = 3; Chip = 3 } }
    '^B550$'                       { return @{ Vendor = 'AMD'; Cpu = 4; Chip = 3 } }
    '^X570$'                       { return @{ Vendor = 'AMD'; Cpu = 4; Chip = 4 } }
    '^A620$'                       { return @{ Vendor = 'AMD'; Cpu = 4; Chip = 3 } }
    '^B840$'                       { return @{ Vendor = 'AMD'; Cpu = $null; Chip = 3 } }
    '^(B650E|X670E|X870|X870E)$'   { return @{ Vendor = 'AMD'; Cpu = 5; Chip = $null } }
    '^(B650|X670|B850)$'           { return @{ Vendor = 'AMD'; Cpu = $null; Chip = $null } }
    '^(H110|H310)$'                { return @{ Vendor = 'Intel'; Cpu = 3; Chip = 2 } }
    '^(B150|H170|Q170|Z170|B250|H270|Q270|Z270|B360|B365|H370|Q370|Z370|Z390|H410|H510)$' { return @{ Vendor = 'Intel'; Cpu = 3; Chip = 3 } }
    '^(B460|H470|Q470|Z490)$'      { return @{ Vendor = 'Intel'; Cpu = $null; Chip = 3 } }
    '^(B560|H570|Q570|Z590)$'      { return @{ Vendor = 'Intel'; Cpu = 4; Chip = 3 } }
    '^H610$'                       { return @{ Vendor = 'Intel'; Cpu = 4; Chip = 3 } }
    '^B660$'                       { return @{ Vendor = 'Intel'; Cpu = 4; Chip = $null } }
    '^(H670|Q670|Z690|B760|H770|Z790|B860|H810|Z890)$' { return @{ Vendor = 'Intel'; Cpu = $null; Chip = $null } }
  }
  return $null
}

# CPU 자체가 PCIe 3.0까지만 지원하는 경우 3을 돌려줍니다. 모르면 $null.
function Get-CpuPcieLimit([string]$Cpu) {
  if ($Cpu -match 'Ryzen') {
    if ($Cpu -match 'Ryzen\s+\d\s+(?:PRO\s+)?[12]\d{3}') { return 3 }
    if ($Cpu -match 'Ryzen\s+\d\s+(?:PRO\s+)?[2345]\d{2}0G') { return 3 }
    if ($Cpu -match 'Ryzen\s+\d\s+(?:PRO\s+)?(?:4\d00|5500|5700)(?![0-9A-Z])') { return 3 }
    if ($Cpu -match 'Ryzen\s+\d\s+(?:PRO\s+)?8\d00G') { return 4 }
    return $null
  }
  if ($Cpu -match 'Intel' -and $Cpu -match 'i[3579]-(\d{4,5})') {
    $n = $Matches[1]
    # 5자리(10400) 또는 1로 시작하는 4자리(노트북 1165G7 = 11세대)는 앞 두 자리가 세대
    if ($n.Length -eq 5 -or $n.StartsWith('1')) { $gen = [int]$n.Substring(0, 2) } else { $gen = [int]$n.Substring(0, 1) }
    if ($gen -le 10) { return 3 }
  }
  return $null
}

function Get-PlatformInfo([string]$Product, [string]$Cpu) {
  $r = @{ Chipset = ''; Vendor = ''; BoardCpuGen = $null; CpuLimit = $null; CpuGen = $null; ChipGen = $null }
  $p = ([string]$Product).ToUpper()
  $chip = ''
  if ($p -match '(?<![A-Z0-9])A([BX]\d{3})(?![0-9])') { $chip = $Matches[1] }
  elseif ($p -match '(?<![A-Z0-9])([ABHQXZ]\d{3})(E?)(?![0-9])') {
    $chip = $Matches[1]
    if ($Matches[2] -eq 'E' -and $chip -match '^(B650|X670|X870)$') { $chip += 'E' }
  }
  $cpuVendor = ''
  if ($Cpu -match 'AMD|Ryzen|Athlon') { $cpuVendor = 'AMD' } elseif ($Cpu -match 'Intel') { $cpuVendor = 'Intel' }
  $r.CpuLimit = Get-CpuPcieLimit $Cpu
  if ($chip) {
    $lim = Get-ChipsetLimits $chip
    if ($lim -and (-not $cpuVendor -or $lim.Vendor -eq $cpuVendor)) {
      $r.Chipset     = $chip
      $r.Vendor      = $lim.Vendor
      $r.BoardCpuGen = $lim.Cpu
      $r.ChipGen     = $lim.Chip
    }
  }
  $g = @(@($r.BoardCpuGen, $r.CpuLimit) | Where-Object { $null -ne $_ })
  if ($g.Count) { $r.CpuGen = [int](($g | Measure-Object -Minimum).Minimum) }
  return $r
}

# PCIe 세대·레인 수로 이론상 최대 속도(GB/s)
function Get-PcieBandwidth($Gen, $Width) {
  $per = 0
  switch ([int]$Gen) { 1 { $per = 0.25 } 2 { $per = 0.5 } 3 { $per = 0.985 } 4 { $per = 1.969 } 5 { $per = 3.938 } 6 { $per = 7.563 } }
  return [math]::Round($per * [int]$Width, 1)
}

function Get-PnpPropValue($Props, [string]$Friendly, [string]$Guid, [int]$PropId) {
  $alt = ('{0} {1}' -f $Guid, $PropId)
  foreach ($p in $Props) {
    $k = [string]$p.KeyName
    if ($k -eq $Friendly -or $k -eq $alt) { return $p.Data }
  }
  return $null
}

function Get-PciLinkInfo($Props) {
  $g = '{3ab22e31-8264-4b4e-9af5-a8d2d8e33e62}'
  return @{
    CurSpeed = Get-PnpPropValue $Props 'DEVPKEY_PciDevice_CurrentLinkSpeed' $g 9
    CurWidth = Get-PnpPropValue $Props 'DEVPKEY_PciDevice_CurrentLinkWidth' $g 10
    MaxSpeed = Get-PnpPropValue $Props 'DEVPKEY_PciDevice_MaxLinkSpeed'     $g 11
    MaxWidth = Get-PnpPropValue $Props 'DEVPKEY_PciDevice_MaxLinkWidth'     $g 12
  }
}

function Get-PciRawText($Props) {
  $lines = @()
  foreach ($p in $Props) {
    $k = [string]$p.KeyName
    if ($k -match 'PciDevice|3ab22e31') { $lines += ("{0} = {1}" -f $k, (@($p.Data) -join ',')) }
  }
  return ($lines -join "`n")
}

# 모든 PCI 장치의 위치 경로(PCIROOT(0)#PCI(0301)#PCI(0000) 같은 값)를 한 번에 읽어 둡니다.
function Get-PciPathMap {
  if ($null -ne $script:PciPathMap) { return $script:PciPathMap }
  $map = @{}
  $ids = @($PciDevices | ForEach-Object { [string]$_.InstanceId } | Where-Object { $_ })
  if ($ids.Count) {
    try {
      foreach ($p in @(Get-PnpDeviceProperty -InstanceId $ids -KeyName 'DEVPKEY_Device_LocationPaths' -ErrorAction SilentlyContinue)) {
        $v = @($p.Data) | Where-Object { [string]$_ -like 'PCIROOT*' } | Select-Object -First 1
        if ($v) { $map[[string]$p.InstanceId] = [string]$v }
      }
    } catch { }
  }
  $script:PciPathMap = $map
  return $map
}

# 'PCIROOT(0)#PCI(0301)#PCI(0000)' → 루트 포트(장치 03, 기능 01). 브리지 뒤의 장치만 해당.
function Get-RootPortInfo([string]$Path) {
  if ($Path -match '^PCIROOT\((\d+)\)#PCI\(([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})\)#PCI\(') {
    return @{ Root = $Matches[1]; Dev = $Matches[2].ToUpper(); Fn = $Matches[3].ToUpper() }
  }
  return $null
}

# 그래픽카드와 같은 CPU 레인 묶음(같은 루트 장치 번호, 다른 기능 번호)에 붙은 장치를 찾습니다.
# 레인을 x8/x8로 나눠 쓰는 경우입니다(추정). 경로를 모르면 $null.
function Find-LaneSharers($GpuDev) {
  $map = Get-PciPathMap
  $gid = [string]$GpuDev.InstanceId
  if (-not $map.ContainsKey($gid)) { return $null }
  $gp = Get-RootPortInfo $map[$gid]
  if (-not $gp) { return $null }
  $list = @()
  foreach ($d in $PciDevices) {
    $id = [string]$d.InstanceId
    if ($id -eq $gid -or -not $map.ContainsKey($id)) { continue }
    if ((@($d.CompatibleID) -join ' ') -match 'CC_0604') { continue }
    $rp = Get-RootPortInfo $map[$id]
    if ($rp -and $rp.Root -eq $gp.Root -and $rp.Dev -eq $gp.Dev -and $rp.Fn -ne $gp.Fn) { $list += $d }
  }
  return ,$list
}

# NVMe 컨트롤러 아래에 붙은 디스크 이름(예: SAMSUNG MZVL21T0HCLR)
function Get-NvmeDiskName($Ctrl, $Props) {
  $name = [string]$Ctrl.FriendlyName
  if ($null -eq $Props) {
    try { $Props = @(Get-PnpDeviceProperty -InstanceId $Ctrl.InstanceId -KeyName 'DEVPKEY_Device_Children' -ErrorAction Stop) } catch { $Props = @() }
  }
  $children = Get-PnpPropValue $Props 'DEVPKEY_Device_Children' '{4340a6c5-93fa-4706-972c-7b648008a5a7}' 9
  foreach ($ch in @($children)) {
    if (-not $ch) { continue }
    $cd = @($AllPnp | Where-Object { $_.InstanceId -eq $ch }) | Select-Object -First 1
    if ($cd -and $cd.FriendlyName) { return [string]$cd.FriendlyName }
  }
  return $name
}

function Get-PciDeviceLabel($Dev) {
  if ((@($Dev.CompatibleID) -join ' ') -match 'CC_010802') { return ("NVMe SSD " + (Get-NvmeDiskName $Dev $null)) }
  if ($Dev.FriendlyName) { return [string]$Dev.FriendlyName }
  return [string]$Dev.InstanceId
}

function Convert-MediaType($v) {
  if ($v -is [string]) { return $v }
  switch ([int]$v) { 3 { return 'HDD' } 4 { return 'SSD' } 5 { return 'SCM' } default { return 'Unspecified' } }
}

function Convert-BusType($v) {
  if ($v -is [string]) { return $v }
  switch ([int]$v) {
    1 { return 'SCSI' } 3 { return 'ATA' } 7 { return 'USB' } 8 { return 'RAID' } 10 { return 'SAS' }
    11 { return 'SATA' } 12 { return 'SD' } 14 { return 'Virtual' } 16 { return 'Storage Spaces' }
    17 { return 'NVMe' } 18 { return 'SCM' } 19 { return 'UFS' }
    default { return 'Unknown' }
  }
}

function Convert-Health($v) {
  if ($v -is [string]) { return $v }
  switch ([int]$v) { 0 { return 'Healthy' } 1 { return 'Warning' } 2 { return 'Unhealthy' } default { return 'Unknown' } }
}

function Convert-HealthKo([string]$h) {
  switch ($h) { 'Healthy' { return (Txt '좋음' 'Good') } 'Warning' { return (Txt '주의' 'Caution') } 'Unhealthy' { return (Txt '나쁨' 'Bad') } default { return (Txt '알 수 없음' 'Unknown') } }
}

function Get-ConnName([int64]$v) {
  switch ($v) {
    0  { return 'VGA' }
    4  { return 'DVI' }
    5  { return 'HDMI' }
    6  { return (Txt 'LVDS(내장)' 'LVDS (built-in)') }
    10 { return 'DisplayPort' }
    11 { return (Txt 'DisplayPort(내장)' 'DisplayPort (built-in)') }
    15 { return (Txt 'Miracast(무선)' 'Miracast (wireless)') }
    16 { return (Txt '간접 연결' 'Indirect') }
    2147483648 { return (Txt '노트북 내장 화면' 'Laptop built-in screen') }
    default { return ((Txt '기타({0})' 'Other ({0})') -f $v) }
  }
}

function Test-IsDiscreteGpuName([string]$n) {
  return ($n -match '(?i)NVIDIA|Radeon\s*(?:\(TM\)\s*)?(?:RX|Pro|VII)\s*\d|Radeon\s+RX\s+Vega|Arc(?:\(TM\))?\s*[AB]\d{3}')
}

function Test-IsIntegratedGpuName([string]$n) {
  if (Test-IsDiscreteGpuName $n) { return $false }
  return ($n -match '(?i)Intel|Radeon\s*\(TM\)|Radeon\s+(?:Vega|Graphics)|Vega\s*\d+\s*Graphics')
}

# ============================================================
# 모니터 주사율 확인용 Windows API (점검은 읽기만 함. SetMode는 고치기에서만 사용)
# ============================================================
$DisplayCs = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class PcDiagDisplayInfo {
    public string DeviceName;
    public string AdapterName;
    public string MonitorName;
    public string MonitorId;
    public int Width;
    public int Height;
    public int CurrentHz;
    public int MaxHzAtCurrentRes;
    public int MaxHzAny;
    public string AllRatesAtCurrentRes;
    public int BitsPerColor;   // 지금 색 깊이(색마다 비트 수: 8, 10 ...). 0 = 모름
    public bool Primary;       // 주 모니터 (윈도우 설정의 '이 디스플레이를 주 모니터로 만들기')
}

public static class PcDiagDisplay {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion;
        public short dmDriverVersion;
        public short dmSize;
        public short dmDriverExtra;
        public int dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public int dmDisplayOrientation;
        public int dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel;
        public int dmPelsWidth;
        public int dmPelsHeight;
        public int dmDisplayFlags;
        public int dmDisplayFrequency;
        public int dmICMMethod;
        public int dmICMIntent;
        public int dmMediaType;
        public int dmDitherType;
        public int dmReserved1;
        public int dmReserved2;
        public int dmPanningWidth;
        public int dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum, ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplaySettings(string lpszDeviceName, int iModeNum, ref DEVMODE lpDevMode);

    static DEVMODE NewDevMode() {
        DEVMODE d = new DEVMODE();
        d.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        return d;
    }

    // ---- 지금 색 깊이 읽기 (QueryDisplayConfig + DisplayConfigGetDeviceInfo, 읽기만 함, 윈도우 10 1709 이상) ----
    [StructLayout(LayoutKind.Sequential)]
    public struct LUID { public uint LowPart; public int HighPart; }

    [StructLayout(LayoutKind.Sequential)]
    public struct DC_PATH_SOURCE { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }

    [StructLayout(LayoutKind.Sequential)]
    public struct DC_PATH_TARGET {
        public LUID adapterId; public uint id; public uint modeInfoIdx; public uint outputTechnology;
        public uint rotation; public uint scaling; public uint rrNum; public uint rrDen;
        public uint scanLineOrdering; public int targetAvailable; public uint statusFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct DC_PATH_INFO { public DC_PATH_SOURCE sourceInfo; public DC_PATH_TARGET targetInfo; public uint flags; }

    [StructLayout(LayoutKind.Sequential)]
    public struct DC_MODE_INFO {
        public uint infoType; public uint id; public LUID adapterId;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 48)] public byte[] data;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct DC_HEADER { public uint type; public uint size; public LUID adapterId; public uint id; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DC_SOURCE_NAME {
        public DC_HEADER header;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string viewGdiDeviceName;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct DC_ADVANCED_COLOR {
        public DC_HEADER header; public uint value; public uint colorEncoding; public uint bitsPerColorChannel;
    }

    [DllImport("user32.dll")]
    static extern int GetDisplayConfigBufferSizes(uint flags, out uint numPaths, out uint numModes);

    [DllImport("user32.dll")]
    static extern int QueryDisplayConfig(uint flags, ref uint numPaths, [Out] DC_PATH_INFO[] paths, ref uint numModes, [Out] DC_MODE_INFO[] modes, IntPtr topologyId);

    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo")]
    static extern int GetSourceName(ref DC_SOURCE_NAME packet);

    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo")]
    static extern int GetAdvancedColor(ref DC_ADVANCED_COLOR packet);

    // 키: \\.\DISPLAY1 같은 장치 이름, 값: 색마다 비트 수. 읽지 못하면 빈 목록.
    public static Dictionary<string, int> GetBitsPerColor() {
        Dictionary<string, int> map = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        try {
            uint np, nm;
            if (GetDisplayConfigBufferSizes(2, out np, out nm) != 0) return map;   // 2 = QDC_ONLY_ACTIVE_PATHS
            DC_PATH_INFO[] paths = new DC_PATH_INFO[np];
            DC_MODE_INFO[] modes = new DC_MODE_INFO[nm];
            if (QueryDisplayConfig(2, ref np, paths, ref nm, modes, IntPtr.Zero) != 0) return map;
            for (int i = 0; i < np; i++) {
                DC_SOURCE_NAME sn = new DC_SOURCE_NAME();
                sn.header.type = 1;   // GET_SOURCE_NAME
                sn.header.size = (uint)Marshal.SizeOf(typeof(DC_SOURCE_NAME));
                sn.header.adapterId = paths[i].sourceInfo.adapterId;
                sn.header.id = paths[i].sourceInfo.id;
                if (GetSourceName(ref sn) != 0) continue;

                DC_ADVANCED_COLOR ac = new DC_ADVANCED_COLOR();
                ac.header.type = 9;   // GET_ADVANCED_COLOR_INFO
                ac.header.size = (uint)Marshal.SizeOf(typeof(DC_ADVANCED_COLOR));
                ac.header.adapterId = paths[i].targetInfo.adapterId;
                ac.header.id = paths[i].targetInfo.id;
                if (GetAdvancedColor(ref ac) != 0) continue;
                int bits = (int)ac.bitsPerColorChannel;
                if (bits > 0 && bits <= 16 && !map.ContainsKey(sn.viewGdiDeviceName)) map[sn.viewGdiDeviceName] = bits;
            }
        } catch { }
        return map;
    }

    public static List<PcDiagDisplayInfo> GetDisplays() {
        List<PcDiagDisplayInfo> list = new List<PcDiagDisplayInfo>();
        Dictionary<string, int> bitsMap = GetBitsPerColor();
        for (uint i = 0; i < 32; i++) {
            DISPLAY_DEVICE ad = new DISPLAY_DEVICE();
            ad.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
            if (!EnumDisplayDevices(null, i, ref ad, 0)) break;
            if ((ad.StateFlags & 0x1) == 0) continue;

            DEVMODE cur = NewDevMode();
            if (!EnumDisplaySettings(ad.DeviceName, -1, ref cur)) continue;

            PcDiagDisplayInfo info = new PcDiagDisplayInfo();
            info.DeviceName = ad.DeviceName;
            info.AdapterName = ad.DeviceString;
            info.Width = cur.dmPelsWidth;
            info.Height = cur.dmPelsHeight;
            info.CurrentHz = cur.dmDisplayFrequency;
            info.Primary = ((ad.StateFlags & 0x4) != 0);
            int bpc;
            if (bitsMap.TryGetValue(ad.DeviceName, out bpc)) info.BitsPerColor = bpc;

            DISPLAY_DEVICE mon = new DISPLAY_DEVICE();
            mon.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
            if (EnumDisplayDevices(ad.DeviceName, 0, ref mon, 1)) {
                info.MonitorName = mon.DeviceString;
                info.MonitorId = mon.DeviceID;
            }

            SortedSet<int> rates = new SortedSet<int>();
            int maxAny = 0;
            int maxCur = 0;
            DEVMODE m = NewDevMode();
            for (int j = 0; j < 20000; j++) {
                if (!EnumDisplaySettings(ad.DeviceName, j, ref m)) break;
                if (m.dmDisplayFrequency > maxAny) maxAny = m.dmDisplayFrequency;
                bool sameRes = (m.dmPelsWidth == cur.dmPelsWidth && m.dmPelsHeight == cur.dmPelsHeight)
                            || (m.dmPelsWidth == cur.dmPelsHeight && m.dmPelsHeight == cur.dmPelsWidth);
                if (sameRes) {
                    rates.Add(m.dmDisplayFrequency);
                    if (m.dmDisplayFrequency > maxCur) maxCur = m.dmDisplayFrequency;
                }
            }
            info.MaxHzAny = maxAny;
            info.MaxHzAtCurrentRes = maxCur;
            info.AllRatesAtCurrentRes = string.Join(",", rates);
            list.Add(info);
        }
        return list;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int ChangeDisplaySettingsEx(string lpszDeviceName, ref DEVMODE lpDevMode, IntPtr hwnd, uint dwflags, IntPtr lParam);

    public static int[] GetCurrentMode(string dev) {
        DEVMODE d = NewDevMode();
        if (!EnumDisplaySettings(dev, -1, ref d)) return null;
        return new int[] { d.dmPelsWidth, d.dmPelsHeight, d.dmDisplayFrequency };
    }

    public static int GetMaxHzAt(string dev, int w, int h) {
        int max = 0;
        DEVMODE m = NewDevMode();
        for (int j = 0; j < 20000; j++) {
            if (!EnumDisplaySettings(dev, j, ref m)) break;
            bool same = (m.dmPelsWidth == w && m.dmPelsHeight == h) || (m.dmPelsWidth == h && m.dmPelsHeight == w);
            if (same && m.dmDisplayFrequency > max) max = m.dmDisplayFrequency;
        }
        return max;
    }

    // 고치기에서만 사용. how: 2 = 가능한지 시험만, 0 = 잠깐 바꿔 보기(저장 안 함, 재시작하면 원래대로), 1 = 저장
    // 반환: 0 = 성공, 1 = 재시작 필요, 그 밖 = 실패
    public static int SetMode(string dev, int w, int h, int hz, int how) {
        DEVMODE d = NewDevMode();
        if (!EnumDisplaySettings(dev, -1, ref d)) return -100;
        d.dmPelsWidth = w;
        d.dmPelsHeight = h;
        d.dmDisplayFrequency = hz;
        d.dmFields = 0x80000 | 0x100000 | 0x400000;
        uint flags = 0x0u;
        if (how == 1) flags = 0x1u;
        if (how == 2) flags = 0x2u;
        return ChangeDisplaySettingsEx(dev, ref d, IntPtr.Zero, flags, IntPtr.Zero);
    }
}
'@

function Get-MonitorWmiMaps {
  $names  = @{}
  $conns  = @{}
  $native = @{}
  try {
    foreach ($m in @(Get-CimInstance -Namespace 'root\wmi' -ClassName WmiMonitorID -ErrorAction Stop)) {
      $n = (@($m.UserFriendlyName) | Where-Object { $_ -ne 0 } | ForEach-Object { [char]$_ }) -join ''
      $names[[string]$m.InstanceName] = $n.Trim()
    }
  } catch { }
  try {
    foreach ($c in @(Get-CimInstance -Namespace 'root\wmi' -ClassName WmiMonitorConnectionParams -ErrorAction Stop)) {
      $conns[[string]$c.InstanceName] = [int64]$c.VideoOutputTechnology
    }
  } catch { }
  # 모니터가 알려 주는 '권장(기본) 해상도'
  try {
    foreach ($s in @(Get-CimInstance -Namespace 'root\wmi' -ClassName WmiMonitorListedSupportedSourceModes -ErrorAction Stop)) {
      $modes = @($s.MonitorSourceModes)
      $idx = [int]$s.PreferredMonitorSourceModeIndex
      if ($idx -ge 0 -and $idx -lt $modes.Count) {
        $pm = $modes[$idx]
        $w = [int]$pm.HorizontalActivePixels
        $h = [int]$pm.VerticalActivePixels
        if ($w -gt 0 -and $h -gt 0) { $native[[string]$s.InstanceName] = @($w, $h) }
      }
    }
  } catch { }
  return @{ Names = $names; Conns = $conns; Native = $native }
}

function Find-MonitorKey($Map, [string]$MonitorId) {
  if (-not $MonitorId) { return $null }
  $parts = $MonitorId.Split('#')
  if ($parts.Count -lt 3) { return $null }
  $prefix = ('DISPLAY\{0}\{1}' -f $parts[1], $parts[2])
  foreach ($k in $Map.Keys) {
    if (([string]$k).StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return $k }
  }
  return $null
}

# ============================================================
# 1. 기본 정보
# ============================================================
function Invoke-BasicCheck {
  $cat = '기본 정보'
  $os   = Get-CimInstance Win32_OperatingSystem
  $cs   = Get-CimInstance Win32_ComputerSystem
  $cpu  = @(Get-CimInstance Win32_Processor)[0]
  $bb   = Get-CimInstance Win32_BaseBoard
  $bios = Get-CimInstance Win32_BIOS
  $enc  = @(Get-CimInstance Win32_SystemEnclosure)[0]
  $bat  = @(Get-CimInstance Win32_Battery)
  $csp  = $null
  try { $csp = @(Get-CimInstance Win32_ComputerSystemProduct -ErrorAction Stop)[0] } catch { }

  $script:CpuName      = (([string]$cpu.Name) -replace '\s+', ' ').Trim()
  $script:IsDualCcdX3D = $script:CpuName -match '(7900X3D|7950X3D|9900X3D|9950X3D)'
  $script:BoardMaker   = ([string]$bb.Manufacturer).Trim()
  $script:BoardProduct = ([string]$bb.Product).Trim()
  try { $script:WinBuild = [int]$os.BuildNumber } catch { }
  $script:IsManagedPc  = [bool]$cs.PartOfDomain

  $portable     = @(8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
  $desktopTypes = @(3, 4, 5, 6, 7, 13, 15, 16, 35, 36)
  $chassis      = @($enc.ChassisTypes)
  $isPortable   = @($chassis | Where-Object { $portable -contains $_ }).Count -gt 0
  $isDesktopCh  = @($chassis | Where-Object { $desktopTypes -contains $_ }).Count -gt 0
  if ($isPortable -or $cs.PCSystemType -eq 2) { $script:IsLaptop = $true }
  elseif ($isDesktopCh) { $script:IsLaptop = $false }
  else { $script:IsLaptop = ($bat.Count -gt 0) }

  $script:OnAC = $true
  if ($script:IsLaptop) {
    try {
      Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
      $script:OnAC = ([string][System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus -ne 'Offline')
    } catch {
      if ($bat.Count -gt 0) { $script:OnAC = ($bat[0].BatteryStatus -ne 1) }
    }
  }

  $biosDate = ''
  try { $biosDate = ([datetime]$bios.ReleaseDate).ToString('yyyy-MM-dd') } catch { }

  $Sys['운영체제'] = ((Txt "{0} (빌드 {1})" "{0} (build {1})") -f $os.Caption, $os.BuildNumber)
  $Sys['CPU']      = ((Txt "{0} ({1}코어 {2}스레드)" "{0} ({1} cores, {2} threads)") -f $script:CpuName, $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
  $Sys['메인보드'] = (("{0} {1}" -f $bb.Manufacturer, $bb.Product).Trim())
  $Sys['BIOS']     = (("{0} {1}" -f $bios.SMBIOSBIOSVersion, $biosDate).Trim())

  if ($script:IsLaptop) {
    $form = (Txt '노트북' 'Laptop')
    if ($script:OnAC) { $form += (Txt ' (전원 어댑터 연결 중)' ' (on AC power)') } else { $form += (Txt ' (배터리 사용 중)' ' (on battery)') }
  } else {
    $form = (Txt '데스크톱' 'Desktop')
  }
  $Sys['기기 형태'] = $form

  Add-Result $cat '기기 형태' $S_INFO $form ''
  Add-Result $cat '운영체제' $S_INFO $Sys['운영체제'] ''

  if ($script:IsManagedPc) {
    Add-Result $cat '관리되는 PC' $S_INFO (Txt '회사·학교 도메인에 가입된 PC입니다.' 'This PC is joined to a company or school domain.') (Txt '회사·학교 관리자가 설정을 정해 두었을 수 있어서 고치기 기능은 쓰지 않습니다. 바꿔야 할 항목이 있으면 PC 관리자에게 문의하세요.' 'A company or school administrator may have set the settings, so the fix features are not used. Ask your PC administrator if something needs to be changed.')
  }
  $script:HkcuOk = Test-HkcuIsDesktopUser
  if (-not $script:HkcuOk) {
    Add-Result $cat '실행 계정' $S_INFO (Txt '로그인한 계정과 다른 관리자 계정으로 실행되었습니다.' 'It was run with an administrator account different from the signed-in account.') (Txt '게임 모드·시작 프로그램 같은 "사용자별" 설정은 그 관리자 계정 기준으로 읽었을 수 있어 정확하지 않을 수 있고, 고치기 창에서도 바꾸지 않습니다. 정확히 보려면 관리자 계정으로 로그인해서 실행하세요.' 'Per-user settings such as Game Mode and startup programs may have been read for that administrator account and may be inaccurate; they are also not changed in the fix window. For accurate results, sign in with the administrator account and run it.')
  }

  # --- BIOS: 버전 확인 + 제조사 공식 지원 페이지 찾기 (BIOS는 절대 직접 바꾸지 않음) ---
  $tgt = Get-SupportTarget $cs $csp
  $script:BiosInfo = @{ Version = [string]$bios.SMBIOSBIOSVersion; Date = $biosDate; Target = $tgt }
  if ($tgt) {
    $q = $tgt.Model + ' BIOS'
    $dom = Get-SupportDomain $tgt.Maker
    if ($dom) { $q += ' site:' + $dom }
    $url = 'https://www.google.com/search?q=' + [uri]::EscapeDataString($q)
    $bt = ((Txt "BIOS 확인 ({0} {1})" "Check BIOS ({0} {1})") -f (Get-MakerShort $tgt.Maker), $tgt.Model)
    Add-Link 'bios' $bt $url (Txt '제조사 공식 사이트에서 이 모델의 지원(BIOS) 페이지를 찾는 검색을 엽니다.' 'Opens a search for this model''s support (BIOS) page on the maker''s official site.') ($BiosCaution -join "`r`n`r`n")
  }
  if ($biosDate) {
    $adv = ''
    try {
      if (((Get-Date) - [datetime]$bios.ReleaseDate).TotalDays -gt 730) {
        if ($script:IsLaptop) {
          $adv = (Txt '이 BIOS는 나온 지 2년이 넘었습니다. 노트북은 제조사 업데이트 프로그램(Samsung Update, LG Update, Lenovo Vantage, MyASUS, HP Support Assistant 등)이나 제조사 홈페이지에서 새 버전이 있는지 확인할 수 있습니다.' 'This BIOS is more than 2 years old. For laptops, you can check for a new version with the maker''s update tool (Samsung Update, LG Update, Lenovo Vantage, MyASUS, HP Support Assistant, etc.) or on the maker''s website.')
        } else {
          $adv = (Txt '이 BIOS는 나온 지 2년이 넘었습니다. 오래된 메인보드는 이미 마지막 버전이라 더 새 BIOS가 없는 경우가 많으니, 메인보드 제조사 지원 페이지에서 더 새 버전이 있는지만 확인해 보세요.' 'This BIOS is more than 2 years old. Older motherboards often already have their last version, so just check the motherboard maker''s support page for a newer one.')
        }
        $adv += (Txt ' 새 버전이 있어도 지금 문제가 없다면 꼭 해야 하는 것은 아닙니다. 이 프로그램은 BIOS를 직접 바꾸지 않으며, 고치기 창의 [BIOS 확인] 버튼으로 제조사 페이지를 찾을 수 있습니다. 업데이트 전에 보고서 아래쪽의 "BIOS 주의사항"을 꼭 읽어 주세요.' ' Even if a new version exists, you do not have to update if everything works now. This program does not change the BIOS; you can find the maker''s page with the [Check BIOS] button in the fix window. Before updating, be sure to read "BIOS cautions" at the bottom of the report.')
      }
    } catch { }
    Add-Result $cat 'BIOS 버전' $S_INFO ("{0} ({1})" -f $bios.SMBIOSBIOSVersion, $biosDate) $adv
  }

  # --- 메인보드·CPU의 PCIe 세대 한계 (추정) ---
  $script:Platform = Get-PlatformInfo $script:BoardProduct $script:CpuName
  $pf = $script:Platform
  if ($null -ne $pf.CpuGen -or $null -ne $pf.ChipGen) {
    $parts = @()
    if ($pf.Chipset) { $parts += ((Txt "{0} 칩셋" "{0} chipset") -f $pf.Chipset) }
    if ($null -ne $pf.CpuGen) { $parts += ((Txt "그래픽카드 슬롯·CPU 쪽 M.2: PCIe {0}.0까지" "Graphics card slot / CPU-side M.2: up to PCIe {0}.0") -f $pf.CpuGen) }
    if ($null -ne $pf.ChipGen) { $parts += ((Txt "칩셋 쪽 슬롯(보통 아래쪽 슬롯·두 번째 M.2): PCIe {0}.0까지" "Chipset-side slots (usually lower slots / second M.2): up to PCIe {0}.0") -f $pf.ChipGen) }
    if ($null -ne $pf.CpuLimit -and ($null -eq $pf.BoardCpuGen -or $pf.CpuLimit -lt $pf.BoardCpuGen)) { $parts += ((Txt "이 CPU는 PCIe {0}.0까지 지원" "This CPU supports up to PCIe {0}.0") -f $pf.CpuLimit) }
    Add-Result $cat '메인보드 PCIe 지원(추정)' $S_INFO ($parts -join ', ') (Txt '그래픽카드나 SSD가 더 높은 PCIe 세대를 지원해도 여기까지만 동작합니다. 고장이 아니라 메인보드·CPU의 한계입니다.' 'Even if the graphics card or SSD supports a newer PCIe generation, it runs only up to this. It is not a fault but a limit of the motherboard/CPU.')
  }

  # --- 노트북 배터리 상태 ---
  if ($script:IsLaptop -and $bat.Count -gt 0) {
    try {
      $st = @(Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryStaticData -ErrorAction Stop)[0]
      $fc = @(Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryFullChargedCapacity -ErrorAction Stop)[0]
      $cy = $null
      try { $cy = @(Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryCycleCount -ErrorAction Stop)[0].CycleCount } catch { }
      $design = [double]$st.DesignedCapacity
      $full   = [double]$fc.FullChargedCapacity
      Add-Raw (Txt '배터리' 'Battery') ("Design={0} Full={1} Cycle={2}" -f $design, $full, $cy)
      if ($design -gt 0 -and $full -gt 0) {
        $pct = [math]::Round(100.0 * $full / $design)
        $found = ((Txt "새것 대비 {0}% (설계 {1}mWh, 지금 완충 시 {2}mWh)" "{0}% of new (design {1} mWh, full charge now {2} mWh)") -f $pct, $design, $full)
        if ($cy) { $found += ((Txt ", 충전 횟수 {0}회" ", {0} charge cycles") -f $cy) }
        $badv = (Txt '배터리는 쓰면서 조금씩 닳는 소모품입니다. 사용 시간이 너무 짧아 불편하면 제조사 서비스센터에서 배터리 교체를 문의하세요.' 'A battery is a consumable that wears down with use. If the battery life is too short, ask the maker''s service center about a replacement.')
        if ($pct -lt 40) { Add-Result $cat '배터리 상태' $S_BAD $found $badv }
        elseif ($pct -lt 60) { Add-Result $cat '배터리 상태' $S_WARN $found $badv }
        else { Add-Result $cat '배터리 상태' $S_OK $found '' }
      }
    } catch { Add-Raw (Txt '배터리 읽기 오류' 'Battery read error') $_.Exception.Message }
  }

  Add-Raw (Txt '기본 정보' 'Basic info') ("CPU={0} | Board={1} {2} | BIOS={3} {4} | Chassis={5} | PCSystemType={6} | Battery={7} | Chipset={8} CpuGen={9} ChipGen={10} CpuLimit={11}" -f `
      $script:CpuName, $bb.Manufacturer, $bb.Product, $bios.SMBIOSBIOSVersion, $biosDate, ($chassis -join ','), $cs.PCSystemType, $bat.Count, $pf.Chipset, $pf.CpuGen, $pf.ChipGen, $pf.CpuLimit)
}

# ============================================================
# 2. 모니터
# ============================================================
# 모니터 목록 읽기 (테스트에서 가짜로 바꿀 수 있게 따로 둠)
function Get-DisplayList {
  if (-not ('PcDiagDisplay' -as [type])) { Add-Type -TypeDefinition $DisplayCs -Language CSharp -ErrorAction Stop }
  return [PcDiagDisplay]::GetDisplays()
}

function Invoke-DisplayCheck {
  $cat = '모니터'
  $displays = $null
  try {
    $displays = Get-DisplayList
  } catch {
    Add-Raw (Txt '모니터 API 오류' 'Monitor API error') $_.Exception.Message
  }

  $vcNames = @()
  try { $vcNames = @(Get-CimInstance Win32_VideoController | ForEach-Object { [string]$_.Name }) } catch { }

  if (-not $displays -or $displays.Count -eq 0) {
    foreach ($vc in @(Get-CimInstance Win32_VideoController)) {
      if ($vc.CurrentRefreshRate) {
        Add-Result $cat ("{0}에 연결된 화면" -f $vc.Name) $S_INFO ((Txt "현재 {0}Hz (최대값은 확인하지 못했습니다)" "now {0}Hz (could not read the maximum)") -f $vc.CurrentRefreshRate) ''
      }
    }
    return
  }

  $wmi = Get-MonitorWmiMaps
  $rawLines = @()
  $idx = 0
  $onIgpu = @()
  foreach ($d in $displays) {
    $idx++
    $key = Find-MonitorKey $wmi.Names $d.MonitorId
    if (-not $key) { $key = Find-MonitorKey $wmi.Conns $d.MonitorId }
    $mName = $null
    if ($key -and $wmi.Names.ContainsKey($key) -and $wmi.Names[$key]) { $mName = $wmi.Names[$key] }
    if (-not $mName) { $mName = $d.MonitorName }
    if (-not $mName) { $mName = "모니터 $idx" }
    $conn = ''
    if ($key -and $wmi.Conns.ContainsKey($key)) { $conn = Get-ConnName $wmi.Conns[$key] }
    $nk = Find-MonitorKey $wmi.Native $d.MonitorId
    $nat = $null
    if ($nk) { $nat = $wmi.Native[$nk] }

    $label = ("모니터 {0}: {1}" -f $idx, $mName)
    $found = ((Txt "{0}x{1}, 현재 {2}Hz / 이 해상도 최대 {3}Hz" "{0}x{1}, now {2}Hz / max at this resolution {3}Hz") -f $d.Width, $d.Height, $d.CurrentHz, $d.MaxHzAtCurrentRes)
    $bpc = 0
    try { $bpc = [int]$d.BitsPerColor } catch { }
    if ($bpc -gt 0) { $found += ((Txt ", 색 깊이 {0}비트" ", color depth {0}-bit") -f $bpc) }
    if ($conn) { $found += (Txt ", 연결: $conn" ", connection: $conn") }
    $found += ((Txt ", 그래픽: {0}" ", graphics: {0}") -f $d.AdapterName)
    $isPrimary = $false
    try { $isPrimary = [bool]$d.Primary } catch { }
    if ($displays.Count -gt 1 -and $isPrimary) { $found += (Txt ', 주 모니터' ', main display') }

    $rawLines += ("{0} | {1} | {2}x{3} cur={4} maxAtRes={5} maxAny={6} rates=[{7}] conn={8} native={9} bpc={10} primary={11} id={12}" -f `
        $d.DeviceName, $mName, $d.Width, $d.Height, $d.CurrentHz, $d.MaxHzAtCurrentRes, $d.MaxHzAny, $d.AllRatesAtCurrentRes, $conn, ($nat -join 'x'), $bpc, $isPrimary, $d.MonitorId)

    if (Test-IsIntegratedGpuName ([string]$d.AdapterName)) { $onIgpu += (Tk $label) }
    if ($d.MaxHzAtCurrentRes -gt $script:MaxMonitorHz) { $script:MaxMonitorHz = [int]$d.MaxHzAtCurrentRes }

    # 해상도가 모니터 기본(권장) 해상도보다 낮은지
    $lowRes = $false
    $resAdv = ''
    if ($nat) {
      $curLong  = [math]::Max($d.Width, $d.Height); $curShort = [math]::Min($d.Width, $d.Height)
      $natLong  = [math]::Max($nat[0], $nat[1]);    $natShort = [math]::Min($nat[0], $nat[1])
      if ($curLong -lt $natLong -or $curShort -lt $natShort) {
        $lowRes = $true
        $found += ((Txt " (모니터 기본 해상도 {0}x{1}보다 낮음)" " (lower than the monitor's native resolution {0}x{1})") -f $nat[0], $nat[1])
        $resAdv = ((Txt "해상도가 모니터 기본값보다 낮으면 글자와 화면이 흐릿해집니다. [설정 → 시스템 → 디스플레이 → 디스플레이 해상도]에서 '(권장)'이 붙은 {0}x{1}로 바꾸세요. 일부러 낮춘 것이라면 무시하세요." "When the resolution is lower than the monitor's native one, text and images look blurry. In [Settings → System → Display → Display resolution], choose {0}x{1} marked '(Recommended)'. Ignore this if you lowered it on purpose.") -f $nat[0], $nat[1])
      }
    }

    if ($d.CurrentHz -le 1 -or $d.MaxHzAtCurrentRes -le 1) {
      Add-Result $cat $label $S_NA $found ''
    } elseif (($d.MaxHzAtCurrentRes - $d.CurrentHz) -ge 5) {
      # 이미 고주사율(120Hz 이상)이면 일부러 낮췄을 수 있음: 최대 주사율에서는 대역폭이 모자라
      # 색 깊이가 10비트 → 8비트로 내려가는 모니터·케이블이 있음 (실제 사례: 3440x1440 165Hz는 8비트, 144Hz는 10비트)
      $highHz = ($d.CurrentHz -ge 120)
      $depthNote = (Txt '모니터·케이블에 따라 주사율을 최대로 올리면 색 깊이가 10비트에서 8비트로 내려갈 수 있습니다.' 'Depending on the monitor and cable, raising the refresh rate to the maximum can lower the color depth from 10-bit to 8-bit.')
      if ($bpc -ge 10) { $depthNote = ((Txt "지금 색 깊이가 {0}비트입니다. 모니터·케이블에 따라 주사율을 최대로 올리면 8비트로 내려갈 수 있습니다." "The color depth is now {0}-bit. Depending on the monitor and cable, raising the refresh rate to the maximum can lower it to 8-bit.") -f $bpc) }
      $adv = ((Txt "설정 → 시스템 → 디스플레이 → 고급 디스플레이에서 '새로 고침 빈도'를 {0}Hz로 바꾸세요. 점검 뒤에 뜨는 고치기 창에서 바로 바꿀 수도 있습니다." "In Settings → System → Display → Advanced display, change 'Choose a refresh rate' to {0}Hz. You can also change it right away in the fix window that opens after the check.") -f $d.MaxHzAtCurrentRes)
      if ($highHz) {
        $adv = ((Txt "이미 높은 주사율이라 게임에 큰 문제는 없습니다. {0} 색을 중요하게 여겨 일부러 낮춘 것이라면 그대로 두세요. 더 부드러운 화면을 원하면 고치기 창에서 {1}Hz로 바꿀 수 있습니다." "The refresh rate is already high, so this is not a big problem for games. {0} If you lowered it on purpose for better color, leave it as it is. For smoother motion, you can change it to {1}Hz in the fix window.") -f $depthNote, $d.MaxHzAtCurrentRes)
      }
      if ($resAdv) { $adv += ' ' + $resAdv }
      $hzNote = (Txt '모니터를 지금 해상도에서 쓸 수 있는 최대 주사율로 바꿉니다. ' 'Changes the monitor to the highest refresh rate available at the current resolution. ') + $depthNote + (Txt ' 바꾼 뒤 15초 안에 [유지]를 누르지 않으면 원래대로 돌아가므로, 화면이 안 나와도 그냥 기다리면 됩니다.' ' If you do not press [Keep] within 15 seconds after the change, it goes back, so just wait if the screen goes blank.')
      if ($IsLaptop) { $hzNote += (Txt ' 노트북은 높은 주사율에서 배터리 사용 시간이 줄 수 있습니다.' ' On laptops, a high refresh rate can shorten battery life.') }
      # 고주사율에서 더 올리는 것은 자동 최적화에 넣지 않음(색 깊이가 줄 수 있어 사용자가 직접 골라야 함)
      Add-Fix -Id ('display-hz:' + $d.DeviceName) -Category $cat -Title ((Tk $label) + (Txt ' 주사율' ' refresh rate')) -From ("{0}Hz" -f $d.CurrentHz) -To ("{0}Hz" -f $d.MaxHzAtCurrentRes) -Kind 'Display' -Params @{ Device = [string]$d.DeviceName; HzOnly = $true; Width = [int]$d.Width; Height = [int]$d.Height; Hz = [int]$d.MaxHzAtCurrentRes } -Note $hzNote -Safe:((-not $IsLaptop) -and (-not $highHz))
      if ($highHz) {
        Add-Result $cat $label $S_INFO $found $adv
      } elseif ($IsLaptop) {
        $adv += (Txt ' 노트북은 배터리 사용 중이거나 "동적 새로 고침 빈도"가 켜져 있으면 일부러 낮게 표시될 수 있습니다.' ' Laptops may show a lower rate on purpose when on battery or when "Dynamic refresh rate" is on.')
        Add-Result $cat $label $S_WARN $found $adv
      } else {
        Add-Result $cat $label $S_BAD ((Txt "모니터 성능을 다 못 쓰고 있습니다. " "The monitor is not used to its full capability. ") + $found) $adv
      }
    } elseif ($lowRes) {
      Add-Result $cat $label $S_WARN $found $resAdv
    } elseif ($d.MaxHzAtCurrentRes -gt 61) {
      Add-Result $cat $label $S_OK ((Txt "최대 주사율로 설정됨. " "Set to the maximum refresh rate. ") + $found) ''
    } else {
      $adv = (Txt '사무용 60Hz 모니터라면 정상입니다. 144Hz 이상 게이밍 모니터인데 60Hz까지만 보인다면 케이블(HDMI 버전)과 포트를 확인하고, 가능하면 DisplayPort 케이블로 연결해 보세요.' 'This is normal for a 60Hz office monitor. If it is a 144Hz+ gaming monitor but only 60Hz is available, check the cable (HDMI version) and port, and try a DisplayPort cable if possible.')
      if ($d.MaxHzAny -gt ($d.MaxHzAtCurrentRes + 5)) {
        $adv += ((Txt " (참고: 더 낮은 해상도에서는 최대 {0}Hz까지 선택할 수 있습니다.)" " (Note: up to {0}Hz is available at lower resolutions.)") -f $d.MaxHzAny)
      }
      Add-Result $cat $label $S_INFO $found $adv
    }

    if ($lowRes) {
      $tw = [int]$nat[0]; $th = [int]$nat[1]
      if ($d.Height -gt $d.Width -and $tw -gt $th) { $tw = [int]$nat[1]; $th = [int]$nat[0] }
      $thz = Get-MaxHzAtRes $d.DeviceName $tw $th
      if ($thz -gt 1) {
        Add-Fix -Id ('display-res:' + $d.DeviceName) -Category $cat -Title ((Tk $label) + (Txt ' 해상도' ' resolution')) -From ("{0}x{1}" -f $d.Width, $d.Height) -To ("{0}x{1} {2}Hz" -f $tw, $th, $thz) -Kind 'Display' -Params @{ Device = [string]$d.DeviceName; Width = $tw; Height = $th; Hz = $thz } -Note (Txt '모니터 기본(권장) 해상도로 바꿉니다. 글자·아이콘 크기가 달라질 수 있으니 일부러 낮춘 것이라면 고르지 마세요. 15초 안에 [유지]를 누르지 않으면 원래대로 돌아갑니다.' 'Changes to the monitor''s native (recommended) resolution. Text and icon sizes may change, so do not choose this if you lowered it on purpose. If you do not press [Keep] within 15 seconds, it goes back.')
      }
    }
  }
  Add-Raw (Txt '모니터' 'Monitor') ($rawLines -join "`n")

  # --- 모니터 케이블이 메인보드(내장 그래픽)에 꽂혀 있는지 ---
  $hasDiscrete = @($vcNames | Where-Object { Test-IsDiscreteGpuName $_ }).Count -gt 0
  if (-not $IsLaptop -and $hasDiscrete) {
    $item = '모니터 케이블 연결 위치'
    if ($onIgpu.Count -eq 0) {
      Add-Result $cat $item $S_OK (Txt '모든 모니터가 그래픽카드에 연결되어 있습니다.' 'All monitors are connected to the graphics card.') ''
    } elseif ($onIgpu.Count -eq $displays.Count) {
      Add-Result $cat $item $S_BAD ((Txt "모니터가 그래픽카드가 아니라 메인보드(내장 그래픽)에 꽂혀 있습니다: " "A monitor is plugged into the motherboard (integrated graphics), not the graphics card: ") + ($onIgpu -join ', ')) (Txt 'PC 뒷면에서 모니터 케이블을 위쪽 메인보드 단자가 아니라, 아래쪽에 가로로 길게 있는 그래픽카드 단자로 옮겨 꽂으세요. 지금은 그래픽카드 성능을 제대로 못 쓰고 있을 가능성이 큽니다.' 'At the back of the PC, move the monitor cable from the upper motherboard port to the graphics card port (the long horizontal row lower down). Right now the graphics card''s performance is most likely not being used properly.')
    } else {
      Add-Result $cat $item $S_WARN ((Txt "일부 모니터가 메인보드(내장 그래픽)에 꽂혀 있습니다: " "Some monitors are plugged into the motherboard (integrated graphics): ") + ($onIgpu -join ', ')) (Txt '보조 모니터를 일부러 내장 그래픽에 연결한 것이 아니라면, 게임하는 모니터는 그래픽카드 단자에 꽂으세요.' 'Unless you connected a secondary monitor to the integrated graphics on purpose, plug the gaming monitor into the graphics card.')
    }
  }
}

# ============================================================
# 3. 메모리(램)
# ============================================================
function Invoke-PagefileCheck([string]$Cat) {
  $item = '가상 메모리(페이지 파일)'
  $adv  = (Txt '가상 메모리를 끄거나 작게 줄여도 PC가 빨라지지 않고, 램이 모자랄 때 게임이 튕기거나 "메모리 부족" 오류가 날 수 있습니다. Win+R → sysdm.cpl → [고급] 탭 → 성능 [설정] → [고급] 탭 → 가상 메모리 [변경]에서 "모든 드라이브에 대한 페이징 파일 크기 자동 관리"를 켜 두는 것을 권장합니다.' 'Turning virtual memory off or making it small does not speed up the PC, and games can crash or show "out of memory" errors when RAM runs short. It is recommended to turn on "Automatically manage paging file size for all drives" in Win+R → sysdm.cpl → [Advanced] tab → Performance [Settings] → [Advanced] tab → Virtual memory [Change].')
  try {
    $cs       = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $usage    = @(Get-CimInstance Win32_PageFileUsage -ErrorAction SilentlyContinue)
    $settings = @(Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue)
    $allocMB  = [double](($usage | Measure-Object -Property AllocatedBaseSize -Sum).Sum)
    $setText  = (($settings | ForEach-Object { "{0} {1}-{2}MB" -f ([string]$_.Name).Substring(0, [math]::Min(2, ([string]$_.Name).Length)), $_.InitialSize, $_.MaximumSize }) -join ', ')
    Add-Raw (Txt '페이지 파일' 'Page file') ("Auto={0} | Files={1} | AllocatedMB={2} | Settings={3}" -f $cs.AutomaticManagedPagefile, $usage.Count, $allocMB, $setText)
    $sysManaged = @($settings | Where-Object { [int]$_.InitialSize -eq 0 -and [int]$_.MaximumSize -eq 0 }).Count -gt 0
    $pfNote = (Txt '가상 메모리(페이지 파일)를 윈도우가 알아서 관리하도록 바꿉니다. 직접 정해 둔 크기 설정은 사라지고(되돌리기로 복구 가능), PC를 다시 시작해야 적용됩니다.' 'Lets Windows manage virtual memory (page file) automatically. The size you set yourself is removed (can be restored with undo), and it applies after a restart.')
    if ($cs.AutomaticManagedPagefile) {
      Add-Result $Cat $item $S_OK (Txt '윈도우가 자동으로 관리 중 (권장 설정)' 'Managed automatically by Windows (recommended)') ''
    } elseif ($usage.Count -eq 0) {
      Add-Result $Cat $item $S_WARN (Txt '꺼져 있습니다.' 'Turned off.') $adv
      Add-Fix -Id 'pagefile-auto' -Category $Cat -Title (Txt '가상 메모리 자동 관리 켜기' 'Turn on automatic virtual memory') -From (Txt '꺼짐' 'Off') -To (Txt '윈도우 자동 관리' 'Managed by Windows') -Kind 'Pagefile' -Params @{} -Note $pfNote -Reboot -NeedAdmin -System
    } elseif ($sysManaged) {
      Add-Result $Cat $item $S_OK ((Txt "시스템이 크기를 관리 중 (지금 {0}GB)" "System managed size (now {0}GB)") -f [math]::Round($allocMB / 1024, 1)) ''
    } elseif ($allocMB -lt 4096) {
      Add-Result $Cat $item $S_WARN ((Txt "직접 설정됨, 합계 {0}GB로 작습니다." "Set manually, {0}GB in total, which is small.") -f [math]::Round($allocMB / 1024, 1)) $adv
      Add-Fix -Id 'pagefile-auto' -Category $Cat -Title (Txt '가상 메모리 자동 관리 켜기' 'Turn on automatic virtual memory') -From ((Txt "직접 설정 {0}GB" "Manual {0}GB") -f [math]::Round($allocMB / 1024, 1)) -To (Txt '윈도우 자동 관리' 'Managed by Windows') -Kind 'Pagefile' -Params @{} -Note $pfNote -Reboot -NeedAdmin -System
    } else {
      Add-Result $Cat $item $S_OK ((Txt "직접 설정됨 (합계 {0}GB)" "Set manually ({0}GB in total)") -f [math]::Round($allocMB / 1024, 1)) ''
    }
  } catch {
    Add-Raw (Txt '페이지 파일 오류' 'Page file error') $_.Exception.Message
  }
}

function Invoke-MemoryCheck {
  $cat = '메모리(램)'
  $mods = @(Get-CimInstance Win32_PhysicalMemory)
  if ($mods.Count -eq 0) {
    Add-Result $cat '램 정보' $S_NA (Txt '램 정보를 읽을 수 없습니다.' 'Cannot read RAM information.') ''
    return
  }

  $slots = 0
  foreach ($a in @(Get-CimInstance Win32_PhysicalMemoryArray)) {
    if ($a.Use -eq 3 -and $a.MemoryDevices) { $slots += [int]$a.MemoryDevices }
  }

  $rows = @()
  foreach ($m in $mods) {
    $rows += [pscustomobject]@{
      Slot   = ("{0} {1}" -f $m.DeviceLocator, $m.BankLabel).Trim()
      Short  = Get-SlotShortName ([string]$m.DeviceLocator)
      SizeGB = [math]::Round([double]$m.Capacity / 1GB)
      Type   = Get-MemTypeName ([int]$m.SMBIOSMemoryType)
      Rated  = [int]$m.Speed
      Config = [int]$m.ConfiguredClockSpeed
      Maker  = ([string]$m.Manufacturer).Trim()
      Part   = ([string]$m.PartNumber).Trim()
      Key    = Get-MemChannelKey ([string]$m.DeviceLocator) ([string]$m.BankLabel)
      Form   = [int]$m.FormFactor
      Volt   = [int]$m.ConfiguredVoltage
    }
  }
  Add-Raw (Txt '램 모듈' 'RAM modules') ($rows | Format-Table -AutoSize | Out-String -Width 250)

  $n        = $rows.Count
  $total    = ($rows | Measure-Object -Property SizeGB -Sum).Sum
  $type     = ''
  $typed    = @($rows | Where-Object { $_.Type })
  if ($typed.Count) { $type = $typed[0].Type }
  $cfgs     = @($rows | Where-Object { $_.Config -gt 0 } | ForEach-Object { $_.Config })
  $cfg      = 0
  if ($cfgs.Count) { $cfg = ($cfgs | Measure-Object -Minimum).Minimum }
  $rateds   = @($rows | Where-Object { $_.Rated -gt 0 } | ForEach-Object { $_.Rated })
  $ratedSpd = 0
  if ($rateds.Count) { $ratedSpd = ($rateds | Measure-Object -Minimum).Minimum }
  $sizes    = (($rows | ForEach-Object { "{0}GB" -f $_.SizeGB }) -join ' + ')
  $slotList = (($rows | ForEach-Object { $_.Slot }) -join ' / ')
  if ($slots -gt 0) { $slotText = ((Txt "슬롯 {0}개 중 {1}개 사용" "{1} of {0} slots used") -f $slots, $n) } else { $slotText = ((Txt "{0}개 장착" "{0} installed") -f $n) }
  $isSoldered = ($type -like 'LPDDR*')

  $Sys['램'] = ("{0}GB {1} ({2}), {3} MT/s" -f $total, $type, $sizes, $cfg)
  Add-Result $cat '구성' $S_INFO ((Txt "총 {0}GB {1}, {2}, {3}, 현재 {4} MT/s" "{0}GB total {1}, {2}, {3}, now {4} MT/s") -f $total, $type, $sizes, $slotText, $cfg) ''

  # --- 용량 ---
  $usableGB = $null
  try { $usableGB = [math]::Round([double](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1) } catch { }
  $capFound = ((Txt "설치 {0}GB" "{0}GB installed") -f $total)
  if ($usableGB) { $capFound += ((Txt ", 윈도우가 쓸 수 있는 양 {0}GB" ", usable by Windows {0}GB") -f $usableGB) }
  if ($usableGB -and ($total - $usableGB) -gt [math]::Max(3, $total * 0.15)) {
    Add-Result $cat '용량' $S_WARN ($capFound + (Txt '. 설치된 램 일부를 윈도우가 쓰지 못하고 있습니다.' '. Part of the installed RAM cannot be used by Windows.')) (Txt 'BIOS에서 내장 그래픽용 메모리를 크게 잡아 두었거나, 시스템 구성(Win+R → msconfig) → [부팅] → [고급 옵션]의 "최대 메모리"가 체크되어 있는 경우입니다. 후자라면 체크를 해제하고 재시작하세요.' 'The BIOS may reserve a lot of memory for integrated graphics, or "Maximum memory" may be checked in System Configuration (Win+R → msconfig) → [Boot] → [Advanced options]. In the latter case, uncheck it and restart.')
  } elseif ($total -lt 8) {
    if ($IsLaptop) { Add-Result $cat '용량' $S_WARN $capFound (Txt '8GB 미만은 요즘 윈도우와 게임에 부족합니다.' 'Less than 8GB is not enough for today''s Windows and games.') }
    else { Add-Result $cat '용량' $S_BAD $capFound (Txt '8GB 미만은 요즘 윈도우와 게임에 부족합니다. 같은 램을 추가하는 것을 권장합니다.' 'Less than 8GB is not enough for today''s Windows and games. Adding the same RAM is recommended.') }
  } elseif ($total -lt 16) {
    if ($IsLaptop) { Add-Result $cat '용량' $S_INFO $capFound (Txt '게임용으로는 16GB 이상을 권장합니다.' '16GB or more is recommended for gaming.') }
    else { Add-Result $cat '용량' $S_WARN $capFound (Txt '요즘 게임은 16GB 이상을 권장합니다. 램을 늘리면 끊김이 줄어들 수 있습니다.' 'Recent games recommend 16GB or more. More RAM can reduce stutter.') }
  } elseif ($total -ge 32) {
    Add-Result $cat '용량' $S_OK ($capFound + (Txt '. 넉넉합니다.' '. Plenty.')) ''
  } else {
    Add-Result $cat '용량' $S_OK ($capFound + (Txt '. 게임용으로 충분합니다.' '. Enough for gaming.')) ''
  }

  # --- 가상 메모리 ---
  Invoke-PagefileCheck $cat

  # --- 채널(싱글/듀얼) ---
  $item = '채널(싱글/듀얼)'
  $moveAdv = (Txt 'PC 전원을 완전히 끄고 전원 케이블도 뽑은 뒤, 메인보드 설명서의 권장 슬롯으로 옮기세요. 램 슬롯이 4개인 보드는 보통 CPU 쪽에서 세어 2번째·4번째 슬롯(이름으로는 A2·B2)입니다. 양쪽 끝 걸쇠가 "딸깍" 할 때까지 꾹 눌러 꽂고, 옮긴 직후 첫 부팅은 메인보드가 램을 새로 맞추느라 몇 분 동안 화면이 안 나오거나 저절로 몇 번 다시 켜질 수 있으니 전원을 끄지 말고 기다리세요(최대 10분). 평소 켤 때 ''삐'' 소리가 나는 PC라면 그 소리가 나면 통과한 것이고, 메인보드에 DRAM 표시등이 있으면 그 불이 꺼질 때까지 기다리면 됩니다. 끝내 켜지지 않으면 원래 자리로 다시 꽂으면 예전처럼 켜집니다.' 'Turn the PC off completely and unplug the power cable, then move the RAM to the slots recommended in the motherboard manual. On boards with 4 RAM slots, these are usually the 2nd and 4th slots counted from the CPU (named A2 and B2). Press firmly until the latches at both ends click. The first boot after moving can show no picture for a few minutes or restart by itself several times while the motherboard re-trains the RAM, so do not turn it off; just wait (up to 10 minutes). If your PC normally beeps at startup, the beep means it passed; if the motherboard has a DRAM light, wait until it goes off. If it never starts, put the RAM back where it was and it will start as before.')
  if ($isSoldered) {
    Add-Result $cat $item $S_INFO (Txt '메인보드에 붙어 있는 램(LPDDR)이라 재장착·추가 대상이 아닙니다.' 'The RAM is soldered to the motherboard (LPDDR), so it cannot be reseated or added.') ''
  } elseif ($n -eq 1) {
    $found = (Txt '램이 1개만 꽂혀 있어 싱글 채널로 동작합니다.' 'Only 1 RAM stick is installed, so it runs in single channel.')
    $adv   = (Txt '같은 모델의 램을 1개 더 장착하면 듀얼 채널이 되어 게임 성능(특히 CPU 영향이 큰 게임)과 내장 그래픽 성능이 크게 오를 수 있습니다.' 'Adding 1 more stick of the same model gives dual channel, which can greatly improve game performance (especially CPU-heavy games) and integrated graphics performance.')
    if ($IsLaptop) { Add-Result $cat $item $S_WARN $found ($adv + (Txt ' 노트북은 빈 램 슬롯이 있는지 먼저 확인하세요.' ' On a laptop, first check whether there is an empty RAM slot.')) }
    else { Add-Result $cat $item $S_BAD $found $adv }
  } else {
    $keys = @($rows | ForEach-Object { $_.Key })
    if (@($keys | Where-Object { -not $_ }).Count -gt 0) {
      Add-Result $cat $item $S_INFO ((Txt "슬롯 이름으로 채널을 판별하지 못했습니다. 슬롯: " "Could not tell the channel from the slot names. Slots: ") + $slotList) (Txt '메인보드 설명서에서 램 2개일 때 권장 슬롯(4슬롯 보드는 보통 A2·B2)에 꽂혀 있는지 확인하세요.' 'Check in the motherboard manual that 2 sticks are in the recommended slots (usually A2 and B2 on 4-slot boards).')
    } else {
      $distinct = @($keys | Sort-Object -Unique)
      if ($distinct.Count -ge 2) {
        Add-Result $cat $item $S_OK ((Txt "듀얼 채널로 동작하는 것으로 보입니다 (슬롯 이름 기준 추정). 슬롯: " "Seems to run in dual channel (estimated from slot names). Slots: ") + $slotList) ''
      } else {
        $found = ((Txt "램 {0}개가 모두 같은 채널 슬롯에 꽂힌 것으로 보여 싱글 채널로 동작할 가능성이 큽니다 (슬롯 이름 기준 추정). 슬롯: {1}" "All {0} RAM sticks seem to be in slots of the same channel, so it is likely running in single channel (estimated from slot names). Slots: {1}") -f $n, $slotList)
        $adv   = $moveAdv
        $shorts = @($rows | ForEach-Object { $_.Short })
        if ($n -eq 2 -and $slots -eq 4 -and @($shorts | Where-Object { -not $_ }).Count -eq 0) {
          $keep = @($shorts | Where-Object { @('A2', 'B2') -contains $_ }) | Select-Object -First 1
          if ($keep) {
            $moveFrom = @($shorts | Where-Object { $_ -ne $keep }) | Select-Object -First 1
            if ($keep -eq 'A2') { $moveTo = 'B2' } else { $moveTo = 'A2' }
            if ($moveFrom) {
              $adv = ((Txt "지금은 {0}·{1}에 꽂혀 있습니다. {2}에 꽂힌 램 1개를 {3} 슬롯으로 옮기면 권장 위치(A2·B2)가 됩니다. " "Now they are in {0} and {1}. Moving the stick in {2} to slot {3} gives the recommended position (A2 and B2). ") -f $shorts[0], $shorts[1], $moveFrom, $moveTo) + $moveAdv
            }
          }
        }
        if ($IsLaptop) { Add-Result $cat $item $S_WARN $found $adv } else { Add-Result $cat $item $S_BAD $found $adv }
      }
    }
  }

  # --- 서로 다른 램 혼용 ---
  $partsU = @($rows | ForEach-Object { $_.Part } | Sort-Object -Unique)
  $sizesU = @($rows | ForEach-Object { $_.SizeGB } | Sort-Object -Unique)
  if (-not $isSoldered -and $n -ge 2 -and ($partsU.Count -gt 1 -or $sizesU.Count -gt 1)) {
    Add-Result $cat '램 혼용' $S_WARN ((Txt "서로 다른 램이 섞여 있습니다: " "Different RAM sticks are mixed: ") + ($partsU -join ', ')) (Txt '다른 램을 섞으면 느린 쪽 속도에 맞춰지거나, XMP/EXPO를 켰을 때 불안정할 수 있습니다. 가능하면 같은 제품 2개(키트)로 맞추는 게 좋습니다.' 'Mixing different RAM can make it run at the slower stick''s speed or be unstable with XMP/EXPO on. If possible, use a matching pair (kit) of the same product.')
  }

  # --- 램 속도 (XMP/EXPO) ---
  $item = '램 속도(XMP/EXPO)'
  if ($IsLaptop -or $isSoldered) {
    Add-Result $cat '램 속도' $S_INFO ((Txt "현재 {0} MT/s로 동작 중입니다." "Running now at {0} MT/s.") -f $cfg) (Txt '노트북은 보통 램 속도를 따로 설정하지 않습니다.' 'Laptops usually do not let you set the RAM speed.')
    return
  }
  $rated = $null
  foreach ($r in $rows) {
    $x = Get-RamRatedSpeed $r.Part
    if ($x) { $rated = $x; break }
  }
  $prof   = Get-MemProfileInfo $type
  $xmpAdv = $prof.How
  if ($type -eq 'DDR5' -and $n -ge 4) { $xmpAdv += (Txt ' (DDR5를 4개 꽂으면 고속 동작이 어려워 속도를 낮춰 쓰는 경우가 흔합니다.)' ' (With 4 DDR5 sticks, high speeds are hard, so a lower speed is common.)') }

  if ($rated -and $rated.Kind -eq 'OC' -and $cfg -gt 0 -and $cfg -lt ($rated.Speed - 100)) {
    Add-Result $cat $item $S_WARN ((Txt "제품번호로 보면 정격 {0} MT/s 램인데 현재 {1} MT/s로 동작 중입니다. {2}가 꺼져 있을 가능성이 큽니다." "By its part number this RAM is rated {0} MT/s, but it is running now at {1} MT/s. {2} is most likely off.") -f $rated.Speed, $cfg, $prof.Name) $xmpAdv
  } elseif ($rated -and $rated.Kind -eq 'OC') {
    Add-Result $cat $item $S_OK ((Txt "정격 {0} MT/s에 맞게 {1} MT/s로 동작 중입니다 ({2} 켜짐 추정)." "Running now at {1} MT/s, matching its rating of {0} MT/s ({2} on, estimated).") -f $rated.Speed, $cfg, $prof.Name) ''
  } elseif ($rated -and $rated.Kind -eq 'JEDEC' -and $ratedSpd -gt 0 -and $cfg -gt 0 -and $cfg -lt ($ratedSpd - 100)) {
    Add-Result $cat $item $S_INFO ((Txt "제조사 기본형(JEDEC) 램으로 보입니다. 램 자체는 {0} MT/s까지 되는데 지금은 {1} MT/s로 동작 중입니다." "It seems to be standard (JEDEC) RAM. The RAM itself can do {0} MT/s, but it is running now at {1} MT/s.") -f $ratedSpd, $cfg) (Txt 'CPU나 메인보드가 정한 기본 속도에 맞춰 낮춰진 것이라 고장은 아닙니다. DDR5를 4개 꽂았거나, CPU가 공식으로 지원하는 램 속도가 이보다 낮으면 흔히 이렇게 됩니다. 이런 램은 XMP/EXPO 설정이 없고, BIOS에서 속도를 직접 올리는 것은 CPU 기준으로는 오버클럭이라 잘 모르면 지금처럼 쓰는 것이 안전합니다.' 'It was lowered to the default speed set by the CPU or motherboard, so it is not a fault. This often happens with 4 DDR5 sticks, or when the CPU''s official RAM speed is lower. This kind of RAM has no XMP/EXPO setting, and raising the speed in the BIOS counts as overclocking for the CPU, so if you are unsure, it is safest to leave it as it is.')
  } elseif ($rated -and $rated.Kind -eq 'JEDEC') {
    Add-Result $cat $item $S_OK ((Txt "제조사 기본형(JEDEC) 램으로 보이며 {0} MT/s로 정상 동작 중입니다. 이런 램은 XMP/EXPO 설정이 없습니다." "It seems to be standard (JEDEC) RAM, running now at {0} MT/s, which is normal. This kind of RAM has no XMP/EXPO setting.") -f $cfg) ''
  } elseif (($type -eq 'DDR4' -and $cfg -gt 0 -and $cfg -le 2666) -or ($type -eq 'DDR5' -and $cfg -gt 0 -and $cfg -le 4800)) {
    Add-Result $cat $item $S_WARN ((Txt "현재 {0} MT/s로, {1} 기본(JEDEC) 속도로 동작 중일 수 있습니다." "Running now at {0} MT/s; it may be running at the {1} default (JEDEC) speed.") -f $cfg, $type) ((Txt '램 옆면 스티커나 포장에 3200·3600(DDR4) 또는 6000(DDR5)처럼 더 높은 속도가 적혀 있다면 BIOS에서 ' 'If the sticker on the RAM or its box shows a higher speed such as 3200/3600 (DDR4) or 6000 (DDR5), turn on ') + $prof.Name + (Txt '를 켜야 그 속도가 납니다. ' ' in the BIOS to get that speed. ') + $xmpAdv)
  } elseif ($type -eq 'DDR4' -and $ratedSpd -ge 2933 -and $cfg -gt 0 -and $cfg -ge ($ratedSpd - 100)) {
    Add-Result $cat $item $S_INFO ((Txt "현재 {0} MT/s로, 램이 알려 주는 기본 속도({1})로 동작 중입니다. 기본 속도가 {1}인 DDR4 램은 대부분 XMP가 없는 제조사 기본형이라 지금이 정상일 가능성이 큽니다(추정)." "Running now at {0} MT/s, the default speed the RAM reports ({1}). DDR4 RAM with a default of {1} is mostly standard RAM without XMP, so this is most likely normal (estimated).") -f $cfg, $ratedSpd) ((Txt '램 옆면 스티커에 이보다 높은 속도(예: DDR4-3200·3600)가 적혀 있을 때만 해당합니다. 그럴 때는 BIOS에서 ' 'This applies only if the RAM sticker shows a higher speed (e.g. DDR4-3200/3600). In that case, turn on ') + $prof.Name + (Txt '를 켜면 됩니다. BIOS를 만지기 전에 보고서 아래쪽의 "BIOS 주의사항"을 먼저 읽어 주세요.' ' in the BIOS. Before touching the BIOS, please read "BIOS cautions" at the bottom of the report first.'))
  } elseif (($type -eq 'DDR4' -and $cfg -gt 0 -and $cfg -lt 3200) -or ($type -eq 'DDR5' -and $cfg -gt 0 -and $cfg -lt 6000)) {
    $f = ((Txt "현재 {0} MT/s로 동작 중입니다." "Running now at {0} MT/s.") -f $cfg)
    if ($ratedSpd -gt 0) { $f += ((Txt " (램이 알려 주는 기본 속도 {0})" " (default speed reported by the RAM: {0})") -f $ratedSpd) }
    Add-Result $cat $item $S_INFO $f ((Txt "램 옆면 스티커에 이보다 높은 속도(예: DDR4-3200, DDR5-6000)가 적혀 있으면 BIOS에서 {0}를 켜면 그 속도가 납니다. 스티커 속도가 지금과 같거나 XMP가 없는 기본형 램이면 지금이 정상입니다. {1}" "If the RAM sticker shows a higher speed (e.g. DDR4-3200, DDR5-6000), turning on {0} in the BIOS gives that speed. If the sticker speed is the same as now, or it is standard RAM without XMP, this is normal. {1}") -f $prof.Name, $xmpAdv)
  } else {
    Add-Result $cat $item $S_INFO ((Txt "현재 {0} MT/s로 동작 중입니다." "Running now at {0} MT/s.") -f $cfg) ''
  }
}

# ============================================================
# 4. 그래픽카드 (드라이버, PCIe 배속, Resizable BAR)
# ============================================================
# 게이밍 RTX 번호대인지 (Gens = '45' 이면 RTX 40·50, '345' 이면 RTX 30·40·50). 쿼드로 RTX 4000/5000 같은 전문가용은 제외
function Test-NvGamingRtx([string]$Name, [string]$Gens) {
  if (-not $Name -or $Name -match '(?i)Quadro') { return $false }
  return ($Name -match ('RTX\s*[' + $Gens + ']0[5-9]0'))
}

function Invoke-GpuCheck {
  $cat = '그래픽카드'
  $vcs = @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Remote|Virtual|Parsec|Mirage|Indirect|DisplayLink|Citrix|VMware|Hyper-V' })
  $script:GpuNames = @($vcs | ForEach-Object { $_.Name })
  if ($script:GpuNames.Count) { $Sys['그래픽카드'] = ($script:GpuNames -join ' / ') }

  foreach ($vc in $vcs) {
    $item = ("드라이버: {0}" -f $vc.Name)
    if ($vc.Name -match 'Microsoft (기본|Basic)') {
      Add-Result $cat '그래픽 드라이버' $S_BAD (Txt '그래픽 드라이버가 설치되지 않아 윈도우 기본 드라이버로 동작 중입니다.' 'The graphics driver is not installed, so the basic Windows driver is in use.') (Txt '그래픽카드 제조사(NVIDIA·AMD·인텔) 홈페이지에서 최신 드라이버를 설치하세요. 설치 전에는 게임 성능이 크게 떨어지고 고주사율도 안 될 수 있습니다.' 'Install the latest driver from the graphics card maker''s website (NVIDIA, AMD, Intel). Until then, game performance drops a lot and high refresh rates may not work.')
      continue
    }
    $vendor = Get-GpuVendor ([string]$vc.Name)
    $dl = Get-DriverLink $vendor
    if ($dl) { Add-Link ('driver-' + $vendor) $dl.Title $dl.Url $dl.Note '' }
    $date = $null
    try { $date = [datetime]$vc.DriverDate } catch { }
    $friendly = ''
    if ($vendor -eq 'NVIDIA') {
      $nv = Convert-NvidiaDriverVersion ([string]$vc.DriverVersion)
      if ($nv) { $friendly = ((Txt 'NVIDIA 표기 ' 'NVIDIA version ') + $nv) }
    } elseif ($vendor -eq 'AMD') {
      $rs = Get-AmdSoftwareVersion ([string]$vc.Name)
      if ($rs) { $friendly = ('AMD Software ' + $rs) }
    }
    $found = ((Txt "버전 {0}" "version {0}") -f $vc.DriverVersion)
    if ($friendly) { $found += (" ({0})" -f $friendly) }
    if ($date) { $found += ((Txt ", 날짜 {0}" ", date {0}") -f $date.ToString('yyyy-MM-dd')) }
    $how = Get-DriverHowText $vendor
    $days = $null
    if ($date) { $days = ((Get-Date) - $date).TotalDays }
    if ($null -ne $days -and $days -gt 365) {
      Add-Result $cat $item $S_WARN ($found + (Txt '. 1년 넘게 업데이트되지 않았습니다.' '. Not updated for over a year.')) ((Txt '최신 드라이버로 업데이트하면 최신 게임 성능과 안정성이 좋아집니다. ' 'Updating to the latest driver improves performance and stability in new games. ') + $how)
    } elseif ($null -ne $days -and $days -gt 180) {
      Add-Result $cat $item $S_INFO ($found + (Txt '. 6개월 넘게 업데이트되지 않았습니다.' '. Not updated for over 6 months.')) ((Txt '급하지는 않지만, 새 게임을 하거나 문제가 있으면 최신 버전을 확인해 보세요. ' 'Not urgent, but check for the latest version if you play a new game or have problems. ') + $how)
    } else {
      Add-Result $cat $item $S_OK $found ''
    }
  }

  # --- NVIDIA: nvidia-smi (드라이버에 포함된 공식 도구, 읽기만 함) ---
  $script:NvSmi = $null
  $bar1 = $null
  $smi = @("$env:SystemRoot\System32\nvidia-smi.exe", "$env:ProgramFiles\NVIDIA Corporation\NVSMI\nvidia-smi.exe") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
  if ($smi) {
    try {
      $q = @(& $smi '--query-gpu=name,pcie.link.gen.current,pcie.link.gen.max,pcie.link.width.current,pcie.link.width.max' '--format=csv,noheader' 2>$null)
      Add-Raw 'nvidia-smi PCIe' ($q -join "`n")
      if ($q.Count) {
        $f = @(([string]$q[0]).Split(',') | ForEach-Object { $_.Trim() })
        if ($f.Count -ge 5) {
          $gm = 0; [void][int]::TryParse($f[2], [ref]$gm)
          $script:NvSmi = @{ Name = $f[0]; GenMax = $gm }
        }
      }
      $memq = @(& $smi '-q' '-d' 'MEMORY' 2>$null)
      $inBar = $false
      foreach ($line in $memq) {
        if ($line -match 'BAR1') { $inBar = $true; continue }
        if ($inBar -and $line -match 'Total\s*:\s*(\d+)\s*MiB') { $bar1 = [int]$Matches[1]; break }
      }
      Add-Raw 'nvidia-smi BAR1' ("BAR1 Total = {0} MiB" -f $bar1)
    } catch {
      Add-Raw (Txt 'nvidia-smi 오류' 'nvidia-smi error') $_.Exception.Message
    }
  }

  # --- PCIe 배속 ---
  $gpuDevs = @($PciDevices | Where-Object { ((@($_.CompatibleID) -join ' ') -match 'CC_030[02]') -or ([string]$_.Class -eq 'Display') })
  foreach ($g in $gpuDevs) {
    $props = @()
    try { $props = @(Get-PnpDeviceProperty -InstanceId $g.InstanceId -ErrorAction Stop) } catch { }
    $link = Get-PciLinkInfo $props
    Add-Raw ((Txt "PCIe 속성: " "PCIe properties: ") + $g.FriendlyName) (Get-PciRawText $props)
    if (-not $link.MaxWidth -or -not $link.CurWidth) { continue }

    $cw = [int]$link.CurWidth; $mw = [int]$link.MaxWidth
    $cs = [int]$link.CurSpeed; $ms = [int]$link.MaxSpeed
    $item  = ("PCIe 연결: {0}" -f $g.FriendlyName)
    $found = ((Txt "현재 x{0} (PCIe {1}.0) / 최대 x{2} (PCIe {3}.0)" "now x{0} (PCIe {1}.0) / max x{2} (PCIe {3}.0)") -f $cw, $cs, $mw, $ms)

    # 이 PC(메인보드·CPU)가 지원하는 최대 세대
    $sysGen = $null
    if ($NvSmi -and $NvSmi.GenMax -gt 0 -and [string]$g.FriendlyName -match 'NVIDIA') { $sysGen = [int]$NvSmi.GenMax }
    elseif ($null -ne $Platform.CpuGen) { $sysGen = [int]$Platform.CpuGen }
    $effGen = $ms
    if ($sysGen -and $sysGen -lt $effGen) { $effGen = $sysGen }
    $genNote = ''
    if ($sysGen -and $ms -gt $sysGen) {
      $genNote = ((Txt " 이 PC(메인보드·CPU)는 PCIe {0}.0까지 지원해서 그래픽카드도 {0}.0으로 동작합니다. 메인보드 한계라 정상이며, 성능 차이는 대부분 작습니다." " This PC (motherboard/CPU) supports up to PCIe {0}.0, so the graphics card also runs at {0}.0. This is a motherboard limit and normal; the performance difference is usually small.") -f $sysGen)
    } elseif ($cs -gt 0 -and $ms -gt 0 -and $cs -lt $ms) {
      $genNote = (Txt ' 지금 PCIe 세대가 낮게 보이는 것은 그래픽카드가 쉬고 있을 때 절전하는 정상 동작입니다.' ' The low PCIe generation shown now is normal power saving while the graphics card is idle.')
    }

    if ($cw -lt $mw) {
      if ($IsLaptop) {
        Add-Result $cat $item $S_WARN ($found + (Txt '. 노트북은 설계상 낮은 배속으로 연결된 경우가 많아 문제가 아닐 수 있습니다.' '. Laptops are often designed with fewer lanes, so this may not be a problem.')) ''
        continue
      }
      $sharers = Find-LaneSharers $g
      if ($sharers -and $sharers.Count -gt 0) {
        $names = @($sharers | ForEach-Object { Get-PciDeviceLabel $_ } | Sort-Object -Unique)
        foreach ($s in $sharers) { $script:GpuLaneSharers[[string]$s.InstanceId] = [string]$g.FriendlyName }
        $msg = ((Txt "그래픽카드 슬롯의 레인을 '{0}'와(과) 나눠 쓰고 있어 x{1}로 동작합니다 (두 번째 긴 슬롯에 꽂힌 장치로 추정). {2}." "The graphics card slot shares lanes with '{0}', so it runs at x{1} (probably a device in the second long slot). {2}.") -f ($names -join "', '"), $cw, $found)
        if ($effGen -ge 4 -and $cw -ge 8) {
          Add-Result $cat $item $S_INFO ($msg + (Txt ' PCIe 4.0 이상에서 x8은 3.0 x16과 속도가 같아 손해가 거의 없습니다.' ' On PCIe 4.0 or newer, x8 is as fast as 3.0 x16, so there is almost no loss.')) ''
        } else {
          $chipNote = ''
          if ($null -ne $Platform.ChipGen) { $chipNote = ((Txt " (이 메인보드의 칩셋 쪽 슬롯은 PCIe {0}.0까지)" " (this motherboard's chipset-side slots go up to PCIe {0}.0)") -f $Platform.ChipGen) }
          $adv = ((Txt "PCIe {0}.0 x{1}은 이 그래픽카드 성능을 게임에 따라 몇 % 정도 깎을 수 있습니다(대부분 크지는 않음). 선택지는 두 가지입니다. ① 그 장치를 칩셋 쪽 슬롯(보통 맨 아래 긴 슬롯)으로 옮기면 그래픽카드는 x16이 되지만, 옮긴 장치는 느려집니다{2}. ② 지금처럼 두면 그 장치의 속도가 유지됩니다. 옮길 때는 PC를 끄고 전원 케이블을 뽑은 뒤 작업하세요." "PCIe {0}.0 x{1} can cost this graphics card a few percent in some games (usually not much). There are two choices. ① Move that device to a chipset-side slot (usually the lowest long slot): the graphics card gets x16, but the moved device becomes slower{2}. ② Leave it as it is: that device keeps its speed. Before moving anything, turn the PC off and unplug the power cable.") -f $effGen, $cw, $chipNote)
          Add-Result $cat $item $S_WARN $msg $adv
        }
      } else {
        Add-Result $cat $item $S_BAD ((Txt "그래픽카드가 최대 x{0}을 지원하는데 x{1}로만 연결되어 있습니다. {2}." "The graphics card supports up to x{0} but is connected at only x{1}. {2}.") -f $mw, $cw, $found) (Txt '두 번째 긴 슬롯에 다른 카드(SSD 연장 보드·랜카드·캡처보드 등)가 꽂혀 있으면 많은 메인보드에서 첫 슬롯이 x8로 줄어듭니다. 그런 카드가 없다면 PC 전원을 끄고 그래픽카드를 맨 위의 긴 슬롯(CPU와 가장 가까운 x16 슬롯)에 끝까지 다시 꽂아 보세요. 일부 메인보드는 특정 M.2 슬롯에 SSD를 꽂아도 그래픽카드 슬롯이 x8로 줄어드니 설명서도 확인하세요.' 'If another card (SSD adapter, network card, capture card, etc.) is in the second long slot, many motherboards reduce the first slot to x8. If there is no such card, turn the PC off and reseat the graphics card fully in the top long slot (the x16 slot closest to the CPU). On some motherboards, an SSD in certain M.2 slots also reduces the graphics card slot to x8, so check the manual too.')
      }
    } else {
      Add-Result $cat $item $S_OK ((Txt "정상 배속으로 연결됨. " "Connected at full width. ") + $found + '.' + $genNote) ''
    }
  }

  # --- Resizable BAR (NVIDIA) ---
  if ($bar1) {
    $item = 'Resizable BAR'
    $nvName = ''
    if ($NvSmi) { $nvName = $NvSmi.Name }
    $supports = Test-NvGamingRtx $nvName '345'
    if ($bar1 -gt 256) {
      Add-Result $cat $item $S_OK ((Txt "켜짐 ({0}, BAR1 {1} MiB)" "On ({0}, BAR1 {1} MiB)") -f $nvName, $bar1) ''
    } elseif ($supports -and -not $IsLaptop) {
      Add-Result $cat $item $S_WARN ((Txt "꺼짐 ({0}, BAR1 {1} MiB)" "Off ({0}, BAR1 {1} MiB)") -f $nvName, $bar1) ((Txt "BIOS에서 'Above 4G Decoding'과 'Re-Size BAR Support'를 켜세요. 윈도우가 UEFI 모드로 설치되어 있고 CSM이 꺼져 있어야 합니다. 게임에 따라 몇 % 정도 좋아질 수 있습니다." "Turn on 'Above 4G Decoding' and 'Re-Size BAR Support' in the BIOS. Windows must be installed in UEFI mode with CSM off. Some games gain a few percent.") + $BiosTail)
    } else {
      Add-Result $cat $item $S_INFO ((Txt "꺼짐 ({0}). 이 기기에서는 지원하지 않거나 설정할 수 없는 경우가 많습니다." "Off ({0}). This device often does not support it or does not let you set it.") -f $nvName) ''
    }
  }
}

# ============================================================
# 5. 저장장치
# ============================================================
function Get-DriveMedia([string]$Letter) {
  try {
    $part = Get-Partition -DriveLetter $Letter -ErrorAction Stop | Select-Object -First 1
    $k = [string]$part.DiskNumber
    if ($DiskMap.ContainsKey($k)) { return $DiskMap[$k].Media }
  } catch { }
  return ''
}

function Get-SteamLibraries {
  $steam = $null
  try { $steam = [string](Get-ItemProperty 'HKCU:\Software\Valve\Steam' -Name 'SteamPath' -ErrorAction Stop).SteamPath } catch { }
  if (-not $steam) {
    try { $steam = [string](Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -Name 'InstallPath' -ErrorAction Stop).InstallPath } catch { }
  }
  if (-not $steam) { return $null }
  $steam = $steam -replace '/', '\'
  $libs = New-Object System.Collections.Generic.List[string]
  $libs.Add($steam)
  $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
  if (Test-Path -LiteralPath $vdf) {
    try {
      $txt = [System.IO.File]::ReadAllText($vdf)
      foreach ($m in [regex]::Matches($txt, '"(?:path|\d+)"\s+"([A-Za-z]:[^"]*)"')) {
        $lp = $m.Groups[1].Value -replace '\\\\', '\'
        if (-not ($libs -contains $lp)) { $libs.Add($lp) }
      }
    } catch { }
  }
  $out = @()
  foreach ($l in $libs) {
    if ($l -notmatch '^[A-Za-z]:') { continue }
    $cnt = 0
    try { $cnt = @(Get-ChildItem -LiteralPath (Join-Path $l 'steamapps') -Filter 'appmanifest_*.acf' -File -ErrorAction Stop).Count } catch { }
    $out += [pscustomobject]@{ Drive = $l.Substring(0, 1).ToUpper(); Count = $cnt }
  }
  return ,$out
}

function Invoke-SteamCheck([string]$Cat) {
  $libs = Get-SteamLibraries
  if ($null -eq $libs) { return }
  $byDrive = @($libs | Group-Object Drive | ForEach-Object { [pscustomobject]@{ Drive = $_.Name; Count = ($_.Group | Measure-Object -Property Count -Sum).Sum } } | Where-Object { $_.Count -gt 0 })
  $total = ($byDrive | Measure-Object -Property Count -Sum).Sum
  if (-not $total) { return }
  $parts = @()
  $onHdd = 0
  foreach ($b in $byDrive) {
    $media = Get-DriveMedia $b.Drive
    $mt = $media
    if (-not $mt -or $mt -eq 'Unspecified') { $mt = (Txt '종류 모름' 'unknown type') }
    $parts += ((Txt "{0}: {1}개({2})" "{0}: {1} games ({2})") -f $b.Drive, $b.Count, $mt)
    if ($media -eq 'HDD') { $onHdd += $b.Count }
  }
  Add-Raw (Txt '스팀 라이브러리 (드라이브만)' 'Steam libraries (drives only)') ($parts -join ', ')
  $found = ((Txt "스팀 게임 {0}개 — {1}" "{0} Steam games — {1}") -f $total, ($parts -join ', '))
  if ($onHdd -gt 0) {
    Add-Result $Cat '스팀 게임 위치' $S_WARN ((Txt "{0}. 그중 {1}개가 하드디스크(HDD)에 있습니다." "{0}. {1} of them are on a hard disk (HDD).") -f $found, $onHdd) (Txt "하드디스크에 있는 게임은 로딩이 길고, 최신 게임 중에는 SSD가 필수인 경우도 있습니다. 자주 하는 게임은 스팀 → 라이브러리 → 게임 우클릭 → 속성 → [설치된 파일] → '설치 폴더 이동'으로 SSD 드라이브로 옮길 수 있습니다(다시 다운로드할 필요 없음)." "Games on a hard disk load slowly, and some new games require an SSD. You can move games you play often to an SSD with Steam → Library → right-click the game → Properties → [Installed Files] → 'Move install folder' (no need to download again).")
  } else {
    Add-Result $Cat '스팀 게임 위치' $S_OK ($found + (Txt '. 하드디스크에 있는 게임은 없습니다.' '. No games are on a hard disk.')) ''
  }
}

function Invoke-StorageCheck {
  $cat = '저장장치(SSD/HDD)'
  $pdisks = @()
  try { $pdisks = @(Get-PhysicalDisk -ErrorAction Stop) } catch { Add-Raw (Txt 'Get-PhysicalDisk 오류' 'Get-PhysicalDisk error') $_.Exception.Message }
  $cDisk = $null
  $script:SystemDiskMedia = ''
  $sysLetter = 'C'
  if ([string]$env:SystemDrive -match '^([A-Za-z]):') { $sysLetter = $Matches[1].ToUpper() }
  try { $cDisk = (Get-Partition -DriveLetter $sysLetter -ErrorAction Stop).DiskNumber } catch { }

  $hasSsd = $false
  $raw = @()
  foreach ($d in $pdisks) {
    $media  = Convert-MediaType $d.MediaType
    $bus    = Convert-BusType $d.BusType
    $health = Convert-Health $d.HealthStatus
    $sizeGB = [math]::Round([double]$d.Size / 1GB)
    if ($media -eq 'SSD' -or $bus -eq 'NVMe') { $hasSsd = $true }
    $mapMedia = $media
    if ($bus -eq 'NVMe') { $mapMedia = 'SSD' }
    $script:DiskMap[[string]$d.DeviceId] = @{ Media = $mapMedia; Bus = $bus; Name = ([string]$d.FriendlyName).Trim() }
    $isSystem = ($null -ne $cDisk -and [string]$d.DeviceId -eq [string]$cDisk)
    if ($isSystem -and ($mapMedia -eq 'SSD' -or $mapMedia -eq 'HDD')) { $script:SystemDiskMedia = $mapMedia }

    $rel = $null
    if ($IsAdmin) { try { $rel = $d | Get-StorageReliabilityCounter -ErrorAction Stop } catch { } }

    $item  = ("{0} ({1}GB, {2} {3})" -f ([string]$d.FriendlyName).Trim(), $sizeGB, $bus, $media)
    $parts = @((Txt "상태: " "Health: ") + (Convert-HealthKo $health))
    $wear  = $null
    $hours = $null
    $uncErr = [int64]0
    if ($rel) {
      foreach ($ue in @($rel.ReadErrorsUncorrected, $rel.WriteErrorsUncorrected)) { if ($null -ne $ue -and [int64]$ue -gt 0) { $uncErr += [int64]$ue } }
    }
    if ($uncErr -gt 0) { $parts += ((Txt "고치지 못한 읽기·쓰기 오류 {0}회" "{0} uncorrected read/write errors") -f $uncErr) }
    if ($rel) {
      if ($null -ne $rel.Wear -and ($bus -eq 'NVMe' -or [int]$rel.Wear -gt 0)) { $wear = [int]$rel.Wear; $parts += ((Txt "수명 사용량 {0}%" "{0}% of life used") -f $wear) }
      if ($rel.Temperature) { $parts += ((Txt "온도 {0}°C" "temperature {0}°C") -f $rel.Temperature) }
      if ($rel.PowerOnHours) {
        $hours = [int64]$rel.PowerOnHours
        $parts += ((Txt "사용 시간 {0}시간(약 {1}년)" "{0} hours in use (about {1} years)") -f $hours, [math]::Round($hours / 8760.0, 1))
      }
    } elseif (-not $IsAdmin) {
      $parts += (Txt '수명·온도는 관리자 권한이 있어야 확인 가능' 'life and temperature need administrator rights to check')
    }
    if ($isSystem) { $parts += ((Txt "윈도우 설치 드라이브({0}:)" "Windows drive ({0}:)") -f $sysLetter) }
    $found = ($parts -join ', ')

    $raw += ("{0} | bus={1} media={2} health={3} size={4}GB wear={5} temp={6} hours={7} system={8}" -f `
        $d.FriendlyName, $bus, $media, $health, $sizeGB, $(if ($rel) { $rel.Wear } else { '' }), $(if ($rel) { $rel.Temperature } else { '' }), $(if ($rel) { $rel.PowerOnHours } else { '' }), $isSystem)

    if ($uncErr -gt 0) { $raw[$raw.Count - 1] += (" uncorrected={0}" -f $uncErr) }
    if ($health -eq 'Unhealthy') {
      Add-Result $cat $item $S_BAD $found (Txt '디스크 상태가 나쁩니다. 중요한 자료를 바로 백업하고 교체를 검토하세요.' 'The disk is in bad health. Back up important data right away and consider replacing it.')
    } elseif ($health -eq 'Warning') {
      Add-Result $cat $item $S_WARN $found (Txt '디스크에 이상 징후가 있습니다. 중요한 자료를 백업해 두세요.' 'The disk shows warning signs. Back up important data.')
    } elseif ($uncErr -gt 0) {
      Add-Result $cat $item $S_WARN $found (Txt '디스크가 스스로 고치지 못한 읽기·쓰기 오류를 기록했습니다. 아직 상태가 "좋음"이어도 고장의 초기 신호일 수 있으니 이 디스크의 중요한 자료를 바로 다른 곳에 백업해 두세요.' 'The disk recorded read/write errors it could not fix itself. Even if its health is still "Good", this can be an early sign of failure, so back up the important data on this disk elsewhere right away.')
    } elseif ($null -ne $wear -and $wear -ge 90) {
      Add-Result $cat $item $S_BAD $found (Txt 'SSD 수명을 거의 다 썼습니다. 자료를 백업하고 교체를 준비하세요.' 'The SSD is almost worn out. Back up your data and prepare to replace it.')
    } elseif ($null -ne $wear -and $wear -ge 70) {
      Add-Result $cat $item $S_WARN $found (Txt 'SSD 수명을 많이 썼습니다. 자료를 백업해 두고 교체 시기를 미리 생각해 두세요.' 'The SSD has used much of its life. Back up your data and plan a replacement in advance.')
    } elseif ($isSystem -and $media -eq 'HDD') {
      Add-Result $cat $item $S_WARN ($found + (Txt '. 윈도우가 하드디스크(HDD)에 설치되어 있습니다.' '. Windows is installed on a hard disk (HDD).')) (Txt '윈도우를 SSD로 옮기면 부팅·프로그램 실행 속도가 크게 빨라집니다.' 'Moving Windows to an SSD makes booting and starting programs much faster.')
    } elseif ($null -ne $hours -and $hours -gt 50000) {
      Add-Result $cat $item $S_INFO ($found + (Txt '. 오래 사용한 디스크입니다.' '. This disk has been used for a long time.')) (Txt '지금 고장 징후는 없지만 오래 쓴 디스크는 예고 없이 고장 날 수 있습니다. 이 디스크에 있는 중요한 자료(사진·문서 등)는 다른 곳에도 백업해 두세요.' 'There are no signs of failure now, but old disks can fail without warning. Back up important data on this disk (photos, documents, etc.) elsewhere too.')
    } else {
      Add-Result $cat $item $S_OK $found ''
    }
  }
  Add-Raw (Txt '저장장치' 'Storage') ($raw -join "`n")

  # --- NVMe SSD PCIe 배속 ---
  $nvmeCtrls = @($PciDevices | Where-Object { (@($_.CompatibleID) -join ' ') -match 'CC_010802' })
  $cpuGen  = $Platform.CpuGen
  $chipGen = $Platform.ChipGen
  foreach ($c in $nvmeCtrls) {
    $props = @()
    try { $props = @(Get-PnpDeviceProperty -InstanceId $c.InstanceId -ErrorAction Stop) } catch { }
    $link = Get-PciLinkInfo $props
    $diskName = ''
    try { $diskName = [string](Get-NvmeDiskName $c $props) } catch { }
    $rawHead = (Txt "PCIe 속성: " "PCIe properties: ") + $c.FriendlyName
    if ($diskName -and $diskName -ne [string]$c.FriendlyName) { $rawHead += (" ({0})" -f $diskName) }
    Add-Raw $rawHead (Get-PciRawText $props)
    if (-not $diskName) { $diskName = [string]$c.FriendlyName }
    if (-not $link.MaxWidth -or -not $link.CurWidth) { continue }

    $cw = [int]$link.CurWidth; $mw = [int]$link.MaxWidth
    $cs = [int]$link.CurSpeed; $ms = [int]$link.MaxSpeed
    $item  = ("SSD PCIe 연결: {0}" -f $diskName)
    $found = ((Txt "현재 x{0} (PCIe {1}.0) / 최대 x{2} (PCIe {3}.0), 이론상 최대 약 {4}GB/s" "now x{0} (PCIe {1}.0) / max x{2} (PCIe {3}.0), theoretical max about {4}GB/s") -f $cw, $cs, $mw, $ms, (Get-PcieBandwidth $cs $cw))
    $shareNote = ''
    if ($GpuLaneSharers.ContainsKey([string]$c.InstanceId)) { $shareNote = (Txt ' 그래픽카드와 레인을 나눠 쓰는 슬롯(두 번째 긴 슬롯의 연장 보드 등)에 있습니다(추정).' ' It is in a slot that shares lanes with the graphics card (e.g. an adapter in the second long slot) (estimated).') }
    $onChip = ($null -ne $chipGen -and $null -ne $cpuGen -and $chipGen -lt $cpuGen -and $cs -eq $chipGen -and $cs -lt $ms)

    if ($cw -lt $mw) {
      if ($onChip) {
        Add-Result $cat $item $S_WARN ((Txt "SSD가 x{0}을 지원하는데 x{1}로만 연결되어 있습니다. 칩셋 쪽 슬롯(PCIe {2}.0)에 꽂혀 있는 것으로 보입니다. {3}.{4}" "The SSD supports x{0} but is connected at only x{1}. It seems to be in a chipset-side slot (PCIe {2}.0). {3}.{4}") -f $mw, $cw, $chipGen, $found, $shareNote) ((Txt '칩셋 쪽 아래 슬롯은 기본값이 x2일 수 있습니다. BIOS에 이 슬롯의 대역폭을 x4로 바꾸는 설정(예: ASUS는 PCIEX16_3 Bandwidth)이 있는 보드도 있는데, 바꾸면 작은 x1 슬롯 일부가 꺼질 수 있으니 메인보드 설명서를 확인하세요. 게임 로딩 체감 차이는 대부분 크지 않습니다.' 'Chipset-side lower slots may default to x2. Some boards have a BIOS setting to change this slot to x4 (e.g. PCIEX16_3 Bandwidth on ASUS), but that may turn off some small x1 slots, so check the motherboard manual. The difference in game loading is usually small.') + $BiosTail)
      } else {
        Add-Result $cat $item $S_WARN ((Txt "SSD가 최대 x{0}을 지원하는데 x{1}로만 연결되어 있습니다. {2}.{3}" "The SSD supports up to x{0} but is connected at only x{1}. {2}.{3}") -f $mw, $cw, $found, $shareNote) (Txt '이 M.2 슬롯(또는 연장 보드를 꽂은 슬롯)이 설계상 레인이 적을 수 있습니다. 다른 M.2 슬롯(보통 CPU와 가까운 첫 번째 슬롯)이 비어 있다면 옮겼을 때 최대 속도가 나올 수 있습니다. 메인보드 설명서를 확인하세요.' 'This M.2 slot (or the slot with the adapter) may have fewer lanes by design. If another M.2 slot (usually the first one near the CPU) is free, moving the SSD there may give full speed. Check the motherboard manual.')
      }
    } elseif ($cs -gt 0 -and $ms -gt 0 -and $cs -lt $ms) {
      if ($null -ne $cpuGen -and $cs -ge $cpuGen) {
        Add-Result $cat $item $S_INFO ((Txt "메인보드 한계(정상): 이 PC는 PCIe {0}.0까지라 {1}.0 SSD도 {0}.0으로 동작합니다. {2}.{3}" "Motherboard limit (normal): this PC supports up to PCIe {0}.0, so the {1}.0 SSD also runs at {0}.0. {2}.{3}") -f $cpuGen, $ms, $found, $shareNote) ''
      } elseif ($onChip) {
        Add-Result $cat $item $S_INFO ((Txt "칩셋 쪽 슬롯(PCIe {0}.0)에 연결되어 있습니다. {1}.{2}" "Connected to a chipset-side slot (PCIe {0}.0). {1}.{2}") -f $chipGen, $found, $shareNote) ((Txt "칩셋 쪽 슬롯은 PCIe {0}.0까지라 SSD가 최대 속도를 내지 못합니다. 그래픽카드 x16을 지키려고 일부러 이 슬롯에 꽂은 것이라면 정상적인 선택입니다. 게임 로딩 체감 차이는 대부분 크지 않습니다." "Chipset-side slots go up to PCIe {0}.0, so the SSD cannot reach its top speed. If you put it in this slot on purpose to keep the graphics card at x16, that is a sensible choice. The difference in game loading is usually small.") -f $chipGen)
      } else {
        Add-Result $cat $item $S_WARN ((Txt "SSD는 PCIe {0}.0을 지원하지만 {1}.0으로 연결되어 있습니다. {2}.{3}" "The SSD supports PCIe {0}.0 but is connected at {1}.0. {2}.{3}") -f $ms, $cs, $found, $shareNote) (Txt '이 M.2 슬롯이나 메인보드가 낮은 세대만 지원할 수 있습니다. 일상 사용 체감 차이는 크지 않지만, 더 빠른 세대를 지원하는 M.2 슬롯이 있다면 옮겨 보세요.' 'This M.2 slot or the motherboard may support only an older generation. The difference in daily use is small, but if there is an M.2 slot that supports a faster generation, try moving it there.')
      }
    } else {
      Add-Result $cat $item $S_OK ((Txt "최대 속도로 연결됨. " "Connected at full speed. ") + $found + '.' + $shareNote) ''
    }
  }

  # --- 여유 공간 ---
  foreach ($v in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')) {
    if (-not $v.Size) { continue }
    $pct    = [math]::Round(100.0 * [double]$v.FreeSpace / [double]$v.Size)
    $freeGB = [math]::Round([double]$v.FreeSpace / 1GB)
    $item   = ("여유 공간 {0}" -f $v.DeviceID)
    $found  = ((Txt "{0}GB 남음 (전체의 {1}%)" "{0}GB free ({1}% of total)") -f $freeGB, $pct)
    $adv    = (Txt '여유 공간이 너무 적으면 SSD가 느려지고 윈도우 업데이트도 실패할 수 있습니다. 안 쓰는 게임·파일을 지우거나 [설정 → 시스템 → 저장소 → 임시 파일]을 정리하세요.' 'If free space is too low, the SSD slows down and Windows updates can fail. Delete unused games and files, or clean up [Settings → System → Storage → Temporary files].')
    if ($freeGB -lt 10 -or ($pct -lt 10 -and $freeGB -lt 100)) {
      Add-Result $cat $item $S_BAD $found $adv
    } elseif ($pct -lt 15 -and $freeGB -lt 150) {
      Add-Result $cat $item $S_WARN $found $adv
    } else {
      Add-Result $cat $item $S_OK $found ''
    }
  }

  # --- 스팀 게임 위치 ---
  try { Invoke-SteamCheck $cat } catch { Add-Raw (Txt '스팀 확인 오류' 'Steam check error') $_.Exception.Message }

  # --- TRIM ---
  if ($hasSsd) {
    try {
      $fs = (@(fsutil behavior query DisableDeleteNotify 2>&1) | ForEach-Object { [string]$_ }) -join "`n"
      Add-Raw 'fsutil DisableDeleteNotify' $fs
      $val = $null
      if ($fs -match 'NTFS\s+DisableDeleteNotify\s*=\s*(\d)') { $val = [int]$Matches[1] }
      elseif ($fs -match 'DisableDeleteNotify\s*=\s*(\d)') { $val = [int]$Matches[1] }
      if ($val -eq 0) {
        Add-Result $cat 'SSD TRIM' $S_OK (Txt '켜짐 (SSD 속도·수명 유지 기능이 정상 동작 중)' 'On (the feature that keeps SSD speed and life is working)') ''
      } elseif ($val -eq 1) {
        Add-Result $cat 'SSD TRIM' $S_BAD (Txt '꺼짐' 'Off') (Txt "SSD 속도를 유지해 주는 TRIM 기능이 꺼져 있습니다. 점검 뒤에 뜨는 고치기 창에서 켤 수 있습니다(관리자 권한 명령 프롬프트에서 'fsutil behavior set DisableDeleteNotify 0' 을 실행해도 됩니다)." "TRIM, which keeps the SSD fast, is turned off. You can turn it on in the fix window after the check (or run 'fsutil behavior set DisableDeleteNotify 0' in an administrator command prompt).")
        Add-Fix -Id 'trim-on' -Category $cat -Title (Txt 'SSD TRIM 켜기' 'Turn on SSD TRIM') -From (Txt '꺼짐' 'Off') -To (Txt '켜짐 (윈도우 기본값)' 'On (Windows default)') -Kind 'Trim' -Params @{} -Note (Txt 'SSD 속도·수명을 유지해 주는 TRIM 기능을 윈도우 기본값(켜짐)으로 되돌립니다.' 'Restores TRIM, which keeps the SSD fast and healthy, to the Windows default (on).') -Safe -NeedAdmin -System
      } elseif (-not $IsAdmin) {
        Add-Result $cat 'SSD TRIM' $S_NA (Txt '관리자 권한이 있어야 확인할 수 있습니다.' 'Needs administrator rights to check.') ''
      } else {
        Add-Result $cat 'SSD TRIM' $S_NA (Txt '확인하지 못했습니다.' 'Could not check.') ''
      }
    } catch { }

    try {
      $t = Get-ScheduledTask -TaskPath '\Microsoft\Windows\Defrag\' -TaskName 'ScheduledDefrag' -ErrorAction Stop
      if ([string]$t.State -eq 'Disabled') {
        Add-Result $cat '드라이브 최적화 예약' $S_WARN (Txt '꺼져 있습니다.' 'Turned off.') (Txt "SSD에서는 이 예약 작업이 조각 모음이 아니라 TRIM(정리)을 해 주므로 켜 두는 게 좋습니다. 고치기 창에서 켜거나, 시작 메뉴에서 '드라이브 조각 모음 및 최적화'를 열고 [설정 변경]에서 '예약 실행'을 켜세요." "On an SSD this scheduled task runs TRIM (cleanup), not defragmentation, so it is best left on. Turn it on in the fix window, or open 'Defragment and Optimize Drives' from the Start menu and turn on 'Run on a schedule' in [Change settings].")
        Add-Fix -Id 'defrag-schedule' -Category $cat -Title (Txt '드라이브 최적화 예약 켜기' 'Turn on scheduled drive optimization') -From (Txt '꺼짐' 'Off') -To (Txt '켜짐 (윈도우 기본값)' 'On (Windows default)') -Kind 'Task' -Params @{ TaskPath = '\Microsoft\Windows\Defrag\'; TaskName = 'ScheduledDefrag' } -Note (Txt 'SSD는 TRIM 정리를, HDD는 조각 모음을 주기적으로 해 주는 윈도우 기본 예약 작업을 다시 켭니다.' 'Turns the default Windows scheduled task back on; it runs TRIM on SSDs and defragmentation on HDDs regularly.') -Safe -NeedAdmin -System
      } else {
        Add-Result $cat '드라이브 최적화 예약' $S_OK (Txt '켜짐 (SSD에는 조각 모음 대신 TRIM을 해 줍니다. 끄지 않는 게 좋습니다.)' 'On (runs TRIM instead of defragmentation on SSDs; best left on)') ''
      }
    } catch { }
  }
}

# ============================================================
# 6. 전원·게임 설정
# ============================================================
function Invoke-PowerGameCheck {
  $cat = '전원·게임 설정'

  # --- 전원 관리 옵션 ---
  $out = (@(powercfg /getactivescheme 2>$null) | ForEach-Object { [string]$_ }) -join ' '
  Add-Raw 'powercfg /getactivescheme' $out
  $guid = $null
  if ($out -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { $guid = $Matches[1].ToLower() }
  $pname = ''
  # 이름에 괄호가 들어간 직접 만든 옵션(예: '고성능 (게임용)')도 통째로 읽도록 GUID 뒤 첫 괄호부터 끝 괄호까지
  if ($out -match '[0-9a-fA-F]{12}\s*\((.+)\)\s*$') { $pname = $Matches[1] }
  $kind = 'custom'
  switch ($guid) {
    '381b4222-f694-41f0-9685-ff5bb260df2e' { $kind = 'balanced' }
    '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' { $kind = 'high' }
    'e9a42b02-d5df-448d-aa00-03f14749eb61' { $kind = 'ultimate' }
    'a1841308-3541-4fab-bc81-f71556f20b4a' { $kind = 'saver' }
  }

  $overlay = $null
  try {
    $pk = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' -ErrorAction Stop
    if ($OnAC) { $ov = [string]$pk.ActiveOverlayAcPowerScheme } else { $ov = [string]$pk.ActiveOverlayDcPowerScheme }
    switch ($ov.ToLower()) {
      'ded574b5-45a0-4f42-8737-46345c09c238' { $overlay = '최고 성능' }
      '961cc777-2547-4f9d-8174-7d86181b8a7a' { $overlay = '효율 우선' }
      default { $overlay = '균형' }
    }
    Add-Raw (Txt '전원 모드 오버레이' 'Power mode overlay') ("AC={0} DC={1}" -f $pk.ActiveOverlayAcPowerScheme, $pk.ActiveOverlayDcPowerScheme)
  } catch { }

  $planName = $pname
  # 영어 화면: 윈도우 기본 전원 관리 옵션은 영어 이름으로 (직접 만든 옵션은 이름 그대로)
  if ($script:UiLang -eq 'en' -and $pname -match '[가-힣]') {
    switch ($kind) { 'balanced' { $planName = 'Balanced' } 'high' { $planName = 'High performance' } 'ultimate' { $planName = 'Ultimate Performance' } 'saver' { $planName = 'Power saver' } }
    # 복사해서 만든 옵션도 이름이 윈도우 기본 이름 그대로면 영어로
    switch ($pname.Trim()) { '균형 조정' { $planName = 'Balanced' } '고성능' { $planName = 'High performance' } '최고의 성능' { $planName = 'Ultimate Performance' } '절전' { $planName = 'Power saver' } }
  }
  if (-not $planName) { $planName = $guid }
  $found = [string]$planName
  if ($overlay -and $kind -eq 'balanced') { $found += ((Txt ", 전원 모드: {0}" ", power mode: {0}") -f (Tk $overlay)) }
  $item = '전원 관리 옵션'

  if (-not $guid) {
    Add-Result $cat $item $S_NA (Txt '전원 관리 옵션을 읽지 못했습니다.' 'Could not read the power plan.') ''
  } elseif ($IsLaptop) {
    if ($OnAC) { $found += (Txt ' (전원 어댑터 연결 중)' ' (on AC power)') } else { $found += (Txt ' (배터리 사용 중)' ' (on battery)') }
    Add-Result $cat $item $S_INFO $found (Txt '게임할 때는 전원 어댑터를 꽂고 [설정 → 시스템 → 전원]에서 전원 모드를 "최고 성능"으로 두면 좋습니다. 배터리로 쓸 때는 절약 설정이 정상입니다.' 'For gaming, plug in the power adapter and set the power mode to "Best performance" in [Settings → System → Power]. Power-saving settings are normal on battery.')
  } elseif ($kind -eq 'saver') {
    Add-Result $cat $item $S_BAD ($found + (Txt '. 절전 모드라 성능이 제한됩니다.' '. Power saver limits performance.')) (Txt '제어판 → 전원 옵션에서 "균형 조정"으로 바꾸세요. 고치기 창에서 바로 바꿀 수도 있습니다.' 'Change it to "Balanced" in Control Panel → Power Options. You can also change it right away in the fix window.')
    Add-Fix -Id 'power-balanced' -Category $cat -Title (Txt "전원 관리 옵션을 '균형 조정'으로" "Set the power plan to 'Balanced'") -From $planName -To (Txt '균형 조정 (윈도우 기본값)' 'Balanced (Windows default)') -Kind 'PowerPlan' -Params @{ Guid = $PowerGuidBalanced } -Note (Txt '절전 모드는 CPU 성능을 제한합니다. 윈도우 기본값인 균형 조정으로 바꿉니다. 균형 조정도 게임할 때는 성능을 충분히 냅니다.' 'Power saver limits CPU performance. Changes it to Balanced, the Windows default. Balanced gives full performance when gaming.') -Safe -System
  } elseif ($IsDualCcdX3D -and ($kind -eq 'high' -or $kind -eq 'ultimate')) {
    Add-Result $cat $item $S_WARN ($found + ((Txt ". 이 CPU({0})는 AMD가 '균형 조정'을 권장합니다." ". AMD recommends 'Balanced' for this CPU ({0}).") -f $CpuName)) (Txt "고성능 계열 전원 옵션은 게임을 3D V-캐시가 있는 코어로 몰아주는 기능(코어 파킹)을 방해할 수 있습니다. 제어판 → 전원 옵션에서 '균형 조정'으로 바꾸고, AMD 칩셋 드라이버가 최신인지 확인하세요." "High-performance power plans can interfere with the feature that steers games to the cores with 3D V-Cache (core parking). Change it to 'Balanced' in Control Panel → Power Options, and make sure the AMD chipset driver is up to date.")
    Add-Fix -Id 'power-balanced' -Category $cat -Title (Txt "전원 관리 옵션을 '균형 조정'으로" "Set the power plan to 'Balanced'") -From $planName -To (Txt '균형 조정' 'Balanced') -Kind 'PowerPlan' -Params @{ Guid = $PowerGuidBalanced } -Note ((Txt "이 CPU({0})는 AMD가 '균형 조정'을 권장합니다. 일부러 고성능을 고른 것이라면 그대로 두셔도 됩니다." "AMD recommends 'Balanced' for this CPU ({0}). If you chose high performance on purpose, you can leave it.") -f $CpuName) -System
  } elseif ($kind -eq 'balanced' -and $overlay -eq '효율 우선') {
    Add-Result $cat $item $S_WARN ($found + (Txt '. 효율 우선이라 성능이 조금 제한될 수 있습니다.' '. "Best power efficiency" mode may limit performance a little.')) (Txt '[설정 → 시스템 → 전원]에서 전원 모드를 "균형" 또는 "최고 성능"으로 바꾸세요.' 'Change the power mode to "Balanced" or "Best performance" in [Settings → System → Power].')
  } elseif ($kind -eq 'balanced') {
    $msg = $found + (Txt '. 대부분의 데스크톱에 충분한 설정입니다.' '. This is enough for most desktops.')
    if ($IsDualCcdX3D) { $msg = $found + (Txt '. 이 CPU에 권장되는 설정입니다.' '. This is the recommended setting for this CPU.') }
    Add-Result $cat $item $S_OK $msg ''
  } else {
    Add-Result $cat $item $S_OK $found ''
  }

  # --- 게임 모드 ---
  $gm = $null
  try { $gm = (Get-ItemProperty 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled' -ErrorAction Stop).AutoGameModeEnabled } catch { }
  if ($null -eq $gm) {
    Add-Result $cat '게임 모드' $S_OK (Txt '켜짐 (기본값)' 'On (default)') ''
  } elseif ([int]$gm -eq 1) {
    Add-Result $cat '게임 모드' $S_OK (Txt '켜짐' 'On') ''
  } else {
    Add-Result $cat '게임 모드' $S_WARN (Txt '꺼짐' 'Off') (Txt '[설정 → 게임 → 게임 모드]에서 켤 수 있습니다. 게임 중 윈도우 업데이트 같은 백그라운드 작업을 줄여 줍니다.' 'You can turn it on in [Settings → Gaming → Game Mode]. It reduces background work such as Windows Update during games.')
    Add-Fix -Id 'gamemode-on' -Category $cat -Title (Txt '게임 모드 켜기' 'Turn on Game Mode') -From (Txt '꺼짐' 'Off') -To (Txt '켜짐 (윈도우 기본값)' 'On (Windows default)') -Kind 'Reg' -Params @{ Ops = @(@{ Path = 'HKCU:\Software\Microsoft\GameBar'; Name = 'AutoGameModeEnabled'; Type = 'DWord'; Value = 1 }) } -Note (Txt '게임 중에 윈도우 업데이트 같은 백그라운드 작업을 줄여 주는 윈도우 기본 기능을 다시 켭니다.' 'Turns the default Windows feature back on that reduces background work such as Windows Update during games.') -Safe -UsesHkcu
  }

  # --- Xbox 백그라운드 녹화 ---
  $hist = $null
  try { $hist = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'HistoricalCaptureEnabled' -ErrorAction Stop).HistoricalCaptureEnabled } catch { }
  if ($null -ne $hist -and [int]$hist -eq 1) {
    Add-Result $cat 'Xbox 백그라운드 녹화' $S_WARN (Txt '켜짐 (게임 중 항상 화면을 녹화해 두는 기능)' 'On (always records the screen in the background during games)') (Txt "녹화 기능을 쓰지 않는다면 끄는 게 좋습니다. 게임 중 계속 녹화하느라 성능이 조금 떨어질 수 있습니다. [설정 → 게임 → 캡처]에서 '발생한 상황 녹화'(Record what happened)를 끄세요." "If you do not use recording, it is better to turn it off. Constant recording during games can lower performance a little. Turn off 'Record what happened' in [Settings → Gaming → Captures].")
    Add-Fix -Id 'xbox-history-off' -Category $cat -Title (Txt 'Xbox 백그라운드 녹화 끄기' 'Turn off Xbox background recording') -From (Txt '켜짐' 'On') -To (Txt '꺼짐' 'Off') -Kind 'Reg' -Params @{ Ops = @(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name = 'HistoricalCaptureEnabled'; Type = 'DWord'; Value = 0 }) } -Note (Txt '게임 중 항상 화면을 녹화해 두는 기능(발생한 상황 녹화)을 끕니다. 게임 장면을 자주 클립으로 저장한다면 고르지 마세요. 직접 녹화(Win+Alt+R)는 그대로 쓸 수 있습니다.' 'Turns off the feature that always records the screen during games (Record what happened). Do not choose this if you often save game clips. Manual recording (Win+Alt+R) still works.') -UsesHkcu
  } else {
    Add-Result $cat 'Xbox 백그라운드 녹화' $S_OK (Txt '꺼짐' 'Off') ''
  }

  # --- 하드웨어 가속 GPU 예약(HAGS) ---
  $hags = $null
  try { $hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode' -ErrorAction Stop).HwSchMode } catch { }
  $isRtx4050 = @($GpuNames | Where-Object { Test-NvGamingRtx ([string]$_) '45' }).Count -gt 0
  $hagsAdv = (Txt '[설정 → 시스템 → 디스플레이 → 그래픽]의 고급(기본) 그래픽 설정에서 "하드웨어 가속 GPU 예약"을 켤 수 있고, 재부팅해야 적용됩니다.' 'You can turn on "Hardware-accelerated GPU scheduling" under the advanced (default) graphics settings in [Settings → System → Display → Graphics]; it applies after a restart.')
  if ($null -ne $hags -and [int]$hags -eq 2) {
    Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_OK (Txt '켜짐' 'On') ''
  } elseif ($null -ne $hags -and [int]$hags -eq 1) {
    $hagsNote = (Txt '그래픽카드가 화면 작업 순서를 직접 관리하게 하는 윈도우 기능을 켭니다. PC를 다시 시작해야 적용되고, 드물게 특정 게임·프로그램에서 끊김이 생기면 되돌리세요.' 'Turns on the Windows feature that lets the graphics card manage its own work queue. It applies after a restart; undo it if a specific game or program starts to stutter (rare).')
    if ($isRtx4050) { $hagsNote = (Txt 'RTX 40·50 시리즈의 DLSS 프레임 생성을 쓰려면 필요합니다. ' 'Needed for DLSS Frame Generation on RTX 40/50 series. ') + $hagsNote }
    Add-Fix -Id 'hags-on' -Category $cat -Title (Txt '하드웨어 가속 GPU 예약(HAGS) 켜기' 'Turn on Hardware-accelerated GPU scheduling (HAGS)') -From (Txt '꺼짐' 'Off') -To (Txt '켜짐' 'On') -Kind 'Reg' -Params @{ Ops = @(@{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; Name = 'HwSchMode'; Type = 'DWord'; Value = 2 }) } -Note $hagsNote -Reboot -NeedAdmin -System
    if ($isRtx4050) {
      Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_WARN (Txt '꺼짐' 'Off') ((Txt 'RTX 40·50 시리즈의 DLSS 프레임 생성을 쓰려면 켜야 합니다. ' 'Must be on to use DLSS Frame Generation on RTX 40/50 series. ') + $hagsAdv)
    } else {
      Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_INFO (Txt '꺼짐' 'Off') ((Txt '대부분의 게임에서 체감 차이는 작습니다. ' 'In most games the difference is small. ') + $hagsAdv)
    }
  } else {
    Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_INFO (Txt '기본값 (윈도우와 그래픽 드라이버가 결정)' 'Default (decided by Windows and the graphics driver)') ''
  }

  # --- 창 모드 게임 최적화 / 가변 주사율 (윈도우 11 22H2 이상) ---
  if ($WinBuild -ge 22621) {
    $dx = Get-DxUserSettings
    Add-Raw (Txt '그래픽 설정(DirectX)' 'Graphics settings (DirectX)') ("Exists={0} Value={1}" -f $dx.Exists, $dx.Raw)
    $swap = [string]$dx.Map['SwapEffectUpgradeEnable']
    $item = '창 모드 게임 최적화'
    if ($swap -eq '1') {
      Add-Result $cat $item $S_OK (Txt '켜짐' 'On') ''
    } else {
      if ($swap -eq '0') { $cur = (Txt '꺼짐' 'Off') } else { $cur = (Txt '기본값(꺼짐)' 'Default (off)') }
      Add-Result $cat $item $S_INFO $cur (Txt '창 모드·테두리 없는 창 모드로 하는 게임(DirectX 10·11)의 입력 지연을 줄이고 자동 HDR·가변 주사율을 쓸 수 있게 해 주는 윈도우 11 기능입니다. [설정 → 시스템 → 디스플레이 → 그래픽 → 고급(기본) 그래픽 설정]에서 켤 수 있고, 고치기 창에서도 켤 수 있습니다.' 'A Windows 11 feature that reduces input lag in games played in windowed or borderless mode (DirectX 10/11) and enables Auto HDR and variable refresh rate. You can turn it on in [Settings → System → Display → Graphics → Advanced (default) graphics settings], or in the fix window.')
      Add-Fix -Id 'dx-windowed-on' -Category $cat -Title (Txt '창 모드 게임 최적화 켜기' 'Turn on Optimizations for windowed games') -From $cur -To (Txt '켜짐' 'On') -Kind 'DxPref' -Params @{ Key = 'SwapEffectUpgradeEnable'; Value = '1' } -Note (Txt '창 모드·테두리 없는 창 모드 게임의 입력 지연을 줄여 주는 윈도우 11 공식 기능입니다. 게임을 다시 켜면 적용되고, 특정 게임에서 화면 문제가 생기면 되돌리세요.' 'An official Windows 11 feature that reduces input lag in windowed and borderless games. It applies when you restart the game; undo it if a game shows display problems.') -UsesHkcu
    }
    if ($MaxMonitorHz -gt 75) {
      $vrr = [string]$dx.Map['VRROptimizeEnable']
      $item = '가변 주사율(VRR) 최적화'
      if ($vrr -eq '1') {
        Add-Result $cat $item $S_OK (Txt '켜짐' 'On') ''
      } else {
        if ($vrr -eq '0') { $cur = (Txt '꺼짐' 'Off') } else { $cur = (Txt '기본값(꺼짐)' 'Default (off)') }
        Add-Result $cat $item $S_INFO $cur (Txt 'G-SYNC·FreeSync 모니터에서, 가변 주사율을 직접 지원하지 않는 DirectX 11 게임에도 가변 주사율을 쓰게 해 주는 윈도우 기능입니다. 모니터와 그래픽카드가 가변 주사율을 지원할 때만 의미가 있습니다.' 'A Windows feature for G-SYNC/FreeSync monitors that enables variable refresh rate even in DirectX 11 games that do not support it directly. It only matters if the monitor and graphics card support variable refresh rate.')
        Add-Fix -Id 'dx-vrr-on' -Category $cat -Title (Txt '가변 주사율(VRR) 최적화 켜기' 'Turn on Variable refresh rate (VRR) optimization') -From $cur -To (Txt '켜짐' 'On') -Kind 'DxPref' -Params @{ Key = 'VRROptimizeEnable'; Value = '1' } -Note (Txt 'G-SYNC·FreeSync 모니터일 때만 의미가 있습니다. 게임을 다시 켜면 적용되고, 로딩 화면 등에서 화면이 깜빡이면 되돌리세요.' 'Only matters for G-SYNC/FreeSync monitors. It applies when you restart the game; undo it if the screen flickers on loading screens etc.') -UsesHkcu
      }
    }
  }

  # --- 마우스 가속 ---
  $ms = $null
  try { $ms = [string](Get-ItemProperty 'HKCU:\Control Panel\Mouse' -Name 'MouseSpeed' -ErrorAction Stop).MouseSpeed } catch { }
  if ($ms -eq '1') {
    Add-Result $cat '마우스 가속(포인터 정확도 향상)' $S_INFO (Txt '켜짐' 'On') (Txt 'FPS 게임에서는 에임을 일정하게 하려고 끄는 사람이 많습니다(취향 문제). [설정 → 블루투스 및 장치 → 마우스 → 추가 마우스 설정 → 포인터 옵션]에서 바꿀 수 있습니다.' 'Many people turn it off in FPS games for consistent aim (a matter of taste). You can change it in [Settings → Bluetooth & devices → Mouse → Additional mouse settings → Pointer Options].')
  } elseif ($ms -eq '0') {
    Add-Result $cat '마우스 가속(포인터 정확도 향상)' $S_INFO (Txt '꺼짐' 'Off') ''
  }
}

# ============================================================
# 7. 백그라운드 프로그램
# ============================================================
$KnownApps = @(
  @{ L = 'Armoury Crate(ASUS)';                 P = @('ArmouryCrate*', 'ArmourySocketServer', 'ArmourySwAgent', 'LightingService', 'AacAmbientLighting*') },
  @{ L = (Txt 'iCUE(커세어)' 'iCUE (Corsair)');                         P = @('iCUE*', 'Corsair.Service*', 'CorsairDeviceControlService*') },
  @{ L = 'Razer Synapse';                       P = @('Razer Synapse*', 'RazerCentral*', 'RzSynapse*') },
  @{ L = 'NZXT CAM';                            P = @('NZXT CAM*') },
  @{ L = 'MSI Center / Dragon Center';          P = @('MSI.CentralServer*', 'MSI_Central_Service*', 'MSI.Center*', 'Dragon Center*', 'MSI_Companion*') },
  @{ L = 'GIGABYTE Control Center / RGB Fusion'; P = @('GCC', 'GigabyteControlCenter*', 'RGBFusion*', 'GigabyteUpdateService*') },
  @{ L = 'Logitech G HUB';                      P = @('lghub*') },
  @{ L = 'SteelSeries GG';                      P = @('SteelSeriesGG*', 'SteelSeriesEngine*', 'SteelSeriesSonar*') },
  @{ L = 'SignalRGB';                           P = @('SignalRgb*') },
  @{ L = 'Lian Li L-Connect';                   P = @('L-Connect*') },
  @{ L = 'Wallpaper Engine';                    P = @('wallpaper32', 'wallpaper64', 'wallpaperservice32*') },
  @{ L = 'Overwolf';                            P = @('Overwolf*') },
  @{ L = 'MSI Afterburner / RTSS';              P = @('MSIAfterburner*', 'RTSS*', 'EncoderServer*') },
  @{ L = 'Discord';                             P = @('Discord') },
  @{ L = (Txt 'NVIDIA 오버레이' 'NVIDIA overlay');                     P = @('NVIDIA Overlay', 'NVIDIA Share'); NotStartup = $true; Tip = (Txt 'NVIDIA 오버레이는 [시작 앱]에서 끄는 것이 아니라, NVIDIA 앱(또는 GeForce Experience) 설정에서 "게임 내 오버레이"를 끄면 꺼집니다. 녹화·인스턴트 리플레이·성능 표시를 쓰지 않는다면 꺼도 됩니다.' 'The NVIDIA overlay is not turned off in [Startup apps]; turn off "In-game overlay" in the NVIDIA app (or GeForce Experience) settings. You can turn it off if you do not use recording, instant replay or the performance overlay.') }
)

# 은행·공공기관 사이트가 설치를 요구하는 보안 프로그램 (실행 중인 것만 보여 줌, 지우라고 강요하지 않음)
$KrSecApps = @(
  @{ L = 'IPinside LWS Agent';        P = @('I3GProc', 'I3GMainSvc') },
  @{ L = 'Veraport';                  P = @('veraport', 'veraport-x64') },
  @{ L = 'Delfino';                   P = @('delfino') },
  @{ L = 'WIZVERA Process Manager';   P = @('wpmsvc') },
  @{ L = 'MagicLine4NX';              P = @('MagicLine4NX', 'MagicLine4NXServices') },
  @{ L = 'INISAFE CrossWeb EX';       P = @('CrossEXService') },
  @{ L = 'AnySign4PC';                P = @('AnySign4PC') }
)

function Get-KrSecRunning($Names) {
  $out = @()
  foreach ($k in $KrSecApps) {
    $hit = $false
    foreach ($n in @($Names)) { if (@($k.P | Where-Object { [string]$n -eq $_ }).Count -gt 0) { $hit = $true; break } }
    if ($hit) { $out += $k.L }
  }
  return ,$out
}

# MagicLine4NX 1.0.0.1 ~ 1.0.0.26: 해킹에 실제로 악용된 취약점이 있는 버전 (AhnLab ASEC, 국가정보원 2023 경고)
function Test-MagicLineVulnerable([string]$Ver) {
  $v = $null
  if (-not [version]::TryParse(($Ver -replace ',', '.' -replace '\s', ''), [ref]$v)) { return $false }
  return ($v -ge [version]'1.0.0.1' -and $v -le [version]'1.0.0.26')
}

function Get-MagicLineVersion {
  $dirs = @()
  foreach ($pf in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) { if ($pf) { $dirs += (Join-Path $pf 'DreamSecurity\MagicLine4NX') } }
  foreach ($d in $dirs) {
    if (-not (Test-Path -LiteralPath $d)) { continue }
    foreach ($f in @(Get-ChildItem -LiteralPath $d -Filter 'MagicLine4NX*.exe' -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'Uninstall' } | Sort-Object Name)) {
      $fv = [string]$f.VersionInfo.FileVersion
      if ($fv) { return $fv }
    }
  }
  return $null
}

function Test-StartupApproved([string]$ApprovedKey, [string]$Name) {
  try {
    $v = (Get-ItemProperty -LiteralPath $ApprovedKey -Name $Name -ErrorAction Stop).$Name
    $b = [byte[]]$v
    if ($b -and $b.Length -gt 0 -and ($b[0] -band 1)) { return $false }
  } catch { }
  return $true
}

function Get-StartupEntries {
  $out = @()
  $skip = @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')
  $apBase = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
  $runKeys = @(
    @{ K = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';              A = ('HKCU:\' + $apBase + '\Run') },
    @{ K = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';              A = ('HKLM:\' + $apBase + '\Run') },
    @{ K = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run';  A = ('HKLM:\' + $apBase + '\Run32') }
  )
  foreach ($rk in $runKeys) {
    try {
      $props = Get-ItemProperty -LiteralPath $rk.K -ErrorAction Stop
      foreach ($pp in $props.PSObject.Properties) {
        if ($skip -contains $pp.Name) { continue }
        $out += [pscustomobject]@{ Name = ($pp.Name -replace '_[0-9A-Fa-f]{16,}$', ''); On = (Test-StartupApproved $rk.A $pp.Name); ApKey = $rk.A; ValueName = [string]$pp.Name }
      }
    } catch { }
  }
  foreach ($sf in @(@{ F = [Environment]::GetFolderPath('Startup'); A = ('HKCU:\' + $apBase + '\StartupFolder') }, @{ F = [Environment]::GetFolderPath('CommonStartup'); A = ('HKLM:\' + $apBase + '\StartupFolder') })) {
    if (-not $sf.F) { continue }
    try {
      foreach ($f in @(Get-ChildItem -LiteralPath $sf.F -File -ErrorAction Stop | Where-Object { $_.Name -ne 'desktop.ini' })) {
        $out += [pscustomobject]@{ Name = [IO.Path]::GetFileNameWithoutExtension($f.Name); On = (Test-StartupApproved $sf.A $f.Name); ApKey = $sf.A; ValueName = [string]$f.Name }
      }
    } catch { }
  }
  return ,$out
}

function Invoke-BackgroundCheck {
  $cat = '백그라운드 프로그램'

  # --- 3초 동안 CPU 사용량 측정 (프로그램 목록만 읽음) ---
  $snap = @{}
  foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
    try { if ($null -ne $p.TotalProcessorTime) { $snap[$p.Id] = $p.TotalProcessorTime.TotalMilliseconds } } catch { }
  }
  $sw = [Diagnostics.Stopwatch]::StartNew()
  Start-Sleep -Seconds 3
  $procs = @(Get-Process -ErrorAction SilentlyContinue)
  $elapsed = [math]::Max(1.0, $sw.Elapsed.TotalMilliseconds)
  $cores = [math]::Max(1, [Environment]::ProcessorCount)
  $rows = @()
  foreach ($p in $procs) {
    if ($p.Id -eq 0 -or $p.Id -eq $PID -or $p.ProcessName -eq 'Idle') { continue }
    $cpu = 0.0
    try {
      if ($snap.ContainsKey($p.Id) -and $null -ne $p.TotalProcessorTime) {
        $cpu = ($p.TotalProcessorTime.TotalMilliseconds - $snap[$p.Id]) / ($elapsed * $cores) * 100.0
      }
    } catch { }
    if ($cpu -lt 0) { $cpu = 0.0 }
    $rows += [pscustomobject]@{ Name = [string]$p.ProcessName; Cpu = $cpu; MemMB = ([double]$p.WorkingSet64 / 1MB) }
  }
  $byName = @($rows | Group-Object Name | ForEach-Object {
      [pscustomobject]@{
        Name  = $_.Name
        Cpu   = ($_.Group | Measure-Object -Property Cpu -Sum).Sum
        MemMB = ($_.Group | Measure-Object -Property MemMB -Sum).Sum
      } })

  # --- 알려진 상주 프로그램 ---
  $found = @()
  $heavy = $false
  $tips = @()
  $anyStartup = $false
  foreach ($k in $KnownApps) {
    $m = @($rows | Where-Object { $n = $_.Name; @($k.P | Where-Object { $n -like $_ }).Count -gt 0 })
    if ($m.Count -eq 0) { continue }
    $c  = ($m | Measure-Object -Property Cpu -Sum).Sum
    $mb = ($m | Measure-Object -Property MemMB -Sum).Sum
    if ($c -ge 2) { $heavy = $true }
    if ($k.Tip) { $tips += [string]$k.Tip }
    if (-not $k.NotStartup) { $anyStartup = $true }
    $found += ((Txt "{0}(램 약 {1}MB{2})" "{0} (RAM about {1}MB{2})") -f $k.L, [math]::Round($mb), $(if ($c -ge 1) { (", CPU {0}%" -f [math]::Round($c, 1)) } else { '' }))
  }
  $appAdv = ''
  if ($anyStartup) { $appAdv = (Txt '조명·팬·마우스 설정 등 필요한 기능을 쓰는 중이면 그대로 두세요. 쓰지 않는다면 작업 관리자(Ctrl+Shift+Esc) → [시작 앱]에서 "사용 안 함"으로 바꾸면 부팅이 빨라지고 메모리 여유가 생깁니다. ' 'If you use features like lighting, fans or mouse settings, leave it on. If not, setting it to "Disabled" in Task Manager (Ctrl+Shift+Esc) → [Startup apps] makes booting faster and frees memory. ') }
  if ($tips.Count) { $appAdv += ((@($tips | Select-Object -Unique)) -join ' ') + ' ' }
  $appAdv += (Txt '게임 화면 위에 뜨는 오버레이(Discord·NVIDIA·Steam 등)를 여러 개 함께 켜 두면 게임에 따라 끊김이 생길 수 있습니다.' 'Running several game overlays (Discord, NVIDIA, Steam, etc.) at the same time can cause stutter in some games.')
  if ($found.Count -eq 0) {
    Add-Result $cat '알려진 상주 프로그램' $S_OK (Txt '알려진 무거운 상주 프로그램(조명·주변기기 관리, 오버레이 등)이 실행 중이지 않습니다.' 'No known heavy background programs (lighting/peripheral tools, overlays, etc.) are running.') ''
  } elseif ($found.Count -ge 4 -or $heavy) {
    Add-Result $cat '알려진 상주 프로그램' $S_WARN ((Txt "{0}개 실행 중: {1}" "{0} running: {1}") -f $found.Count, ($found -join ', ')) $appAdv
  } else {
    Add-Result $cat '알려진 상주 프로그램' $S_INFO ((Txt "{0}개 실행 중: {1}" "{0} running: {1}") -f $found.Count, ($found -join ', ')) $appAdv
  }

  # --- 은행·공공기관 보안 프로그램 (정보) ---
  $kr = Get-KrSecRunning @($rows | ForEach-Object { $_.Name })
  if ($kr.Count -gt 0) {
    $krMb = [math]::Round([double](($rows | Where-Object { $n = $_.Name; @($KrSecApps | Where-Object { $_.P -contains $n }).Count -gt 0 } | Measure-Object -Property MemMB -Sum).Sum))
    Add-Result $cat '은행·공공기관 보안 프로그램' $S_INFO ((Txt "{0}개 실행 중: {1} (램 약 {2}MB)" "{0} running: {1} (RAM about {2}MB)") -f $kr.Count, ($kr -join ', '), $krMb) (Txt '은행·홈택스 같은 사이트가 설치하라고 한 프로그램들로, 켜 둔 채로 늘 실행됩니다. 필요한 프로그램이니 함부로 끄지 마세요. 그런 사이트를 거의 쓰지 않는다면 [설정 → 앱 → 설치된 앱]에서 지워도 되고, 나중에 사이트에 들어가면 다시 설치하라고 안내합니다.' 'Programs that sites such as Korean banks or Hometax asked you to install; they keep running all the time. They are needed for those sites, so do not just kill them. If you rarely use such sites, you can remove them in [Settings → Apps → Installed apps]; the site will ask you to install them again when you visit.')
  }

  # --- MagicLine4NX 취약 버전 (파일 버전만 읽음) ---
  $mlv = Get-MagicLineVersion
  if ($mlv) {
    Add-Raw 'MagicLine4NX' ("FileVersion={0}" -f $mlv)
    if (Test-MagicLineVulnerable $mlv) {
      Add-Result $cat 'MagicLine4NX 버전' $S_BAD ((Txt "{0} (해킹에 악용된 보안 취약점이 있는 버전 1.0.0.1~1.0.0.26)" "{0} (a version with a security hole that was exploited by hackers: 1.0.0.1-1.0.0.26)") -f $mlv) (Txt '은행·공공기관 공동인증서 프로그램(드림시큐리티)입니다. 이 버전은 해킹 조직이 실제로 악용해 국가정보원과 안랩이 2023년에 업데이트하거나 지우라고 경고했습니다. [설정 → 앱 → 설치된 앱]에서 MagicLine4NX를 지우세요. 필요하면 은행 사이트에 들어갈 때 최신 버전이 다시 설치됩니다.' 'A certificate program (DreamSecurity) used by Korean banks and government sites. This version was actually exploited by a hacking group, and in 2023 the National Intelligence Service and AhnLab warned users to update or remove it. Remove MagicLine4NX in [Settings → Apps → Installed apps]. If you need it, the latest version is installed again when you visit the bank site.')
      Add-Link -Id 'apps-installed' -Title (Txt '설치된 앱 열기' 'Open Installed apps') -Target 'ms-settings:appsfeatures' -Note (Txt 'MagicLine4NX 같은 프로그램을 지울 수 있는 윈도우 설정 화면입니다.' 'The Windows settings page where you can remove programs such as MagicLine4NX.')
    } else {
      Add-Result $cat 'MagicLine4NX 버전' $S_OK ((Txt "{0} (알려진 취약 버전 아님)" "{0} (not a known vulnerable version)") -f $mlv) ''
    }
  }

  # --- 지금 CPU 사용량 ---
  $ignore = @('WmiPrvSE', 'powershell', 'conhost', 'csc', 'cvtres')
  $avSelf = @('MsMpEng', 'MpDefenderCoreService', 'NisSrv')
  $rawCand = @($byName | Where-Object { $ignore -notcontains $_.Name })
  $cand = @($rawCand | Where-Object { $avSelf -notcontains $_.Name })
  $avCpu = [math]::Round([double](($rawCand | Where-Object { $avSelf -contains $_.Name } | Measure-Object -Property Cpu -Sum).Sum), 0)
  $totalCpu = [math]::Round((($cand | Measure-Object -Property Cpu -Sum).Sum), 0)
  $top = @($cand | Sort-Object Cpu -Descending | Select-Object -First 3 | Where-Object { $_.Cpu -ge 3 })
  $topText = (($top | ForEach-Object { "{0} {1}%" -f $_.Name, [math]::Round($_.Cpu) }) -join ', ')
  Add-Raw (Txt 'CPU 사용량 상위 (3초 측정)' 'Top CPU usage (3-second sample)') ((@($rawCand | Sort-Object Cpu -Descending | Select-Object -First 8 | ForEach-Object { "{0} {1:N1}% {2:N0}MB" -f $_.Name, $_.Cpu, $_.MemMB })) -join "`n")
  $f = ((Txt "약 {0}% (게임을 하지 않는 지금 3초 동안 측정)" "about {0}% (measured for 3 seconds now, while not gaming)") -f $totalCpu)
  if ($topText) { $f += ((Txt ". 많이 쓰는 프로그램: " ". Heavy programs: ") + $topText) }
  if ($avCpu -ge 3) { $f += ((Txt ". 윈도우 보안(백신) 검사 {0}%는 이 도구가 실행되면서 생긴 검사일 수 있어 판정에서 뺐습니다" ". Windows Security (antivirus) scanning at {0}% was left out of the judgment because it may be caused by running this tool") -f $avCpu) }
  if ($totalCpu -ge 40 -or @($top | Where-Object { $_.Cpu -ge 15 }).Count -gt 0) {
    Add-Result $cat '지금 CPU 사용량' $S_WARN $f (Txt '아무것도 안 하는데 CPU를 많이 쓰는 프로그램이 있으면 게임 중 끊김의 원인이 될 수 있습니다. 작업 관리자(Ctrl+Shift+Esc)에서 해당 프로그램이 무엇인지 확인하세요. 윈도우 업데이트나 백신 검사가 잠깐 돌고 있는 경우도 있으니, 몇 분 뒤 다시 실행해 같은지 보세요.' 'Programs using a lot of CPU while idle can cause stutter in games. Check what the program is in Task Manager (Ctrl+Shift+Esc). Windows Update or an antivirus scan may be running briefly, so run this again a few minutes later to see if it is the same.')
  } else {
    Add-Result $cat '지금 CPU 사용량' $S_OK $f ''
  }

  # --- 지금 램 사용량 ---
  try {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $totGB  = [double]$os.TotalVisibleMemorySize / 1MB
    $freeGB = [double]$os.FreePhysicalMemory / 1MB
    $usedPct = [math]::Round(100.0 * ($totGB - $freeGB) / $totGB)
    $topMem = @($byName | Where-Object { $_.MemMB -ge 100 } | Sort-Object MemMB -Descending | Select-Object -First 3)
    $f = ((Txt "사용 중 {0}GB / {1}GB ({2}%)" "{0}GB / {1}GB in use ({2}%)") -f [math]::Round($totGB - $freeGB, 1), [math]::Round($totGB, 1), $usedPct)
    if ($topMem.Count) { $f += ((Txt ". 많이 쓰는 프로그램: " ". Heavy programs: ") + (($topMem | ForEach-Object { "{0} {1:N1}GB" -f $_.Name, ($_.MemMB / 1024) }) -join ', ')) }
    if ($usedPct -ge 85) {
      Add-Result $cat '지금 램 사용량' $S_WARN $f (Txt '게임을 하지 않는데도 램이 거의 꽉 찼습니다. 게임 전에 웹 브라우저 탭 등을 닫거나 상주 프로그램을 줄이세요. 자주 그렇다면 램 증설을 고려하세요.' 'RAM is almost full even without gaming. Close browser tabs and the like before gaming, or reduce background programs. If this happens often, consider adding RAM.')
    } else {
      Add-Result $cat '지금 램 사용량' $S_OK $f ''
    }
  } catch { }

  # --- 시작 프로그램 ---
  try {
    $entries = Get-StartupEntries
    $on = @($entries | Where-Object { $_.On } | ForEach-Object { $_.Name } | Sort-Object -Unique)
    $list = ($on | Select-Object -First 12) -join ', '
    if ($on.Count -gt 12) { $list += ((Txt ' 외 {0}개' ' and {0} more') -f ($on.Count - 12)) }
    $f = ((Txt "켜진 시작 프로그램 {0}개" "{0} startup programs enabled") -f $on.Count)
    if ($on.Count) { $f += (": " + $list) }
    $adv = (Txt '작업 관리자(Ctrl+Shift+Esc) → [시작 앱]에서 안 쓰는 프로그램을 "사용 안 함"으로 바꾸면 부팅이 빨라지고 메모리 여유가 생깁니다. 백신·오디오·그래픽 드라이버 관련 항목은 그대로 두세요.' 'In Task Manager (Ctrl+Shift+Esc) → [Startup apps], set programs you do not use to "Disabled" to boot faster and free memory. Leave antivirus, audio and graphics driver items as they are.')
    if ($on.Count -ge 15) { Add-Result $cat '시작 프로그램' $S_WARN $f $adv }
    else { Add-Result $cat '시작 프로그램' $S_INFO $f $(if ($on.Count -ge 8) { $adv } else { '' }) }

    # 고치기 목록: 켜진 시작 프로그램 (보안·드라이버 관련은 올리지 않음, 자동 최적화에는 넣지 않음)
    $offered = @{}
    foreach ($e in @($entries | Where-Object { $_.On -and $_.ApKey -and $_.ValueName })) {
      if ([string]$e.Name -match $StartupProtect -or [string]$e.ValueName -match $StartupProtect) { continue }
      $key = ([string]$e.ApKey + '|' + [string]$e.ValueName)
      if ($offered.ContainsKey($key)) { continue }
      $offered[$key] = $true
      $isLm = ([string]$e.ApKey).StartsWith('HKLM')
      Add-Fix -Id ('startup:' + $key) -Category $cat -Title ((Txt '시작 프로그램 끄기: ' 'Disable startup program: ') + $e.Name) -From (Txt '켜짐' 'On') -To (Txt '꺼짐 (다음 로그인부터)' 'Off (from next sign-in)') -Kind 'Reg' -Params @{ Ops = @(@{ Path = [string]$e.ApKey; Name = [string]$e.ValueName; Type = 'Binary'; Value = (Get-StartupOffValue) }) } -Note (Txt '윈도우가 켜질 때 이 프로그램이 자동으로 실행되지 않게 합니다. 작업 관리자 [시작 앱]에서 [사용 안 함]을 누른 것과 같고, 프로그램을 지우지 않으므로 필요할 때 직접 실행하면 됩니다. 메신저처럼 켜져 있어야 알림을 받는 프로그램은 신중히 고르세요.' 'Stops this program from starting automatically with Windows. It is the same as [Disable] in Task Manager [Startup apps]; the program is not removed, so you can still start it yourself. Choose carefully for programs like messengers that must run to receive notifications.') -NeedAdmin:$isLm -UsesHkcu:(-not $isLm) -System:$isLm
    }
    if ($on.Count -gt 0) { Add-Link 'startupapps' (Txt '시작 앱 설정 열기' 'Open Startup apps settings') 'ms-settings:startupapps' (Txt '윈도우 설정의 [시작 앱] 화면을 엽니다.' 'Opens the [Startup apps] page in Windows Settings.') '' }
  } catch { }
}

# ============================================================
# 8. 네트워크
# ============================================================
# 공유기(기본 게이트웨이)까지 핑을 20번 보내 응답 시간·손실·흔들림을 잼 (읽기만, 공유기 주소는 결과에 안 남김)
function Get-DefaultGatewayInfo {
  $best = $null
  try {
    $routes = @(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Where-Object { [string]$_.NextHop -ne '0.0.0.0' })
    foreach ($r in $routes) {
      $ifc = $null
      try { $ifc = Get-NetIPInterface -InterfaceIndex $r.InterfaceIndex -AddressFamily IPv4 -ErrorAction Stop } catch { }
      if ($ifc -and [string]$ifc.ConnectionState -ne 'Connected') { continue }
      $m = [int]$r.RouteMetric
      if ($ifc) { $m += [int]$ifc.InterfaceMetric }
      if (-not $best -or $m -lt $best.Metric) { $best = @{ Hop = [string]$r.NextHop; Index = [int]$r.InterfaceIndex; Metric = $m } }
    }
  } catch { }
  return $best
}

function Measure-GatewayPing([string]$Hop, [int]$Count = 20) {
  if ($env:PCDIAG_TESTMODE -eq '1' -and $env:PCDIAG_REALPING -ne '1') { return $null }
  if (-not $Hop) { return $null }
  $times = New-Object System.Collections.Generic.List[double]
  $lost = 0
  $p = New-Object System.Net.NetworkInformation.Ping
  try {
    for ($i = 0; $i -lt $Count; $i++) {
      try {
        $r = $p.Send($Hop, 1000)
        if ($r.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { $times.Add([double]$r.RoundtripTime) } else { $lost++ }
      } catch { $lost++ }
      Start-Sleep -Milliseconds 100
    }
  } finally { $p.Dispose() }
  return (Get-PingStats $times.ToArray() $Count $lost)
}

function Get-PingStats([double[]]$Times, [int]$Sent, [int]$Lost) {
  $st = @{ Sent = $Sent; Lost = $Lost; Avg = $null; Max = $null; Jitter = $null }
  if ($Times -and $Times.Count -gt 0) {
    $st.Avg = [Math]::Round((($Times | Measure-Object -Average).Average), 1)
    $st.Max = [double](($Times | Measure-Object -Maximum).Maximum)
    $j = 0.0
    if ($Times.Count -gt 1) {
      for ($i = 1; $i -lt $Times.Count; $i++) { $j += [Math]::Abs($Times[$i] - $Times[$i - 1]) }
      $j = $j / ($Times.Count - 1)
    }
    $st.Jitter = [Math]::Round($j, 1)
  }
  return $st
}

# 판단만 따로 (테스트용). 반환: @{ Status; Found; Advice }
function Get-PingVerdict($St, [bool]$IsWifi) {
  $note = (Txt ' (PC ↔ 공유기 구간만 잰 값입니다. 인터넷 회사·게임 서버 쪽 핑은 따로입니다.)' ' (This measures only the PC ↔ router part. Ping to your internet provider or game servers is separate.)')
  if (-not $St -or $St.Sent -le 0) { return @{ Status = $S_NA; Found = (Txt '재지 못했습니다.' 'Could not measure.'); Advice = '' } }
  if ($St.Lost -ge $St.Sent) {
    return @{ Status = $S_INFO; Found = (Txt '공유기가 핑에 응답하지 않았습니다.' 'The router did not answer pings.'); Advice = (Txt '일부 공유기는 보안 설정 때문에 핑에 답하지 않습니다. 인터넷이 잘 되면 문제 아닙니다.' 'Some routers do not answer pings because of their security settings. If the internet works, this is not a problem.') }
  }
  $lossPct = [Math]::Round(100.0 * $St.Lost / $St.Sent)
  $found = ((Txt "평균 {0}ms, 최대 {1}ms, 흔들림 {2}ms, 손실 {3}% ({4}번 중)" "average {0}ms, max {1}ms, jitter {2}ms, loss {3}% (of {4})") -f $St.Avg, $St.Max, $St.Jitter, $lossPct, $St.Sent)
  if ($IsWifi) {
    $bad  = ($lossPct -ge 10 -or $St.Avg -gt 30 -or $St.Max -gt 150)
    $warn = ($lossPct -gt 0 -or $St.Avg -gt 10 -or $St.Max -gt 60 -or $St.Jitter -gt 10)
    $adv  = (Txt '와이파이는 거리·벽·전자레인지·이웃 와이파이 때문에 핑이 흔들릴 수 있습니다. 공유기와 가까이 두거나 5GHz로 연결하고, 게임은 가능하면 유선으로 연결하세요.' 'Wi-Fi ping can fluctuate because of distance, walls, microwaves or neighbors'' Wi-Fi. Move closer to the router or connect on 5GHz, and use a wired connection for gaming if possible.')
  } else {
    $bad  = ($lossPct -ge 10 -or $St.Avg -gt 10 -or $St.Max -gt 50)
    $warn = ($lossPct -gt 0 -or $St.Avg -gt 3 -or $St.Max -gt 20 -or $St.Jitter -gt 3)
    $adv  = (Txt '유선인데 공유기까지 핑이 높거나 손실이 있으면 랜선·공유기 포트·랜카드 절전 설정이 원인일 수 있습니다. 랜선이나 꽂는 포트를 바꿔 보고, 공유기를 껐다 켜 보세요. 점검하는 동안 큰 다운로드가 돌고 있었다면 그 때문일 수 있습니다.' 'On a wired connection, high ping or loss to the router can come from the LAN cable, the router port or network card power saving. Try another cable or port and restart the router. A large download running during the check can also cause this.')
  }
  if ($bad) { return @{ Status = $S_BAD; Found = $found + $note; Advice = $adv } }
  if ($warn) { return @{ Status = $S_WARN; Found = $found + $note; Advice = $adv } }
  return @{ Status = $S_OK; Found = $found; Advice = '' }
}

function Invoke-NetworkCheck {
  $cat = '네트워크'
  $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { [string]$_.InterfaceDescription -notmatch 'Bluetooth' })
  if ($adapters.Count -eq 0) {
    Add-Result $cat '네트워크 어댑터' $S_NA (Txt '네트워크 어댑터 정보를 읽지 못했습니다.' 'Could not read network adapter information.') ''
    return
  }

  $psMap = @{
    '*EEE'                   = 1
    'EEE'                    = 1
    'AdvancedEEE'            = 1
    'EEELinkAdvertisement'   = 1
    'EnableGreenEthernet'    = 1
    'GreenEthernet'          = 1
    'PowerSavingMode'        = 1
    'EnableExtraPowerSaving' = 1
    'GigaLite'               = 1
    'EnableGigaLite'         = 1
    'AutoDisableGigabit'     = 1
    '*SelectiveSuspend'      = 1
  }

  # 와이파이 대역 (SSID 등 개인정보는 저장하지 않음)
  $band = $null; $chan = $null; $radio = $null
  try {
    foreach ($line in @(netsh wlan show interfaces 2>$null)) {
      $l = [string]$line
      if ($l -match '^\s*(Band|대역)\s*:\s*(.+?)\s*$') { $band = $Matches[2] }
      elseif ($l -match '^\s*(Channel|채널)\s*:\s*(\d+)') { $chan = [int]$Matches[2] }
      elseif ($l -match '^\s*(Radio type|라디오 유형|무선 유형)\s*:\s*(.+?)\s*$') { $radio = $Matches[2] }
    }
  } catch { }
  if ($band -or $chan -or $radio) {
    Add-Raw (Txt '와이파이 (이름·주소 제외)' 'Wi-Fi (name/address excluded)') ("Band={0} Channel={1} Radio={2}" -f $band, $chan, $radio)
  } else {
    Add-Raw (Txt '와이파이 (이름·주소 제외)' 'Wi-Fi (name/address excluded)') (Txt '연결 없음' 'not connected')
  }

  foreach ($a in $adapters) {
    $desc   = [string]$a.InterfaceDescription
    $isWifi = ([string]$a.PhysicalMediaType -match '802\.11|Wireless') -or ($desc -match 'Wi-?Fi|Wireless|WLAN|802\.11')
    $isUp   = ([string]$a.Status -eq 'Up')
    if ($isWifi) { $kindName = '와이파이' } else { $kindName = '유선 랜' }
    $item = ("{0}: {1}" -f $kindName, $desc)
    if ($isUp) { $statusText = ((Txt "연결됨 ({0})" "connected ({0})") -f $a.LinkSpeed) } else { $statusText = (Txt '연결 안 됨' 'not connected') }

    $adv = @()
    try { $adv = @(Get-NetAdapterAdvancedProperty -Name $a.Name -ErrorAction Stop) } catch { }
    $on = @()
    $offKw = @()
    $rawAdv = @()
    foreach ($p in $adv) {
      $kw = [string]$p.RegistryKeyword
      $rv = @($p.RegistryValue)[0]
      $rawAdv += ("{0} | {1} = {2} ({3})" -f $kw, $p.DisplayName, $p.DisplayValue, $rv)
      if ($psMap.ContainsKey($kw) -and $null -ne $rv -and [string]$rv -ne '0') {
        $on += [string]$p.DisplayName
        if (@(@($p.ValidRegistryValues) | ForEach-Object { [string]$_ }) -contains '0') { $offKw += $kw }
      }
    }
    Add-Raw ((Txt "랜카드 고급 속성: " "Network card advanced properties: ") + $desc) ($rawAdv -join "`n")

    $allowOff = ''
    try { $allowOff = [string](Get-NetAdapterPowerManagement -Name $a.Name -ErrorAction Stop).AllowComputerToTurnOffDevice } catch { }

    if (-not $isWifi) {
      $issues = @()
      if ($on.Count -gt 0) { $issues += ((Txt '켜진 절전 기능: ' 'Power-saving features on: ') + ($on -join ', ')) }
      if ($allowOff -eq 'Enabled' -and -not $IsLaptop) { $issues += (Txt "'전원을 절약하기 위해 컴퓨터가 이 장치를 끌 수 있음' 켜짐" "'Allow the computer to turn off this device to save power' is on") }
      if ($issues.Count -gt 0) {
        Add-Result $cat $item $S_WARN ($statusText + '. ' + ($issues -join ' / ')) (Txt '온라인 게임 중 핑이 튀거나 끊긴다면 꺼 볼 만한 항목입니다. 장치 관리자 → 네트워크 어댑터 → 이 랜카드 더블클릭 → [고급] 탭에서 해당 항목을 "사용 안 함"으로, [전원 관리] 탭에서 체크를 해제하세요(고치기 창에서도 끌 수 있습니다). 모든 PC에서 문제를 일으키는 것은 아닙니다.' 'Worth turning off if your ping spikes or drops during online games. In Device Manager → Network adapters → double-click this network card → [Advanced] tab, set the item to "Disabled", and on the [Power Management] tab uncheck the box (you can also turn them off in the fix window). It does not cause problems on every PC.')
        $pmOff = ($allowOff -eq 'Enabled' -and -not $IsLaptop)
        if ($offKw.Count -gt 0 -or $pmOff) {
          Add-Fix -Id ('nic-power:' + [string]$a.Name) -Category $cat -Title ((Txt '랜카드 절전 끄기: ' 'Turn off network card power saving: ') + $desc) -From (Txt '절전 켜짐' 'Power saving on') -To (Txt '절전 끔' 'Power saving off') -Kind 'NicProp' -Params @{ Adapter = [string]$a.Name; Keywords = @($offKw); TurnOffPm = $pmOff } -Note (Txt '랜카드의 절전 기능(Energy Efficient Ethernet·Green Ethernet 등)을 끕니다. 적용하는 순간 인터넷이 몇 초 끊겼다가 다시 연결됩니다. 핑이 튀거나 끊기는 문제가 있을 때 해 볼 만한 설정이며, 효과가 없으면 되돌리세요.' 'Turns off the network card''s power-saving features (Energy Efficient Ethernet, Green Ethernet, etc.). The internet drops for a few seconds when applied and then reconnects. Worth trying if your ping spikes or drops; undo it if it does not help.') -NeedAdmin -System
        }
      } else {
        Add-Result $cat $item $S_OK ($statusText + (Txt '. 절전 관련 설정에 문제 없음' '. No issues with power-saving settings')) ''
      }
      if ($isUp -and $a.Speed -and [double]$a.Speed -le 100000000) {
        Add-Result $cat ("유선 연결 속도: " + $desc) $S_WARN ((Txt "{0}로 연결되어 있습니다." "Connected at {0}.") -f $a.LinkSpeed) (Txt '요즘 랜카드와 공유기는 대부분 1Gbps 이상으로 연결됩니다. 100Mbps 이하라면 랜선 불량이나 오래된 랜선(CAT5), 공유기 포트 문제일 수 있으니 랜선을 바꾸거나 다른 포트에 꽂아 보세요. (인터넷 요금제 속도와는 별개입니다.)' 'Most network cards and routers today connect at 1Gbps or more. If it is 100Mbps or less, the LAN cable may be faulty or old (CAT5), or the router port may be the problem; try another cable or port. (This is separate from your internet plan speed.)')
      }
    } else {
      if (-not $isUp) {
        Add-Result $cat $item $S_INFO (Txt '연결 안 됨' 'not connected') ''
        continue
      }
      $bandText = $null
      if ($band) { $bandText = $band }
      elseif ($chan) { if ($chan -le 14) { $bandText = (Txt '2.4 GHz(추정)' '2.4 GHz (estimated)') } else { $bandText = (Txt '5 GHz 이상(추정)' '5 GHz or higher (estimated)') } }
      if (-not $bandText) {
        Add-Result $cat $item $S_NA ((Txt "{0}. 주파수 대역을 읽지 못했습니다." "{0}. Could not read the frequency band.") -f $statusText) (Txt 'Windows 11 최신 버전에서는 [설정 → 개인 정보 및 보안 → 위치]가 켜져 있어야 와이파이 정보를 읽을 수 있습니다.' 'On recent Windows 11 versions, [Settings → Privacy & security → Location] must be on to read Wi-Fi information.')
      } elseif ($bandText -match '2\.4') {
        Add-Result $cat $item $S_WARN ((Txt "2.4GHz 대역에 연결되어 있습니다 ({0})." "Connected on the 2.4GHz band ({0}).") -f $statusText) (Txt '2.4GHz는 느리고 간섭이 많습니다. 공유기가 5GHz를 지원하면 이름 끝에 _5G 등이 붙은 와이파이로 연결하세요. 게임은 가능하면 유선 연결이 가장 안정적입니다.' '2.4GHz is slow and has a lot of interference. If your router supports 5GHz, connect to the Wi-Fi whose name ends in _5G or similar. For gaming, a wired connection is the most stable if possible.')
      } else {
        Add-Result $cat $item $S_OK ((Txt "{0} 대역에 연결되어 있습니다 ({1})." "Connected on the {0} band ({1}).") -f $bandText, $statusText) ''
      }
    }
  }

  # 공유기까지 핑
  $gw = Get-DefaultGatewayInfo
  if ($gw) {
    $gwWifi = $false
    foreach ($a in $adapters) {
      if ([int]$a.ifIndex -eq $gw.Index) {
        $gwWifi = ([string]$a.PhysicalMediaType -match '802\.11|Wireless') -or ([string]$a.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11')
      }
    }
    $st = Measure-GatewayPing $gw.Hop
    if ($st) {
      if ($gwWifi) { $kindTxt = 'wifi' } else { $kindTxt = 'wired' }
      Add-Raw (Txt '공유기까지 핑 (주소 제외)' 'Ping to router (address excluded)') ("kind={0} sent={1} lost={2} avg={3} max={4} jitter={5}" -f $kindTxt, $st.Sent, $st.Lost, $st.Avg, $st.Max, $st.Jitter)
      $v = Get-PingVerdict $st $gwWifi
      Add-Result $cat '공유기까지 핑' $v.Status $v.Found $v.Advice
    }
  }
}

# ============================================================
# 9. 보안·BIOS
# ============================================================
function Invoke-SecurityCheck {
  $cat = '보안·BIOS'

  $fw = $null
  try { $fw = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control' -Name 'PEFirmwareType' -ErrorAction Stop).PEFirmwareType } catch { }
  if ($fw -eq 2) {
    Add-Result $cat '부팅 방식' $S_OK (Txt 'UEFI 모드' 'UEFI mode') ''
  } elseif ($fw -eq 1) {
    Add-Result $cat '부팅 방식' $S_WARN (Txt '레거시(BIOS/CSM) 모드로 설치되어 있습니다.' 'Installed in legacy (BIOS/CSM) mode.') (Txt '이 상태에서는 보안 부팅, Resizable BAR 등을 쓸 수 없습니다. UEFI로 바꾸려면 디스크 변환이나 윈도우 재설치가 필요할 수 있어 잘 아는 사람의 도움을 권합니다.' 'In this state you cannot use Secure Boot, Resizable BAR, etc. Switching to UEFI may need disk conversion or reinstalling Windows, so getting help from someone experienced is recommended.')
  }

  $sb = $null
  if ($IsAdmin) { try { $sb = [bool](Confirm-SecureBootUEFI -ErrorAction Stop) } catch { } }
  if ($null -eq $sb) {
    try {
      $v = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -Name 'UEFISecureBootEnabled' -ErrorAction Stop).UEFISecureBootEnabled
      $sb = ([int]$v -eq 1)
    } catch { }
  }
  if ($sb -eq $true) {
    Add-Result $cat '보안 부팅(Secure Boot)' $S_OK (Txt '켜짐' 'On') ''
  } elseif ($sb -eq $false) {
    Add-Result $cat '보안 부팅(Secure Boot)' $S_WARN (Txt '꺼짐' 'Off') ((Txt '발로란트, 배틀필드 6 같은 일부 온라인 게임은 보안 부팅이 켜져 있어야 실행됩니다. BIOS의 Boot 또는 Security 메뉴에서 켤 수 있습니다(CSM이 꺼져 있어야 함).' 'Some online games such as Valorant and Battlefield 6 only run with Secure Boot on. You can turn it on in the Boot or Security menu of the BIOS (CSM must be off).') + $BiosTail)
  } else {
    Add-Result $cat '보안 부팅(Secure Boot)' $S_NA (Txt '확인하지 못했습니다.' 'Could not check.') ''
  }

  $tpmAdv = (Txt 'BIOS에서 Intel PTT(인텔 CPU) 또는 AMD fTPM(AMD CPU)을 켜세요. 윈도우 11과 일부 온라인 게임(발로란트 등)에 필요합니다.' 'Turn on Intel PTT (Intel CPU) or AMD fTPM (AMD CPU) in the BIOS. It is needed for Windows 11 and some online games (Valorant, etc.).') + $BiosTail
  if ($IsAdmin) {
    $done = $false
    try {
      $t = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction Stop
      if ($t) {
        $spec = ([string]$t.SpecVersion).Split(',')[0].Trim()
        Add-Raw 'TPM' ("SpecVersion={0} Enabled={1} Activated={2}" -f $t.SpecVersion, $t.IsEnabled_InitialValue, $t.IsActivated_InitialValue)
        if ($spec -like '2.0*' -and $t.IsEnabled_InitialValue -ne $false) {
          Add-Result $cat 'TPM' $S_OK ((Txt "TPM {0} 켜짐" "TPM {0} on") -f $spec) ''
        } else {
          Add-Result $cat 'TPM' $S_WARN ((Txt "TPM {0} (켜짐 여부: {1})" "TPM {0} (enabled: {1})") -f $spec, $t.IsEnabled_InitialValue) $tpmAdv
        }
        $done = $true
      }
    } catch { }
    if (-not $done) {
      try {
        $gt = Get-Tpm -ErrorAction Stop
        if ($gt.TpmPresent -and $gt.TpmReady) { Add-Result $cat 'TPM' $S_OK (Txt 'TPM 켜짐' 'TPM on') '' }
        else { Add-Result $cat 'TPM' $S_WARN (Txt 'TPM이 꺼져 있거나 준비되지 않았습니다.' 'TPM is off or not ready.') $tpmAdv }
        $done = $true
      } catch { }
    }
    if (-not $done) { Add-Result $cat 'TPM' $S_WARN (Txt 'TPM을 찾지 못했습니다 (꺼져 있을 수 있음).' 'Could not find a TPM (it may be off).') $tpmAdv }
  } else {
    Add-Result $cat 'TPM' $S_NA (Txt '관리자 권한이 있어야 확인할 수 있습니다.' 'Needs administrator rights to check.') ''
  }

  try {
    $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop
    $hvci = (@($dg.SecurityServicesRunning) -contains 2)
    Add-Raw 'DeviceGuard' ("VBS={0} Running=[{1}]" -f $dg.VirtualizationBasedSecurityStatus, (@($dg.SecurityServicesRunning) -join ','))
    $hr = Get-HvciResult $hvci $dg.VirtualizationBasedSecurityStatus
    Add-Result $cat '메모리 무결성(HVCI)' $S_INFO $hr.Found $hr.Advice
  } catch { }

  # --- 백신 프로그램 (윈도우 보안 센터에 등록된 것) ---
  try {
    $avs = @(Get-CimInstance -Namespace 'root\SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction Stop)
    $onList = @()
    $rawList = @()
    foreach ($a in $avs) {
      $hex = '{0:X6}' -f [int]$a.productState
      $enabled = @('10', '11') -contains $hex.Substring($hex.Length - 4, 2)
      $rawList += ("{0} state=0x{1} on={2}" -f $a.displayName, $hex, $enabled)
      if ($enabled) { $onList += [string]$a.displayName }
    }
    Add-Raw (Txt '백신' 'Antivirus') ($rawList -join "`n")
    $onList = @($onList | Sort-Object -Unique)
    if ($onList.Count -ne 1) { Add-Link 'winsec' (Txt 'Windows 보안 열기' 'Open Windows Security') 'windowsdefender:' (Txt '윈도우 보안(백신) 설정 화면을 엽니다.' 'Opens the Windows Security (antivirus) settings page.') '' }
    if ($onList.Count -ge 2) {
      Add-Result $cat '백신 프로그램' $S_WARN ((Txt "실시간 감시가 켜진 백신이 {0}개입니다: {1}" "{0} antivirus programs have real-time protection on: {1}") -f $onList.Count, ($onList -join ', ')) (Txt '백신 2개를 동시에 켜 두면 서로 검사하느라 PC가 느려지거나 충돌할 수 있습니다. 하나만 남기세요. 윈도우 기본 Microsoft Defender만으로도 충분합니다.' 'Running 2 antivirus programs at once can slow down the PC or cause conflicts as they scan each other. Keep only one. The built-in Microsoft Defender is enough.')
    } elseif ($onList.Count -eq 1) {
      Add-Result $cat '백신 프로그램' $S_OK ((Txt "{0} 켜짐" "{0} on") -f $onList[0]) ''
    } elseif ($avs.Count -gt 0) {
      Add-Result $cat '백신 프로그램' $S_WARN (Txt '실시간 감시가 켜진 백신이 없습니다.' 'No antivirus with real-time protection is on.') (Txt '[설정 → 개인 정보 및 보안 → Windows 보안 → 바이러스 및 위협 방지]에서 실시간 보호를 켜세요.' 'Turn on real-time protection in [Settings → Privacy & security → Windows Security → Virus & threat protection].')
    }
  } catch { }
}

# ============================================================
# 10. 안정성 기록 (최근 30일 이벤트 로그, 읽기만 함)
# ============================================================
$BugCheckNames = @{
  'A'   = 'IRQL_NOT_LESS_OR_EQUAL'
  '19'  = 'BAD_POOL_HEADER'
  '1A'  = 'MEMORY_MANAGEMENT'
  '1E'  = 'KMODE_EXCEPTION_NOT_HANDLED'
  '24'  = 'NTFS_FILE_SYSTEM'
  '3B'  = 'SYSTEM_SERVICE_EXCEPTION'
  '4E'  = 'PFN_LIST_CORRUPT'
  '50'  = 'PAGE_FAULT_IN_NONPAGED_AREA'
  '77'  = 'KERNEL_STACK_INPAGE_ERROR'
  '7A'  = 'KERNEL_DATA_INPAGE_ERROR'
  '7E'  = 'SYSTEM_THREAD_EXCEPTION_NOT_HANDLED'
  '9F'  = 'DRIVER_POWER_STATE_FAILURE'
  'C2'  = 'BAD_POOL_CALLER'
  'D1'  = 'DRIVER_IRQL_NOT_LESS_OR_EQUAL'
  'EF'  = 'CRITICAL_PROCESS_DIED'
  'F4'  = 'CRITICAL_OBJECT_TERMINATION'
  '101' = 'CLOCK_WATCHDOG_TIMEOUT'
  '10E' = 'VIDEO_MEMORY_MANAGEMENT_INTERNAL'
  '113' = 'VIDEO_DXGKRNL_FATAL_ERROR'
  '116' = 'VIDEO_TDR_FAILURE'
  '117' = 'VIDEO_TDR_TIMEOUT_DETECTED'
  '119' = 'VIDEO_SCHEDULER_INTERNAL_ERROR'
  '124' = 'WHEA_UNCORRECTABLE_ERROR'
  '133' = 'DPC_WATCHDOG_VIOLATION'
  '139' = 'KERNEL_SECURITY_CHECK_FAILURE'
  '154' = 'UNEXPECTED_STORE_EXCEPTION'
}

# 최근 N일 이벤트를 읽습니다. 날짜는 XPath의 timediff(밀리초)로 걸러서
# 윈도우 날짜 표시 형식(예: 2026-11-11(수))과 상관없이 동작하게 합니다.
function Get-EventXPath([string]$Provider, [int[]]$Ids, [int]$Days = 30) {
  $conds = @()
  if ($Provider) { $conds += ("Provider[@Name='{0}']" -f $Provider) }
  if ($Ids -and $Ids.Count -gt 0) { $conds += ('(' + (($Ids | ForEach-Object { 'EventID=' + $_ }) -join ' or ') + ')') }
  $conds += ('TimeCreated[timediff(@SystemTime) <= {0}]' -f ([int64]$Days * 86400000))
  return ('*[System[' + ($conds -join ' and ') + ']]')
}

function Get-EventsSafe([string]$LogName, [string]$Provider, [int[]]$Ids, [int]$Max = 300) {
  $xp = Get-EventXPath $Provider $Ids 30
  try {
    return ,@(Get-WinEvent -LogName $LogName -FilterXPath $xp -MaxEvents $Max -ErrorAction Stop)
  } catch {
    $id = [string]$_.FullyQualifiedErrorId
    $msg = [string]$_.Exception.Message
    if ($id -match 'NoMatching' -or $msg -match 'No events were found|일치하는 이벤트|이벤트를 찾을 수 없|not an event provider|이벤트 공급자') { return ,@() }
    Add-Raw ((Txt '이벤트 로그 읽기 오류: ' 'Event log read error: ') + $LogName + ' ' + $Provider) $msg
    return $null
  }
}

# 부팅 지연 기록에서 뺄 윈도우·보안 구성 요소 (끄면 안 되는 것)
function Test-SystemBootProcess([string]$Exe, [string]$Name) {
  $sysExe = '(?i)^(MsMpEng|MpDefenderCoreService|NisSrv|MsSense|SecurityHealthService|SecurityHealthSystray|wevtutil|svchost|services|lsass|wininit|winlogon|csrss|smss|explorer|dwm|sihost|ctfmon|audiodg|spoolsv|SearchIndexer|SearchHost|TrustedInstaller|TiWorker|WmiPrvSE|RuntimeBroker|taskhostw|fontdrvhost|StartMenuExperienceHost|ShellExperienceHost)\.exe$'
  if ($Exe -and $Exe -match $sysExe) { return $true }
  if ($Name -match '(?i)^(Windows|Microsoft Windows|Microsoft Defender|Windows Defender)\b') { return $true }
  if ($Name -match $StartupProtect -or ($Exe -and $Exe -match $StartupProtect)) { return $true }
  return $false
}

function Test-UnderTempFolder([string]$Path) {
  if (-not $Path) { return $false }
  if ($Path -match '(?i)\\AppData\\Local\\Temp(\\|$)') { return $true }
  $tmp = [string]$env:TEMP
  if ($tmp -and ($Path.TrimEnd('\') + '\').StartsWith($tmp.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
  return $false
}

function Get-ReportFolder([string]$ScriptDir) {
  $desk = [Environment]::GetFolderPath('Desktop')
  if (-not $ScriptDir) { return @{ Dir = $desk; InTemp = $false } }
  if (Test-UnderTempFolder $ScriptDir) { return @{ Dir = $desk; InTemp = $true } }
  return @{ Dir = $ScriptDir; InTemp = $false }
}

function Get-EventDataMap($Ev) {
  $map = @{}
  try {
    $x = [xml]$Ev.ToXml()
    $i = 0
    foreach ($d in @($x.Event.EventData.Data)) {
      if ($null -eq $d) { continue }
      $name = ''
      $val  = ''
      if ($d -is [System.Xml.XmlElement]) { $name = $d.GetAttribute('Name'); $val = $d.InnerText } else { $val = [string]$d }
      if (-not $name) { $name = "#$i" }
      $map[$name] = $val
      $i++
    }
  } catch { }
  return $map
}

function Invoke-StabilityCheck {
  $cat = '안정성 기록'

  # --- 블루스크린 ---
  $bsod = Get-EventsSafe 'System' 'Microsoft-Windows-WER-SystemErrorReporting' @(1001)
  if ($null -eq $bsod) {
    Add-Result $cat '블루스크린(최근 30일)' $S_NA (Txt '기록을 읽지 못했습니다.' 'Could not read the records.') ''
  } elseif ($bsod.Count -eq 0) {
    Add-Result $cat '블루스크린(최근 30일)' $S_OK (Txt '없음' 'None') ''
  } else {
    $codes = @()
    foreach ($ev in $bsod) {
      $m = Get-EventDataMap $ev
      $all = [string]$m['param1']
      if (-not $all) { $all = [string]$m['#0'] }
      if (-not $all) { $all = ($m.Values -join ' ') }
      $key = '?'
      if ($all -match '0x([0-9a-fA-F]{8})(?![0-9a-fA-F])') { $key = ('{0:X}' -f [Convert]::ToInt64($Matches[1], 16)) }
      $codes += $key
    }
    $groups = @($codes | Group-Object | Sort-Object Count -Descending)
    $txt = (($groups | ForEach-Object {
          $nm = ''
          if ($BugCheckNames.ContainsKey($_.Name)) { $nm = ' ' + $BugCheckNames[$_.Name] }
          (Txt "0x{0}{1} {2}회" "0x{0}{1} {2} times") -f $_.Name, $nm, $_.Count }) -join ', ')
    $last = ($bsod | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated.ToString('yyyy-MM-dd HH:mm')
    $hints = @()
    if (@($codes | Where-Object { @('1A', '4E', '50', '19', 'C2') -contains $_ }).Count) { $hints += (Txt '메모리 관련 오류가 보입니다. 램 설정(XMP/D.O.C.P.)을 최근 바꿨다면 원래대로 되돌려 보고, 시작 메뉴의 "Windows 메모리 진단"을 실행해 보세요.' 'Memory-related errors appear. If you recently changed RAM settings (XMP/D.O.C.P.), set them back, and run "Windows Memory Diagnostic" from the Start menu.') }
    if (@($codes | Where-Object { @('116', '117', '113', '119', '10E') -contains $_ }).Count) { $hints += (Txt '그래픽 관련 오류가 보입니다. 그래픽 드라이버를 새로 설치하고, 그래픽카드 오버클럭을 쓰고 있다면 끄세요.' 'Graphics-related errors appear. Reinstall the graphics driver, and turn off graphics card overclocking if you use it.') }
    if (@($codes | Where-Object { @('124', '101') -contains $_ }).Count) { $hints += (Txt 'CPU·하드웨어 오류가 보입니다. 오버클럭·언더볼트·XMP 설정을 기본값으로 돌려 보고, 온도와 파워(PSU)를 확인하세요.' 'CPU/hardware errors appear. Set overclocking, undervolting and XMP back to default, and check temperatures and the power supply (PSU).') }
    if (@($codes | Where-Object { @('7A', '77', 'F4', '24', '154') -contains $_ }).Count) { $hints += (Txt '디스크 관련 오류가 보입니다. 중요한 자료를 백업하고 SSD/HDD 상태와 케이블을 확인하세요.' 'Disk-related errors appear. Back up important data and check the SSD/HDD health and cables.') }
    if ($hints.Count -eq 0) { $hints += (Txt '드라이버 문제인 경우가 많습니다. 칩셋·그래픽 드라이버를 최신으로 설치하고, 블루스크린 직전에 새로 설치한 프로그램이나 장치가 있는지 떠올려 보세요.' 'This is often a driver problem. Install the latest chipset and graphics drivers, and think about whether you installed a new program or device right before the blue screen.') }
    $st = $S_WARN
    if ($bsod.Count -ge 2) { $st = $S_BAD }
    Add-Result $cat '블루스크린(최근 30일)' $st ((Txt "{0}회 (가장 최근 {1}). 코드: {2}" "{0} times (latest {1}). Codes: {2}") -f $bsod.Count, $last, $txt) ($hints -join ' ')
  }

  # --- 갑자기 꺼짐 (Kernel-Power 41) ---
  $kp = Get-EventsSafe 'System' 'Microsoft-Windows-Kernel-Power' @(41)
  if ($null -eq $kp) {
    Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_NA (Txt '기록을 읽지 못했습니다.' 'Could not read the records.') ''
  } else {
    $sudden = @(); $button = 0; $withBsod = 0
    foreach ($ev in $kp) {
      $m = Get-EventDataMap $ev
      $bc = [string]$m['BugcheckCode']; $pb = [string]$m['PowerButtonTimestamp']
      if ($bc -and $bc -ne '0') { $withBsod++ }
      elseif ($pb -and $pb -ne '0') { $button++ }
      else { $sudden += $ev }
    }
    $f = ((Txt "원인 없이 갑자기 꺼지거나 재시작된 기록 {0}회" "{0} unexpected shutdowns or restarts") -f $sudden.Count)
    if ($button) { $f += ((Txt ", 전원 버튼을 길게 눌러 끈 기록 {0}회" ", {0} forced shutdowns with the power button") -f $button) }
    if ($sudden.Count) { $f += ((Txt " (가장 최근 {0})" " (latest {0})") -f ($sudden | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated.ToString('yyyy-MM-dd HH:mm')) }
    if ($sudden.Count -eq 0) {
      Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_OK $f ''
    } elseif ($sudden.Count -le 2) {
      Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_INFO $f (Txt '정전, 멀티탭 전원 차단, 리셋 버튼, 부품 교체 후 부팅 실패 같은 경우라면 괜찮습니다.' 'This is fine if it was a power outage, a power strip switched off, the reset button, or a failed boot after replacing parts.')
    } else {
      Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_WARN $f (Txt '정전이나 강제 종료가 아닌데 게임 중 화면이 꺼지며 재부팅되는 일이 반복된다면 파워(PSU) 용량·노후, 그래픽카드 보조전원 케이블, CPU·그래픽카드 온도, 오버클럭·XMP(D.O.C.P.) 설정을 의심해 볼 수 있습니다.' 'If the screen goes off and the PC reboots during games repeatedly without a power outage or forced shutdown, suspect the power supply (PSU) capacity or age, the graphics card power cables, CPU/graphics card temperatures, or overclocking/XMP (D.O.C.P.) settings.')
    }
  }

  # --- 하드웨어 오류 (WHEA) ---
  $wh = Get-EventsSafe 'System' 'Microsoft-Windows-WHEA-Logger' @()
  if ($null -eq $wh) {
    Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_NA (Txt '기록을 읽지 못했습니다.' 'Could not read the records.') ''
  } else {
    if ($wh.Count -eq 0) {
      Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_OK (Txt '없음' 'None') ''
    } else {
      $fatal = @($wh | Where-Object { $_.Level -le 2 })
      $ids = @($wh | Group-Object Id | Sort-Object Count -Descending)
      $idText = (($ids | ForEach-Object { (Txt "ID {0} {1}회" "ID {0} {1} times") -f $_.Name, $_.Count }) -join ', ')
      $advs = @()
      $idList = @($wh | ForEach-Object { [int]$_.Id })
      if ($idList -contains 19 -or $idList -contains 18) { $advs += (Txt 'CPU 쪽 오류(ID 18·19)는 오버클럭·언더볼트(커브 옵티마이저)·램 고속 설정(XMP/D.O.C.P.)이 불안정할 때 흔합니다. 이런 설정을 쓰고 있다면 기본값으로 돌려 보세요.' 'CPU-side errors (ID 18/19) are common when overclocking, undervolting (Curve Optimizer) or fast RAM settings (XMP/D.O.C.P.) are unstable. If you use such settings, set them back to default.') }
      if ($idList -contains 47) { $advs += (Txt '메모리 오류(ID 47)는 램 고속 설정을 끄거나 램을 다시 꽂아 확인해 보세요.' 'For memory errors (ID 47), turn off fast RAM settings or reseat the RAM.') }
      if ($idList -contains 17) { $advs += (Txt 'PCIe 연결 오류(ID 17)는 그래픽카드·SSD·연장 보드 쪽에서 생긴 것으로, 대부분 자동으로 고쳐지지만 많이 쌓이면 해당 카드를 다시 꽂아 보세요.' 'PCIe link errors (ID 17) come from the graphics card, SSD or an adapter. They are usually corrected automatically, but if many pile up, reseat that card.') }
      if ($advs.Count -eq 0) { $advs += (Txt '하드웨어가 스스로 보고한 오류입니다. 자주 생기면 오버클럭 설정을 기본값으로 돌리고 부품 연결을 확인하세요.' 'These are errors reported by the hardware itself. If they happen often, set overclocking back to default and check the part connections.') }
      $cntText = ((Txt "{0}회" "{0} times") -f $wh.Count)
      if ($wh.Count -ge 300) { $cntText = (Txt '300회 이상' '300 or more'); $idText = (Txt '최근 300개 중 ' 'of the last 300: ') + $idText }
      $f = ((Txt "{0} ({1}, 가장 최근 {2})" "{0} ({1}, latest {2})") -f $cntText, $idText, ($wh | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated.ToString('yyyy-MM-dd HH:mm'))
      if ($fatal.Count) {
        Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_BAD ($f + ((Txt ". 심각한 오류 {0}회 포함" ". includes {0} serious errors") -f $fatal.Count)) ($advs -join ' ')
      } elseif (($idList -contains 19) -or ($idList -contains 47) -or $wh.Count -gt 10) {
        Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_WARN ($f + (Txt '. 자동으로 고쳐진 오류입니다.' '. These errors were corrected automatically.')) ($advs -join ' ')
      } else {
        Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_INFO ($f + (Txt '. 자동으로 고쳐진 오류입니다.' '. These errors were corrected automatically.')) ($advs -join ' ')
      }
    }
  }

  # --- 그래픽 드라이버 멈춤(TDR) ---
  $tdr = Get-EventsSafe 'System' 'Display' @(4101)
  $nv  = Get-EventsSafe 'System' 'nvlddmkm' @(153)
  if ($null -eq $tdr -and $null -eq $nv) {
    Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $S_NA (Txt '기록을 읽지 못했습니다.' 'Could not read the records.') ''
  } else {
    $evs = @(@(@($tdr) + @($nv)) | Where-Object { $_ } | Sort-Object TimeCreated)
    $incidents = @()
    $incTdr = @()
    $prevT = $null
    foreach ($ev in $evs) {
      $is4101 = ([int]$ev.Id -eq 4101)
      if ($null -eq $prevT -or ($ev.TimeCreated - $prevT).TotalSeconds -gt 120) { $incidents += $ev.TimeCreated; $incTdr += $is4101 }
      elseif ($is4101) { $incTdr[$incTdr.Count - 1] = $true }
      $prevT = $ev.TimeCreated
    }
    $cnt = $incidents.Count
    $cntTdr = @($incTdr | Where-Object { $_ }).Count
    $dates = $incidents
    if ($evs.Count -gt 0) { Add-Raw (Txt '그래픽 드라이버 멈춤 기록' 'Graphics driver hang records') ((@($evs | ForEach-Object { "{0} {1} {2}" -f $_.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'), $_.ProviderName, $_.Id })) -join "`n") }
    if ($cnt -eq 0) {
      Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $S_OK (Txt '없음' 'None') ''
    } else {
      $last = ($dates | Sort-Object -Descending | Select-Object -First 1).ToString('yyyy-MM-dd HH:mm')
      $recText = ''
      if ($evs.Count -gt $cnt) { $recText = ((Txt "기록 {0}개를 같은 때끼리 묶음, " "{0} records grouped by time, ") -f $evs.Count) }
      if ($cntTdr -gt 0) {
        $st = $S_WARN
        if ($cntTdr -ge 5) { $st = $S_BAD }
        Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $st ((Txt "{0}회 ({1}가장 최근 {2})" "{0} times ({1}latest {2})") -f $cnt, $recText, $last) (Txt '게임 중 화면이 잠깐 까맣게 됐다가 돌아오거나 게임이 튕긴 기록입니다. 그래픽 드라이버를 깨끗하게 다시 설치하고, 그래픽카드 오버클럭(MSI Afterburner 등)을 쓰고 있다면 끄세요. 계속되면 그래픽카드 보조전원 케이블과 파워(PSU)를 확인하세요.' 'Records of the screen going black briefly and coming back, or games crashing, during play. Do a clean reinstall of the graphics driver, and turn off graphics card overclocking (MSI Afterburner, etc.) if you use it. If it continues, check the graphics card power cables and the power supply (PSU).')
      } else {
        # NVIDIA 오류(153)만 있고 윈도우의 '멈췄다가 복구됨'(Display 4101) 기록은 없음 → 확실하지 않으므로 한 단계 낮게
        $st = $S_INFO
        if ($cnt -ge 5) { $st = $S_WARN }
        Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $st ((Txt "{0}회 (NVIDIA 오류 기록만 있음, {1}가장 최근 {2})" "{0} times (NVIDIA error records only, {1}latest {2})") -f $cnt, $recText, $last) (Txt "NVIDIA 드라이버가 오류를 기록했지만, 윈도우의 '드라이버가 멈췄다가 복구됨' 기록은 없습니다. 게임이 튕기거나 화면이 잠깐 까맣게 된 적이 없었다면 크게 신경 쓰지 않아도 됩니다. 그런 일이 있었다면 그래픽 드라이버를 깨끗하게 다시 설치하고, 그래픽카드 오버클럭(MSI Afterburner 등)을 쓰고 있다면 끄세요." "The NVIDIA driver logged errors, but Windows has no 'driver stopped responding and recovered' records. If games did not crash and the screen did not go black, you do not need to worry much. If that did happen, do a clean reinstall of the graphics driver and turn off graphics card overclocking (MSI Afterburner, etc.) if you use it.")
      }
    }
  }

  # --- 부팅 시간 (관리자 권한 필요) ---
  $boot = Get-EventsSafe 'Microsoft-Windows-Diagnostics-Performance/Operational' '' @(100) 10
  if ($null -eq $boot) {
    if ($IsAdmin) { Add-Result $cat '부팅 시간' $S_NA (Txt '기록을 읽지 못했습니다.' 'Could not read the records.') '' }
    else { Add-Result $cat '부팅 시간' $S_NA (Txt '관리자 권한이 있어야 확인할 수 있습니다.' 'Needs administrator rights to check.') '' }
  } elseif ($boot.Count -gt 0) {
    $secs = @()
    foreach ($ev in $boot) {
      $m = Get-EventDataMap $ev
      $v = 0
      if ([int]::TryParse([string]$m['MainPathBootTime'], [ref]$v) -and $v -gt 0) { $secs += [math]::Round($v / 1000.0) }
    }
    if ($secs.Count) {
      $recent = @($secs | Select-Object -First 5)
      $avg = [math]::Round((($recent | Measure-Object -Average).Average))
      $f = ((Txt "최근 부팅 {0}초 (최근 {1}번 평균 {2}초, 메인보드 로고 이후 바탕 화면이 뜰 때까지)" "Last boot {0} s (average of last {1}: {2} s, from the motherboard logo until the desktop appears)") -f $secs[0], $recent.Count, $avg)
      $adv = (Txt '시작 프로그램을 줄이면 빨라집니다.' 'Reducing startup programs makes it faster.')
      if ($script:SystemDiskMedia -eq 'HDD') { $adv += (Txt ' 윈도우가 하드디스크(HDD)에 설치되어 있어, SSD로 옮기는 것이 가장 효과가 큽니다.' ' Windows is installed on a hard disk (HDD), so moving it to an SSD helps the most.') }
      elseif ($script:SystemDiskMedia -ne 'SSD') { $adv += (Txt ' 윈도우가 하드디스크(HDD)에 있다면 SSD로 옮기는 것이 가장 효과가 큽니다.' ' If Windows is on a hard disk (HDD), moving it to an SSD helps the most.') }
      if ($avg -gt 60) { Add-Result $cat '부팅 시간' $S_WARN $f $adv }
      elseif ($avg -gt 30) { Add-Result $cat '부팅 시간' $S_INFO $f $adv }
      else { Add-Result $cat '부팅 시간' $S_OK $f '' }
    }
    $slow = Get-EventsSafe 'Microsoft-Windows-Diagnostics-Performance/Operational' '' @(101) 50
    if ($slow -and $slow.Count -gt 0) {
      $names = @()
      foreach ($ev in $slow) {
        $m = Get-EventDataMap $ev
        $nm = [string]$m['FriendlyName']
        $exe = ''
        try { $exe = [IO.Path]::GetFileName([string]$m['Name']) } catch { }
        if (-not $nm) { $nm = $exe }
        if (-not $nm) { continue }
        if (Test-SystemBootProcess $exe $nm) { continue }
        $names += $nm
      }
      $g = @($names | Group-Object | Sort-Object Count -Descending | Select-Object -First 5)
      if ($g.Count) {
        Add-Result $cat '부팅을 늦춘 프로그램' $S_INFO ((($g | ForEach-Object { (Txt "{0} {1}회" "{0} {1} times") -f $_.Name, $_.Count }) -join ', ')) (Txt '윈도우가 "평소보다 시작이 오래 걸렸다"고 기록한 프로그램입니다(윈도우·보안 구성 요소는 뺐습니다). 작업 관리자 → [시작 앱]에 있는 프로그램이고 꼭 필요하지 않다면 꺼 두세요. 업데이트 도우미(Google·NVIDIA 등)는 잠깐 실행되는 것이라 그대로 두셔도 됩니다. [시작 앱]에 보이지 않는 프로그램은 그 프로그램의 설정에서 "윈도우 시작 시 실행"을 끄거나, 쓰지 않는 프로그램이면 [설정 → 앱]에서 지우면 됩니다.' 'Programs that Windows recorded as "took longer than usual to start" (Windows and security components excluded). If a program is in Task Manager → [Startup apps] and you do not really need it, turn it off. Update helpers (Google, NVIDIA, etc.) run only briefly, so you can leave them. For programs not shown in [Startup apps], turn off "Run when Windows starts" in that program''s settings, or uninstall it in [Settings → Apps] if you do not use it.')
      }
    }
  }
}

# ============================================================
# 11. 장치 상태
# ============================================================
# 'on' / 'off' / 'unknown' (빠른 시작은 최대 절전이 켜져 있어야 동작)
# VirtualizationBasedSecurityStatus: 0 꺼짐, 1 설정됨(동작 안 함), 2 동작 중
function Get-HvciResult([bool]$Hvci, $VbsStatus) {
  if ($Hvci) { return @{ Found = (Txt '켜짐' 'On'); Advice = (Txt '보안 기능입니다. 게임 성능이 약간 떨어질 수 있지만 보안을 위해 켜 두는 것을 권장하며, 끄는 것은 본인 판단입니다.' 'A security feature. It can lower game performance slightly, but keeping it on is recommended for security; turning it off is your call.') } }
  if ($null -ne $VbsStatus -and [int]$VbsStatus -eq 2) { return @{ Found = (Txt '꺼짐 (가상화 기반 보안(VBS)은 켜짐)' 'Off (virtualization-based security (VBS) is on)'); Advice = (Txt '메모리 무결성은 꺼져 있지만 그 바탕이 되는 가상화 기반 보안(VBS)은 켜져 있습니다. VBS도 게임 성능을 조금 낮출 수 있다는 보고가 있지만, 다른 보안 기능이 쓰고 있을 수 있어 끄는 것은 권장하지 않습니다.' 'Memory integrity is off, but the virtualization-based security (VBS) it relies on is on. There are reports that VBS can also lower game performance slightly, but other security features may be using it, so turning it off is not recommended.') } }
  if ($null -ne $VbsStatus -and [int]$VbsStatus -eq 0) { return @{ Found = (Txt '꺼짐 (가상화 기반 보안(VBS)도 꺼짐)' 'Off (virtualization-based security (VBS) is also off)'); Advice = '' } }
  return @{ Found = (Txt '꺼짐' 'Off'); Advice = '' }
}

function Get-FastStartupState {
  $hb = $null; $he = $null
  try { $hb = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name 'HiberbootEnabled' -ErrorAction Stop).HiberbootEnabled } catch { }
  try { $he = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name 'HibernateEnabled' -ErrorAction Stop).HibernateEnabled } catch { }
  if ($null -eq $hb) { return 'unknown' }
  if ([int]$hb -eq 1 -and ($null -eq $he -or [int]$he -ne 0)) { return 'on' }
  return 'off'
}

function Invoke-DeviceCheck {
  $cat = '장치 상태'
  $bad = @($AllPnp | Where-Object { [string]$_.Status -eq 'Error' -or [string]$_.Status -eq 'Degraded' })
  if ($bad.Count -eq 0) {
    Add-Result $cat '장치 관리자' $S_OK (Txt '오류가 있는 장치가 없습니다.' 'No devices with errors.') ''
  } else {
    $names = (($bad | Select-Object -First 8 | ForEach-Object { if ($_.FriendlyName) { $_.FriendlyName } else { $_.InstanceId } }) -join ', ')
    if ($bad.Count -gt 8) { $names += ((Txt ' 외 {0}개' ' and {0} more') -f ($bad.Count - 8)) }
    Add-Result $cat '장치 관리자' $S_WARN ((Txt "문제가 있는 장치 {0}개: {1}" "{0} devices with problems: {1}") -f $bad.Count, $names) (Txt '드라이버가 없거나 오류가 난 장치입니다(장치 관리자에서 노란 느낌표). 새로 조립한 PC라면 메인보드 제조사 홈페이지에서 칩셋·랜·오디오 드라이버를 설치하세요.' 'These devices have a missing or failed driver (yellow exclamation mark in Device Manager). For a newly built PC, install the chipset, LAN and audio drivers from the motherboard maker''s website.')
    Add-Raw (Txt '오류 장치' 'Error devices') ($bad | Select-Object FriendlyName, Class, Status, InstanceId | Format-Table -AutoSize | Out-String -Width 250)
  }

  # --- 재시작이 필요한 업데이트 ---
  $pending = @()
  if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $pending += (Txt '윈도우 구성 요소' 'Windows components') }
  if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $pending += (Txt '윈도우 업데이트' 'Windows Update') }
  Add-Link 'winupdate' (Txt '윈도우 업데이트 열기' 'Open Windows Update') 'ms-settings:windowsupdate' (Txt '윈도우 업데이트 설정 화면을 엽니다.' 'Opens the Windows Update settings page.') ''
  if ($pending.Count) {
    Add-Result $cat '재시작 대기 중인 업데이트' $S_WARN ((Txt "다시 시작해야 끝나는 업데이트가 있습니다 ({0})." "There are updates that finish after a restart ({0}).") -f ($pending -join ', ')) (Txt '업데이트가 반쯤 적용된 상태라 느려지거나 불안정할 수 있습니다. 작업을 저장하고 PC를 [다시 시작]하세요.' 'Updates are half applied, which can make the PC slow or unstable. Save your work and [Restart] the PC.')
  } else {
    Add-Result $cat '재시작 대기 중인 업데이트' $S_OK (Txt '없음' 'None') ''
  }

  # --- 마지막 재시작 ---
  try {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $days = [math]::Floor(((Get-Date) - $os.LastBootUpTime).TotalDays)
    $fast = Get-FastStartupState
    Add-Raw (Txt '빠른 시작' 'Fast startup') $fast
    if ($days -ge 14 -and $fast -ne 'on') {
      Add-Result $cat '마지막 재시작' $S_INFO ((Txt "{0}일 전" "{0} days ago") -f $days) (Txt '2주 넘게 PC를 새로 시작하지 않은 상태입니다. 가끔은 [다시 시작]을 눌러 주면 쌓인 문제가 정리됩니다.' 'The PC has not been restarted for over 2 weeks. Pressing [Restart] now and then clears accumulated problems.')
    } elseif ($days -ge 14) {
      Add-Result $cat '마지막 재시작' $S_INFO ((Txt "{0}일 전" "{0} days ago") -f $days) (Txt '윈도우의 "빠른 시작" 기능 때문에 [시스템 종료] 후 다시 켜도 완전히 새로 시작한 것이 아닙니다. 가끔은 [다시 시작]을 눌러 주면 쌓인 문제가 정리됩니다.' 'Because of the Windows "Fast startup" feature, [Shut down] and turning on again is not a full fresh start. Pressing [Restart] now and then clears accumulated problems.')
    } else {
      Add-Result $cat '마지막 재시작' $S_INFO ((Txt "{0}일 전" "{0} days ago") -f $days) ''
    }
  } catch { }
}

# ============================================================
# 지난번 결과와 비교
# ============================================================
function Get-StatusRank([string]$s) {
  switch ($s) {
    $S_BAD  { return 3 }
    $S_WARN { return 2 }
    $S_OK   { return 0 }
    $S_INFO { return 0 }
    default { return -1 }
  }
}

# 항목별로 '비교할 핵심 값'만 꺼냅니다(판정 기준이 바뀌어도 실제 변화만 잡기 위해).
# Num 은 클수록 좋은 값.
function Get-CompareFact([string]$Item, [string]$Found) {
  if ($Item -like 'SSD PCIe 연결: *') {
    if ($Found -match '(?:현재|now) x(\d+) \(PCIe (\d+)\.0\)') {
      $w = [int]$Matches[1]; $g = [int]$Matches[2]
      return @{ Text = ("PCIe {0}.0 x{1}" -f $g, $w); Num = (Get-PcieBandwidth $g $w) }
    }
    return $null
  }
  if ($Item -like 'PCIe 연결: *') {
    if ($Found -match '(?:현재|now) x(\d+)') { $w = [int]$Matches[1]; return @{ Text = ("x{0}" -f $w); Num = $w } }
    return $null
  }
  if ($Item -match '^모니터 \d+: ') {
    if ($Found -match '(\d+)x(\d+), (?:현재|now) (\d+)Hz') { return @{ Text = ("{0}x{1} {2}Hz" -f $Matches[1], $Matches[2], $Matches[3]); Num = [int]$Matches[3] } }
    return $null
  }
  if ($Item -eq '채널(싱글/듀얼)') {
    $slots = ''
    if ($Found -match '(?:슬롯|Slots): (.+)$') { $slots = ' (' + (($Matches[1] -replace '\s*BANK\s*\d+', '').Trim()) + ')' }
    if ($Found -match '듀얼|dual channel') { return @{ Text = ((Txt '듀얼 채널' 'dual channel') + $slots); Num = 2 } }
    if ($Found -match '싱글|single channel') { return @{ Text = ((Txt '싱글 채널' 'single channel') + $slots); Num = 1 } }
    return $null
  }
  if ($Item -like '그래픽 드라이버 멈춤*' -or $Item -like '블루스크린*' -or $Item -like '갑자기 꺼짐*' -or $Item -like '하드웨어 오류 기록*') {
    # 세는 방법이 바뀌거나 30일이 지나 개수가 줄어도 '새로 생긴 기록'이 없으면 변화 없음으로 봄 (마지막 기록이 더 최근 = 나빠짐)
    # 예전 결과에는 날짜만 있으므로, 한쪽에 시각이 없으면 날짜끼리 비교 (Short)
    if ($Found -match '(?:가장 최근|latest) (\d{4})-(\d{2})-(\d{2})(?: (\d{2}):(\d{2}))?') {
      $y = $Matches[1]; $mo = $Matches[2]; $dd = $Matches[3]; $hh = $Matches[4]; $mi = $Matches[5]
      $day = @{ Text = ((Txt "마지막 기록 {0}-{1}-{2}" "last record {0}-{1}-{2}") -f $y, $mo, $dd); Num = -[double]($y + $mo + $dd); Level = 'day' }
      if ($hh) { return @{ Text = ((Txt "마지막 기록 {0}-{1}-{2} {3}:{4}" "last record {0}-{1}-{2} {3}:{4}") -f $y, $mo, $dd, $hh, $mi); Num = -[double]($y + $mo + $dd + $hh + $mi); Level = 'min'; Short = $day } }
      return $day
    }
    return $null
  }
  if ($Item -like '램 속도*') {
    if ($Found -match '(?:현재|now at) (\d+) MT/s') { return @{ Text = ("{0} MT/s" -f $Matches[1]); Num = [int]$Matches[1] } }
    if ($Found -match '(\d+) MT/s로') { return @{ Text = ("{0} MT/s" -f $Matches[1]); Num = [int]$Matches[1] } }
    return $null
  }
  return $null
}

function Get-DownloadsFolder {
  try {
    $v = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders' -ErrorAction Stop).'{374DE290-123F-4565-9164-39C4925E467B}'
    if ($v) { return [string]$v }
  } catch { }
  if ($env:USERPROFILE) { return (Join-Path $env:USERPROFILE 'Downloads') }
  return $null
}

function Get-HistoryPath {
  if (-not $env:LOCALAPPDATA) { return $null }
  return (Join-Path (Join-Path $env:LOCALAPPDATA 'PC-Check') 'last-result.json')
}

# 예전 TXT 결과(v0.1 포함) 중 가장 최근 것을 찾습니다.
function Find-BaselineTxt {
  $dirs = New-Object System.Collections.Generic.List[string]
  $cands = @($PSScriptRoot)
  if ($PSScriptRoot) { $cands += (Split-Path -Parent $PSScriptRoot) }
  $cands += [Environment]::GetFolderPath('Desktop')
  $cands += (Get-DownloadsFolder)
  foreach ($d in $cands) {
    if ($d -and (Test-Path -LiteralPath $d) -and -not ($dirs -contains $d)) { $dirs.Add($d) }
  }
  $best = $null
  foreach ($d in $dirs) {
    try {
      foreach ($f in @(Get-ChildItem -LiteralPath $d -Filter 'PC진단_결과_*.txt' -File -Recurse -Depth 3 -ErrorAction SilentlyContinue)) {
        if (-not $best -or $f.LastWriteTime -gt $best.LastWriteTime) { $best = $f }
      }
    } catch { }
  }
  return $best
}

function Read-BaselineTxt([string]$Path) {
  $entries = New-Object System.Collections.Generic.List[object]
  $ver = ''; $time = ''; $cat = ''; $inRes = $false
  foreach ($l in [System.IO.File]::ReadAllLines($Path)) {
    if (-not $inRes) {
      if ($l -match '^PC 진단 결과 \((?:읽기 전용 )?v([0-9.]+)\)') { $ver = $Matches[1] }
      elseif ($l -match '^생성: (\d{4}-\d{2}-\d{2} \d{2}:\d{2})') { $time = $Matches[1] }
      elseif ($l -eq '[결과]') { $inRes = $true }
      continue
    }
    if ($l -match '^\[') { break }
    if ($l -match '^■ (.+)$') { $cat = $Matches[1].Trim(); continue }
    if ($l -match '^  \[([^\]]+)\] (.+)$') {
      $entries.Add([pscustomobject]@{ Category = $cat; Status = $Matches[1]; Rest = $Matches[2]; Used = $false })
    }
  }
  return @{ Version = $ver; Time = $time; Entries = $entries }
}

function Read-BaselineJson([string]$Path) {
  $o = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json
  $entries = New-Object System.Collections.Generic.List[object]
  foreach ($r in @($o.Results)) {
    $entries.Add([pscustomobject]@{ Category = [string]$r.Category; Status = [string]$r.Status; Rest = ([string]$r.Item + ': ' + [string]$r.Found); Used = $false })
  }
  return @{ Version = [string]$o.Version; Time = [string]$o.Time; Entries = $entries }
}

# 이 PC에 저장해 둔 기록(last-result.json)이 있으면 항상 그것과 비교합니다.
# 바탕화면 등에 있는 TXT는 다른 사람 PC의 결과일 수도 있어서, 기록이 없을 때(처음 쓰는 버전·예전 버전)만 씁니다.
function Get-Baseline {
  $hp = Get-HistoryPath
  if ($hp -and (Test-Path -LiteralPath $hp)) {
    try { return (Read-BaselineJson $hp) } catch { Add-Raw (Txt '이전 기록 읽기 오류' 'Previous record read error') $_.Exception.Message }
  }
  $txt = $null
  try { $txt = Find-BaselineTxt } catch { }
  try {
    if ($txt) { return (Read-BaselineTxt $txt.FullName) }
  } catch {
    Add-Raw (Txt '이전 결과 읽기 오류' 'Previous result read error') $_.Exception.Message
  }
  return $null
}

function Compare-WithBaseline($Base) {
  $list = New-Object System.Collections.Generic.List[object]
  if (-not $Base) { return ,$list }
  foreach ($r in $Results) {
    $prefix = $r.Item + ': '
    $old = $null
    foreach ($e in $Base.Entries) {
      if (-not $e.Used -and $e.Category -eq $r.Category -and ([string]$e.Rest).StartsWith($prefix, [StringComparison]::Ordinal)) { $old = $e; break }
    }
    if (-not $old) { continue }
    $old.Used = $true
    $oldFound = ([string]$old.Rest).Substring($prefix.Length)
    $ro = Get-StatusRank $old.Status
    $rn = Get-StatusRank $r.Status
    if ($ro -lt 0 -or $rn -lt 0) { continue }
    $fo = Get-CompareFact $r.Item $oldFound
    $fn = Get-CompareFact $r.Item $r.Found
    if ($fo -and $fn -and [string]$fo.Level -ne [string]$fn.Level) {
      if ($fo.Short) { $fo = $fo.Short }
      if ($fn.Short) { $fn = $fn.Short }
    }
    $dir = ''
    if ($fo -and $fn) {
      if ($fo.Text -eq $fn.Text) { continue }
      $from = $fo.Text; $to = $fn.Text
      if ($null -ne $fo.Num -and $null -ne $fn.Num -and $fo.Num -ne $fn.Num) {
        if ($fn.Num -gt $fo.Num) { $dir = '좋아짐' } else { $dir = '나빠짐' }
      } elseif ($rn -lt $ro) { $dir = '좋아짐' }
      elseif ($rn -gt $ro) { $dir = '나빠짐' }
      else { $dir = '바뀜' }
    } else {
      if ($ro -eq $rn) { continue }
      if ($oldFound.Length -le 40 -and $r.Found.Length -le 40) { $from = $oldFound; $to = $r.Found }
      else { $from = (Tk $old.Status); $to = (Tk $r.Status) }
      if ($rn -lt $ro) { $dir = '좋아짐' } else { $dir = '나빠짐' }
    }
    $list.Add([pscustomobject]@{ Dir = $dir; Category = $r.Category; Item = $r.Item; From = $from; To = $to })
  }
  return ,$list
}

function Save-History {
  $hp = Get-HistoryPath
  if (-not $hp) { return }
  try {
    $dir = Split-Path -Parent $hp
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null }
    $obj = [ordered]@{
      Version = $ScriptVersion
      Time    = $RunTime
      Results = @($Results | ForEach-Object { [ordered]@{ Category = $_.Category; Item = $_.Item; Status = $_.Status; Found = $_.Found } })
    }
    [System.IO.File]::WriteAllText($hp, ($obj | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($true)))
  } catch { }
}

# ============================================================
# 결과 출력
# ============================================================
function Get-StatusColor([string]$s) {
  switch ($s) {
    $S_BAD  { return 'Red' }
    $S_WARN { return 'Yellow' }
    $S_OK   { return 'Green' }
    $S_INFO { return 'Cyan' }
    default { return 'DarkGray' }
  }
}

function Get-StatusClass([string]$s) {
  switch ($s) {
    $S_BAD  { return 'bad' }
    $S_WARN { return 'warn' }
    $S_OK   { return 'ok' }
    $S_INFO { return 'info' }
    default { return 'na' }
  }
}

function Get-DirColor([string]$d) {
  switch ($d) { '좋아짐' { return 'Green' } '나빠짐' { return 'Red' } default { return 'Cyan' } }
}

function Get-DirClass([string]$d) {
  switch ($d) { '좋아짐' { return 'up' } '나빠짐' { return 'down' } default { return 'mid' } }
}

function Get-BaselineLabel {
  if (-not $Baseline) { return '' }
  $t = $Baseline.Time
  if (-not $t) { $t = (Txt '날짜 모름' 'unknown date') }
  $v = $Baseline.Version
  if ($v) { return ((Txt "{0} 결과 (v{1})" "{0} result (v{1})") -f $t, $v) }
  return ((Txt "{0} 결과" "{0} result") -f $t)
}

function Get-Counts {
  return [ordered]@{
    $S_BAD  = @($Results | Where-Object { $_.Status -eq $S_BAD }).Count
    $S_WARN = @($Results | Where-Object { $_.Status -eq $S_WARN }).Count
    $S_OK   = @($Results | Where-Object { $_.Status -eq $S_OK }).Count
    $S_INFO = @($Results | Where-Object { $_.Status -eq $S_INFO }).Count
    $S_NA   = @($Results | Where-Object { $_.Status -eq $S_NA }).Count
  }
}

function Get-CountsText {
  $c = Get-Counts
  return (($c.Keys | ForEach-Object { (Txt "{0} {1}개" "{0} {1}") -f (Tk $_), $c[$_] }) -join ' · ')
}

function Write-ConsoleReport {
  Write-Host ''
  Write-Host (Txt '==================== 진단 결과 ====================' '==================== Results ====================') -ForegroundColor White
  Write-Host (Get-CountsText)
  foreach ($c in $CategoryOrder) {
    $items = @($Results | Where-Object { $_.Category -eq $c })
    if ($items.Count -eq 0) { continue }
    Write-Host ''
    Write-Host ("■ " + (Tk $c)) -ForegroundColor White
    foreach ($r in $items) {
      Write-Host ("  [{0}] " -f (Tk $r.Status)) -ForegroundColor (Get-StatusColor $r.Status) -NoNewline
      Write-Host ("{0}: {1}" -f (Tk $r.Item), $r.Found)
      if ($r.Advice -and $r.Status -ne $S_OK) { Write-Host ("        → " + $r.Advice) -ForegroundColor DarkGray }
    }
  }

  Write-Host ''
  Write-Host (Txt '==================== 지난번과 비교 ====================' '==================== Compared with last time ====================') -ForegroundColor White
  if (-not $Baseline) {
    Write-Host (Txt '이전 결과가 없어 비교하지 않았습니다. 다음 실행부터 지난번과 비교해 보여 줍니다.' 'No previous result, so nothing was compared. From the next run, changes since last time will be shown.') -ForegroundColor DarkGray
  } else {
    Write-Host ((Txt "기준: " "Baseline: ") + (Get-BaselineLabel)) -ForegroundColor DarkGray
    if ($Changes.Count -eq 0) {
      Write-Host (Txt '  지난번과 달라진 점이 없습니다.' '  No changes since last time.')
    } else {
      foreach ($c in $Changes) {
        Write-Host ("  [{0}] " -f (Tk $c.Dir)) -ForegroundColor (Get-DirColor $c.Dir) -NoNewline
        Write-Host ("{0}: {1} → {2}" -f (Tk $c.Item), $c.From, $c.To)
      }
    }
  }
}

function Get-CardHtml($r) {
  $h = '<div class="card ' + (Get-StatusClass $r.Status) + '"><div class="row"><span class="badge">' + (HtmlEnc (Tk $r.Status)) + '</span><span class="item">' + (HtmlEnc (Tk $r.Item)) + '</span></div>'
  $h += '<div class="found">' + (HtmlEnc $r.Found) + '</div>'
  if ($r.Advice) { $h += '<div class="advice">' + (HtmlEnc $r.Advice) + '</div>' }
  $h += '</div>'
  return $h
}

$ReportCss = @'
:root{--bg:#f5f6f8;--card:#fff;--text:#1d2330;--muted:#5b6475;--line:#e2e5ea;--ok:#1a7f4b;--warn:#a35f00;--bad:#c62828;--info:#2f5fa7;--na:#6b7280}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);font-family:"Malgun Gothic","맑은 고딕","Apple SD Gothic Neo",system-ui,sans-serif;line-height:1.6}
main{max-width:880px;margin:0 auto;padding:32px 20px 64px}
h1{font-size:26px;margin:0 0 4px}
h2{font-size:19px;margin:34px 0 12px;padding-bottom:6px;border-bottom:1px solid var(--line)}
h3{font-size:15px;margin:22px 0 6px;color:var(--muted)}
.meta{color:var(--muted);font-size:13px;margin:0 0 18px}
.chips{display:flex;flex-wrap:wrap;gap:8px;margin:4px 0 8px}
.chip{padding:6px 12px;border-radius:999px;background:var(--card);border:1px solid var(--line);font-size:14px}
.chip b{margin-left:6px}
.chip.bad b{color:var(--bad)}.chip.warn b{color:var(--warn)}.chip.ok b{color:var(--ok)}.chip.info b{color:var(--info)}.chip.na b{color:var(--na)}
table.sys{width:100%;border-collapse:collapse;background:var(--card);border:1px solid var(--line);font-size:14px}
table.sys th{text-align:left;width:110px;color:var(--muted);font-weight:normal;padding:8px 12px;border-bottom:1px solid var(--line);vertical-align:top}
table.sys td{padding:8px 12px;border-bottom:1px solid var(--line)}
.card{background:var(--card);border:1px solid var(--line);border-left:5px solid var(--na);border-radius:8px;padding:12px 14px;margin:8px 0}
.card.ok{border-left-color:var(--ok)}.card.warn{border-left-color:var(--warn)}.card.bad{border-left-color:var(--bad)}.card.info{border-left-color:var(--info)}
.row{display:flex;gap:10px;align-items:center;flex-wrap:wrap}
.badge{font-size:12px;font-weight:bold;padding:2px 8px;border-radius:6px;color:#fff;background:var(--na);white-space:nowrap}
.ok .badge{background:var(--ok)}.warn .badge{background:var(--warn)}.bad .badge{background:var(--bad)}.info .badge{background:var(--info)}
.item{font-weight:bold}
.found{margin-top:6px;font-size:14px}
.advice{margin-top:6px;font-size:14px;color:var(--muted);padding-left:12px;border-left:2px solid var(--line)}
.empty{color:var(--muted);font-size:14px}
.chg{display:flex;flex-wrap:wrap;gap:4px 12px;align-items:baseline;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:10px 14px;margin:6px 0;font-size:14px}
.chg .dir{font-size:12px;font-weight:bold;padding:2px 8px;border-radius:6px;color:#fff;background:var(--info);white-space:nowrap}
.chg.up .dir{background:var(--ok)}.chg.down .dir{background:var(--bad)}
.chg .citem{font-weight:bold}
.chg .ft{color:var(--muted)}
details{margin-top:30px;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:10px 14px}
summary{cursor:pointer;color:var(--muted)}
pre{white-space:pre-wrap;word-break:break-all;font-size:12px}
.foot{margin-top:28px;color:var(--muted);font-size:13px}
.fix{display:flex;flex-wrap:wrap;gap:4px 12px;align-items:baseline;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:10px 14px;margin:6px 0;font-size:14px}
.ftag{font-size:12px;font-weight:bold;padding:2px 8px;border-radius:6px;color:#fff;background:var(--na);white-space:nowrap}
.ftag.auto{background:var(--ok)}
.rb{font-size:12px;color:var(--warn);font-weight:bold}
ul.links{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:10px 14px 10px 34px;margin:8px 0;font-size:14px}
ul.links li{margin:5px 0}
a{color:var(--info)}
.caution{background:#fff8e6;border:1px solid #f0c36d;border-left:5px solid var(--warn);border-radius:8px;padding:12px 16px;margin:14px 0;font-size:14px}
.caution b{color:var(--warn)}
.caution ul{margin:8px 0 0;padding-left:20px}
.caution li{margin:4px 0}
.tools{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin:10px 0 0}
.tools button{font:inherit;font-size:13px;padding:6px 12px;border-radius:8px;border:1px solid var(--line);background:var(--card);color:var(--text);cursor:pointer}
.tools button:hover{border-color:var(--info)}
#tbMsg{font-size:13px;color:var(--ok)}
#sumText{position:absolute;left:-9999px;top:0;width:10px;height:10px}
body.only .card.ok,body.only .card.info,body.only .card.na{display:none}
@media print{.tools{display:none}}
'@

# 보고서 안의 버튼 동작 (문제만 보기, 요약 복사). 인터넷으로 보내는 것은 없음.
$ReportJs = @'
(function(){
var fb=document.getElementById('tbFilter'),cb=document.getElementById('tbCopy'),m=document.getElementById('tbMsg'),t=document.getElementById('sumText');
if(!fb||!cb||!t)return;
var onText=fb.textContent,only=false;
fb.onclick=function(){
only=!only;
if(only){document.body.className='only';fb.textContent=fb.getAttribute('data-off');}else{document.body.className='';fb.textContent=onText;}
var s=document.querySelectorAll('section.cat');
for(var i=0;i<s.length;i++){var n=s[i].querySelectorAll('.card.bad,.card.warn').length;s[i].style.display=(only&&n==0)?'none':'';}
};
function done(ok){m.style.color=ok?'':'#c62828';m.textContent=cb.getAttribute(ok?'data-ok':'data-fail');}
function oldCopy(){var r=false;try{t.focus();t.select();r=document.execCommand('copy');}catch(e){}done(r);}
cb.onclick=function(){
if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t.value).then(function(){done(true);},function(){oldCopy();});}else{oldCopy();}
};
})();
'@

function Build-Html {
  $sb = New-Object System.Text.StringBuilder
  if ($IsAdmin) { $adminText = (Txt '관리자 권한으로 실행' 'Run with administrator rights') } else { $adminText = (Txt '일반 권한으로 실행(일부 항목 확인 불가)' 'Run without administrator rights (some items not checked)') }
  [void]$sb.Append((Txt '<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>PC 진단 보고서</title><style>' '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>PC Check report</title><style>'))
  [void]$sb.Append($ReportCss)
  [void]$sb.Append('</style></head><body><main>')
  [void]$sb.Append((Txt '<h1>PC 진단 보고서</h1>' '<h1>PC Check report</h1>'))
  [void]$sb.Append('<p class="meta">' + (HtmlEnc ((Txt "{0} · PC 진단 v{1} · {2}" "{0} · PC Check v{1} · {2}") -f $RunTime, $ScriptVersion, $adminText)) + '</p>')

  $c = Get-Counts
  [void]$sb.Append('<div class="chips">')
  foreach ($k in $c.Keys) {
    [void]$sb.Append('<span class="chip ' + (Get-StatusClass $k) + '">' + (HtmlEnc (Tk $k)) + '<b>' + $c[$k] + '</b></span>')
  }
  [void]$sb.Append('</div>')

  # 보기 도구: 문제만 보기 / 요약 복사 (보고서 안에서만 동작, 외부로 보내는 것 없음)
  $fOn  = HtmlEnc (Txt '문제·확인 필요만 보기' 'Show only problems / checks')
  $fOff = HtmlEnc (Txt '모든 항목 보기' 'Show all items')
  [void]$sb.Append('<div class="tools"><button type="button" id="tbFilter" data-off="' + $fOff + '">' + $fOn + '</button>')
  [void]$sb.Append('<button type="button" id="tbCopy" data-ok="' + (HtmlEnc (Txt '복사했습니다. 붙여넣기(Ctrl+V) 하세요.' 'Copied. Paste it with Ctrl+V.')) + '" data-fail="' + (HtmlEnc (Txt '복사하지 못했습니다. TXT 파일을 열어 복사하세요.' 'Could not copy. Open the TXT file and copy from there.')) + '">' + (HtmlEnc (Txt '요약 복사 (AI·커뮤니티에 붙여넣기용)' 'Copy summary (to paste to an AI or a community)')) + '</button><span id="tbMsg"></span></div>')
  [void]$sb.Append('<textarea id="sumText" readonly aria-hidden="true">' + (HtmlEnc (Get-SummaryText)) + '</textarea>')

  [void]$sb.Append((Txt '<h2>지난번과 비교</h2>' '<h2>Compared with last time</h2>'))
  if (-not $Baseline) {
    [void]$sb.Append((Txt '<p class="empty">이전 결과가 없어 비교하지 않았습니다. 다음 실행부터 지난번과 비교해 보여 줍니다.</p>' '<p class="empty">No previous result, so nothing was compared. From the next run, changes since last time will be shown.</p>'))
  } else {
    [void]$sb.Append((Txt '<p class="meta">기준: ' '<p class="meta">Baseline: ') + (HtmlEnc (Get-BaselineLabel)) + '</p>')
    if ($Changes.Count -eq 0) {
      [void]$sb.Append((Txt '<p class="empty">지난번과 달라진 점이 없습니다.</p>' '<p class="empty">No changes since last time.</p>'))
    } else {
      foreach ($ch in $Changes) {
        [void]$sb.Append('<div class="chg ' + (Get-DirClass $ch.Dir) + '"><span class="dir">' + (HtmlEnc (Tk $ch.Dir)) + '</span><span class="citem">' + (HtmlEnc (Tk $ch.Item)) + '</span><span class="ft">' + (HtmlEnc ("{0} → {1}" -f $ch.From, $ch.To)) + '</span></div>')
      }
    }
  }

  [void]$sb.Append((Txt '<h2>PC 정보</h2><table class="sys">' '<h2>PC information</h2><table class="sys">'))
  foreach ($k in $Sys.Keys) {
    [void]$sb.Append('<tr><th>' + (HtmlEnc (Tk $k)) + '</th><td>' + (HtmlEnc ([string]$Sys[$k])) + '</td></tr>')
  }
  [void]$sb.Append('</table>')

  [void]$sb.Append((Txt '<h2>먼저 확인할 항목</h2>' '<h2>Check these first</h2>'))
  $top = @($Results | Where-Object { $_.Status -eq $S_BAD }) + @($Results | Where-Object { $_.Status -eq $S_WARN })
  if ($top.Count -eq 0) {
    [void]$sb.Append((Txt '<p class="empty">문제나 확인이 필요한 항목이 없습니다.</p>' '<p class="empty">No items with problems or needing a check.</p>'))
  } else {
    foreach ($r in $top) { [void]$sb.Append((Get-CardHtml $r)) }
  }

  [void]$sb.Append((Txt '<h2>고칠 수 있는 항목</h2>' '<h2>Items that can be fixed</h2>'))
  if ($FixItems.Count -eq 0) {
    [void]$sb.Append((Txt '<p class="empty">이 프로그램이 바로 고칠 수 있는 항목이 없습니다.</p>' '<p class="empty">There are no items this program can fix directly.</p>'))
  } else {
    [void]$sb.Append((Txt '<p class="meta">이 보고서를 연 뒤 뜨는 "고치기" 창에서 고를 수 있습니다. [자동 최적화]는 초록색 "자동 최적화" 표시가 있는 안전한 항목만 바꿉니다. 바꾸기 전 원래 값을 저장하므로 되돌릴 수 있습니다.</p>' '<p class="meta">You can choose them in the "Fix" window that opens after this report. [Auto optimize] changes only the safe items marked with the green "Auto optimize" tag. The original values are saved before any change, so you can undo.</p>'))
    foreach ($f in $FixItems) {
      if ($f.Safe) { $tag = (Txt '<span class="ftag auto">자동 최적화</span>' '<span class="ftag auto">Auto optimize</span>') } else { $tag = (Txt '<span class="ftag">직접 선택</span>' '<span class="ftag">Choose yourself</span>') }
      $rbh = ''
      if ($f.Reboot) { $rbh = (Txt '<span class="rb">재시작 필요</span>' '<span class="rb">Restart needed</span>') }
      [void]$sb.Append('<div class="fix">' + $tag + '<span class="citem">' + (HtmlEnc $f.Title) + '</span><span class="ft">' + (HtmlEnc ("{0} → {1}" -f $f.From, $f.To)) + '</span>' + $rbh + '</div>')
    }
  }
  if ($FixNeedAdmin -gt 0) { [void]$sb.Append('<p class="meta">' + (HtmlEnc ((Txt "관리자 권한 없이 실행해서 {0}개 항목은 고치기 목록에서 빠졌습니다." "Run without administrator rights, so {0} items were left out of the fix list.") -f $FixNeedAdmin)) + '</p>') }

  [void]$sb.Append((Txt '<h2>전체 결과</h2>' '<h2>All results</h2>'))
  foreach ($cat in $CategoryOrder) {
    $items = @($Results | Where-Object { $_.Category -eq $cat })
    if ($items.Count -eq 0) { continue }
    [void]$sb.Append('<section class="cat"><h3>' + (HtmlEnc (Tk $cat)) + '</h3>')
    foreach ($r in $items) { [void]$sb.Append((Get-CardHtml $r)) }
    [void]$sb.Append('</section>')
  }

  [void]$sb.Append((Txt '<h2>드라이버·BIOS 확인</h2>' '<h2>Driver and BIOS check</h2>'))
  [void]$sb.Append((Txt '<p class="meta">이 프로그램은 드라이버와 BIOS를 직접 설치하거나 바꾸지 않습니다. 아래 공식 페이지에서 확인하세요.</p>' '<p class="meta">This program does not install or change drivers or the BIOS. Check on the official pages below.</p>'))
  $web = @($OpenLinks | Where-Object { ([string]$_.Target) -match '^https://' })
  if ($web.Count -gt 0) {
    [void]$sb.Append('<ul class="links">')
    foreach ($l in $web) {
      [void]$sb.Append('<li><a href="' + (HtmlEnc $l.Target) + '" target="_blank" rel="noopener">' + (HtmlEnc $l.Title) + '</a>')
      if ($l.Note) { [void]$sb.Append(' <span class="ft">- ' + (HtmlEnc $l.Note) + '</span>') }
      [void]$sb.Append('</li>')
    }
    [void]$sb.Append('</ul>')
  }
  if ($BiosInfo -and $BiosInfo.Version) {
    $bv = [string]$BiosInfo.Version
    if ($BiosInfo.Date) { $bv += (' (' + $BiosInfo.Date + ')') }
    [void]$sb.Append((Txt '<p class="meta">지금 BIOS: ' '<p class="meta">Current BIOS: ') + (HtmlEnc $bv) + '</p>')
  }
  [void]$sb.Append((Txt '<div class="caution"><b>⚠ BIOS 주의사항</b><ul>' '<div class="caution"><b>⚠ BIOS cautions</b><ul>'))
  foreach ($c in (Get-BiosCaution)) { [void]$sb.Append('<li>' + (HtmlEnc $c) + '</li>') }
  [void]$sb.Append('</ul></div>')

  [void]$sb.Append((Txt '<details><summary>원본 데이터 (문제 해결용)</summary><pre>' '<details><summary>Raw data (for troubleshooting)</summary><pre>'))
  [void]$sb.Append((HtmlEnc ($RawLog -join "`n")))
  [void]$sb.Append('</pre></details>')
  [void]$sb.Append((Txt '<p class="foot">점검은 PC 설정을 바꾸지 않고 정보만 읽어서 만들었습니다. 설정은 점검 뒤에 뜨는 "고치기" 창에서 직접 고른 항목만 바뀌고, 바꾸기 전 값을 저장해 되돌릴 수 있습니다. BIOS와 드라이버는 직접 바꾸지 않습니다. "추정"이라고 적힌 항목은 확실하지 않을 수 있습니다.</p>' '<p class="foot">The check only read information without changing PC settings. Settings change only for items you choose in the "Fix" window after the check, and the previous values are saved so you can undo. Drivers and the BIOS are never changed directly. Items marked "estimated" may not be certain.</p>'))
  [void]$sb.Append('</main><script>' + $ReportJs + '</script></body></html>')
  return $sb.ToString()
}

# 요약 글 (보고서의 [요약 복사] 버튼용): 정상 항목과 원본 데이터를 뺀 짧은 글
function Get-SummaryText {
  $sb = New-Object System.Text.StringBuilder
  if ($IsAdmin) { $adminText = (Txt '예' 'Yes') } else { $adminText = (Txt '아니요' 'No') }
  [void]$sb.AppendLine(((Txt "PC 진단 요약 (v{0}, {1}, 관리자 권한: {2})" "PC Check summary (v{0}, {1}, administrator rights: {2})") -f $ScriptVersion, $RunTime, $adminText))
  [void]$sb.AppendLine(((Txt "요약: {0}" "Summary: {0}") -f (Get-CountsText)))
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[PC 정보]' '[PC information]'))
  foreach ($k in $Sys.Keys) { [void]$sb.AppendLine(("{0}: {1}" -f (Tk $k), $Sys[$k])) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[정상이 아닌 항목]' '[Items that are not OK]'))
  $n = 0
  foreach ($st in @($S_BAD, $S_WARN, $S_NA, $S_INFO)) {
    foreach ($r in @($Results | Where-Object { $_.Status -eq $st })) {
      [void]$sb.AppendLine(("[{0}] {1} / {2}: {3}" -f (Tk $r.Status), (Tk $r.Category), (Tk $r.Item), $r.Found))
      if ($r.Advice -and ($st -eq $S_BAD -or $st -eq $S_WARN)) { [void]$sb.AppendLine(("    → {0}" -f $r.Advice)) }
      $n++
    }
  }
  if ($n -eq 0) { [void]$sb.AppendLine((Txt '없음' 'None')) }
  if ($Baseline -and $Changes.Count -gt 0) {
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine((Txt '[지난번과 달라진 점]' '[Changes since last time]'))
    foreach ($ch in $Changes) { [void]$sb.AppendLine(("{0} - {1}: {2} → {3}" -f (Tk $ch.Dir), (Tk $ch.Item), $ch.From, $ch.To)) }
  }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '(자세한 원본 데이터는 결과 TXT 파일에 있습니다. 와이파이 이름·시리얼 번호·사용자 이름·컴퓨터 이름은 넣지 않았습니다.)' '(Detailed raw data is in the result TXT file. The Wi-Fi name, serial numbers, user name and computer name are not included.)'))
  return $sb.ToString()
}

function Build-Txt {
  $sb = New-Object System.Text.StringBuilder
  if ($IsAdmin) { $adminText = (Txt '예' 'Yes') } else { $adminText = (Txt '아니요' 'No') }
  [void]$sb.AppendLine(((Txt "PC 진단 결과 (v{0})" "PC Check result (v{0})") -f $ScriptVersion))
  [void]$sb.AppendLine(((Txt "생성: {0}, 관리자 권한: {1}" "Created: {0}, administrator rights: {1}") -f $RunTime, $adminText))
  [void]$sb.AppendLine(((Txt "요약: {0}" "Summary: {0}") -f (Get-CountsText)))
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[지난번과 비교]' '[Compared with last time]'))
  if (-not $Baseline) {
    [void]$sb.AppendLine((Txt '이전 결과가 없어 비교하지 않았습니다.' 'No previous result, so nothing was compared.'))
  } else {
    [void]$sb.AppendLine(((Txt "기준: {0}" "Baseline: {0}") -f (Get-BaselineLabel)))
    if ($Changes.Count -eq 0) {
      [void]$sb.AppendLine((Txt '달라진 점 없음' 'No changes'))
    } else {
      foreach ($ch in $Changes) { [void]$sb.AppendLine(("  {0} - {1}: {2} → {3}" -f (Tk $ch.Dir), (Tk $ch.Item), $ch.From, $ch.To)) }
    }
  }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[PC 정보]' '[PC information]'))
  foreach ($k in $Sys.Keys) { [void]$sb.AppendLine(("{0}: {1}" -f (Tk $k), $Sys[$k])) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[결과]' '[Results]'))
  foreach ($cat in $CategoryOrder) {
    $items = @($Results | Where-Object { $_.Category -eq $cat })
    if ($items.Count -eq 0) { continue }
    [void]$sb.AppendLine(("■ {0}" -f (Tk $cat)))
    foreach ($r in $items) {
      [void]$sb.AppendLine(("  [{0}] {1}: {2}" -f (Tk $r.Status), (Tk $r.Item), $r.Found))
      if ($r.Advice -and $r.Status -ne $S_OK) { [void]$sb.AppendLine(("      → {0}" -f $r.Advice)) }
    }
    [void]$sb.AppendLine('')
  }
  [void]$sb.AppendLine((Txt '[고칠 수 있는 항목]' '[Items that can be fixed]'))
  if ($FixItems.Count -eq 0) { [void]$sb.AppendLine((Txt '  없음' '  None')) }
  foreach ($f in $FixItems) {
    if ($f.Safe) { $tag = (Txt '자동 최적화' 'Auto optimize') } else { $tag = (Txt '직접 선택' 'Choose yourself') }
    $rbt = ''
    if ($f.Reboot) { $rbt = (Txt ' (재시작 필요)' ' (restart needed)') }
    [void]$sb.AppendLine(("  - ({0}) {1}: {2} → {3}{4}" -f $tag, $f.Title, $f.From, $f.To, $rbt))
  }
  if ($FixNeedAdmin -gt 0) { [void]$sb.AppendLine(((Txt "  (관리자 권한 없이 실행해서 {0}개 항목은 빠짐)" "  ({0} items left out because it was run without administrator rights)") -f $FixNeedAdmin)) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[드라이버·BIOS 확인]' '[Driver and BIOS check]'))
  foreach ($l in @($OpenLinks | Where-Object { ([string]$_.Target) -match '^https://' })) { [void]$sb.AppendLine(("  - {0}: {1}" -f $l.Title, $l.Target)) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[BIOS 주의사항]' '[BIOS cautions]'))
  foreach ($c in (Get-BiosCaution)) { [void]$sb.AppendLine(("  - {0}" -f $c)) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine((Txt '[원본 데이터]' '[Raw data]'))
  [void]$sb.AppendLine(($RawLog -join "`r`n"))
  return $sb.ToString()
}

# ============================================================
# 고치기 (점검이 끝난 뒤, 사용자가 고른 항목만 바꿉니다)
#  - 바꾸기 전에 원래 값을 %LOCALAPPDATA%\PC-Check\fix-backup-*.json 에 먼저 저장합니다.
#    저장에 실패하면 그 항목은 바꾸지 않습니다.
#  - BIOS·드라이버는 절대 바꾸지 않습니다. 공식 페이지를 열어 주기만 합니다.
# ============================================================
$FixUiCs = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

public class PcFixRow {
    public string Id;
    public string Category;
    public string Title;
    public string From;
    public string To;
    public string Note;
    public bool Safe;
    public bool Reboot;
}

public class PcFixLink {
    public string Title;
    public string Target;
    public string Note;
    public string Caution;
}

public class PcFixChoice {
    public string Action = "close";
    public string[] Ids = new string[0];
}

public static class PcFixUi {
    public static string FontName = "Malgun Gothic";
    public static bool En = false;   // true = 영어 화면
    static string T(string ko, string en) { return En ? en : ko; }
    public static float ScaleOverride = 0f;   // 시험용 (0 = 화면 배율을 그대로 씀)
    static bool inited = false;
    static float scale = 1f;

    [DllImport("kernel32.dll")] static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);

    static void Init() {
        if (inited) return;
        inited = true;
        try { Application.EnableVisualStyles(); } catch { }
        // 윈도우 화면 배율(125%·150% 등)만큼 고정 크기를 키움. 배율을 모르는 창이면 96이라 그대로(1배)
        try { using (Form t = new Form()) using (Graphics g = t.CreateGraphics()) { if (g.DpiX > 0) scale = g.DpiX / 96f; } } catch { }
        if (ScaleOverride > 0f) scale = ScaleOverride;
        if (scale < 1f) scale = 1f;
    }

    static int S(int px) { return (int)Math.Round(px * scale); }

    // 화면보다 커지지 않게
    static Size Fit(int w, int h) {
        Rectangle wa = Screen.PrimaryScreen.WorkingArea;
        return new Size(Math.Min(S(w), (int)(wa.Width * 0.95)), Math.Min(S(h), (int)(wa.Height * 0.95)));
    }

    static Font Fnt(float size, FontStyle style) {
        return new Font(FontName, size, style);
    }

    public static void FocusConsole() {
        try {
            IntPtr h = GetConsoleWindow();
            if (h != IntPtr.Zero) { ShowWindow(h, 9); SetForegroundWindow(h); }
        } catch { }
    }

    // 다른 창(브라우저 등) 뒤에 숨지 않도록 맨 위에 뜨는 메시지 상자
    static DialogResult TopBox(IWin32Window owner, string text, string title, MessageBoxButtons buttons, MessageBoxIcon icon) {
        if (owner != null) return MessageBox.Show(owner, text, title, buttons, icon);
        using (Form o = new Form()) {
            o.TopMost = true;
            o.ShowInTaskbar = false;
            o.FormBorderStyle = FormBorderStyle.None;
            o.StartPosition = FormStartPosition.CenterScreen;
            o.Size = new Size(1, 1);
            o.Opacity = 0;
            o.Show();
            o.Activate();
            DialogResult r = MessageBox.Show(o, text, title, buttons, icon);
            o.Close();
            return r;
        }
    }

    public static bool Ask(string title, string text) {
        Init();
        return TopBox(null, text, title, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;
    }

    public static void Info(string title, string text) {
        Init();
        TopBox(null, text, title, MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    public static bool Open(string target) {
        try {
            Process.Start(target);
            return true;
        } catch (Exception ex) {
            TopBox(null, T("열지 못했습니다: ", "Could not open: ") + ex.Message, T("PC 진단", "PC Check"), MessageBoxButtons.OK, MessageBoxIcon.Information);
            return false;
        }
    }

    static string ListText(List<PcFixRow> rows) {
        StringBuilder sb = new StringBuilder();
        int n = 0;
        foreach (PcFixRow r in rows) {
            n++;
            if (n > 14) { sb.AppendLine(T("- … 외 " + (rows.Count - 14) + "개", "- … and " + (rows.Count - 14) + " more")); break; }
            sb.Append("- ").Append(r.Title).Append(": ").Append(r.From).Append(" → ").Append(r.To);
            if (r.Reboot) sb.Append(T(" (재시작 후 적용)", " (applies after restart)"));
            sb.AppendLine();
        }
        return sb.ToString();
    }

    static Button Btn(string text, bool strong) {
        Button b = new Button();
        b.Text = text;
        b.AutoSize = true;
        b.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        b.Padding = new Padding(10, 4, 10, 4);
        b.Margin = new Padding(6, 0, 0, 0);
        if (strong) b.Font = Fnt(9.75f, FontStyle.Bold);
        return b;
    }

    static void LinkClick(object sender, EventArgs e) {
        Button b = (Button)sender;
        PcFixLink l = (PcFixLink)b.Tag;
        if (!string.IsNullOrEmpty(l.Caution)) {
            DialogResult d = TopBox(b.FindForm(), l.Caution + T("\r\n\r\n위 내용을 읽었다면 [확인]을 눌러 페이지를 여세요.", "\r\n\r\nIf you have read the above, press [OK] to open the page."), T("주의 - ", "Caution - ") + l.Title, MessageBoxButtons.OKCancel, MessageBoxIcon.Warning);
            if (d != DialogResult.OK) return;
        }
        Open(l.Target);
    }

    public static PcFixChoice Show(PcFixRow[] rowArr, PcFixLink[] linkArr, string header, string undoText) {
        Init();
        List<PcFixRow> rows = new List<PcFixRow>(rowArr == null ? new PcFixRow[0] : rowArr);
        PcFixLink[] links = (linkArr == null) ? new PcFixLink[0] : linkArr;
        PcFixChoice choice = new PcFixChoice();

        Form f = new Form();
        f.Text = T("PC 진단 - 고치기", "PC Check - Fix");
        f.Font = Fnt(9.75f, FontStyle.Regular);
        f.StartPosition = FormStartPosition.CenterScreen;
        f.Size = Fit(980, 700);
        f.MinimumSize = Fit(780, 540);
        f.TopMost = true;
        // 보고서(브라우저)가 늦게 열려도 이 창이 가려지지 않도록 몇 초 동안 맨 위에 둠
        f.Shown += delegate {
            f.Activate();
            System.Windows.Forms.Timer top = new System.Windows.Forms.Timer();
            top.Interval = 6000;
            top.Tick += delegate { top.Stop(); top.Dispose(); f.TopMost = false; };
            top.Start();
        };

        TableLayoutPanel t = new TableLayoutPanel();
        t.Dock = DockStyle.Fill;
        t.Padding = new Padding(14, 12, 14, 12);
        t.ColumnCount = 1;
        t.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100f));
        t.RowCount = 6;
        t.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        t.RowStyles.Add(new RowStyle(SizeType.Percent, 100f));
        t.RowStyles.Add(new RowStyle(SizeType.Absolute, S(84)));
        t.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        t.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        t.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        f.Controls.Add(t);

        Label head = new Label();
        head.Text = header;
        head.AutoSize = true;
        head.MaximumSize = new Size(S(930), 0);
        head.Margin = new Padding(0, 0, 0, 10);
        t.Controls.Add(head, 0, 0);

        ListView lv = new ListView();
        lv.View = View.Details;
        lv.CheckBoxes = true;
        lv.FullRowSelect = true;
        lv.GridLines = true;
        lv.HideSelection = false;
        lv.MultiSelect = false;
        lv.Dock = DockStyle.Fill;
        lv.Columns.Add(T("분류", "Category"), S(165));
        lv.Columns.Add(T("항목", "Item"), S(300));
        lv.Columns.Add(T("지금", "Now"), S(115));
        lv.Columns.Add(T("바꾼 뒤", "After"), S(165));
        lv.Columns.Add(T("자동 최적화", "Auto optimize"), S(En ? 115 : 90));
        lv.Columns.Add(T("재시작", "Restart"), S(60));
        int safeCount = 0;
        foreach (PcFixRow r in rows) {
            ListViewItem it = new ListViewItem(r.Category);
            it.SubItems.Add(r.Title);
            it.SubItems.Add(r.From);
            it.SubItems.Add(r.To);
            it.SubItems.Add(r.Safe ? T("포함", "Included") : "-");
            it.SubItems.Add(r.Reboot ? T("필요", "Needed") : "-");
            it.Checked = r.Safe;
            it.Tag = r;
            lv.Items.Add(it);
            if (r.Safe) safeCount++;
        }
        t.Controls.Add(lv, 0, 1);

        TextBox detail = new TextBox();
        detail.Multiline = true;
        detail.ReadOnly = true;
        detail.ScrollBars = ScrollBars.Vertical;
        detail.Dock = DockStyle.Fill;
        detail.Margin = new Padding(0, 8, 0, 0);
        detail.Text = rows.Count > 0
            ? T("항목을 클릭하면 무엇이 바뀌는지 자세한 설명이 여기에 나옵니다.", "Click an item to see here what it changes.")
            : T("지금 이 프로그램이 바로 고칠 수 있는 항목은 없습니다. 아래 버튼으로 드라이버·BIOS 확인 페이지는 열 수 있습니다.", "There are no items this program can fix directly right now. You can still open driver and BIOS check pages with the buttons below.");
        lv.SelectedIndexChanged += delegate {
            if (lv.SelectedItems.Count == 0) return;
            PcFixRow r = (PcFixRow)lv.SelectedItems[0].Tag;
            string s = r.Title + "  (" + r.From + " → " + r.To + ")\r\n" + r.Note;
            if (r.Reboot) s += T("\r\n※ PC를 다시 시작해야 적용됩니다.", "\r\n※ Applies after restarting the PC.");
            if (r.Safe) s += T("\r\n※ 자동 최적화에 포함되는 안전한 항목입니다.", "\r\n※ A safe item included in auto optimize.");
            detail.Text = s;
        };
        t.Controls.Add(detail, 0, 2);

        Label ll = new Label();
        ll.Text = T("확인·설정 열기  (공식 페이지나 윈도우 설정 화면만 엽니다. 드라이버·BIOS를 직접 설치하지 않습니다.)", "Check / open settings  (opens only official pages or Windows settings; never installs drivers or the BIOS)");
        ll.AutoSize = true;
        ll.Margin = new Padding(0, 10, 0, 4);
        t.Controls.Add(ll, 0, 3);

        FlowLayoutPanel lp = new FlowLayoutPanel();
        lp.AutoSize = true;
        lp.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        lp.Dock = DockStyle.Fill;
        lp.WrapContents = true;
        lp.Margin = new Padding(0);
        ToolTip tip = new ToolTip();
        foreach (PcFixLink l in links) {
            Button b = new Button();
            b.Text = string.IsNullOrEmpty(l.Caution) ? l.Title : ("⚠ " + l.Title);
            b.AutoSize = true;
            b.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            b.Padding = new Padding(6, 2, 6, 2);
            b.Margin = new Padding(0, 0, 6, 6);
            b.Tag = l;
            if (!string.IsNullOrEmpty(l.Note)) tip.SetToolTip(b, l.Note);
            b.Click += LinkClick;
            lp.Controls.Add(b);
        }
        t.Controls.Add(lp, 0, 4);

        FlowLayoutPanel bp = new FlowLayoutPanel();
        bp.FlowDirection = FlowDirection.RightToLeft;
        bp.AutoSize = true;
        bp.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        bp.Dock = DockStyle.Fill;
        bp.WrapContents = false;
        bp.Margin = new Padding(0, 10, 0, 0);
        Button bClose = Btn(T("닫기", "Close"), false);
        Button bApply = Btn(T("선택한 항목 적용", "Apply selected"), false);
        Button bAuto = Btn(T("자동 최적화 (안전한 항목 " + safeCount + "개)", "Auto optimize (" + safeCount + " safe items)"), true);
        Button bUndo = Btn(T("지난번 변경 되돌리기", "Undo last changes"), false);
        Button bNone = Btn(T("모두 해제", "Clear all"), false);
        Button bSafe = Btn(T("안전한 항목만 체크", "Check safe items only"), false);
        Button bLang = Btn("Language / 언어", false);
        bApply.Enabled = rows.Count > 0;
        bAuto.Enabled = safeCount > 0;
        bNone.Enabled = rows.Count > 0;
        bSafe.Enabled = safeCount > 0;
        bp.Controls.Add(bClose);
        bp.Controls.Add(bApply);
        bp.Controls.Add(bAuto);
        if (!string.IsNullOrEmpty(undoText)) bp.Controls.Add(bUndo);
        Label gap = new Label();
        gap.Width = 20;
        bp.Controls.Add(gap);
        bp.Controls.Add(bNone);
        bp.Controls.Add(bSafe);
        bp.Controls.Add(bLang);
        t.Controls.Add(bp, 0, 5);

        bClose.Click += delegate { f.Close(); };
        bLang.Click += delegate { choice.Action = "lang"; f.Close(); };
        bNone.Click += delegate { foreach (ListViewItem it in lv.Items) it.Checked = false; };
        bSafe.Click += delegate { foreach (ListViewItem it in lv.Items) it.Checked = ((PcFixRow)it.Tag).Safe; };

        bAuto.Click += delegate {
            List<PcFixRow> sel = rows.FindAll(delegate (PcFixRow r) { return r.Safe; });
            if (sel.Count == 0) return;
            string msg = T("자동 최적화는 아래의 안전한 항목만 바꿉니다.\r\n\r\n", "Auto optimize changes only the safe items below.\r\n\r\n") + ListText(sel)
                + T("\r\n바꾸기 전 원래 값을 저장해 두므로 나중에 [지난번 변경 되돌리기]로 되돌릴 수 있습니다.\r\n진행할까요?", "\r\nThe original values are saved first, so you can undo later with [Undo last changes].\r\nProceed?");
            if (TopBox(f, msg, T("자동 최적화", "Auto optimize"), MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) {
                choice.Action = "auto";
                choice.Ids = sel.ConvertAll(delegate (PcFixRow r) { return r.Id; }).ToArray();
                f.Close();
            }
        };

        bApply.Click += delegate {
            List<PcFixRow> sel = new List<PcFixRow>();
            foreach (ListViewItem it in lv.Items) if (it.Checked) sel.Add((PcFixRow)it.Tag);
            if (sel.Count == 0) {
                TopBox(f, T("바꿀 항목 왼쪽의 네모 칸에 체크한 뒤 눌러 주세요.", "Check the box to the left of the items to change, then press this."), T("선택한 항목 적용", "Apply selected"), MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            string msg = T("아래 " + sel.Count + "개 항목을 바꿉니다.\r\n\r\n", "Changes the " + sel.Count + " items below.\r\n\r\n") + ListText(sel)
                + T("\r\n바꾸기 전 원래 값을 저장해 두므로 나중에 [지난번 변경 되돌리기]로 되돌릴 수 있습니다.\r\n진행할까요?", "\r\nThe original values are saved first, so you can undo later with [Undo last changes].\r\nProceed?");
            if (TopBox(f, msg, T("선택한 항목 적용", "Apply selected"), MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) {
                choice.Action = "apply";
                choice.Ids = sel.ConvertAll(delegate (PcFixRow r) { return r.Id; }).ToArray();
                f.Close();
            }
        };

        bUndo.Click += delegate {
            string msg = undoText + T("\r\n\r\n진행할까요?", "\r\n\r\nProceed?");
            if (TopBox(f, msg, T("지난번 변경 되돌리기", "Undo last changes"), MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) {
                choice.Action = "undo";
                f.Close();
            }
        };

        f.ShowDialog();
        f.Dispose();
        return choice;
    }

    // 언어 고르기 (Language). 반환: "auto" / "ko" / "en", 취소하면 ""
    public static string PickLanguage(string current) {
        Init();
        Form f = new Form();
        f.Text = "Language / 언어";
        f.Font = Fnt(10f, FontStyle.Regular);
        f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.MaximizeBox = false;
        f.MinimizeBox = false;
        f.StartPosition = FormStartPosition.CenterScreen;
        f.TopMost = true;
        f.AutoSize = true;
        f.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        f.Padding = new Padding(12);

        TableLayoutPanel t = new TableLayoutPanel();
        t.AutoSize = true;
        t.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        t.ColumnCount = 1;
        t.RowCount = 6;
        t.Location = new Point(12, 12);

        Label l = new Label();
        l.Text = "Choose the language for the next check.\r\n다음 점검부터 쓸 언어를 고르세요.";
        l.AutoSize = true;
        l.Margin = new Padding(3, 3, 3, 10);
        RadioButton rAuto = new RadioButton();
        rAuto.Text = "Automatic (Windows language) / 자동 (윈도우 언어)";
        rAuto.AutoSize = true;
        RadioButton rKo = new RadioButton();
        rKo.Text = "한국어 (Korean)";
        rKo.AutoSize = true;
        RadioButton rEn = new RadioButton();
        rEn.Text = "English (영어)";
        rEn.AutoSize = true;
        if (current == "ko") rKo.Checked = true; else if (current == "en") rEn.Checked = true; else rAuto.Checked = true;

        Button ok = new Button();
        ok.Text = "OK / 확인";
        ok.AutoSize = true;
        ok.MinimumSize = new Size(S(110), S(32));
        Button cancel = new Button();
        cancel.Text = "Cancel / 취소";
        cancel.AutoSize = true;
        cancel.MinimumSize = new Size(S(110), S(32));
        FlowLayoutPanel bp = new FlowLayoutPanel();
        bp.FlowDirection = FlowDirection.RightToLeft;
        bp.AutoSize = true;
        bp.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        bp.Anchor = AnchorStyles.Right;
        bp.Margin = new Padding(0, 12, 0, 0);
        bp.Controls.Add(cancel);
        bp.Controls.Add(ok);
        t.Controls.Add(l, 0, 0);
        t.Controls.Add(rAuto, 0, 1);
        t.Controls.Add(rKo, 0, 2);
        t.Controls.Add(rEn, 0, 3);
        t.Controls.Add(bp, 0, 4);
        f.Controls.Add(t);
        f.AcceptButton = ok;
        f.CancelButton = cancel;

        string result = "";
        ok.Click += delegate {
            if (rKo.Checked) result = "ko"; else if (rEn.Checked) result = "en"; else result = "auto";
            f.Close();
        };
        cancel.Click += delegate { f.Close(); };
        f.Shown += delegate { f.Activate(); };
        f.ShowDialog();
        f.Dispose();
        return result;
    }

    // 화면 설정을 바꾼 뒤 "유지할까요?" (시간이 지나면 자동으로 되돌림)
    public static bool ConfirmKeep(string text, int seconds) {
        Init();
        Form f = new Form();
        f.Text = T("PC 진단 - 화면 확인", "PC Check - Display check");
        f.Font = Fnt(10f, FontStyle.Regular);
        f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.MaximizeBox = false;
        f.MinimizeBox = false;
        f.ShowInTaskbar = true;
        f.StartPosition = FormStartPosition.CenterScreen;
        f.TopMost = true;
        // 글자 길이·글꼴·화면 배율에 맞춰 창이 스스로 커지도록 (글자가 잘리지 않게)
        f.AutoSize = true;
        f.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        f.Padding = new Padding(12);

        TableLayoutPanel t = new TableLayoutPanel();
        t.AutoSize = true;
        t.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        t.ColumnCount = 1;
        t.RowCount = 3;
        t.Location = new Point(12, 12);

        Label l = new Label();
        l.Text = text;
        l.AutoSize = true;
        l.MinimumSize = new Size(S(470), 0);
        l.MaximumSize = new Size(S(470), 0);
        l.Margin = new Padding(3, 3, 3, 10);
        Label c = new Label();
        c.AutoSize = true;
        c.MaximumSize = new Size(S(470), 0);
        c.Font = Fnt(10f, FontStyle.Bold);
        c.Margin = new Padding(3, 3, 3, 12);
        Button keep = new Button();
        keep.Text = T("유지", "Keep");
        keep.AutoSize = true;
        keep.MinimumSize = new Size(S(120), S(36));
        Button back = new Button();
        back.Text = T("되돌리기", "Revert");
        back.AutoSize = true;
        back.MinimumSize = new Size(S(120), S(36));
        FlowLayoutPanel bp = new FlowLayoutPanel();
        bp.FlowDirection = FlowDirection.RightToLeft;
        bp.AutoSize = true;
        bp.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        bp.Anchor = AnchorStyles.Right;
        bp.Margin = new Padding(0);
        bp.Controls.Add(back);
        bp.Controls.Add(keep);
        t.Controls.Add(l, 0, 0);
        t.Controls.Add(c, 0, 1);
        t.Controls.Add(bp, 0, 2);
        f.Controls.Add(t);
        f.AcceptButton = keep;
        f.CancelButton = back;

        bool kept = false;
        int left = seconds;
        c.Text = T(left + "초 뒤 원래대로 돌아갑니다.", "Going back in " + left + " seconds.");
        System.Windows.Forms.Timer tm = new System.Windows.Forms.Timer();
        tm.Interval = 1000;
        tm.Tick += delegate {
            left--;
            if (left <= 0) { tm.Stop(); f.Close(); }
            else c.Text = T(left + "초 뒤 원래대로 돌아갑니다.", "Going back in " + left + " seconds.");
        };
        keep.Click += delegate { kept = true; f.Close(); };
        back.Click += delegate { f.Close(); };
        f.Shown += delegate { f.Activate(); tm.Start(); };
        f.ShowDialog();
        tm.Stop();
        tm.Dispose();
        f.Dispose();
        return kept;
    }
}
'@

function Get-PcCheckDir {
  if (-not $env:LOCALAPPDATA) { return $null }
  return (Join-Path $env:LOCALAPPDATA 'PC-Check')
}

# --- 실제로 설정을 읽고 바꾸는 작은 함수들 (테스트에서는 가짜로 바꿔 끼웁니다) ---
function Set-RegValue([string]$Path, [string]$Name, [string]$Type, $Value) {
  if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force -ErrorAction Stop | Out-Null }
  $v = $null
  switch ($Type) {
    'Binary' {
      if ($Value -is [string]) { $v = [Convert]::FromBase64String($Value) } else { $v = [byte[]]@($Value) }
    }
    'MultiString' {
      $arr = @()
      if ($null -ne $Value) { $arr = @($Value | ForEach-Object { [string]$_ }) }
      $v = [string[]]$arr
    }
    'DWord' { $v = [int]$Value }
    'QWord' { $v = [long]$Value }
    default { $v = [string]$Value }
  }
  New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType $Type -Value $v -Force -ErrorAction Stop | Out-Null
}

function Remove-RegValue([string]$Path, [string]$Name) {
  $st = Get-RegState $Path $Name
  if (-not $st.Exists) { return }
  Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
}

function Initialize-DisplayApi {
  if (-not ('PcDiagDisplay' -as [type])) { Add-Type -TypeDefinition $DisplayCs -Language CSharp -ErrorAction Stop }
}

function Get-DisplayModeNow([string]$Device) {
  Initialize-DisplayApi
  $m = [PcDiagDisplay]::GetCurrentMode($Device)
  if ($null -eq $m) { return $null }
  return @{ Width = [int]$m[0]; Height = [int]$m[1]; Hz = [int]$m[2] }
}

# 지금 색 깊이(색마다 비트 수). 모르면 0. 읽기만 함
function Get-DisplayBitsNow([string]$Device) {
  try {
    Initialize-DisplayApi
    $map = [PcDiagDisplay]::GetBitsPerColor()
    if ($map.ContainsKey($Device)) { return [int]$map[$Device] }
  } catch { }
  return 0
}

# Mode: 'test' = 가능한지 시험만 / 'temp' = 잠깐 바꿔 보기(저장 안 함) / 'save' = 저장
function Set-DisplayModeRaw([string]$Device, [int]$Width, [int]$Height, [int]$Hz, [string]$Mode) {
  Initialize-DisplayApi
  $how = 0
  if ($Mode -eq 'save') { $how = 1 }
  elseif ($Mode -eq 'test') { $how = 2 }
  return [int][PcDiagDisplay]::SetMode($Device, $Width, $Height, $Hz, $how)
}

function Get-MaxHzAtRes([string]$Device, [int]$Width, [int]$Height) {
  try {
    Initialize-DisplayApi
    return [int][PcDiagDisplay]::GetMaxHzAt($Device, $Width, $Height)
  } catch { return 0 }
}

function Get-ActivePowerGuid {
  $out = (@(powercfg /getactivescheme 2>$null) | ForEach-Object { [string]$_ }) -join ' '
  if ($out -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { return $Matches[1].ToLower() }
  return $null
}

function Set-ActivePowerGuid([string]$Guid) {
  $o = @(powercfg /setactive $Guid 2>&1)
  if ($LASTEXITCODE -ne 0) { throw ((Txt 'powercfg 오류: ' 'powercfg error: ') + (($o | ForEach-Object { [string]$_ }) -join ' ')) }
}

function Get-TrimValue {
  $fs = (@(fsutil behavior query DisableDeleteNotify 2>&1) | ForEach-Object { [string]$_ }) -join "`n"
  if ($fs -match 'NTFS\s+DisableDeleteNotify\s*=\s*(\d)') { return [int]$Matches[1] }
  if ($fs -match 'DisableDeleteNotify\s*=\s*(\d)') { return [int]$Matches[1] }
  return $null
}

function Set-TrimValue([int]$Value) {
  $o = @(fsutil behavior set DisableDeleteNotify $Value 2>&1)
  if ($LASTEXITCODE -ne 0) { throw ((Txt 'fsutil 오류: ' 'fsutil error: ') + (($o | ForEach-Object { [string]$_ }) -join ' ')) }
}

function Get-TaskEnabled([string]$TaskPath, [string]$TaskName) {
  $t = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop
  return ([string]$t.State -ne 'Disabled')
}

function Set-TaskEnabled([string]$TaskPath, [string]$TaskName, [bool]$On) {
  if ($On) { Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null }
  else { Disable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null }
}

function Get-NicState([string]$Adapter, [string[]]$Keywords) {
  $props = @()
  foreach ($kw in @($Keywords)) {
    if (-not $kw) { continue }
    $p = Get-NetAdapterAdvancedProperty -Name $Adapter -RegistryKeyword $kw -ErrorAction Stop
    $props += [ordered]@{ Keyword = [string]$kw; Value = [string](@($p.RegistryValue)[0]) }
  }
  $pm = ''
  try { $pm = [string](Get-NetAdapterPowerManagement -Name $Adapter -ErrorAction Stop).AllowComputerToTurnOffDevice } catch { }
  return @{ Props = $props; Pm = $pm }
}

function Set-NicState([string]$Adapter, $Props, [string]$Pm) {
  foreach ($p in @($Props)) {
    if ($null -eq $p) { continue }
    Set-NetAdapterAdvancedProperty -Name $Adapter -RegistryKeyword ([string]$p.Keyword) -RegistryValue ([string]$p.Value) -NoRestart -ErrorAction Stop
  }
  if ($Pm -eq 'Enabled' -or $Pm -eq 'Disabled') {
    $pmArgs = @{ Name = $Adapter; AllowComputerToTurnOffDevice = $Pm; ErrorAction = 'Stop' }
    $cmd = Get-Command Set-NetAdapterPowerManagement -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Parameters.ContainsKey('NoRestart')) { $pmArgs.NoRestart = $true }
    Set-NetAdapterPowerManagement @pmArgs
  }
  Restart-NetAdapter -Name $Adapter -Confirm:$false -ErrorAction SilentlyContinue
}

function Set-AutoPagefile {
  $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
  Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $true } -ErrorAction Stop
}

function Open-Target([string]$Target) {
  try { Start-Process $Target -ErrorAction Stop } catch { Write-Host ((Txt '열지 못했습니다: ' 'Could not open: ') + $_.Exception.Message) -ForegroundColor Yellow }
}

function Read-UserLine([string]$Prompt) {
  $a = Read-Host $Prompt
  if ($null -eq $a) { return '' }
  return ([string]$a).Trim()
}

# 시스템 복원 지점 (윈도우가 24시간에 1개만 허용하거나, 시스템 보호가 꺼져 있으면 만들어지지 않습니다)
function New-RestorePointSafe {
  if (-not $IsAdmin) { return (Txt '복원 지점: 관리자 권한이 없어 만들지 않았습니다. 대신 바꾼 항목의 원래 값을 저장해 두었습니다.' 'Restore point: not created because there are no administrator rights. The original values of the changed items were saved instead.') }
  $out = ''
  try {
    # 백그라운드 작업(Start-Job)은 새 PowerShell이라 이 스크립트의 함수(Txt 등)를 모름 → 설명 글을 넘겨줌
    $rpDesc = (Txt 'PC 진단 고치기 전' 'Before PC Check fixes')
    $job = Start-Job -ArgumentList $rpDesc -ScriptBlock {
      param([string]$d)
      $w = @()
      try {
        Checkpoint-Computer -Description $d -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop -WarningVariable w -WarningAction SilentlyContinue
        if (@($w).Count -gt 0) { 'WARN' } else { 'OK' }
      } catch { 'ERR ' + $_.Exception.Message }
    }
    if (Wait-Job -Job $job -Timeout 150) {
      $out = (@(Receive-Job -Job $job -ErrorAction SilentlyContinue) | ForEach-Object { [string]$_ }) -join ' '
    } else {
      $out = 'TIMEOUT'
      Stop-Job -Job $job -ErrorAction SilentlyContinue
    }
    Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
  } catch { $out = 'ERR ' + $_.Exception.Message }
  if ($out -like 'OK*') { return (Txt '시스템 복원 지점을 만들었습니다.' 'Created a system restore point.') }
  if ($out -like 'WARN*') { return (Txt '최근 24시간 안에 만든 복원 지점이 있어 새로 만들지 않았습니다(윈도우 제한). 대신 바꾼 항목의 원래 값을 저장해 두었습니다.' 'A restore point was already created in the last 24 hours, so a new one was not created (Windows limit). The original values of the changed items were saved instead.') }
  if ($out -eq 'TIMEOUT') { return (Txt '복원 지점을 만드는 데 너무 오래 걸려 건너뛰었습니다. 대신 바꾼 항목의 원래 값을 저장해 두었습니다.' 'Creating the restore point took too long, so it was skipped. The original values of the changed items were saved instead.') }
  return (Txt '복원 지점을 만들지 못했습니다(시스템 보호가 꺼져 있을 수 있음). 대신 바꾼 항목의 원래 값을 저장해 두었습니다.' 'Could not create a restore point (System Protection may be off). The original values of the changed items were saved instead.')
}

# 화면 설정을 바꾼 뒤 "유지할까요?" (시간 안에 답하지 않으면 원래대로)
function Confirm-KeepDisplay([string]$Text, [int]$Seconds = 15) {
  if ($script:FixUiMode -eq 'gui') {
    try { return [bool][PcFixUi]::ConfirmKeep($Text, $Seconds) } catch { }
  }
  Write-Host ''
  Write-Host $Text -ForegroundColor Yellow
  Write-Host ((Txt "{0}초 안에 Y 키를 누르면 유지합니다. 누르지 않으면 원래대로 돌아갑니다." "Press the Y key within {0} seconds to keep it. If you do not, it goes back.") -f $Seconds) -ForegroundColor Yellow
  $end = (Get-Date).AddSeconds($Seconds)
  try {
    while ((Get-Date) -lt $end) {
      if ([Console]::KeyAvailable) {
        $k = [Console]::ReadKey($true)
        return ($k.KeyChar -eq 'y' -or $k.KeyChar -eq 'Y' -or $k.KeyChar -eq [char]0x315B)
      }
      Start-Sleep -Milliseconds 200
    }
  } catch { }
  return $false
}

# --- 항목 종류별: 원래 값 읽기 / 바꾸기 / 되돌리기 ---
function Get-FixUndoState($Item) {
  $p = $Item.Params
  switch ($Item.Kind) {
    'Reg' {
      $states = @()
      foreach ($op in @($p.Ops)) { $states += (Get-RegState ([string]$op.Path) ([string]$op.Name)) }
      return @{ Kind = 'Reg'; States = $states }
    }
    'DxPref'   { return @{ Kind = 'Reg'; States = @((Get-RegState $DxPrefPath $DxPrefName)) } }
    'Pagefile' { return @{ Kind = 'Reg'; States = @((Get-RegState $PagingPath 'PagingFiles')) } }
    'Display' {
      $m = Get-DisplayModeNow ([string]$p.Device)
      if (-not $m) { throw (Txt '지금 화면 설정을 읽지 못했습니다.' 'Could not read the current display settings.') }
      return @{ Kind = 'Display'; Device = [string]$p.Device; Width = $m.Width; Height = $m.Height; Hz = $m.Hz }
    }
    'PowerPlan' {
      $g = Get-ActivePowerGuid
      if (-not $g) { throw (Txt '지금 전원 관리 옵션을 읽지 못했습니다.' 'Could not read the current power plan.') }
      return @{ Kind = 'PowerPlan'; Guid = $g }
    }
    'Trim' {
      $v = Get-TrimValue
      if ($null -eq $v) { throw (Txt '지금 TRIM 설정을 읽지 못했습니다.' 'Could not read the current TRIM setting.') }
      return @{ Kind = 'Trim'; Value = [int]$v }
    }
    'Task' {
      $on = Get-TaskEnabled ([string]$p.TaskPath) ([string]$p.TaskName)
      return @{ Kind = 'Task'; TaskPath = [string]$p.TaskPath; TaskName = [string]$p.TaskName; Enabled = [bool]$on }
    }
    'NicProp' {
      $s = Get-NicState ([string]$p.Adapter) ([string[]]@($p.Keywords))
      return @{ Kind = 'NicProp'; Adapter = [string]$p.Adapter; Props = @($s.Props); Pm = [string]$s.Pm }
    }
  }
  throw ((Txt '알 수 없는 항목 종류: ' 'Unknown item kind: ') + $Item.Kind)
}

function Invoke-FixApplyOne($Item) {
  $p = $Item.Params
  switch ($Item.Kind) {
    'Reg' {
      foreach ($op in @($p.Ops)) { Set-RegValue ([string]$op.Path) ([string]$op.Name) ([string]$op.Type) $op.Value }
      return @{ Status = 'applied'; Message = '' }
    }
    'DxPref' {
      $st = Get-RegState $DxPrefPath $DxPrefName
      $m = ConvertFrom-DxString ([string]$st.Value)
      $m[[string]$p.Key] = [string]$p.Value
      Set-RegValue $DxPrefPath $DxPrefName 'String' (ConvertTo-DxString $m)
      return @{ Status = 'applied'; Message = (Txt '게임을 다시 켜면 적용됩니다.' 'Applies when you restart the game.') }
    }
    'Pagefile' {
      Set-AutoPagefile
      return @{ Status = 'applied'; Message = (Txt 'PC를 다시 시작하면 적용됩니다.' 'Applies after restarting the PC.') }
    }
    'Display' {
      $dev = [string]$p.Device
      $old = Get-DisplayModeNow $dev
      if (-not $old) { throw (Txt '지금 화면 설정을 읽지 못했습니다.' 'Could not read the current display settings.') }
      $w = [int]$p.Width; $h = [int]$p.Height; $hz = [int]$p.Hz
      if ($p.HzOnly) {
        # 주사율만 올림: 적용하는 시점의 해상도에서 가능한 최대값 (해상도 항목과 함께 골라도 꼬이지 않게)
        $w = $old.Width; $h = $old.Height
        $hz = Get-MaxHzAtRes $dev $w $h
        if ($hz -le $old.Hz) { return @{ Status = 'skipped'; Message = (Txt '이미 최대 주사율이라 바꿀 필요가 없었습니다.' 'Already at the maximum refresh rate, so no change was needed.') } }
      }
      $t = Set-DisplayModeRaw $dev $w $h $hz 'test'
      if ($t -ne 0) { return @{ Status = 'failed'; Message = ((Txt "이 모니터가 지원하지 않는 설정이라 바꾸지 않았습니다 (코드 {0})." "Not changed because this monitor does not support the setting (code {0}).") -f $t) } }
      $bitsBefore = Get-DisplayBitsNow $dev
      # 먼저 저장하지 않고 잠깐만 바꿈. [유지]를 누르기 전에 전원을 꺼도 다시 켜면 원래 설정으로 돌아옴
      $r = Set-DisplayModeRaw $dev $w $h $hz 'temp'
      if ($r -eq 1) { return @{ Status = 'skipped'; Message = (Txt '이 PC는 화면 설정을 바꾸려면 다시 시작해야 해서, 미리 보여 드릴 수 없어 바꾸지 않았습니다. 윈도우 디스플레이 설정에서 직접 바꿔 주세요.' 'This PC needs a restart to change display settings, so it could not be previewed and was not changed. Please change it yourself in Windows display settings.') } }
      if ($r -ne 0) { return @{ Status = 'failed'; Message = ((Txt "화면 설정을 바꾸지 못했습니다 (코드 {0})." "Could not change the display settings (code {0}).") -f $r) } }
      $bitsAfter = 0
      if ($bitsBefore -gt 0) { Start-Sleep -Milliseconds 800; $bitsAfter = Get-DisplayBitsNow $dev }
      $text = ((Txt "{0}을(를) {1}x{2} {3}Hz로 바꿨습니다.`r`n화면이 잘 보이면 [유지]를 누르세요. 화면이 안 나오거나 이상하면 그냥 기다리면 원래대로 돌아갑니다." "Changed {0} to {1}x{2} {3}Hz.`r`nIf the screen looks fine, press [Keep]. If the screen is blank or looks wrong, just wait and it will go back.") -f $Item.Title, $w, $h, $hz)
      $depthMsg = ''
      if ($bitsBefore -gt 0 -and $bitsAfter -gt 0 -and $bitsAfter -lt $bitsBefore) {
        $depthMsg = ((Txt "색 깊이가 {0}비트에서 {1}비트로 내려갔습니다." "The color depth dropped from {0}-bit to {1}-bit.") -f $bitsBefore, $bitsAfter)
        $text += ((Txt "`r`n`r`n주의: {0} 색을 더 중요하게 여기면 [유지]를 누르지 마세요." "`r`n`r`nNote: {0} If color matters more to you, do not press [Keep].") -f $depthMsg)
      }
      if (Confirm-KeepDisplay $text 15) {
        $sv = Set-DisplayModeRaw $dev $w $h $hz 'save'
        if ($sv -eq 0 -or $sv -eq 1) { return @{ Status = 'applied'; Message = $depthMsg } }
        [void](Set-DisplayModeRaw $dev $old.Width $old.Height $old.Hz 'temp')
        return @{ Status = 'failed'; Message = ((Txt "바꾼 화면 설정을 저장하지 못해 원래대로 돌렸습니다 (코드 {0})." "Could not save the new display settings, so they were set back (code {0}).") -f $sv) }
      }
      $back = Set-DisplayModeRaw $dev $old.Width $old.Height $old.Hz 'temp'
      if ($back -ne 0) { return @{ Status = 'failed'; Message = ((Txt "원래 화면 설정으로 바로 돌리지 못했습니다 (코드 {0}). 바뀐 설정은 저장하지 않았으니 PC를 다시 시작하면 원래대로 돌아옵니다." "Could not set the display back right away (code {0}). The change was not saved, so restarting the PC restores the original.") -f $back) } }
      return @{ Status = 'reverted'; Message = (Txt '[유지]를 누르지 않아 원래대로 돌렸습니다.' 'Set back because [Keep] was not pressed.') }
    }
    'PowerPlan' {
      Set-ActivePowerGuid ([string]$p.Guid)
      if ((Get-ActivePowerGuid) -ne ([string]$p.Guid).ToLower()) { throw (Txt '바꾼 뒤 확인해 보니 적용되지 않았습니다.' 'Checked after the change, but it was not applied.') }
      return @{ Status = 'applied'; Message = '' }
    }
    'Trim' {
      Set-TrimValue 0
      if ((Get-TrimValue) -ne 0) { throw (Txt '바꾼 뒤 확인해 보니 적용되지 않았습니다.' 'Checked after the change, but it was not applied.') }
      return @{ Status = 'applied'; Message = '' }
    }
    'Task' {
      Set-TaskEnabled ([string]$p.TaskPath) ([string]$p.TaskName) $true
      return @{ Status = 'applied'; Message = '' }
    }
    'NicProp' {
      $props = @()
      foreach ($kw in @($p.Keywords)) { if ($kw) { $props += [ordered]@{ Keyword = [string]$kw; Value = '0' } } }
      $pm = ''
      if ($p.TurnOffPm) { $pm = 'Disabled' }
      Set-NicState ([string]$p.Adapter) $props $pm
      return @{ Status = 'applied'; Message = (Txt '인터넷이 몇 초 끊겼다가 다시 연결됩니다.' 'The internet disconnects for a few seconds and reconnects.') }
    }
  }
  throw ((Txt '알 수 없는 항목 종류: ' 'Unknown item kind: ') + $Item.Kind)
}

function Invoke-FixUndoOne($Undo) {
  if ($null -eq $Undo) { throw (Txt '되돌리기 정보가 없습니다.' 'No undo information.') }
  switch ([string]$Undo.Kind) {
    'Reg' {
      $states = @($Undo.States)
      for ($i = $states.Count - 1; $i -ge 0; $i--) {
        $s = $states[$i]
        if ($s.Exists) { Set-RegValue ([string]$s.Path) ([string]$s.Name) ([string]$s.Type) $s.Value }
        else { Remove-RegValue ([string]$s.Path) ([string]$s.Name) }
      }
      return
    }
    'Display' {
      $r = Set-DisplayModeRaw ([string]$Undo.Device) ([int]$Undo.Width) ([int]$Undo.Height) ([int]$Undo.Hz) 'save'
      if ($r -ne 0 -and $r -ne 1) { throw ((Txt "화면 설정을 되돌리지 못했습니다 (코드 {0})." "Could not undo the display settings (code {0}).") -f $r) }
      return
    }
    'PowerPlan' { Set-ActivePowerGuid ([string]$Undo.Guid); return }
    'Trim'      { Set-TrimValue ([int]$Undo.Value); return }
    'Task'      { Set-TaskEnabled ([string]$Undo.TaskPath) ([string]$Undo.TaskName) ([bool]$Undo.Enabled); return }
    'NicProp'   { Set-NicState ([string]$Undo.Adapter) @($Undo.Props) ([string]$Undo.Pm); return }
  }
  throw ((Txt '알 수 없는 되돌리기 종류: ' 'Unknown undo kind: ') + $Undo.Kind)
}

# --- 백업 파일 ---
function Save-FixBackup([string]$Path, $Obj) {
  try {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null }
    [System.IO.File]::WriteAllText($Path, ($Obj | ConvertTo-Json -Depth 12), (New-Object System.Text.UTF8Encoding($true)))
    return $true
  } catch { return $false }
}

# 아직 되돌리지 않은 가장 최근 변경 묶음
function Get-LatestFixBackup {
  $dir = Get-PcCheckDir
  if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return $null }
  foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter 'fix-backup-*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
    try {
      $o = [System.IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json
      if ($o.Undone -eq $true) { continue }
      $items = @(@($o.Items) | Where-Object { $_ -and ($_.Status -eq 'applied' -or $_.Status -eq 'pending') })
      if ($items.Count -eq 0) { continue }
      return @{ Path = $f.FullName; Obj = $o; Items = $items }
    } catch { }
  }
  return $null
}

function Get-FixListText($Items) {
  $lines = @()
  foreach ($r in @($Items)) {
    $s = ("- {0}: {1} → {2}" -f $r.Title, $r.From, $r.To)
    if ($r.Reboot) { $s += (Txt ' (재시작 후 적용)' ' (applies after restart)') }
    $lines += $s
  }
  return ($lines -join "`r`n")
}

function Get-UndoText($Undo) {
  if (-not $Undo) { return '' }
  $lines = @(((Txt "{0}에 바꾼 {1}개 항목을 원래대로 되돌립니다." "Undoes the {1} items changed at {0}.") -f $Undo.Obj.Time, @($Undo.Items).Count))
  foreach ($r in @($Undo.Items)) { $lines += ("- {0}: {1} → {2}" -f $r.Title, $r.To, $r.From) }
  if (@($Undo.Items | Where-Object { $_.Reboot }).Count -gt 0) { $lines += (Txt '(일부 항목은 PC를 다시 시작해야 원래대로 돌아갑니다.)' '(Some items return to the original only after restarting the PC.)') }
  return ($lines -join "`r`n")
}

function Get-FixHeaderText {
  $safe = @($FixItems | Where-Object { $_.Safe }).Count
  $lines = @()
  if ($FixItems.Count -gt 0) {
    $lines += ((Txt "점검에서 찾은 것 중 이 프로그램이 바꿔 줄 수 있는 항목이 {0}개 있습니다. 보고서를 먼저 읽어 보셔도 됩니다." "This program can change {0} of the items found in the check. You can read the report first.") -f $FixItems.Count)
    $lines += ((Txt "[자동 최적화]는 '자동 최적화' 칸이 '포함'인 안전한 항목 {0}개만 바꿉니다. 원하는 것만 바꾸려면 체크한 뒤 [선택한 항목 적용]을 누르세요." "[Auto optimize] changes only the {0} safe items marked 'Included' in the 'Auto optimize' column. To change only what you want, check the items and press [Apply selected].") -f $safe)
    $lines += (Txt '바꾸기 전 원래 값을 저장하므로 [지난번 변경 되돌리기]로 언제든 되돌릴 수 있습니다. 아무것도 바꾸지 않으려면 [닫기]를 누르세요.' 'The original values are saved before any change, so you can always undo with [Undo last changes]. To change nothing, press [Close].')
  } else {
    $lines += (Txt '지금 이 프로그램이 바로 고칠 수 있는 항목은 없습니다. 아래 버튼으로 드라이버·BIOS 확인 페이지는 열 수 있습니다.' 'There are no items this program can fix directly right now. You can still open driver and BIOS check pages with the buttons below.')
  }
  if ($FixNeedAdmin -gt 0) { $lines += ((Txt "(관리자 권한 없이 실행해서 {0}개 항목은 여기 나오지 않습니다. 관리자 권한으로 다시 실행하면 고를 수 있습니다.)" "({0} items are not shown here because it was run without administrator rights. Run it again with administrator rights to choose them.)") -f $FixNeedAdmin) }
  if (-not $HkcuOk) { $lines += (Txt '(로그인한 계정과 다른 관리자 계정으로 실행되어, 게임 모드 같은 사용자별 설정은 여기 나오지 않습니다.)' '(It was run with an administrator account different from the signed-in account, so per-user settings such as Game Mode are not shown here.)') }
  return ($lines -join "`r`n")
}

function Get-SortedLinks {
  $order = @('driver-', 'bios', 'winupdate', 'startupapps', 'winsec')
  $list = @()
  foreach ($pre in $order) { foreach ($l in $OpenLinks) { if (([string]$l.Id).StartsWith($pre) -and $list -notcontains $l) { $list += $l } } }
  foreach ($l in $OpenLinks) { if ($list -notcontains $l) { $list += $l } }
  return ,$list
}

# --- 고르기 화면 ---
function Test-YesAnswer([string]$a) { return ($a -match '^(y|yes|예|네|ㅛ)$') }

function Confirm-Console([string]$Text) {
  Write-Host ''
  Write-Host $Text
  return (Test-YesAnswer (Read-UserLine (Txt '진행할까요? (Y = 예 / N = 아니요)' 'Proceed? (Y = yes / N = no)')))
}

function Show-FixConsole($Undo) {
  $links = Get-SortedLinks
  $undoText = Get-UndoText $Undo
  Write-Host ''
  Write-Host (Txt '==================== 고치기 ====================' '==================== Fix ====================') -ForegroundColor White
  Write-Host (Get-FixHeaderText)
  Write-Host ''
  $i = 0
  foreach ($f in $FixItems) {
    $i++
    $mark = '  '
    if ($f.Safe) { $mark = '★' }
    $rb = ''
    if ($f.Reboot) { $rb = (Txt ' (재시작 후 적용)' ' (applies after restart)') }
    Write-Host ("  {0,2}. {1} {2}: {3} → {4}{5}" -f $i, $mark, $f.Title, $f.From, $f.To, $rb)
  }
  if ($FixItems.Count -gt 0) { Write-Host (Txt '      ★ = 자동 최적화에 포함되는 안전한 항목' '      ★ = safe item included in auto optimize') -ForegroundColor DarkGray }
  $j = 0
  foreach ($l in $links) {
    $j++
    $w = ''
    if ($l.Caution) { $w = (Txt ' (주의사항 먼저 표시)' ' (shows cautions first)') }
    Write-Host ("  L{0}. {1}{2}" -f $j, $l.Title, $w)
  }
  if ($undoText) { Write-Host (Txt '  U. 지난번 변경 되돌리기' '  U. Undo last changes') }
  $safeIds = @($FixItems | Where-Object { $_.Safe } | ForEach-Object { [string]$_.Id })
  while ($true) {
    Write-Host ''
    $ans = Read-UserLine (Txt '입력 (A = 자동 최적화 / 번호 = 직접 선택, 예: 1,3 / L1 = 열기 / U = 되돌리기 / 엔터 = 바꾸지 않고 끝내기)' 'Input (A = auto optimize / numbers = choose, e.g. 1,3 / L1 = open / U = undo / Enter = finish without changes)')
    if (-not $ans) { return @{ Action = 'close'; Ids = @() } }
    $u = $ans.ToUpper()
    if ($u -eq 'A' -or $u -eq 'ㅁ') {
      if ($safeIds.Count -eq 0) { Write-Host (Txt '자동 최적화할 안전한 항목이 없습니다.' 'There are no safe items to auto optimize.') -ForegroundColor Yellow; continue }
      $sel = @($FixItems | Where-Object { $_.Safe })
      if (Confirm-Console ((Txt "자동 최적화는 아래의 안전한 항목만 바꿉니다.`r`n" "Auto optimize changes only the safe items below.`r`n") + (Get-FixListText $sel))) { return @{ Action = 'auto'; Ids = $safeIds } }
      continue
    }
    if ($u -eq 'U' -or $u -eq 'ㅕ') {
      if (-not $undoText) { Write-Host (Txt '되돌릴 변경이 없습니다.' 'There are no changes to undo.') -ForegroundColor Yellow; continue }
      if (Confirm-Console $undoText) { return @{ Action = 'undo'; Ids = @() } }
      continue
    }
    if ($u -match '^L\s*(\d+)$') {
      $n = [int]$Matches[1]
      if ($n -lt 1 -or $n -gt $links.Count) { Write-Host (Txt '없는 번호입니다.' 'No such number.') -ForegroundColor Yellow; continue }
      $l = $links[$n - 1]
      if ($l.Caution) {
        if (-not (Confirm-Console ((Txt "[주의]`r`n" "[Caution]`r`n") + $l.Caution))) { continue }
      }
      Open-Target ([string]$l.Target)
      continue
    }
    $ids = @()
    $bad = $false
    foreach ($s in @($u -split '[,\s]+' | Where-Object { $_ })) {
      $n = 0
      if (-not [int]::TryParse($s, [ref]$n) -or $n -lt 1 -or $n -gt $FixItems.Count) { $bad = $true; break }
      $id = [string]$FixItems[$n - 1].Id
      if ($ids -notcontains $id) { $ids += $id }
    }
    if ($bad -or $ids.Count -eq 0) { Write-Host (Txt '잘못 입력했습니다. 예: 1,3' 'Invalid input. Example: 1,3') -ForegroundColor Yellow; continue }
    $sel = @($FixItems | Where-Object { $ids -contains $_.Id })
    if (Confirm-Console ((Txt "아래 {0}개 항목을 바꿉니다.`r`n{1}" "Changes the {0} items below.`r`n{1}") -f $sel.Count, (Get-FixListText $sel))) { return @{ Action = 'apply'; Ids = $ids } }
  }
}

function Show-FixChooser($Undo) {
  $script:FixUiMode = 'console'
  if ($env:PCDIAG_FIXUI -ne 'console') {
    try {
      Initialize-FixUi
      $rows = @()
      foreach ($f in $FixItems) {
        $r = New-Object PcFixRow
        $r.Id = [string]$f.Id; $r.Category = (Tk ([string]$f.Category)); $r.Title = [string]$f.Title
        $r.From = [string]$f.From; $r.To = [string]$f.To; $r.Note = [string]$f.Note
        $r.Safe = [bool]$f.Safe; $r.Reboot = [bool]$f.Reboot
        $rows += $r
      }
      $links = @()
      # 방금 만든 보고서·결과 파일 다시 열기 (점검 결과 파일만 엶)
      $rpH = [string](Get-Variable -Name htmlPath -Scope Script -ValueOnly -ErrorAction SilentlyContinue)
      $rpT = [string](Get-Variable -Name txtPath -Scope Script -ValueOnly -ErrorAction SilentlyContinue)
      if ($rpH -and (Test-Path -LiteralPath $rpH)) {
        $k = New-Object PcFixLink
        $k.Title = (Txt '보고서 다시 열기' 'Open the report again'); $k.Target = $rpH; $k.Note = $rpH
        $links += $k
      }
      if ($rpT -and (Test-Path -LiteralPath $rpT)) {
        $k = New-Object PcFixLink
        $k.Title = (Txt '결과 TXT 열기 (AI에 붙여넣기용)' 'Open the result TXT (to paste to an AI)'); $k.Target = $rpT; $k.Note = $rpT
        $links += $k
      }
      foreach ($l in (Get-SortedLinks)) {
        $k = New-Object PcFixLink
        $k.Title = [string]$l.Title; $k.Target = [string]$l.Target; $k.Note = [string]$l.Note; $k.Caution = [string]$l.Caution
        $links += $k
      }
      $script:FixUiMode = 'gui'
      $c = [PcFixUi]::Show([PcFixRow[]]$rows, [PcFixLink[]]$links, (Get-FixHeaderText), (Get-UndoText $Undo))
      return @{ Action = [string]$c.Action; Ids = @($c.Ids) }
    } catch {
      $script:FixUiMode = 'console'
      Write-Host ((Txt '고치기 창을 열지 못해 이 화면에서 진행합니다. (' 'Could not open the fix window, so continuing on this screen. (') + $_.Exception.Message + ')') -ForegroundColor Yellow
    }
  }
  return (Show-FixConsole $Undo)
}

# --- 적용 / 되돌리기 ---
# 같은 모니터의 해상도 항목을 주사율 항목보다 먼저 적용합니다.
# 해상도 항목이 그 해상도의 최대 주사율까지 함께 맞추므로, 주사율 항목은 저절로 건너뛰어져 확인 창이 한 번만 뜹니다.
function Get-FixApplyOrder($Items) {
  $all = New-Object System.Collections.Generic.List[object]
  foreach ($it in $Items) { if ($null -ne $it) { $all.Add($it) } }
  $out = New-Object System.Collections.Generic.List[object]
  $used = @{}
  foreach ($it in $all) {
    $id = [string]$it.Id
    if ($used.ContainsKey($id)) { continue }
    if ($id -like 'display-hz:*') {
      $resId = 'display-res:' + $id.Substring(11)
      foreach ($o in $all) { if ([string]$o.Id -eq $resId -and -not $used.ContainsKey($resId)) { $out.Add($o); $used[$resId] = $true } }
    }
    $out.Add($it); $used[$id] = $true
  }
  return ,($out.ToArray())
}

function Invoke-FixBatch($Items, [string]$Mode) {
  $results = New-Object System.Collections.Generic.List[object]
  $Items = Get-FixApplyOrder $Items
  $dir = Get-PcCheckDir
  if (-not $dir) {
    Write-Host (Txt '원래 값을 저장할 폴더를 찾지 못해 아무것도 바꾸지 않았습니다.' 'Could not find a folder to save the original values, so nothing was changed.') -ForegroundColor Red
    return @{ Path = ''; Items = $results; RestorePoint = '' }
  }
  $rp = ''
  if (@($Items | Where-Object { $_.System }).Count -gt 0) {
    Write-Host (Txt '시스템 복원 지점을 만드는 중입니다 (1~2분 걸릴 수 있습니다)...' 'Creating a system restore point (may take 1-2 minutes)...') -ForegroundColor DarkGray
    $rp = New-RestorePointSafe
    Write-Host ('  ' + $rp) -ForegroundColor DarkGray
  }
  $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
  $path = Join-Path $dir ("fix-backup-{0}.json" -f $stamp)
  $n = 1
  while (Test-Path -LiteralPath $path) { $n++; $path = Join-Path $dir ("fix-backup-{0}_{1}.json" -f $stamp, $n) }
  $backup = [ordered]@{
    Version      = $ScriptVersion
    Time         = (Get-Date -Format 'yyyy-MM-dd HH:mm')
    Mode         = $Mode
    RestorePoint = $rp
    Undone       = $false
    Items        = New-Object System.Collections.Generic.List[object]
  }
  foreach ($it in @($Items)) {
    Write-Host ("- {0}: {1} → {2} ... " -f $it.Title, $it.From, $it.To) -NoNewline
    $rec = [ordered]@{ Id = [string]$it.Id; Title = [string]$it.Title; From = [string]$it.From; To = [string]$it.To; Kind = [string]$it.Kind; Reboot = [bool]$it.Reboot; Status = 'pending'; Message = ''; Undo = $null }
    $readOk = $true
    try { $rec.Undo = Get-FixUndoState $it }
    catch {
      $readOk = $false
      $rec.Status = 'skipped'
      $rec.Message = (Txt '원래 값을 읽지 못해 바꾸지 않았습니다: ' 'Not changed because the original value could not be read: ') + $_.Exception.Message
    }
    $backup.Items.Add($rec)
    $saved = Save-FixBackup $path $backup
    if ($readOk -and -not $saved) {
      $rec.Status = 'skipped'
      $rec.Message = (Txt '원래 값을 저장하지 못해 바꾸지 않았습니다.' 'Not changed because the original value could not be saved.')
    }
    if ($rec.Status -eq 'pending') {
      try {
        $r = Invoke-FixApplyOne $it
        $rec.Status = [string]$r.Status
        $rec.Message = [string]$r.Message
      } catch {
        $rec.Status = 'failed'
        $rec.Message = $_.Exception.Message
        try { Invoke-FixUndoOne $rec.Undo } catch { }
      }
      [void](Save-FixBackup $path $backup)
    }
    switch ($rec.Status) {
      'applied'  { Write-Host (Txt '완료' 'Done') -ForegroundColor Green }
      'reverted' { Write-Host (Txt '원래대로 둠' 'Left as before') -ForegroundColor Yellow }
      'skipped'  { Write-Host (Txt '건너뜀' 'Skipped') -ForegroundColor Yellow }
      default    { Write-Host (Txt '실패' 'Failed') -ForegroundColor Red }
    }
    if ($rec.Message) { Write-Host ('    ' + $rec.Message) -ForegroundColor DarkGray }
    $results.Add([pscustomobject]$rec)
  }
  return @{ Path = $path; Items = $results; RestorePoint = $rp }
}

function Show-FixSummary($Res) {
  $items  = @($Res.Items | ForEach-Object { $_ })
  $ok     = @($items | Where-Object { $_.Status -eq 'applied' })
  $fail   = @($items | Where-Object { $_.Status -eq 'failed' -or $_.Status -eq 'skipped' })
  $rev    = @($items | Where-Object { $_.Status -eq 'reverted' })
  $reboot = @($ok | Where-Object { $_.Reboot })
  $lines = @()
  $lines += ((Txt "바꾼 항목 {0}개, 바꾸지 못한 항목 {1}개, 원래대로 둔 항목 {2}개" "{0} items changed, {1} items not changed, {2} items left as before") -f $ok.Count, $fail.Count, $rev.Count)
  foreach ($f in $fail) { $lines += ((Txt "- 바꾸지 못함: {0} ({1})" "- Not changed: {0} ({1})") -f $f.Title, $f.Message) }
  if ($reboot.Count -gt 0) { $lines += ((Txt "PC를 다시 시작해야 적용되는 항목: " "Items that apply after restarting the PC: ") + (($reboot | ForEach-Object { $_.Title }) -join ', ')) }
  if ($Res.RestorePoint) { $lines += $Res.RestorePoint }
  if ($ok.Count -gt 0 -and $Res.Path) { $lines += ((Txt "원래 값은 %LOCALAPPDATA%\PC-Check\{0} 에 저장했습니다. 다음에 실행하면 고치기 창의 [지난번 변경 되돌리기]로 되돌릴 수 있습니다." "The original values were saved to %LOCALAPPDATA%\PC-Check\{0}. Next time, you can undo with [Undo last changes] in the fix window.") -f (Split-Path -Leaf $Res.Path)) }
  Write-Host ''
  foreach ($l in $lines) { Write-Host $l }
  $script:FixSummaryText = ($lines -join "`r`n")
  return ($ok.Count -gt 0)
}

function Invoke-FixUndo($Undo) {
  $items = @($Undo.Items)
  [array]::Reverse($items)
  $ok = 0; $fail = 0
  $reboot = @()
  $failLines = @()
  foreach ($r in $items) {
    Write-Host ("- {0}: {1} → {2} ... " -f $r.Title, $r.To, $r.From) -NoNewline
    try {
      Invoke-FixUndoOne $r.Undo
      $r.Status = 'undone'
      $ok++
      Write-Host (Txt '되돌림' 'Undone') -ForegroundColor Green
      if ($r.Reboot) { $reboot += [string]$r.Title }
    } catch {
      $fail++
      $failLines += ((Txt "- 되돌리지 못함: {0} ({1})" "- Could not undo: {0} ({1})") -f $r.Title, $_.Exception.Message)
      Write-Host ((Txt '실패: ' 'Failed: ') + $_.Exception.Message) -ForegroundColor Red
    }
  }
  try {
    $Undo.Obj.Undone = ($fail -eq 0)
    $Undo.Obj | Add-Member -NotePropertyName 'UndoneTime' -NotePropertyValue (Get-Date -Format 'yyyy-MM-dd HH:mm') -Force
    [System.IO.File]::WriteAllText($Undo.Path, ($Undo.Obj | ConvertTo-Json -Depth 12), (New-Object System.Text.UTF8Encoding($true)))
  } catch { Write-Host (Txt '되돌린 기록을 저장하지 못했습니다.' 'Could not save the undo record.') -ForegroundColor Yellow }
  $lines = @(((Txt "되돌린 항목 {0}개, 되돌리지 못한 항목 {1}개" "{0} items undone, {1} items could not be undone") -f $ok, $fail)) + $failLines
  if ($reboot.Count -gt 0) { $lines += ((Txt 'PC를 다시 시작해야 원래대로 돌아가는 항목: ' 'Items that return to the original after restarting the PC: ') + ($reboot -join ', ')) }
  Write-Host ''
  foreach ($l in $lines) { Write-Host $l }
  $script:FixSummaryText = ($lines -join "`r`n")
  return ($ok -gt 0)
}

# 새 창으로 다시 실행할 때 넘길 언어 인수 (-Lang 을 직접 준 경우에만. 고치기 창에서 언어를 바꿨으면 저장한 설정을 따름)
function Get-LangArgs {
  if (-not $script:LangChanged -and ($Lang -eq 'ko' -or $Lang -eq 'en')) { return @('-Lang', $Lang) }
  return @()
}

# 고치기 창(WinForms) 불러오기 + 화면 언어 맞추기
function Initialize-FixUi {
  if (-not ('PcFixUi' -as [type])) { Add-Type -TypeDefinition $FixUiCs -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -ErrorAction Stop }
  [PcFixUi]::En = ($script:UiLang -eq 'en')
}

# 언어 바꾸기: 고르기 창(안 되면 콘솔) → settings.json 에 저장. 바꿨으면 $true
function Invoke-LanguageChange {
  $cur = Get-LangSetting
  $pick = ''
  $gui = $false
  if ($env:PCDIAG_FIXUI -ne 'console') {
    try { Initialize-FixUi; $pick = [string][PcFixUi]::PickLanguage($cur); $gui = $true } catch { $gui = $false }
  }
  if (-not $gui) {
    Write-Host ''
    Write-Host 'Language / 언어:  1 = Automatic (Windows language) / 자동,  2 = 한국어,  3 = English'
    $a = Read-UserLine 'Number / 번호 (Enter = cancel / 취소)'
    switch ([string]$a) { '1' { $pick = 'auto' } '2' { $pick = 'ko' } '3' { $pick = 'en' } default { $pick = '' } }
  }
  if (-not $pick) { return $false }
  if (-not (Save-LangSetting $pick)) {
    Write-Host 'Could not save the language setting. / 언어 설정을 저장하지 못했습니다.' -ForegroundColor Yellow
    return $false
  }
  $script:LangChanged = $true
  $script:UiLang = Resolve-Lang ''
  if ($gui) { try { [PcFixUi]::En = ($script:UiLang -eq 'en') } catch { } }
  return $true
}

function Start-Recheck {
  if (-not $PSCommandPath) { return $false }
  try {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-NoElevate') + (Get-LangArgs)
    Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -ErrorAction Stop | Out-Null
    return $true
  } catch {
    Write-Host ((Txt '다시 점검을 시작하지 못했습니다: ' 'Could not start the re-check: ') + $_.Exception.Message) -ForegroundColor Yellow
    return $false
  }
}

function Request-Recheck {
  $msg = $script:FixSummaryText + (Txt "`r`n`r`n바뀐 결과를 보려면 다시 점검하세요. 지금 다시 점검할까요?`r`n(재시작이 필요한 항목은 PC를 다시 시작한 뒤 점검해야 바뀐 것으로 나옵니다.)" "`r`n`r`nTo see the new results, run the check again. Check again now?`r`n(Items that need a restart show as changed only after you restart the PC and check again.)")
  $yes = $false
  if ($script:FixUiMode -eq 'gui') {
    try { $yes = [bool][PcFixUi]::Ask((Txt 'PC 진단 - 완료' 'PC Check - Done'), $msg) } catch { $yes = $false }
  } else {
    Write-Host ''
    $yes = Test-YesAnswer (Read-UserLine (Txt '지금 다시 점검할까요? (Y = 예 / 엔터 = 아니요)' 'Check again now? (Y = yes / Enter = no)'))
  }
  if (-not $yes) { return $false }
  return (Start-Recheck)
}

# 점검이 끝난 뒤 실행. 다시 점검을 새 창으로 시작했으면 $script:Relaunched = $true
function Invoke-FixMode {
  $script:Relaunched = $false
  $script:FixSummaryText = ''
  if ($IsManagedPc) {
    Write-Host ''
    Write-Host (Txt '회사·학교 도메인에 가입된 PC라서 고치기 기능은 쓰지 않습니다. 설정 변경은 PC 관리자에게 문의하세요.' 'This PC is joined to a company or school domain, so the fix features are not used. Ask your PC administrator to change settings.') -ForegroundColor Yellow
    return
  }
  $undo = $null
  try { $undo = Get-LatestFixBackup } catch { }
  $choice = Show-FixChooser $undo
  if ($script:FixUiMode -eq 'gui') { try { [PcFixUi]::FocusConsole() } catch { } }
  if ($choice.Action -eq 'lang') {
    if (Invoke-LanguageChange) {
      $script:FixSummaryText = (Txt '언어를 바꿨습니다. 다음 점검부터 적용됩니다.' 'The language was changed. It applies from the next check.')
      $script:Relaunched = [bool](Request-Recheck)
    }
    return
  }
  $did = $false
  if ($choice.Action -eq 'auto' -or $choice.Action -eq 'apply') {
    $ids = @($choice.Ids)
    $sel = @($FixItems | Where-Object { $ids -contains $_.Id })
    if ($sel.Count -eq 0) { return }
    Write-Host ''
    if ($choice.Action -eq 'auto') { Write-Host (Txt '==================== 자동 최적화 ====================' '==================== Auto optimize ====================') -ForegroundColor White }
    else { Write-Host (Txt '==================== 선택한 항목 적용 ====================' '==================== Apply selected ====================') -ForegroundColor White }
    $res = Invoke-FixBatch $sel $choice.Action
    $did = Show-FixSummary $res
  } elseif ($choice.Action -eq 'undo' -and $undo) {
    Write-Host ''
    Write-Host (Txt '==================== 지난번 변경 되돌리기 ====================' '==================== Undo last changes ====================') -ForegroundColor White
    $did = Invoke-FixUndo $undo
  } else {
    Write-Host ''
    Write-Host (Txt '아무것도 바꾸지 않았습니다.' 'Nothing was changed.') -ForegroundColor DarkGray
    return
  }
  if ($did) { $script:Relaunched = [bool](Request-Recheck) }
  elseif ($script:FixUiMode -eq 'gui' -and $script:FixSummaryText) {
    try { [PcFixUi]::Info((Txt 'PC 진단' 'PC Check'), $script:FixSummaryText) } catch { }
  }
}

# 테스트용: 함수만 불러오고 여기서 멈춥니다.
if ($env:PCDIAG_TESTMODE -eq '1') { return }

# ============================================================
# 실행
# ============================================================
# -SetLanguage: 언어만 고르고 끝냄 (점검하지 않음)
if ($SetLanguage) { [void](Invoke-LanguageChange); exit }

$IsAdmin = Test-IsAdmin
if (-not $IsAdmin -and -not $NoElevate) {
  Write-Host ''
  Write-Host (Txt '더 많은 항목을 확인하려면 관리자 권한이 필요합니다.' 'Administrator rights are needed to check more items.') -ForegroundColor Yellow
  Write-Host (Txt '잠시 후 뜨는 "사용자 계정 컨트롤" 창에서 [예]를 눌러 주세요.' 'Please press [Yes] in the "User Account Control" window that appears shortly.') -ForegroundColor Yellow
  Write-Host (Txt '([아니요]를 누르면 관리자 권한 없이 가능한 항목만 확인합니다. 점검만으로는 설정이 바뀌지 않습니다.)' '(If you press [No], only the items possible without administrator rights are checked. The check alone does not change any settings.)') -ForegroundColor DarkGray
  try {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-NoElevate') + (Get-LangArgs)
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -ErrorAction Stop | Out-Null
    exit
  } catch {
    Write-Host (Txt '관리자 권한 없이 계속합니다.' 'Continuing without administrator rights.') -ForegroundColor Yellow
  }
}

try { $Host.UI.RawUI.WindowTitle = (Txt 'PC 진단' 'PC Check') } catch { }
Write-Host ''
Write-Host '====================================================' -ForegroundColor White
Write-Host ((Txt "  PC 진단 v{0}" "  PC Check v{0}") -f $ScriptVersion) -ForegroundColor White
Write-Host (Txt '  점검하는 동안에는 PC 설정을 바꾸지 않고 정보만 읽습니다.' '  While checking, it only reads information and does not change PC settings.') -ForegroundColor White
Write-Host (Txt '  점검이 끝나면 고치기 창에서 직접 고른 항목만 바뀝니다.' '  After the check, only the items you choose in the fix window are changed.') -ForegroundColor White
Write-Host '====================================================' -ForegroundColor White
if (-not $IsAdmin) { Write-Host (Txt '  (일반 권한으로 실행 중: TPM, SSD 수명, 부팅 시간 등 일부 항목은 확인하지 못합니다.)' '  (Running without administrator rights: some items such as TPM, SSD life and boot time cannot be checked.)') -ForegroundColor DarkGray }
Write-Host ''

try { $AllPnp = @(Get-PnpDevice -PresentOnly -ErrorAction Stop) } catch { Add-Raw (Txt 'Get-PnpDevice 오류' 'Get-PnpDevice error') $_.Exception.Message }
$PciDevices = @($AllPnp | Where-Object { [string]$_.InstanceId -like 'PCI\*' })

$steps = @(
  @{ Name = '기본 정보';           Fn = { Invoke-BasicCheck } },
  @{ Name = '모니터';              Fn = { Invoke-DisplayCheck } },
  @{ Name = '메모리(램)';          Fn = { Invoke-MemoryCheck } },
  @{ Name = '그래픽카드';          Fn = { Invoke-GpuCheck } },
  @{ Name = '저장장치(SSD/HDD)';   Fn = { Invoke-StorageCheck } },
  @{ Name = '전원·게임 설정';      Fn = { Invoke-PowerGameCheck } },
  @{ Name = '백그라운드 프로그램'; Fn = { Invoke-BackgroundCheck } },
  @{ Name = '네트워크';            Fn = { Invoke-NetworkCheck } },
  @{ Name = '보안·BIOS';           Fn = { Invoke-SecurityCheck } },
  @{ Name = '안정성 기록';         Fn = { Invoke-StabilityCheck } },
  @{ Name = '장치 상태';           Fn = { Invoke-DeviceCheck } }
)

$i = 0
foreach ($s in $steps) {
  $i++
  Write-Host ((Txt "[{0}/{1}] {2} 확인 중..." "[{0}/{1}] Checking {2}...") -f $i, $steps.Count, (Tk $s.Name)) -ForegroundColor DarkGray
  try {
    & $s.Fn
  } catch {
    Add-Result $s.Name ($s.Name + ' 전체') $S_NA ((Txt '확인 중 오류가 났습니다: ' 'An error occurred while checking: ') + $_.Exception.Message) ''
    Add-Raw ($s.Name + (Txt ' 오류' ' error')) ($_ | Out-String)
  }
}

# 지난번 결과와 비교 (새 결과 파일을 쓰기 전에 읽어야 함)
Write-Host (Txt '지난번 결과와 비교하는 중...' 'Comparing with the last result...') -ForegroundColor DarkGray
try {
  $Baseline = Get-Baseline
  $Changes  = Compare-WithBaseline $Baseline
} catch {
  Add-Raw (Txt '비교 오류' 'Compare error') $_.Exception.Message
}

Write-ConsoleReport

$stamp  = Get-Date -Format 'yyyyMMdd_HHmm'
$rf = Get-ReportFolder $PSScriptRoot
$outDir = $rf.Dir
$htmlPath = Join-Path $outDir ((Txt "PC진단_보고서_{0}.html" "PC-Check_Report_{0}.html") -f $stamp)
$txtPath  = Join-Path $outDir ((Txt "PC진단_결과_{0}.txt" "PC-Check_Result_{0}.txt") -f $stamp)
$enc = New-Object System.Text.UTF8Encoding($true)
$htmlText = Build-Html
$txtText  = Build-Txt
$saved = $false
foreach ($tryDir in @($outDir, [Environment]::GetFolderPath('Desktop'))) {
  if ($saved -or -not $tryDir) { continue }
  try {
    $htmlPath = Join-Path $tryDir ((Txt "PC진단_보고서_{0}.html" "PC-Check_Report_{0}.html") -f $stamp)
    $txtPath  = Join-Path $tryDir ((Txt "PC진단_결과_{0}.txt" "PC-Check_Result_{0}.txt") -f $stamp)
    [System.IO.File]::WriteAllText($htmlPath, $htmlText, $enc)
    [System.IO.File]::WriteAllText($txtPath, $txtText, $enc)
    $saved = $true
  } catch { }
}
if (-not $saved) {
  $outDir   = $env:TEMP
  $htmlPath = Join-Path $outDir ((Txt "PC진단_보고서_{0}.html" "PC-Check_Report_{0}.html") -f $stamp)
  $txtPath  = Join-Path $outDir ((Txt "PC진단_결과_{0}.txt" "PC-Check_Result_{0}.txt") -f $stamp)
  [System.IO.File]::WriteAllText($htmlPath, $htmlText, $enc)
  [System.IO.File]::WriteAllText($txtPath, $txtText, $enc)
}
Save-History

Write-Host ''
Write-Host (Txt '보고서를 저장했습니다.' 'Report saved.') -ForegroundColor White
Write-Host ((Txt "  보고서(HTML): {0}" "  Report (HTML): {0}") -f $htmlPath)
Write-Host ((Txt "  결과(TXT)   : {0}" "  Result (TXT)  : {0}") -f $txtPath)
if ($rf.InTemp) {
  Write-Host (Txt '  (압축을 풀지 않고 실행한 것 같아, 찾기 쉽도록 결과를 바탕화면에 저장했습니다. 다음에는 압축을 먼저 풀고 실행하세요.)' '  (It seems it was run without extracting the zip, so the results were saved to the desktop where they are easy to find. Next time, extract the zip first.)') -ForegroundColor Yellow
}
Write-Host ''
Write-Host (Txt 'AI(Claude, ChatGPT 등)나 커뮤니티에 물어볼 때는 TXT 파일을 메모장으로 열어 전부 복사(Ctrl+A, Ctrl+C)한 뒤 붙여넣으세요.' 'When asking an AI (Claude, ChatGPT, etc.) or a community, open the TXT file in Notepad, copy everything (Ctrl+A, Ctrl+C) and paste it.') -ForegroundColor Yellow
Write-Host (Txt '(TXT·HTML에는 와이파이 이름, 시리얼 번호, 사용자 이름, 컴퓨터 이름을 넣지 않았습니다.)' '(The TXT/HTML do not contain the Wi-Fi name, serial numbers, user name or computer name.)') -ForegroundColor DarkGray
try { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $htmlPath) } catch { }

# ---------------- 고치기 ----------------
if ($env:PCDIAG_NOFIX -ne '1') {
  Write-Host ''
  if ($FixItems.Count -gt 0) {
    Write-Host ((Txt "고칠 수 있는 항목 {0}개 (자동 최적화 대상 {1}개)" "{0} items can be fixed ({1} for auto optimize)") -f $FixItems.Count, @($FixItems | Where-Object { $_.Safe }).Count) -ForegroundColor Yellow
  }
  Write-Host (Txt '잠시 후 고치기 창이 열립니다. 아무것도 바꾸지 않으려면 창에서 [닫기]를 누르세요.' 'The fix window opens shortly. To change nothing, press [Close] in the window.') -ForegroundColor White
  Start-Sleep -Seconds 2
  try { Invoke-FixMode } catch { Write-Host ((Txt '고치기 중 오류가 났습니다: ' 'An error occurred while fixing: ') + $_.Exception.Message) -ForegroundColor Red }
}
if ($Relaunched) {
  Write-Host ''
  Write-Host (Txt '새 창에서 다시 점검합니다. 이 창은 곧 닫힙니다.' 'Re-checking in a new window. This window will close soon.') -ForegroundColor White
  Start-Sleep -Seconds 2
  exit
}
Write-Host ''
Read-Host (Txt '엔터를 누르면 이 창이 닫힙니다' 'Press Enter to close this window') | Out-Null
