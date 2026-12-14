<#
  PC 진단  v0.3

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
param([switch]$NoElevate)

$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'
$ScriptVersion         = '0.3.9'
$RunTime               = Get-Date -Format 'yyyy-MM-dd HH:mm'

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

# BIOS 주의사항 (보고서·고치기 창에 그대로 표시)
$BiosCaution = @(
  'BIOS는 PC에서 가장 민감한 부분입니다. 이 프로그램은 BIOS를 절대 직접 바꾸지 않고, 확인과 안내만 합니다.',
  'BIOS 업데이트 중에 전원이 꺼지거나 다른 모델용 파일을 쓰면 PC가 아예 켜지지 않을 수 있습니다(수리 필요).',
  '지금 문제없이 잘 쓰고 있다면 꼭 업데이트할 필요는 없습니다. 새 CPU 지원이나 보안·안정성 수정이 필요할 때만 하세요.',
  '업데이트할 때는 메인보드·노트북의 정확한 모델명(Rev. 포함)을 확인하고, 제조사 공식 사이트에서만 받고, 설명서 순서대로 진행하고, 끝날 때까지 절대 끄지 마세요. 노트북은 충전기를 꽂은 상태에서 하세요.',
  'BIOS 설정(XMP·D.O.C.P., 보안 부팅, Resizable BAR 등)을 바꿀 때도 모르는 항목은 건드리지 마세요. 이상해지면 BIOS의 "Load Optimized Defaults(기본값 불러오기)"로 되돌릴 수 있고, BIOS를 업데이트하면 설정이 초기화되어 XMP 등을 다시 켜야 할 수 있습니다.'
)
$BiosTail = ' (BIOS를 만지기 전에 보고서 아래쪽의 "BIOS 주의사항"을 먼저 읽어 주세요.)'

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
    $RawLog.Add('(없음)')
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
  if ($m -match 'Samsung') { return '삼성' }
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
    'NVIDIA' { return @{ Title = '그래픽 드라이버 확인 (NVIDIA)'; Url = 'https://www.nvidia.com/ko-kr/geforce/drivers/'; Note = 'NVIDIA 공식 드라이버 페이지를 엽니다. NVIDIA 앱이 설치되어 있으면 앱에서 업데이트해도 됩니다.' } }
    'AMD'    { return @{ Title = '그래픽 드라이버 확인 (AMD)'; Url = 'https://www.amd.com/ko/support/download/drivers.html'; Note = 'AMD 공식 드라이버 페이지를 엽니다. AMD Software(아드레날린)가 설치되어 있으면 앱에서 업데이트해도 됩니다.' } }
    'Intel'  { return @{ Title = '그래픽 드라이버 확인 (인텔)'; Url = 'https://www.intel.co.kr/content/www/kr/ko/support/detect.html'; Note = '인텔 드라이버 및 지원 도우미 페이지를 엽니다.' } }
  }
  return $null
}

function Get-DriverHowText([string]$Vendor) {
  $t = ''
  switch ($Vendor) {
    'NVIDIA' { $t = 'NVIDIA 앱(또는 GeForce Experience)에서 업데이트하거나, 고치기 창의 [그래픽 드라이버 확인] 버튼으로 NVIDIA 공식 페이지를 여세요.' }
    'AMD'    { $t = 'AMD Software(아드레날린)에서 업데이트하거나, 고치기 창의 [그래픽 드라이버 확인] 버튼으로 AMD 공식 페이지를 여세요.' }
    'Intel'  { $t = '인텔 드라이버 및 지원 도우미로 업데이트하거나, 고치기 창의 [그래픽 드라이버 확인] 버튼으로 인텔 공식 페이지를 여세요.' }
    default  { $t = '그래픽카드 제조사 공식 홈페이지에서 최신 드라이버를 확인하세요.' }
  }
  if ($IsLaptop) { $t += ' 노트북은 제조사(삼성·LG·레노버 등)가 주는 드라이버를 쓰는 게 더 안전한 경우가 있습니다.' }
  $t += ' 이 프로그램은 드라이버를 직접 설치하지 않습니다.'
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
  $tail = ' 켠 뒤 부팅이 안 되면 보통 몇 번 재시작하면서 원래 설정으로 돌아오고, 그래도 안 되면 CMOS 초기화로 되돌릴 수 있습니다.' + $BiosTail
  if (-not $amd) {
    return @{ Name = 'XMP'; How = ('PC를 켤 때 Del(또는 F2) 키를 눌러 BIOS에 들어가 XMP 프로필을 켜고 저장하세요.' + $tail) }
  }
  if ($Type -eq 'DDR5') {
    return @{ Name = 'EXPO'; How = ('PC를 켤 때 Del(또는 F2) 키를 눌러 BIOS에 들어가 EXPO(또는 XMP) 프로필을 켜고 저장하세요.' + $tail) }
  }
  if ($mk -match 'ASUS') {
    return @{ Name = 'D.O.C.P.'; How = ('PC를 켤 때 Del 키를 눌러 BIOS에 들어가, 첫 화면(EZ Mode)의 D.O.C.P. 항목을 켜거나 F7(Advanced Mode) → Ai Tweaker → Ai Overclock Tuner를 D.O.C.P.로 바꾼 뒤 F10으로 저장하세요. (ASUS의 AMD용 보드는 XMP를 D.O.C.P.라고 부릅니다.)' + $tail) }
  }
  if ($mk -match 'Micro-Star|MSI') {
    return @{ Name = 'A-XMP'; How = ('PC를 켤 때 Del 키를 눌러 BIOS에 들어가, 화면 위쪽의 A-XMP를 켜고 F10으로 저장하세요.' + $tail) }
  }
  if ($mk -match 'Gigabyte') {
    return @{ Name = 'XMP'; How = ('PC를 켤 때 Del 키를 눌러 BIOS에 들어가, Tweaker(또는 M.I.T.) 메뉴의 Extreme Memory Profile(X.M.P.)을 Profile1로 바꾸고 F10으로 저장하세요.' + $tail) }
  }
  return @{ Name = 'XMP(D.O.C.P.)'; How = ('PC를 켤 때 Del(또는 F2) 키를 눌러 BIOS에 들어가 XMP 프로필(메인보드에 따라 D.O.C.P. 또는 A-XMP라고 표시)을 켜고 저장하세요.' + $tail) }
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
  switch ([int]$Gen) { 1 { $per = 0.25 } 2 { $per = 0.5 } 3 { $per = 0.985 } 4 { $per = 1.969 } 5 { $per = 3.938 } }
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
  switch ($h) { 'Healthy' { return '좋음' } 'Warning' { return '주의' } 'Unhealthy' { return '나쁨' } default { return '알 수 없음' } }
}

function Get-ConnName([int64]$v) {
  switch ($v) {
    0  { return 'VGA' }
    4  { return 'DVI' }
    5  { return 'HDMI' }
    6  { return 'LVDS(내장)' }
    10 { return 'DisplayPort' }
    11 { return 'DisplayPort(내장)' }
    15 { return 'Miracast(무선)' }
    16 { return '간접 연결' }
    2147483648 { return '노트북 내장 화면' }
    default { return ('기타({0})' -f $v) }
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

  $Sys['운영체제'] = ("{0} (빌드 {1})" -f $os.Caption, $os.BuildNumber)
  $Sys['CPU']      = ("{0} ({1}코어 {2}스레드)" -f $script:CpuName, $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
  $Sys['메인보드'] = (("{0} {1}" -f $bb.Manufacturer, $bb.Product).Trim())
  $Sys['BIOS']     = (("{0} {1}" -f $bios.SMBIOSBIOSVersion, $biosDate).Trim())

  if ($script:IsLaptop) {
    $form = '노트북'
    if ($script:OnAC) { $form += ' (전원 어댑터 연결 중)' } else { $form += ' (배터리 사용 중)' }
  } else {
    $form = '데스크톱'
  }
  $Sys['기기 형태'] = $form

  Add-Result $cat '기기 형태' $S_INFO $form ''
  Add-Result $cat '운영체제' $S_INFO $Sys['운영체제'] ''

  if ($script:IsManagedPc) {
    Add-Result $cat '관리되는 PC' $S_INFO '회사·학교 도메인에 가입된 PC입니다.' '회사·학교 관리자가 설정을 정해 두었을 수 있어서 고치기 기능은 쓰지 않습니다. 바꿔야 할 항목이 있으면 PC 관리자에게 문의하세요.'
  }
  $script:HkcuOk = Test-HkcuIsDesktopUser
  if (-not $script:HkcuOk) {
    Add-Result $cat '실행 계정' $S_INFO '로그인한 계정과 다른 관리자 계정으로 실행되었습니다.' '게임 모드·시작 프로그램 같은 "사용자별" 설정은 그 관리자 계정 기준으로 읽었을 수 있어 정확하지 않을 수 있고, 고치기 창에서도 바꾸지 않습니다. 정확히 보려면 관리자 계정으로 로그인해서 실행하세요.'
  }

  # --- BIOS: 버전 확인 + 제조사 공식 지원 페이지 찾기 (BIOS는 절대 직접 바꾸지 않음) ---
  $tgt = Get-SupportTarget $cs $csp
  $script:BiosInfo = @{ Version = [string]$bios.SMBIOSBIOSVersion; Date = $biosDate; Target = $tgt }
  if ($tgt) {
    $q = $tgt.Model + ' BIOS'
    $dom = Get-SupportDomain $tgt.Maker
    if ($dom) { $q += ' site:' + $dom }
    $url = 'https://www.google.com/search?q=' + [uri]::EscapeDataString($q)
    $bt = ("BIOS 확인 ({0} {1})" -f (Get-MakerShort $tgt.Maker), $tgt.Model)
    Add-Link 'bios' $bt $url '제조사 공식 사이트에서 이 모델의 지원(BIOS) 페이지를 찾는 검색을 엽니다.' ($BiosCaution -join "`r`n`r`n")
  }
  if ($biosDate) {
    $adv = ''
    try {
      if (((Get-Date) - [datetime]$bios.ReleaseDate).TotalDays -gt 730) {
        if ($script:IsLaptop) {
          $adv = '이 BIOS는 나온 지 2년이 넘었습니다. 노트북은 제조사 업데이트 프로그램(Samsung Update, LG Update, Lenovo Vantage, MyASUS, HP Support Assistant 등)이나 제조사 홈페이지에서 새 버전이 있는지 확인할 수 있습니다.'
        } else {
          $adv = '이 BIOS는 나온 지 2년이 넘었습니다. 오래된 메인보드는 이미 마지막 버전이라 더 새 BIOS가 없는 경우가 많으니, 메인보드 제조사 지원 페이지에서 더 새 버전이 있는지만 확인해 보세요.'
        }
        $adv += ' 새 버전이 있어도 지금 문제가 없다면 꼭 해야 하는 것은 아닙니다. 이 프로그램은 BIOS를 직접 바꾸지 않으며, 고치기 창의 [BIOS 확인] 버튼으로 제조사 페이지를 찾을 수 있습니다. 업데이트 전에 보고서 아래쪽의 "BIOS 주의사항"을 꼭 읽어 주세요.'
      }
    } catch { }
    Add-Result $cat 'BIOS 버전' $S_INFO ("{0} ({1})" -f $bios.SMBIOSBIOSVersion, $biosDate) $adv
  }

  # --- 메인보드·CPU의 PCIe 세대 한계 (추정) ---
  $script:Platform = Get-PlatformInfo $script:BoardProduct $script:CpuName
  $pf = $script:Platform
  if ($null -ne $pf.CpuGen -or $null -ne $pf.ChipGen) {
    $parts = @()
    if ($pf.Chipset) { $parts += ("{0} 칩셋" -f $pf.Chipset) }
    if ($null -ne $pf.CpuGen) { $parts += ("그래픽카드 슬롯·CPU 쪽 M.2: PCIe {0}.0까지" -f $pf.CpuGen) }
    if ($null -ne $pf.ChipGen) { $parts += ("칩셋 쪽 슬롯(보통 아래쪽 슬롯·두 번째 M.2): PCIe {0}.0까지" -f $pf.ChipGen) }
    if ($null -ne $pf.CpuLimit -and ($null -eq $pf.BoardCpuGen -or $pf.CpuLimit -lt $pf.BoardCpuGen)) { $parts += ("이 CPU는 PCIe {0}.0까지 지원" -f $pf.CpuLimit) }
    Add-Result $cat '메인보드 PCIe 지원(추정)' $S_INFO ($parts -join ', ') '그래픽카드나 SSD가 더 높은 PCIe 세대를 지원해도 여기까지만 동작합니다. 고장이 아니라 메인보드·CPU의 한계입니다.'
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
      Add-Raw '배터리' ("Design={0} Full={1} Cycle={2}" -f $design, $full, $cy)
      if ($design -gt 0 -and $full -gt 0) {
        $pct = [math]::Round(100.0 * $full / $design)
        $found = ("새것 대비 {0}% (설계 {1}mWh, 지금 완충 시 {2}mWh)" -f $pct, $design, $full)
        if ($cy) { $found += (", 충전 횟수 {0}회" -f $cy) }
        $badv = '배터리는 쓰면서 조금씩 닳는 소모품입니다. 사용 시간이 너무 짧아 불편하면 제조사 서비스센터에서 배터리 교체를 문의하세요.'
        if ($pct -lt 40) { Add-Result $cat '배터리 상태' $S_BAD $found $badv }
        elseif ($pct -lt 60) { Add-Result $cat '배터리 상태' $S_WARN $found $badv }
        else { Add-Result $cat '배터리 상태' $S_OK $found '' }
      }
    } catch { Add-Raw '배터리 읽기 오류' $_.Exception.Message }
  }

  Add-Raw '기본 정보' ("CPU={0} | Board={1} {2} | BIOS={3} {4} | Chassis={5} | PCSystemType={6} | Battery={7} | Chipset={8} CpuGen={9} ChipGen={10} CpuLimit={11}" -f `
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
    Add-Raw '모니터 API 오류' $_.Exception.Message
  }

  $vcNames = @()
  try { $vcNames = @(Get-CimInstance Win32_VideoController | ForEach-Object { [string]$_.Name }) } catch { }

  if (-not $displays -or $displays.Count -eq 0) {
    foreach ($vc in @(Get-CimInstance Win32_VideoController)) {
      if ($vc.CurrentRefreshRate) {
        Add-Result $cat ("{0}에 연결된 화면" -f $vc.Name) $S_INFO ("현재 {0}Hz (최대값은 확인하지 못했습니다)" -f $vc.CurrentRefreshRate) ''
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
    $found = ("{0}x{1}, 현재 {2}Hz / 이 해상도 최대 {3}Hz" -f $d.Width, $d.Height, $d.CurrentHz, $d.MaxHzAtCurrentRes)
    $bpc = 0
    try { $bpc = [int]$d.BitsPerColor } catch { }
    if ($bpc -gt 0) { $found += (", 색 깊이 {0}비트" -f $bpc) }
    if ($conn) { $found += ", 연결: $conn" }
    $found += (", 그래픽: {0}" -f $d.AdapterName)

    $rawLines += ("{0} | {1} | {2}x{3} cur={4} maxAtRes={5} maxAny={6} rates=[{7}] conn={8} native={9} bpc={10} id={11}" -f `
        $d.DeviceName, $mName, $d.Width, $d.Height, $d.CurrentHz, $d.MaxHzAtCurrentRes, $d.MaxHzAny, $d.AllRatesAtCurrentRes, $conn, ($nat -join 'x'), $bpc, $d.MonitorId)

    if (Test-IsIntegratedGpuName ([string]$d.AdapterName)) { $onIgpu += $label }
    if ($d.MaxHzAtCurrentRes -gt $script:MaxMonitorHz) { $script:MaxMonitorHz = [int]$d.MaxHzAtCurrentRes }

    # 해상도가 모니터 기본(권장) 해상도보다 낮은지
    $lowRes = $false
    $resAdv = ''
    if ($nat) {
      $curLong  = [math]::Max($d.Width, $d.Height); $curShort = [math]::Min($d.Width, $d.Height)
      $natLong  = [math]::Max($nat[0], $nat[1]);    $natShort = [math]::Min($nat[0], $nat[1])
      if ($curLong -lt $natLong -or $curShort -lt $natShort) {
        $lowRes = $true
        $found += (" (모니터 기본 해상도 {0}x{1}보다 낮음)" -f $nat[0], $nat[1])
        $resAdv = ("해상도가 모니터 기본값보다 낮으면 글자와 화면이 흐릿해집니다. [설정 → 시스템 → 디스플레이 → 디스플레이 해상도]에서 '(권장)'이 붙은 {0}x{1}로 바꾸세요. 일부러 낮춘 것이라면 무시하세요." -f $nat[0], $nat[1])
      }
    }

    if ($d.CurrentHz -le 1 -or $d.MaxHzAtCurrentRes -le 1) {
      Add-Result $cat $label $S_NA $found ''
    } elseif (($d.MaxHzAtCurrentRes - $d.CurrentHz) -ge 5) {
      # 이미 고주사율(120Hz 이상)이면 일부러 낮췄을 수 있음: 최대 주사율에서는 대역폭이 모자라
      # 색 깊이가 10비트 → 8비트로 내려가는 모니터·케이블이 있음 (실제 사례: 3440x1440 165Hz는 8비트, 144Hz는 10비트)
      $highHz = ($d.CurrentHz -ge 120)
      $depthNote = '모니터·케이블에 따라 주사율을 최대로 올리면 색 깊이가 10비트에서 8비트로 내려갈 수 있습니다.'
      if ($bpc -ge 10) { $depthNote = ("지금 색 깊이가 {0}비트입니다. 모니터·케이블에 따라 주사율을 최대로 올리면 8비트로 내려갈 수 있습니다." -f $bpc) }
      $adv = ("설정 → 시스템 → 디스플레이 → 고급 디스플레이에서 '새로 고침 빈도'를 {0}Hz로 바꾸세요. 점검 뒤에 뜨는 고치기 창에서 바로 바꿀 수도 있습니다." -f $d.MaxHzAtCurrentRes)
      if ($highHz) {
        $adv = ("이미 높은 주사율이라 게임에 큰 문제는 없습니다. {0} 색을 중요하게 여겨 일부러 낮춘 것이라면 그대로 두세요. 더 부드러운 화면을 원하면 고치기 창에서 {1}Hz로 바꿀 수 있습니다." -f $depthNote, $d.MaxHzAtCurrentRes)
      }
      if ($resAdv) { $adv += ' ' + $resAdv }
      $hzNote = '모니터를 지금 해상도에서 쓸 수 있는 최대 주사율로 바꿉니다. ' + $depthNote + ' 바꾼 뒤 15초 안에 [유지]를 누르지 않으면 원래대로 돌아가므로, 화면이 안 나와도 그냥 기다리면 됩니다.'
      if ($IsLaptop) { $hzNote += ' 노트북은 높은 주사율에서 배터리 사용 시간이 줄 수 있습니다.' }
      # 고주사율에서 더 올리는 것은 자동 최적화에 넣지 않음(색 깊이가 줄 수 있어 사용자가 직접 골라야 함)
      Add-Fix -Id ('display-hz:' + $d.DeviceName) -Category $cat -Title ($label + ' 주사율') -From ("{0}Hz" -f $d.CurrentHz) -To ("{0}Hz" -f $d.MaxHzAtCurrentRes) -Kind 'Display' -Params @{ Device = [string]$d.DeviceName; HzOnly = $true; Width = [int]$d.Width; Height = [int]$d.Height; Hz = [int]$d.MaxHzAtCurrentRes } -Note $hzNote -Safe:((-not $IsLaptop) -and (-not $highHz))
      if ($highHz) {
        Add-Result $cat $label $S_INFO $found $adv
      } elseif ($IsLaptop) {
        $adv += ' 노트북은 배터리 사용 중이거나 "동적 새로 고침 빈도"가 켜져 있으면 일부러 낮게 표시될 수 있습니다.'
        Add-Result $cat $label $S_WARN $found $adv
      } else {
        Add-Result $cat $label $S_BAD ("모니터 성능을 다 못 쓰고 있습니다. " + $found) $adv
      }
    } elseif ($lowRes) {
      Add-Result $cat $label $S_WARN $found $resAdv
    } elseif ($d.MaxHzAtCurrentRes -gt 61) {
      Add-Result $cat $label $S_OK ("최대 주사율로 설정됨. " + $found) ''
    } else {
      $adv = '사무용 60Hz 모니터라면 정상입니다. 144Hz 이상 게이밍 모니터인데 60Hz까지만 보인다면 케이블(HDMI 버전)과 포트를 확인하고, 가능하면 DisplayPort 케이블로 연결해 보세요.'
      if ($d.MaxHzAny -gt ($d.MaxHzAtCurrentRes + 5)) {
        $adv += (" (참고: 더 낮은 해상도에서는 최대 {0}Hz까지 선택할 수 있습니다.)" -f $d.MaxHzAny)
      }
      Add-Result $cat $label $S_INFO $found $adv
    }

    if ($lowRes) {
      $tw = [int]$nat[0]; $th = [int]$nat[1]
      if ($d.Height -gt $d.Width -and $tw -gt $th) { $tw = [int]$nat[1]; $th = [int]$nat[0] }
      $thz = Get-MaxHzAtRes $d.DeviceName $tw $th
      if ($thz -gt 1) {
        Add-Fix -Id ('display-res:' + $d.DeviceName) -Category $cat -Title ($label + ' 해상도') -From ("{0}x{1}" -f $d.Width, $d.Height) -To ("{0}x{1} {2}Hz" -f $tw, $th, $thz) -Kind 'Display' -Params @{ Device = [string]$d.DeviceName; Width = $tw; Height = $th; Hz = $thz } -Note '모니터 기본(권장) 해상도로 바꿉니다. 글자·아이콘 크기가 달라질 수 있으니 일부러 낮춘 것이라면 고르지 마세요. 15초 안에 [유지]를 누르지 않으면 원래대로 돌아갑니다.'
      }
    }
  }
  Add-Raw '모니터' ($rawLines -join "`n")

  # --- 모니터 케이블이 메인보드(내장 그래픽)에 꽂혀 있는지 ---
  $hasDiscrete = @($vcNames | Where-Object { Test-IsDiscreteGpuName $_ }).Count -gt 0
  if (-not $IsLaptop -and $hasDiscrete) {
    $item = '모니터 케이블 연결 위치'
    if ($onIgpu.Count -eq 0) {
      Add-Result $cat $item $S_OK '모든 모니터가 그래픽카드에 연결되어 있습니다.' ''
    } elseif ($onIgpu.Count -eq $displays.Count) {
      Add-Result $cat $item $S_BAD ("모니터가 그래픽카드가 아니라 메인보드(내장 그래픽)에 꽂혀 있습니다: " + ($onIgpu -join ', ')) 'PC 뒷면에서 모니터 케이블을 위쪽 메인보드 단자가 아니라, 아래쪽에 가로로 길게 있는 그래픽카드 단자로 옮겨 꽂으세요. 지금은 그래픽카드 성능을 제대로 못 쓰고 있을 가능성이 큽니다.'
    } else {
      Add-Result $cat $item $S_WARN ("일부 모니터가 메인보드(내장 그래픽)에 꽂혀 있습니다: " + ($onIgpu -join ', ')) '보조 모니터를 일부러 내장 그래픽에 연결한 것이 아니라면, 게임하는 모니터는 그래픽카드 단자에 꽂으세요.'
    }
  }
}

# ============================================================
# 3. 메모리(램)
# ============================================================
function Invoke-PagefileCheck([string]$Cat) {
  $item = '가상 메모리(페이지 파일)'
  $adv  = '가상 메모리를 끄거나 작게 줄여도 PC가 빨라지지 않고, 램이 모자랄 때 게임이 튕기거나 "메모리 부족" 오류가 날 수 있습니다. Win+R → sysdm.cpl → [고급] 탭 → 성능 [설정] → [고급] 탭 → 가상 메모리 [변경]에서 "모든 드라이브에 대한 페이징 파일 크기 자동 관리"를 켜 두는 것을 권장합니다.'
  try {
    $cs       = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $usage    = @(Get-CimInstance Win32_PageFileUsage -ErrorAction SilentlyContinue)
    $settings = @(Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue)
    $allocMB  = [double](($usage | Measure-Object -Property AllocatedBaseSize -Sum).Sum)
    $setText  = (($settings | ForEach-Object { "{0} {1}-{2}MB" -f ([string]$_.Name).Substring(0, [math]::Min(2, ([string]$_.Name).Length)), $_.InitialSize, $_.MaximumSize }) -join ', ')
    Add-Raw '페이지 파일' ("Auto={0} | Files={1} | AllocatedMB={2} | Settings={3}" -f $cs.AutomaticManagedPagefile, $usage.Count, $allocMB, $setText)
    $sysManaged = @($settings | Where-Object { [int]$_.InitialSize -eq 0 -and [int]$_.MaximumSize -eq 0 }).Count -gt 0
    $pfNote = '가상 메모리(페이지 파일)를 윈도우가 알아서 관리하도록 바꿉니다. 직접 정해 둔 크기 설정은 사라지고(되돌리기로 복구 가능), PC를 다시 시작해야 적용됩니다.'
    if ($cs.AutomaticManagedPagefile) {
      Add-Result $Cat $item $S_OK '윈도우가 자동으로 관리 중 (권장 설정)' ''
    } elseif ($usage.Count -eq 0) {
      Add-Result $Cat $item $S_WARN '꺼져 있습니다.' $adv
      Add-Fix -Id 'pagefile-auto' -Category $Cat -Title '가상 메모리 자동 관리 켜기' -From '꺼짐' -To '윈도우 자동 관리' -Kind 'Pagefile' -Params @{} -Note $pfNote -Reboot -NeedAdmin -System
    } elseif ($sysManaged) {
      Add-Result $Cat $item $S_OK ("시스템이 크기를 관리 중 (지금 {0}GB)" -f [math]::Round($allocMB / 1024, 1)) ''
    } elseif ($allocMB -lt 4096) {
      Add-Result $Cat $item $S_WARN ("직접 설정됨, 합계 {0}GB로 작습니다." -f [math]::Round($allocMB / 1024, 1)) $adv
      Add-Fix -Id 'pagefile-auto' -Category $Cat -Title '가상 메모리 자동 관리 켜기' -From ("직접 설정 {0}GB" -f [math]::Round($allocMB / 1024, 1)) -To '윈도우 자동 관리' -Kind 'Pagefile' -Params @{} -Note $pfNote -Reboot -NeedAdmin -System
    } else {
      Add-Result $Cat $item $S_OK ("직접 설정됨 (합계 {0}GB)" -f [math]::Round($allocMB / 1024, 1)) ''
    }
  } catch {
    Add-Raw '페이지 파일 오류' $_.Exception.Message
  }
}

function Invoke-MemoryCheck {
  $cat = '메모리(램)'
  $mods = @(Get-CimInstance Win32_PhysicalMemory)
  if ($mods.Count -eq 0) {
    Add-Result $cat '램 정보' $S_NA '램 정보를 읽을 수 없습니다.' ''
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
  Add-Raw '램 모듈' ($rows | Format-Table -AutoSize | Out-String -Width 250)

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
  if ($slots -gt 0) { $slotText = ("슬롯 {0}개 중 {1}개 사용" -f $slots, $n) } else { $slotText = ("{0}개 장착" -f $n) }
  $isSoldered = ($type -like 'LPDDR*')

  $Sys['램'] = ("{0}GB {1} ({2}), {3} MT/s" -f $total, $type, $sizes, $cfg)
  Add-Result $cat '구성' $S_INFO ("총 {0}GB {1}, {2}, {3}, 현재 {4} MT/s" -f $total, $type, $sizes, $slotText, $cfg) ''

  # --- 용량 ---
  $usableGB = $null
  try { $usableGB = [math]::Round([double](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1) } catch { }
  $capFound = ("설치 {0}GB" -f $total)
  if ($usableGB) { $capFound += (", 윈도우가 쓸 수 있는 양 {0}GB" -f $usableGB) }
  if ($usableGB -and ($total - $usableGB) -gt [math]::Max(3, $total * 0.15)) {
    Add-Result $cat '용량' $S_WARN ($capFound + '. 설치된 램 일부를 윈도우가 쓰지 못하고 있습니다.') 'BIOS에서 내장 그래픽용 메모리를 크게 잡아 두었거나, 시스템 구성(Win+R → msconfig) → [부팅] → [고급 옵션]의 "최대 메모리"가 체크되어 있는 경우입니다. 후자라면 체크를 해제하고 재시작하세요.'
  } elseif ($total -lt 8) {
    if ($IsLaptop) { Add-Result $cat '용량' $S_WARN $capFound '8GB 미만은 요즘 윈도우와 게임에 부족합니다.' }
    else { Add-Result $cat '용량' $S_BAD $capFound '8GB 미만은 요즘 윈도우와 게임에 부족합니다. 같은 램을 추가하는 것을 권장합니다.' }
  } elseif ($total -lt 16) {
    if ($IsLaptop) { Add-Result $cat '용량' $S_INFO $capFound '게임용으로는 16GB 이상을 권장합니다.' }
    else { Add-Result $cat '용량' $S_WARN $capFound '요즘 게임은 16GB 이상을 권장합니다. 램을 늘리면 끊김이 줄어들 수 있습니다.' }
  } elseif ($total -ge 32) {
    Add-Result $cat '용량' $S_OK ($capFound + '. 넉넉합니다.') ''
  } else {
    Add-Result $cat '용량' $S_OK ($capFound + '. 게임용으로 충분합니다.') ''
  }

  # --- 가상 메모리 ---
  Invoke-PagefileCheck $cat

  # --- 채널(싱글/듀얼) ---
  $item = '채널(싱글/듀얼)'
  $moveAdv = 'PC 전원을 완전히 끄고 전원 케이블도 뽑은 뒤, 메인보드 설명서의 권장 슬롯으로 옮기세요. 램 슬롯이 4개인 보드는 보통 CPU 쪽에서 세어 2번째·4번째 슬롯(이름으로는 A2·B2)입니다. 양쪽 끝 걸쇠가 "딸깍" 할 때까지 꾹 눌러 꽂고, 옮긴 직후 첫 부팅은 메인보드가 램을 새로 맞추느라 몇 분 동안 화면이 안 나오거나 저절로 몇 번 다시 켜질 수 있으니 전원을 끄지 말고 기다리세요(최대 10분). 평소 켤 때 ''삐'' 소리가 나는 PC라면 그 소리가 나면 통과한 것이고, 메인보드에 DRAM 표시등이 있으면 그 불이 꺼질 때까지 기다리면 됩니다. 끝내 켜지지 않으면 원래 자리로 다시 꽂으면 예전처럼 켜집니다.'
  if ($isSoldered) {
    Add-Result $cat $item $S_INFO '메인보드에 붙어 있는 램(LPDDR)이라 재장착·추가 대상이 아닙니다.' ''
  } elseif ($n -eq 1) {
    $found = '램이 1개만 꽂혀 있어 싱글 채널로 동작합니다.'
    $adv   = '같은 모델의 램을 1개 더 장착하면 듀얼 채널이 되어 게임 성능(특히 CPU 영향이 큰 게임)과 내장 그래픽 성능이 크게 오를 수 있습니다.'
    if ($IsLaptop) { Add-Result $cat $item $S_WARN $found ($adv + ' 노트북은 빈 램 슬롯이 있는지 먼저 확인하세요.') }
    else { Add-Result $cat $item $S_BAD $found $adv }
  } else {
    $keys = @($rows | ForEach-Object { $_.Key })
    if (@($keys | Where-Object { -not $_ }).Count -gt 0) {
      Add-Result $cat $item $S_INFO ("슬롯 이름으로 채널을 판별하지 못했습니다. 슬롯: " + $slotList) '메인보드 설명서에서 램 2개일 때 권장 슬롯(4슬롯 보드는 보통 A2·B2)에 꽂혀 있는지 확인하세요.'
    } else {
      $distinct = @($keys | Sort-Object -Unique)
      if ($distinct.Count -ge 2) {
        Add-Result $cat $item $S_OK ("듀얼 채널로 동작하는 것으로 보입니다 (슬롯 이름 기준 추정). 슬롯: " + $slotList) ''
      } else {
        $found = ("램 {0}개가 모두 같은 채널 슬롯에 꽂힌 것으로 보여 싱글 채널로 동작할 가능성이 큽니다 (슬롯 이름 기준 추정). 슬롯: {1}" -f $n, $slotList)
        $adv   = $moveAdv
        $shorts = @($rows | ForEach-Object { $_.Short })
        if ($n -eq 2 -and $slots -eq 4 -and @($shorts | Where-Object { -not $_ }).Count -eq 0) {
          $keep = @($shorts | Where-Object { @('A2', 'B2') -contains $_ }) | Select-Object -First 1
          if ($keep) {
            $moveFrom = @($shorts | Where-Object { $_ -ne $keep }) | Select-Object -First 1
            if ($keep -eq 'A2') { $moveTo = 'B2' } else { $moveTo = 'A2' }
            if ($moveFrom) {
              $adv = ("지금은 {0}·{1}에 꽂혀 있습니다. {2}에 꽂힌 램 1개를 {3} 슬롯으로 옮기면 권장 위치(A2·B2)가 됩니다. " -f $shorts[0], $shorts[1], $moveFrom, $moveTo) + $moveAdv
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
    Add-Result $cat '램 혼용' $S_WARN ("서로 다른 램이 섞여 있습니다: " + ($partsU -join ', ')) '다른 램을 섞으면 느린 쪽 속도에 맞춰지거나, XMP/EXPO를 켰을 때 불안정할 수 있습니다. 가능하면 같은 제품 2개(키트)로 맞추는 게 좋습니다.'
  }

  # --- 램 속도 (XMP/EXPO) ---
  $item = '램 속도(XMP/EXPO)'
  if ($IsLaptop -or $isSoldered) {
    Add-Result $cat '램 속도' $S_INFO ("현재 {0} MT/s로 동작 중입니다." -f $cfg) '노트북은 보통 램 속도를 따로 설정하지 않습니다.'
    return
  }
  $rated = $null
  foreach ($r in $rows) {
    $x = Get-RamRatedSpeed $r.Part
    if ($x) { $rated = $x; break }
  }
  $prof   = Get-MemProfileInfo $type
  $xmpAdv = $prof.How
  if ($type -eq 'DDR5' -and $n -ge 4) { $xmpAdv += ' (DDR5를 4개 꽂으면 고속 동작이 어려워 속도를 낮춰 쓰는 경우가 흔합니다.)' }

  if ($rated -and $rated.Kind -eq 'OC' -and $cfg -gt 0 -and $cfg -lt ($rated.Speed - 100)) {
    Add-Result $cat $item $S_WARN ("제품번호로 보면 정격 {0} MT/s 램인데 현재 {1} MT/s로 동작 중입니다. {2}가 꺼져 있을 가능성이 큽니다." -f $rated.Speed, $cfg, $prof.Name) $xmpAdv
  } elseif ($rated -and $rated.Kind -eq 'OC') {
    Add-Result $cat $item $S_OK ("정격 {0} MT/s에 맞게 {1} MT/s로 동작 중입니다 ({2} 켜짐 추정)." -f $rated.Speed, $cfg, $prof.Name) ''
  } elseif ($rated -and $rated.Kind -eq 'JEDEC' -and $ratedSpd -gt 0 -and $cfg -gt 0 -and $cfg -lt ($ratedSpd - 100)) {
    Add-Result $cat $item $S_INFO ("제조사 기본형(JEDEC) 램으로 보입니다. 램 자체는 {0} MT/s까지 되는데 지금은 {1} MT/s로 동작 중입니다." -f $ratedSpd, $cfg) 'CPU나 메인보드가 정한 기본 속도에 맞춰 낮춰진 것이라 고장은 아닙니다. DDR5를 4개 꽂았거나, CPU가 공식으로 지원하는 램 속도가 이보다 낮으면 흔히 이렇게 됩니다. 이런 램은 XMP/EXPO 설정이 없고, BIOS에서 속도를 직접 올리는 것은 CPU 기준으로는 오버클럭이라 잘 모르면 지금처럼 쓰는 것이 안전합니다.'
  } elseif ($rated -and $rated.Kind -eq 'JEDEC') {
    Add-Result $cat $item $S_OK ("제조사 기본형(JEDEC) 램으로 보이며 {0} MT/s로 정상 동작 중입니다. 이런 램은 XMP/EXPO 설정이 없습니다." -f $cfg) ''
  } elseif (($type -eq 'DDR4' -and $cfg -gt 0 -and $cfg -le 2666) -or ($type -eq 'DDR5' -and $cfg -gt 0 -and $cfg -le 4800)) {
    Add-Result $cat $item $S_WARN ("현재 {0} MT/s로, {1} 기본(JEDEC) 속도로 동작 중일 수 있습니다." -f $cfg, $type) ('램 옆면 스티커나 포장에 3200·3600(DDR4) 또는 6000(DDR5)처럼 더 높은 속도가 적혀 있다면 BIOS에서 ' + $prof.Name + '를 켜야 그 속도가 납니다. ' + $xmpAdv)
  } elseif ($type -eq 'DDR4' -and $ratedSpd -ge 2933 -and $cfg -gt 0 -and $cfg -ge ($ratedSpd - 100)) {
    Add-Result $cat $item $S_INFO ("현재 {0} MT/s로, 램이 알려 주는 기본 속도({1})로 동작 중입니다. 기본 속도가 {1}인 DDR4 램은 대부분 XMP가 없는 제조사 기본형이라 지금이 정상일 가능성이 큽니다(추정)." -f $cfg, $ratedSpd) ('램 옆면 스티커에 이보다 높은 속도(예: DDR4-3200·3600)가 적혀 있을 때만 해당합니다. 그럴 때는 BIOS에서 ' + $prof.Name + '를 켜면 됩니다. BIOS를 만지기 전에 보고서 아래쪽의 "BIOS 주의사항"을 먼저 읽어 주세요.')
  } elseif (($type -eq 'DDR4' -and $cfg -gt 0 -and $cfg -lt 3200) -or ($type -eq 'DDR5' -and $cfg -gt 0 -and $cfg -lt 6000)) {
    $f = ("현재 {0} MT/s로 동작 중입니다." -f $cfg)
    if ($ratedSpd -gt 0) { $f += (" (램이 알려 주는 기본 속도 {0})" -f $ratedSpd) }
    Add-Result $cat $item $S_INFO $f ("램 옆면 스티커에 이보다 높은 속도(예: DDR4-3200, DDR5-6000)가 적혀 있으면 BIOS에서 {0}를 켜면 그 속도가 납니다. 스티커 속도가 지금과 같거나 XMP가 없는 기본형 램이면 지금이 정상입니다. {1}" -f $prof.Name, $xmpAdv)
  } else {
    Add-Result $cat $item $S_INFO ("현재 {0} MT/s로 동작 중입니다." -f $cfg) ''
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
      Add-Result $cat '그래픽 드라이버' $S_BAD '그래픽 드라이버가 설치되지 않아 윈도우 기본 드라이버로 동작 중입니다.' '그래픽카드 제조사(NVIDIA·AMD·인텔) 홈페이지에서 최신 드라이버를 설치하세요. 설치 전에는 게임 성능이 크게 떨어지고 고주사율도 안 될 수 있습니다.'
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
      if ($nv) { $friendly = ('NVIDIA 표기 ' + $nv) }
    } elseif ($vendor -eq 'AMD') {
      $rs = Get-AmdSoftwareVersion ([string]$vc.Name)
      if ($rs) { $friendly = ('AMD Software ' + $rs) }
    }
    $found = ("버전 {0}" -f $vc.DriverVersion)
    if ($friendly) { $found += (" ({0})" -f $friendly) }
    if ($date) { $found += (", 날짜 {0}" -f $date.ToString('yyyy-MM-dd')) }
    $how = Get-DriverHowText $vendor
    $days = $null
    if ($date) { $days = ((Get-Date) - $date).TotalDays }
    if ($null -ne $days -and $days -gt 365) {
      Add-Result $cat $item $S_WARN ($found + '. 1년 넘게 업데이트되지 않았습니다.') ('최신 드라이버로 업데이트하면 최신 게임 성능과 안정성이 좋아집니다. ' + $how)
    } elseif ($null -ne $days -and $days -gt 180) {
      Add-Result $cat $item $S_INFO ($found + '. 6개월 넘게 업데이트되지 않았습니다.') ('급하지는 않지만, 새 게임을 하거나 문제가 있으면 최신 버전을 확인해 보세요. ' + $how)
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
      Add-Raw 'nvidia-smi 오류' $_.Exception.Message
    }
  }

  # --- PCIe 배속 ---
  $gpuDevs = @($PciDevices | Where-Object { ((@($_.CompatibleID) -join ' ') -match 'CC_030[02]') -or ([string]$_.Class -eq 'Display') })
  foreach ($g in $gpuDevs) {
    $props = @()
    try { $props = @(Get-PnpDeviceProperty -InstanceId $g.InstanceId -ErrorAction Stop) } catch { }
    $link = Get-PciLinkInfo $props
    Add-Raw ("PCIe 속성: " + $g.FriendlyName) (Get-PciRawText $props)
    if (-not $link.MaxWidth -or -not $link.CurWidth) { continue }

    $cw = [int]$link.CurWidth; $mw = [int]$link.MaxWidth
    $cs = [int]$link.CurSpeed; $ms = [int]$link.MaxSpeed
    $item  = ("PCIe 연결: {0}" -f $g.FriendlyName)
    $found = ("현재 x{0} (PCIe {1}.0) / 최대 x{2} (PCIe {3}.0)" -f $cw, $cs, $mw, $ms)

    # 이 PC(메인보드·CPU)가 지원하는 최대 세대
    $sysGen = $null
    if ($NvSmi -and $NvSmi.GenMax -gt 0 -and [string]$g.FriendlyName -match 'NVIDIA') { $sysGen = [int]$NvSmi.GenMax }
    elseif ($null -ne $Platform.CpuGen) { $sysGen = [int]$Platform.CpuGen }
    $effGen = $ms
    if ($sysGen -and $sysGen -lt $effGen) { $effGen = $sysGen }
    $genNote = ''
    if ($sysGen -and $ms -gt $sysGen) {
      $genNote = (" 이 PC(메인보드·CPU)는 PCIe {0}.0까지 지원해서 그래픽카드도 {0}.0으로 동작합니다. 메인보드 한계라 정상이며, 성능 차이는 대부분 작습니다." -f $sysGen)
    } elseif ($cs -gt 0 -and $ms -gt 0 -and $cs -lt $ms) {
      $genNote = ' 지금 PCIe 세대가 낮게 보이는 것은 그래픽카드가 쉬고 있을 때 절전하는 정상 동작입니다.'
    }

    if ($cw -lt $mw) {
      if ($IsLaptop) {
        Add-Result $cat $item $S_WARN ($found + '. 노트북은 설계상 낮은 배속으로 연결된 경우가 많아 문제가 아닐 수 있습니다.') ''
        continue
      }
      $sharers = Find-LaneSharers $g
      if ($sharers -and $sharers.Count -gt 0) {
        $names = @($sharers | ForEach-Object { Get-PciDeviceLabel $_ } | Sort-Object -Unique)
        foreach ($s in $sharers) { $script:GpuLaneSharers[[string]$s.InstanceId] = [string]$g.FriendlyName }
        $msg = ("그래픽카드 슬롯의 레인을 '{0}'와(과) 나눠 쓰고 있어 x{1}로 동작합니다 (두 번째 긴 슬롯에 꽂힌 장치로 추정). {2}." -f ($names -join "', '"), $cw, $found)
        if ($effGen -ge 4 -and $cw -ge 8) {
          Add-Result $cat $item $S_INFO ($msg + ' PCIe 4.0 이상에서 x8은 3.0 x16과 속도가 같아 손해가 거의 없습니다.') ''
        } else {
          $chipNote = ''
          if ($null -ne $Platform.ChipGen) { $chipNote = (" (이 메인보드의 칩셋 쪽 슬롯은 PCIe {0}.0까지)" -f $Platform.ChipGen) }
          $adv = ("PCIe {0}.0 x{1}은 이 그래픽카드 성능을 게임에 따라 몇 % 정도 깎을 수 있습니다(대부분 크지는 않음). 선택지는 두 가지입니다. ① 그 장치를 칩셋 쪽 슬롯(보통 맨 아래 긴 슬롯)으로 옮기면 그래픽카드는 x16이 되지만, 옮긴 장치는 느려집니다{2}. ② 지금처럼 두면 그 장치의 속도가 유지됩니다. 옮길 때는 PC를 끄고 전원 케이블을 뽑은 뒤 작업하세요." -f $effGen, $cw, $chipNote)
          Add-Result $cat $item $S_WARN $msg $adv
        }
      } else {
        Add-Result $cat $item $S_BAD ("그래픽카드가 최대 x{0}을 지원하는데 x{1}로만 연결되어 있습니다. {2}." -f $mw, $cw, $found) '두 번째 긴 슬롯에 다른 카드(SSD 연장 보드·랜카드·캡처보드 등)가 꽂혀 있으면 많은 메인보드에서 첫 슬롯이 x8로 줄어듭니다. 그런 카드가 없다면 PC 전원을 끄고 그래픽카드를 맨 위의 긴 슬롯(CPU와 가장 가까운 x16 슬롯)에 끝까지 다시 꽂아 보세요. 일부 메인보드는 특정 M.2 슬롯에 SSD를 꽂아도 그래픽카드 슬롯이 x8로 줄어드니 설명서도 확인하세요.'
      }
    } else {
      Add-Result $cat $item $S_OK ("정상 배속으로 연결됨. " + $found + '.' + $genNote) ''
    }
  }

  # --- Resizable BAR (NVIDIA) ---
  if ($bar1) {
    $item = 'Resizable BAR'
    $nvName = ''
    if ($NvSmi) { $nvName = $NvSmi.Name }
    $supports = Test-NvGamingRtx $nvName '345'
    if ($bar1 -gt 256) {
      Add-Result $cat $item $S_OK ("켜짐 ({0}, BAR1 {1} MiB)" -f $nvName, $bar1) ''
    } elseif ($supports -and -not $IsLaptop) {
      Add-Result $cat $item $S_WARN ("꺼짐 ({0}, BAR1 {1} MiB)" -f $nvName, $bar1) ("BIOS에서 'Above 4G Decoding'과 'Re-Size BAR Support'를 켜세요. 윈도우가 UEFI 모드로 설치되어 있고 CSM이 꺼져 있어야 합니다. 게임에 따라 몇 % 정도 좋아질 수 있습니다." + $BiosTail)
    } else {
      Add-Result $cat $item $S_INFO ("꺼짐 ({0}). 이 기기에서는 지원하지 않거나 설정할 수 없는 경우가 많습니다." -f $nvName) ''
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
    if (-not $mt -or $mt -eq 'Unspecified') { $mt = '종류 모름' }
    $parts += ("{0}: {1}개({2})" -f $b.Drive, $b.Count, $mt)
    if ($media -eq 'HDD') { $onHdd += $b.Count }
  }
  Add-Raw '스팀 라이브러리 (드라이브만)' ($parts -join ', ')
  $found = ("스팀 게임 {0}개 — {1}" -f $total, ($parts -join ', '))
  if ($onHdd -gt 0) {
    Add-Result $Cat '스팀 게임 위치' $S_WARN ("{0}. 그중 {1}개가 하드디스크(HDD)에 있습니다." -f $found, $onHdd) "하드디스크에 있는 게임은 로딩이 길고, 최신 게임 중에는 SSD가 필수인 경우도 있습니다. 자주 하는 게임은 스팀 → 라이브러리 → 게임 우클릭 → 속성 → [설치된 파일] → '설치 폴더 이동'으로 SSD 드라이브로 옮길 수 있습니다(다시 다운로드할 필요 없음)."
  } else {
    Add-Result $Cat '스팀 게임 위치' $S_OK ($found + '. 하드디스크에 있는 게임은 없습니다.') ''
  }
}

function Invoke-StorageCheck {
  $cat = '저장장치(SSD/HDD)'
  $pdisks = @()
  try { $pdisks = @(Get-PhysicalDisk -ErrorAction Stop) } catch { Add-Raw 'Get-PhysicalDisk 오류' $_.Exception.Message }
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
    $parts = @("상태: " + (Convert-HealthKo $health))
    $wear  = $null
    $hours = $null
    $uncErr = [int64]0
    if ($rel) {
      foreach ($ue in @($rel.ReadErrorsUncorrected, $rel.WriteErrorsUncorrected)) { if ($null -ne $ue -and [int64]$ue -gt 0) { $uncErr += [int64]$ue } }
    }
    if ($uncErr -gt 0) { $parts += ("고치지 못한 읽기·쓰기 오류 {0}회" -f $uncErr) }
    if ($rel) {
      if ($null -ne $rel.Wear -and ($bus -eq 'NVMe' -or [int]$rel.Wear -gt 0)) { $wear = [int]$rel.Wear; $parts += ("수명 사용량 {0}%" -f $wear) }
      if ($rel.Temperature) { $parts += ("온도 {0}°C" -f $rel.Temperature) }
      if ($rel.PowerOnHours) {
        $hours = [int64]$rel.PowerOnHours
        $parts += ("사용 시간 {0}시간(약 {1}년)" -f $hours, [math]::Round($hours / 8760.0, 1))
      }
    } elseif (-not $IsAdmin) {
      $parts += '수명·온도는 관리자 권한이 있어야 확인 가능'
    }
    if ($isSystem) { $parts += ("윈도우 설치 드라이브({0}:)" -f $sysLetter) }
    $found = ($parts -join ', ')

    $raw += ("{0} | bus={1} media={2} health={3} size={4}GB wear={5} temp={6} hours={7} system={8}" -f `
        $d.FriendlyName, $bus, $media, $health, $sizeGB, $(if ($rel) { $rel.Wear } else { '' }), $(if ($rel) { $rel.Temperature } else { '' }), $(if ($rel) { $rel.PowerOnHours } else { '' }), $isSystem)

    if ($uncErr -gt 0) { $raw[$raw.Count - 1] += (" uncorrected={0}" -f $uncErr) }
    if ($health -eq 'Unhealthy') {
      Add-Result $cat $item $S_BAD $found '디스크 상태가 나쁩니다. 중요한 자료를 바로 백업하고 교체를 검토하세요.'
    } elseif ($health -eq 'Warning') {
      Add-Result $cat $item $S_WARN $found '디스크에 이상 징후가 있습니다. 중요한 자료를 백업해 두세요.'
    } elseif ($uncErr -gt 0) {
      Add-Result $cat $item $S_WARN $found '디스크가 스스로 고치지 못한 읽기·쓰기 오류를 기록했습니다. 아직 상태가 "좋음"이어도 고장의 초기 신호일 수 있으니 이 디스크의 중요한 자료를 바로 다른 곳에 백업해 두세요.'
    } elseif ($null -ne $wear -and $wear -ge 90) {
      Add-Result $cat $item $S_BAD $found 'SSD 수명을 거의 다 썼습니다. 자료를 백업하고 교체를 준비하세요.'
    } elseif ($null -ne $wear -and $wear -ge 70) {
      Add-Result $cat $item $S_WARN $found 'SSD 수명을 많이 썼습니다. 자료를 백업해 두고 교체 시기를 미리 생각해 두세요.'
    } elseif ($isSystem -and $media -eq 'HDD') {
      Add-Result $cat $item $S_WARN ($found + '. 윈도우가 하드디스크(HDD)에 설치되어 있습니다.') '윈도우를 SSD로 옮기면 부팅·프로그램 실행 속도가 크게 빨라집니다.'
    } elseif ($null -ne $hours -and $hours -gt 50000) {
      Add-Result $cat $item $S_INFO ($found + '. 오래 사용한 디스크입니다.') '지금 고장 징후는 없지만 오래 쓴 디스크는 예고 없이 고장 날 수 있습니다. 이 디스크에 있는 중요한 자료(사진·문서 등)는 다른 곳에도 백업해 두세요.'
    } else {
      Add-Result $cat $item $S_OK $found ''
    }
  }
  Add-Raw '저장장치' ($raw -join "`n")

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
    $rawHead = "PCIe 속성: " + $c.FriendlyName
    if ($diskName -and $diskName -ne [string]$c.FriendlyName) { $rawHead += (" ({0})" -f $diskName) }
    Add-Raw $rawHead (Get-PciRawText $props)
    if (-not $diskName) { $diskName = [string]$c.FriendlyName }
    if (-not $link.MaxWidth -or -not $link.CurWidth) { continue }

    $cw = [int]$link.CurWidth; $mw = [int]$link.MaxWidth
    $cs = [int]$link.CurSpeed; $ms = [int]$link.MaxSpeed
    $item  = ("SSD PCIe 연결: {0}" -f $diskName)
    $found = ("현재 x{0} (PCIe {1}.0) / 최대 x{2} (PCIe {3}.0), 이론상 최대 약 {4}GB/s" -f $cw, $cs, $mw, $ms, (Get-PcieBandwidth $cs $cw))
    $shareNote = ''
    if ($GpuLaneSharers.ContainsKey([string]$c.InstanceId)) { $shareNote = ' 그래픽카드와 레인을 나눠 쓰는 슬롯(두 번째 긴 슬롯의 연장 보드 등)에 있습니다(추정).' }
    $onChip = ($null -ne $chipGen -and $null -ne $cpuGen -and $chipGen -lt $cpuGen -and $cs -eq $chipGen -and $cs -lt $ms)

    if ($cw -lt $mw) {
      if ($onChip) {
        Add-Result $cat $item $S_WARN ("SSD가 x{0}을 지원하는데 x{1}로만 연결되어 있습니다. 칩셋 쪽 슬롯(PCIe {2}.0)에 꽂혀 있는 것으로 보입니다. {3}.{4}" -f $mw, $cw, $chipGen, $found, $shareNote) ('칩셋 쪽 아래 슬롯은 기본값이 x2일 수 있습니다. BIOS에 이 슬롯의 대역폭을 x4로 바꾸는 설정(예: ASUS는 PCIEX16_3 Bandwidth)이 있는 보드도 있는데, 바꾸면 작은 x1 슬롯 일부가 꺼질 수 있으니 메인보드 설명서를 확인하세요. 게임 로딩 체감 차이는 대부분 크지 않습니다.' + $BiosTail)
      } else {
        Add-Result $cat $item $S_WARN ("SSD가 최대 x{0}을 지원하는데 x{1}로만 연결되어 있습니다. {2}.{3}" -f $mw, $cw, $found, $shareNote) '이 M.2 슬롯(또는 연장 보드를 꽂은 슬롯)이 설계상 레인이 적을 수 있습니다. 다른 M.2 슬롯(보통 CPU와 가까운 첫 번째 슬롯)이 비어 있다면 옮겼을 때 최대 속도가 나올 수 있습니다. 메인보드 설명서를 확인하세요.'
      }
    } elseif ($cs -gt 0 -and $ms -gt 0 -and $cs -lt $ms) {
      if ($null -ne $cpuGen -and $cs -ge $cpuGen) {
        Add-Result $cat $item $S_INFO ("메인보드 한계(정상): 이 PC는 PCIe {0}.0까지라 {1}.0 SSD도 {0}.0으로 동작합니다. {2}.{3}" -f $cpuGen, $ms, $found, $shareNote) ''
      } elseif ($onChip) {
        Add-Result $cat $item $S_INFO ("칩셋 쪽 슬롯(PCIe {0}.0)에 연결되어 있습니다. {1}.{2}" -f $chipGen, $found, $shareNote) ("칩셋 쪽 슬롯은 PCIe {0}.0까지라 SSD가 최대 속도를 내지 못합니다. 그래픽카드 x16을 지키려고 일부러 이 슬롯에 꽂은 것이라면 정상적인 선택입니다. 게임 로딩 체감 차이는 대부분 크지 않습니다." -f $chipGen)
      } else {
        Add-Result $cat $item $S_WARN ("SSD는 PCIe {0}.0을 지원하지만 {1}.0으로 연결되어 있습니다. {2}.{3}" -f $ms, $cs, $found, $shareNote) '이 M.2 슬롯이나 메인보드가 낮은 세대만 지원할 수 있습니다. 일상 사용 체감 차이는 크지 않지만, 더 빠른 세대를 지원하는 M.2 슬롯이 있다면 옮겨 보세요.'
      }
    } else {
      Add-Result $cat $item $S_OK ("최대 속도로 연결됨. " + $found + '.' + $shareNote) ''
    }
  }

  # --- 여유 공간 ---
  foreach ($v in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')) {
    if (-not $v.Size) { continue }
    $pct    = [math]::Round(100.0 * [double]$v.FreeSpace / [double]$v.Size)
    $freeGB = [math]::Round([double]$v.FreeSpace / 1GB)
    $item   = ("여유 공간 {0}" -f $v.DeviceID)
    $found  = ("{0}GB 남음 (전체의 {1}%)" -f $freeGB, $pct)
    $adv    = '여유 공간이 너무 적으면 SSD가 느려지고 윈도우 업데이트도 실패할 수 있습니다. 안 쓰는 게임·파일을 지우거나 [설정 → 시스템 → 저장소 → 임시 파일]을 정리하세요.'
    if ($freeGB -lt 10 -or ($pct -lt 10 -and $freeGB -lt 100)) {
      Add-Result $cat $item $S_BAD $found $adv
    } elseif ($pct -lt 15 -and $freeGB -lt 150) {
      Add-Result $cat $item $S_WARN $found $adv
    } else {
      Add-Result $cat $item $S_OK $found ''
    }
  }

  # --- 스팀 게임 위치 ---
  try { Invoke-SteamCheck $cat } catch { Add-Raw '스팀 확인 오류' $_.Exception.Message }

  # --- TRIM ---
  if ($hasSsd) {
    try {
      $fs = (@(fsutil behavior query DisableDeleteNotify 2>&1) | ForEach-Object { [string]$_ }) -join "`n"
      Add-Raw 'fsutil DisableDeleteNotify' $fs
      $val = $null
      if ($fs -match 'NTFS\s+DisableDeleteNotify\s*=\s*(\d)') { $val = [int]$Matches[1] }
      elseif ($fs -match 'DisableDeleteNotify\s*=\s*(\d)') { $val = [int]$Matches[1] }
      if ($val -eq 0) {
        Add-Result $cat 'SSD TRIM' $S_OK '켜짐 (SSD 속도·수명 유지 기능이 정상 동작 중)' ''
      } elseif ($val -eq 1) {
        Add-Result $cat 'SSD TRIM' $S_BAD '꺼짐' "SSD 속도를 유지해 주는 TRIM 기능이 꺼져 있습니다. 점검 뒤에 뜨는 고치기 창에서 켤 수 있습니다(관리자 권한 명령 프롬프트에서 'fsutil behavior set DisableDeleteNotify 0' 을 실행해도 됩니다)."
        Add-Fix -Id 'trim-on' -Category $cat -Title 'SSD TRIM 켜기' -From '꺼짐' -To '켜짐 (윈도우 기본값)' -Kind 'Trim' -Params @{} -Note 'SSD 속도·수명을 유지해 주는 TRIM 기능을 윈도우 기본값(켜짐)으로 되돌립니다.' -Safe -NeedAdmin -System
      } elseif (-not $IsAdmin) {
        Add-Result $cat 'SSD TRIM' $S_NA '관리자 권한이 있어야 확인할 수 있습니다.' ''
      } else {
        Add-Result $cat 'SSD TRIM' $S_NA '확인하지 못했습니다.' ''
      }
    } catch { }

    try {
      $t = Get-ScheduledTask -TaskPath '\Microsoft\Windows\Defrag\' -TaskName 'ScheduledDefrag' -ErrorAction Stop
      if ([string]$t.State -eq 'Disabled') {
        Add-Result $cat '드라이브 최적화 예약' $S_WARN '꺼져 있습니다.' "SSD에서는 이 예약 작업이 조각 모음이 아니라 TRIM(정리)을 해 주므로 켜 두는 게 좋습니다. 고치기 창에서 켜거나, 시작 메뉴에서 '드라이브 조각 모음 및 최적화'를 열고 [설정 변경]에서 '예약 실행'을 켜세요."
        Add-Fix -Id 'defrag-schedule' -Category $cat -Title '드라이브 최적화 예약 켜기' -From '꺼짐' -To '켜짐 (윈도우 기본값)' -Kind 'Task' -Params @{ TaskPath = '\Microsoft\Windows\Defrag\'; TaskName = 'ScheduledDefrag' } -Note 'SSD는 TRIM 정리를, HDD는 조각 모음을 주기적으로 해 주는 윈도우 기본 예약 작업을 다시 켭니다.' -Safe -NeedAdmin -System
      } else {
        Add-Result $cat '드라이브 최적화 예약' $S_OK '켜짐 (SSD에는 조각 모음 대신 TRIM을 해 줍니다. 끄지 않는 게 좋습니다.)' ''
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
  if ($out -match '\(([^)]+)\)\s*$') { $pname = $Matches[1] }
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
    Add-Raw '전원 모드 오버레이' ("AC={0} DC={1}" -f $pk.ActiveOverlayAcPowerScheme, $pk.ActiveOverlayDcPowerScheme)
  } catch { }

  $planName = $pname
  if (-not $planName) { $planName = $guid }
  $found = [string]$planName
  if ($overlay -and $kind -eq 'balanced') { $found += (", 전원 모드: {0}" -f $overlay) }
  $item = '전원 관리 옵션'

  if (-not $guid) {
    Add-Result $cat $item $S_NA '전원 관리 옵션을 읽지 못했습니다.' ''
  } elseif ($IsLaptop) {
    if ($OnAC) { $found += ' (전원 어댑터 연결 중)' } else { $found += ' (배터리 사용 중)' }
    Add-Result $cat $item $S_INFO $found '게임할 때는 전원 어댑터를 꽂고 [설정 → 시스템 → 전원]에서 전원 모드를 "최고 성능"으로 두면 좋습니다. 배터리로 쓸 때는 절약 설정이 정상입니다.'
  } elseif ($kind -eq 'saver') {
    Add-Result $cat $item $S_BAD ($found + '. 절전 모드라 성능이 제한됩니다.') '제어판 → 전원 옵션에서 "균형 조정"으로 바꾸세요. 고치기 창에서 바로 바꿀 수도 있습니다.'
    Add-Fix -Id 'power-balanced' -Category $cat -Title "전원 관리 옵션을 '균형 조정'으로" -From $planName -To '균형 조정 (윈도우 기본값)' -Kind 'PowerPlan' -Params @{ Guid = $PowerGuidBalanced } -Note '절전 모드는 CPU 성능을 제한합니다. 윈도우 기본값인 균형 조정으로 바꿉니다. 균형 조정도 게임할 때는 성능을 충분히 냅니다.' -Safe -System
  } elseif ($IsDualCcdX3D -and ($kind -eq 'high' -or $kind -eq 'ultimate')) {
    Add-Result $cat $item $S_WARN ($found + (". 이 CPU({0})는 AMD가 '균형 조정'을 권장합니다." -f $CpuName)) "고성능 계열 전원 옵션은 게임을 3D V-캐시가 있는 코어로 몰아주는 기능(코어 파킹)을 방해할 수 있습니다. 제어판 → 전원 옵션에서 '균형 조정'으로 바꾸고, AMD 칩셋 드라이버가 최신인지 확인하세요."
    Add-Fix -Id 'power-balanced' -Category $cat -Title "전원 관리 옵션을 '균형 조정'으로" -From $planName -To '균형 조정' -Kind 'PowerPlan' -Params @{ Guid = $PowerGuidBalanced } -Note ("이 CPU({0})는 AMD가 '균형 조정'을 권장합니다. 일부러 고성능을 고른 것이라면 그대로 두셔도 됩니다." -f $CpuName) -System
  } elseif ($kind -eq 'balanced' -and $overlay -eq '효율 우선') {
    Add-Result $cat $item $S_WARN ($found + '. 효율 우선이라 성능이 조금 제한될 수 있습니다.') '[설정 → 시스템 → 전원]에서 전원 모드를 "균형" 또는 "최고 성능"으로 바꾸세요.'
  } elseif ($kind -eq 'balanced') {
    $msg = $found + '. 대부분의 데스크톱에 충분한 설정입니다.'
    if ($IsDualCcdX3D) { $msg = $found + '. 이 CPU에 권장되는 설정입니다.' }
    Add-Result $cat $item $S_OK $msg ''
  } else {
    Add-Result $cat $item $S_OK $found ''
  }

  # --- 게임 모드 ---
  $gm = $null
  try { $gm = (Get-ItemProperty 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled' -ErrorAction Stop).AutoGameModeEnabled } catch { }
  if ($null -eq $gm) {
    Add-Result $cat '게임 모드' $S_OK '켜짐 (기본값)' ''
  } elseif ([int]$gm -eq 1) {
    Add-Result $cat '게임 모드' $S_OK '켜짐' ''
  } else {
    Add-Result $cat '게임 모드' $S_WARN '꺼짐' '[설정 → 게임 → 게임 모드]에서 켤 수 있습니다. 게임 중 윈도우 업데이트 같은 백그라운드 작업을 줄여 줍니다.'
    Add-Fix -Id 'gamemode-on' -Category $cat -Title '게임 모드 켜기' -From '꺼짐' -To '켜짐 (윈도우 기본값)' -Kind 'Reg' -Params @{ Ops = @(@{ Path = 'HKCU:\Software\Microsoft\GameBar'; Name = 'AutoGameModeEnabled'; Type = 'DWord'; Value = 1 }) } -Note '게임 중에 윈도우 업데이트 같은 백그라운드 작업을 줄여 주는 윈도우 기본 기능을 다시 켭니다.' -Safe -UsesHkcu
  }

  # --- Xbox 백그라운드 녹화 ---
  $hist = $null
  try { $hist = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'HistoricalCaptureEnabled' -ErrorAction Stop).HistoricalCaptureEnabled } catch { }
  if ($null -ne $hist -and [int]$hist -eq 1) {
    Add-Result $cat 'Xbox 백그라운드 녹화' $S_WARN '켜짐 (게임 중 항상 화면을 녹화해 두는 기능)' "녹화 기능을 쓰지 않는다면 끄는 게 좋습니다. 게임 중 계속 녹화하느라 성능이 조금 떨어질 수 있습니다. [설정 → 게임 → 캡처]에서 '발생한 상황 녹화'(Record what happened)를 끄세요."
    Add-Fix -Id 'xbox-history-off' -Category $cat -Title 'Xbox 백그라운드 녹화 끄기' -From '켜짐' -To '꺼짐' -Kind 'Reg' -Params @{ Ops = @(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name = 'HistoricalCaptureEnabled'; Type = 'DWord'; Value = 0 }) } -Note '게임 중 항상 화면을 녹화해 두는 기능(발생한 상황 녹화)을 끕니다. 게임 장면을 자주 클립으로 저장한다면 고르지 마세요. 직접 녹화(Win+Alt+R)는 그대로 쓸 수 있습니다.' -UsesHkcu
  } else {
    Add-Result $cat 'Xbox 백그라운드 녹화' $S_OK '꺼짐' ''
  }

  # --- 하드웨어 가속 GPU 예약(HAGS) ---
  $hags = $null
  try { $hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode' -ErrorAction Stop).HwSchMode } catch { }
  $isRtx4050 = @($GpuNames | Where-Object { Test-NvGamingRtx ([string]$_) '45' }).Count -gt 0
  $hagsAdv = '[설정 → 시스템 → 디스플레이 → 그래픽]의 고급(기본) 그래픽 설정에서 "하드웨어 가속 GPU 예약"을 켤 수 있고, 재부팅해야 적용됩니다.'
  if ($null -ne $hags -and [int]$hags -eq 2) {
    Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_OK '켜짐' ''
  } elseif ($null -ne $hags -and [int]$hags -eq 1) {
    $hagsNote = '그래픽카드가 화면 작업 순서를 직접 관리하게 하는 윈도우 기능을 켭니다. PC를 다시 시작해야 적용되고, 드물게 특정 게임·프로그램에서 끊김이 생기면 되돌리세요.'
    if ($isRtx4050) { $hagsNote = 'RTX 40·50 시리즈의 DLSS 프레임 생성을 쓰려면 필요합니다. ' + $hagsNote }
    Add-Fix -Id 'hags-on' -Category $cat -Title '하드웨어 가속 GPU 예약(HAGS) 켜기' -From '꺼짐' -To '켜짐' -Kind 'Reg' -Params @{ Ops = @(@{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; Name = 'HwSchMode'; Type = 'DWord'; Value = 2 }) } -Note $hagsNote -Reboot -NeedAdmin -System
    if ($isRtx4050) {
      Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_WARN '꺼짐' ('RTX 40·50 시리즈의 DLSS 프레임 생성을 쓰려면 켜야 합니다. ' + $hagsAdv)
    } else {
      Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_INFO '꺼짐' ('대부분의 게임에서 체감 차이는 작습니다. ' + $hagsAdv)
    }
  } else {
    Add-Result $cat '하드웨어 가속 GPU 예약(HAGS)' $S_INFO '기본값 (윈도우와 그래픽 드라이버가 결정)' ''
  }

  # --- 창 모드 게임 최적화 / 가변 주사율 (윈도우 11 22H2 이상) ---
  if ($WinBuild -ge 22621) {
    $dx = Get-DxUserSettings
    Add-Raw '그래픽 설정(DirectX)' ("Exists={0} Value={1}" -f $dx.Exists, $dx.Raw)
    $swap = [string]$dx.Map['SwapEffectUpgradeEnable']
    $item = '창 모드 게임 최적화'
    if ($swap -eq '1') {
      Add-Result $cat $item $S_OK '켜짐' ''
    } else {
      if ($swap -eq '0') { $cur = '꺼짐' } else { $cur = '기본값(꺼짐)' }
      Add-Result $cat $item $S_INFO $cur '창 모드·테두리 없는 창 모드로 하는 게임(DirectX 10·11)의 입력 지연을 줄이고 자동 HDR·가변 주사율을 쓸 수 있게 해 주는 윈도우 11 기능입니다. [설정 → 시스템 → 디스플레이 → 그래픽 → 고급(기본) 그래픽 설정]에서 켤 수 있고, 고치기 창에서도 켤 수 있습니다.'
      Add-Fix -Id 'dx-windowed-on' -Category $cat -Title '창 모드 게임 최적화 켜기' -From $cur -To '켜짐' -Kind 'DxPref' -Params @{ Key = 'SwapEffectUpgradeEnable'; Value = '1' } -Note '창 모드·테두리 없는 창 모드 게임의 입력 지연을 줄여 주는 윈도우 11 공식 기능입니다. 게임을 다시 켜면 적용되고, 특정 게임에서 화면 문제가 생기면 되돌리세요.' -UsesHkcu
    }
    if ($MaxMonitorHz -gt 75) {
      $vrr = [string]$dx.Map['VRROptimizeEnable']
      $item = '가변 주사율(VRR) 최적화'
      if ($vrr -eq '1') {
        Add-Result $cat $item $S_OK '켜짐' ''
      } else {
        if ($vrr -eq '0') { $cur = '꺼짐' } else { $cur = '기본값(꺼짐)' }
        Add-Result $cat $item $S_INFO $cur 'G-SYNC·FreeSync 모니터에서, 가변 주사율을 직접 지원하지 않는 DirectX 11 게임에도 가변 주사율을 쓰게 해 주는 윈도우 기능입니다. 모니터와 그래픽카드가 가변 주사율을 지원할 때만 의미가 있습니다.'
        Add-Fix -Id 'dx-vrr-on' -Category $cat -Title '가변 주사율(VRR) 최적화 켜기' -From $cur -To '켜짐' -Kind 'DxPref' -Params @{ Key = 'VRROptimizeEnable'; Value = '1' } -Note 'G-SYNC·FreeSync 모니터일 때만 의미가 있습니다. 게임을 다시 켜면 적용되고, 로딩 화면 등에서 화면이 깜빡이면 되돌리세요.' -UsesHkcu
      }
    }
  }

  # --- 마우스 가속 ---
  $ms = $null
  try { $ms = [string](Get-ItemProperty 'HKCU:\Control Panel\Mouse' -Name 'MouseSpeed' -ErrorAction Stop).MouseSpeed } catch { }
  if ($ms -eq '1') {
    Add-Result $cat '마우스 가속(포인터 정확도 향상)' $S_INFO '켜짐' 'FPS 게임에서는 에임을 일정하게 하려고 끄는 사람이 많습니다(취향 문제). [설정 → 블루투스 및 장치 → 마우스 → 추가 마우스 설정 → 포인터 옵션]에서 바꿀 수 있습니다.'
  } elseif ($ms -eq '0') {
    Add-Result $cat '마우스 가속(포인터 정확도 향상)' $S_INFO '꺼짐' ''
  }
}

# ============================================================
# 7. 백그라운드 프로그램
# ============================================================
$KnownApps = @(
  @{ L = 'Armoury Crate(ASUS)';                 P = @('ArmouryCrate*', 'ArmourySocketServer', 'ArmourySwAgent', 'LightingService', 'AacAmbientLighting*') },
  @{ L = 'iCUE(커세어)';                         P = @('iCUE*', 'Corsair.Service*', 'CorsairDeviceControlService*') },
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
  @{ L = 'NVIDIA 오버레이';                     P = @('NVIDIA Overlay', 'NVIDIA Share'); NotStartup = $true; Tip = 'NVIDIA 오버레이는 [시작 앱]에서 끄는 것이 아니라, NVIDIA 앱(또는 GeForce Experience) 설정에서 "게임 내 오버레이"를 끄면 꺼집니다. 녹화·인스턴트 리플레이·성능 표시를 쓰지 않는다면 꺼도 됩니다.' }
)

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
    $found += ("{0}(램 약 {1}MB{2})" -f $k.L, [math]::Round($mb), $(if ($c -ge 1) { (", CPU {0}%" -f [math]::Round($c, 1)) } else { '' }))
  }
  $appAdv = ''
  if ($anyStartup) { $appAdv = '조명·팬·마우스 설정 등 필요한 기능을 쓰는 중이면 그대로 두세요. 쓰지 않는다면 작업 관리자(Ctrl+Shift+Esc) → [시작 앱]에서 "사용 안 함"으로 바꾸면 부팅이 빨라지고 메모리 여유가 생깁니다. ' }
  if ($tips.Count) { $appAdv += ((@($tips | Select-Object -Unique)) -join ' ') + ' ' }
  $appAdv += '게임 화면 위에 뜨는 오버레이(Discord·NVIDIA·Steam 등)를 여러 개 함께 켜 두면 게임에 따라 끊김이 생길 수 있습니다.'
  if ($found.Count -eq 0) {
    Add-Result $cat '알려진 상주 프로그램' $S_OK '알려진 무거운 상주 프로그램(조명·주변기기 관리, 오버레이 등)이 실행 중이지 않습니다.' ''
  } elseif ($found.Count -ge 4 -or $heavy) {
    Add-Result $cat '알려진 상주 프로그램' $S_WARN ("{0}개 실행 중: {1}" -f $found.Count, ($found -join ', ')) $appAdv
  } else {
    Add-Result $cat '알려진 상주 프로그램' $S_INFO ("{0}개 실행 중: {1}" -f $found.Count, ($found -join ', ')) $appAdv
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
  Add-Raw 'CPU 사용량 상위 (3초 측정)' ((@($rawCand | Sort-Object Cpu -Descending | Select-Object -First 8 | ForEach-Object { "{0} {1:N1}% {2:N0}MB" -f $_.Name, $_.Cpu, $_.MemMB })) -join "`n")
  $f = ("약 {0}% (게임을 하지 않는 지금 3초 동안 측정)" -f $totalCpu)
  if ($topText) { $f += (". 많이 쓰는 프로그램: " + $topText) }
  if ($avCpu -ge 3) { $f += (". 윈도우 보안(백신) 검사 {0}%는 이 도구가 실행되면서 생긴 검사일 수 있어 판정에서 뺐습니다" -f $avCpu) }
  if ($totalCpu -ge 40 -or @($top | Where-Object { $_.Cpu -ge 15 }).Count -gt 0) {
    Add-Result $cat '지금 CPU 사용량' $S_WARN $f '아무것도 안 하는데 CPU를 많이 쓰는 프로그램이 있으면 게임 중 끊김의 원인이 될 수 있습니다. 작업 관리자(Ctrl+Shift+Esc)에서 해당 프로그램이 무엇인지 확인하세요. 윈도우 업데이트나 백신 검사가 잠깐 돌고 있는 경우도 있으니, 몇 분 뒤 다시 실행해 같은지 보세요.'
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
    $f = ("사용 중 {0}GB / {1}GB ({2}%)" -f [math]::Round($totGB - $freeGB, 1), [math]::Round($totGB, 1), $usedPct)
    if ($topMem.Count) { $f += (". 많이 쓰는 프로그램: " + (($topMem | ForEach-Object { "{0} {1:N1}GB" -f $_.Name, ($_.MemMB / 1024) }) -join ', ')) }
    if ($usedPct -ge 85) {
      Add-Result $cat '지금 램 사용량' $S_WARN $f '게임을 하지 않는데도 램이 거의 꽉 찼습니다. 게임 전에 웹 브라우저 탭 등을 닫거나 상주 프로그램을 줄이세요. 자주 그렇다면 램 증설을 고려하세요.'
    } else {
      Add-Result $cat '지금 램 사용량' $S_OK $f ''
    }
  } catch { }

  # --- 시작 프로그램 ---
  try {
    $entries = Get-StartupEntries
    $on = @($entries | Where-Object { $_.On } | ForEach-Object { $_.Name } | Sort-Object -Unique)
    $list = ($on | Select-Object -First 12) -join ', '
    if ($on.Count -gt 12) { $list += (' 외 {0}개' -f ($on.Count - 12)) }
    $f = ("켜진 시작 프로그램 {0}개" -f $on.Count)
    if ($on.Count) { $f += (": " + $list) }
    $adv = '작업 관리자(Ctrl+Shift+Esc) → [시작 앱]에서 안 쓰는 프로그램을 "사용 안 함"으로 바꾸면 부팅이 빨라지고 메모리 여유가 생깁니다. 백신·오디오·그래픽 드라이버 관련 항목은 그대로 두세요.'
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
      Add-Fix -Id ('startup:' + $key) -Category $cat -Title ('시작 프로그램 끄기: ' + $e.Name) -From '켜짐' -To '꺼짐 (다음 로그인부터)' -Kind 'Reg' -Params @{ Ops = @(@{ Path = [string]$e.ApKey; Name = [string]$e.ValueName; Type = 'Binary'; Value = (Get-StartupOffValue) }) } -Note '윈도우가 켜질 때 이 프로그램이 자동으로 실행되지 않게 합니다. 작업 관리자 [시작 앱]에서 [사용 안 함]을 누른 것과 같고, 프로그램을 지우지 않으므로 필요할 때 직접 실행하면 됩니다. 메신저처럼 켜져 있어야 알림을 받는 프로그램은 신중히 고르세요.' -NeedAdmin:$isLm -UsesHkcu:(-not $isLm) -System:$isLm
    }
    if ($on.Count -gt 0) { Add-Link 'startupapps' '시작 앱 설정 열기' 'ms-settings:startupapps' '윈도우 설정의 [시작 앱] 화면을 엽니다.' '' }
  } catch { }
}

# ============================================================
# 8. 네트워크
# ============================================================
function Invoke-NetworkCheck {
  $cat = '네트워크'
  $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { [string]$_.InterfaceDescription -notmatch 'Bluetooth' })
  if ($adapters.Count -eq 0) {
    Add-Result $cat '네트워크 어댑터' $S_NA '네트워크 어댑터 정보를 읽지 못했습니다.' ''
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
  Add-Raw '와이파이 (이름·주소 제외)' ("Band={0} Channel={1} Radio={2}" -f $band, $chan, $radio)

  foreach ($a in $adapters) {
    $desc   = [string]$a.InterfaceDescription
    $isWifi = ([string]$a.PhysicalMediaType -match '802\.11|Wireless') -or ($desc -match 'Wi-?Fi|Wireless|WLAN|802\.11')
    $isUp   = ([string]$a.Status -eq 'Up')
    if ($isWifi) { $kindName = '와이파이' } else { $kindName = '유선 랜' }
    $item = ("{0}: {1}" -f $kindName, $desc)
    if ($isUp) { $statusText = ("연결됨 ({0})" -f $a.LinkSpeed) } else { $statusText = '연결 안 됨' }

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
    Add-Raw ("랜카드 고급 속성: " + $desc) ($rawAdv -join "`n")

    $allowOff = ''
    try { $allowOff = [string](Get-NetAdapterPowerManagement -Name $a.Name -ErrorAction Stop).AllowComputerToTurnOffDevice } catch { }

    if (-not $isWifi) {
      $issues = @()
      if ($on.Count -gt 0) { $issues += ('켜진 절전 기능: ' + ($on -join ', ')) }
      if ($allowOff -eq 'Enabled' -and -not $IsLaptop) { $issues += "'전원을 절약하기 위해 컴퓨터가 이 장치를 끌 수 있음' 켜짐" }
      if ($issues.Count -gt 0) {
        Add-Result $cat $item $S_WARN ($statusText + '. ' + ($issues -join ' / ')) '온라인 게임 중 핑이 튀거나 끊긴다면 꺼 볼 만한 항목입니다. 장치 관리자 → 네트워크 어댑터 → 이 랜카드 더블클릭 → [고급] 탭에서 해당 항목을 "사용 안 함"으로, [전원 관리] 탭에서 체크를 해제하세요(고치기 창에서도 끌 수 있습니다). 모든 PC에서 문제를 일으키는 것은 아닙니다.'
        $pmOff = ($allowOff -eq 'Enabled' -and -not $IsLaptop)
        if ($offKw.Count -gt 0 -or $pmOff) {
          Add-Fix -Id ('nic-power:' + [string]$a.Name) -Category $cat -Title ('랜카드 절전 끄기: ' + $desc) -From '절전 켜짐' -To '절전 끔' -Kind 'NicProp' -Params @{ Adapter = [string]$a.Name; Keywords = @($offKw); TurnOffPm = $pmOff } -Note '랜카드의 절전 기능(Energy Efficient Ethernet·Green Ethernet 등)을 끕니다. 적용하는 순간 인터넷이 몇 초 끊겼다가 다시 연결됩니다. 핑이 튀거나 끊기는 문제가 있을 때 해 볼 만한 설정이며, 효과가 없으면 되돌리세요.' -NeedAdmin -System
        }
      } else {
        Add-Result $cat $item $S_OK ($statusText + '. 절전 관련 설정에 문제 없음') ''
      }
      if ($isUp -and $a.Speed -and [double]$a.Speed -le 100000000) {
        Add-Result $cat ("유선 연결 속도: " + $desc) $S_WARN ("{0}로 연결되어 있습니다." -f $a.LinkSpeed) '요즘 랜카드와 공유기는 대부분 1Gbps 이상으로 연결됩니다. 100Mbps 이하라면 랜선 불량이나 오래된 랜선(CAT5), 공유기 포트 문제일 수 있으니 랜선을 바꾸거나 다른 포트에 꽂아 보세요. (인터넷 요금제 속도와는 별개입니다.)'
      }
    } else {
      if (-not $isUp) {
        Add-Result $cat $item $S_INFO '연결 안 됨' ''
        continue
      }
      $bandText = $null
      if ($band) { $bandText = $band }
      elseif ($chan) { if ($chan -le 14) { $bandText = '2.4 GHz(추정)' } else { $bandText = '5 GHz 이상(추정)' } }
      if (-not $bandText) {
        Add-Result $cat $item $S_NA ("{0}. 주파수 대역을 읽지 못했습니다." -f $statusText) 'Windows 11 최신 버전에서는 [설정 → 개인 정보 및 보안 → 위치]가 켜져 있어야 와이파이 정보를 읽을 수 있습니다.'
      } elseif ($bandText -match '2\.4') {
        Add-Result $cat $item $S_WARN ("2.4GHz 대역에 연결되어 있습니다 ({0})." -f $statusText) '2.4GHz는 느리고 간섭이 많습니다. 공유기가 5GHz를 지원하면 이름 끝에 _5G 등이 붙은 와이파이로 연결하세요. 게임은 가능하면 유선 연결이 가장 안정적입니다.'
      } else {
        Add-Result $cat $item $S_OK ("{0} 대역에 연결되어 있습니다 ({1})." -f $bandText, $statusText) ''
      }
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
    Add-Result $cat '부팅 방식' $S_OK 'UEFI 모드' ''
  } elseif ($fw -eq 1) {
    Add-Result $cat '부팅 방식' $S_WARN '레거시(BIOS/CSM) 모드로 설치되어 있습니다.' '이 상태에서는 보안 부팅, Resizable BAR 등을 쓸 수 없습니다. UEFI로 바꾸려면 디스크 변환이나 윈도우 재설치가 필요할 수 있어 잘 아는 사람의 도움을 권합니다.'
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
    Add-Result $cat '보안 부팅(Secure Boot)' $S_OK '켜짐' ''
  } elseif ($sb -eq $false) {
    Add-Result $cat '보안 부팅(Secure Boot)' $S_WARN '꺼짐' ('발로란트, 배틀필드 6 같은 일부 온라인 게임은 보안 부팅이 켜져 있어야 실행됩니다. BIOS의 Boot 또는 Security 메뉴에서 켤 수 있습니다(CSM이 꺼져 있어야 함).' + $BiosTail)
  } else {
    Add-Result $cat '보안 부팅(Secure Boot)' $S_NA '확인하지 못했습니다.' ''
  }

  $tpmAdv = 'BIOS에서 Intel PTT(인텔 CPU) 또는 AMD fTPM(AMD CPU)을 켜세요. 윈도우 11과 일부 온라인 게임(발로란트 등)에 필요합니다.' + $BiosTail
  if ($IsAdmin) {
    $done = $false
    try {
      $t = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction Stop
      if ($t) {
        $spec = ([string]$t.SpecVersion).Split(',')[0].Trim()
        Add-Raw 'TPM' ("SpecVersion={0} Enabled={1} Activated={2}" -f $t.SpecVersion, $t.IsEnabled_InitialValue, $t.IsActivated_InitialValue)
        if ($spec -like '2.0*' -and $t.IsEnabled_InitialValue -ne $false) {
          Add-Result $cat 'TPM' $S_OK ("TPM {0} 켜짐" -f $spec) ''
        } else {
          Add-Result $cat 'TPM' $S_WARN ("TPM {0} (켜짐 여부: {1})" -f $spec, $t.IsEnabled_InitialValue) $tpmAdv
        }
        $done = $true
      }
    } catch { }
    if (-not $done) {
      try {
        $gt = Get-Tpm -ErrorAction Stop
        if ($gt.TpmPresent -and $gt.TpmReady) { Add-Result $cat 'TPM' $S_OK 'TPM 켜짐' '' }
        else { Add-Result $cat 'TPM' $S_WARN 'TPM이 꺼져 있거나 준비되지 않았습니다.' $tpmAdv }
        $done = $true
      } catch { }
    }
    if (-not $done) { Add-Result $cat 'TPM' $S_WARN 'TPM을 찾지 못했습니다 (꺼져 있을 수 있음).' $tpmAdv }
  } else {
    Add-Result $cat 'TPM' $S_NA '관리자 권한이 있어야 확인할 수 있습니다.' ''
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
    Add-Raw '백신' ($rawList -join "`n")
    $onList = @($onList | Sort-Object -Unique)
    if ($onList.Count -ne 1) { Add-Link 'winsec' 'Windows 보안 열기' 'windowsdefender:' '윈도우 보안(백신) 설정 화면을 엽니다.' '' }
    if ($onList.Count -ge 2) {
      Add-Result $cat '백신 프로그램' $S_WARN ("실시간 감시가 켜진 백신이 {0}개입니다: {1}" -f $onList.Count, ($onList -join ', ')) '백신 2개를 동시에 켜 두면 서로 검사하느라 PC가 느려지거나 충돌할 수 있습니다. 하나만 남기세요. 윈도우 기본 Microsoft Defender만으로도 충분합니다.'
    } elseif ($onList.Count -eq 1) {
      Add-Result $cat '백신 프로그램' $S_OK ("{0} 켜짐" -f $onList[0]) ''
    } elseif ($avs.Count -gt 0) {
      Add-Result $cat '백신 프로그램' $S_WARN '실시간 감시가 켜진 백신이 없습니다.' '[설정 → 개인 정보 및 보안 → Windows 보안 → 바이러스 및 위협 방지]에서 실시간 보호를 켜세요.'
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
    Add-Raw ('이벤트 로그 읽기 오류: ' + $LogName + ' ' + $Provider) $msg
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
    Add-Result $cat '블루스크린(최근 30일)' $S_NA '기록을 읽지 못했습니다.' ''
  } elseif ($bsod.Count -eq 0) {
    Add-Result $cat '블루스크린(최근 30일)' $S_OK '없음' ''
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
          "0x{0}{1} {2}회" -f $_.Name, $nm, $_.Count }) -join ', ')
    $last = ($bsod | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated.ToString('yyyy-MM-dd HH:mm')
    $hints = @()
    if (@($codes | Where-Object { @('1A', '4E', '50', '19', 'C2') -contains $_ }).Count) { $hints += '메모리 관련 오류가 보입니다. 램 설정(XMP/D.O.C.P.)을 최근 바꿨다면 원래대로 되돌려 보고, 시작 메뉴의 "Windows 메모리 진단"을 실행해 보세요.' }
    if (@($codes | Where-Object { @('116', '117', '113', '119', '10E') -contains $_ }).Count) { $hints += '그래픽 관련 오류가 보입니다. 그래픽 드라이버를 새로 설치하고, 그래픽카드 오버클럭을 쓰고 있다면 끄세요.' }
    if (@($codes | Where-Object { @('124', '101') -contains $_ }).Count) { $hints += 'CPU·하드웨어 오류가 보입니다. 오버클럭·언더볼트·XMP 설정을 기본값으로 돌려 보고, 온도와 파워(PSU)를 확인하세요.' }
    if (@($codes | Where-Object { @('7A', '77', 'F4', '24', '154') -contains $_ }).Count) { $hints += '디스크 관련 오류가 보입니다. 중요한 자료를 백업하고 SSD/HDD 상태와 케이블을 확인하세요.' }
    if ($hints.Count -eq 0) { $hints += '드라이버 문제인 경우가 많습니다. 칩셋·그래픽 드라이버를 최신으로 설치하고, 블루스크린 직전에 새로 설치한 프로그램이나 장치가 있는지 떠올려 보세요.' }
    $st = $S_WARN
    if ($bsod.Count -ge 2) { $st = $S_BAD }
    Add-Result $cat '블루스크린(최근 30일)' $st ("{0}회 (가장 최근 {1}). 코드: {2}" -f $bsod.Count, $last, $txt) ($hints -join ' ')
  }

  # --- 갑자기 꺼짐 (Kernel-Power 41) ---
  $kp = Get-EventsSafe 'System' 'Microsoft-Windows-Kernel-Power' @(41)
  if ($null -eq $kp) {
    Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_NA '기록을 읽지 못했습니다.' ''
  } else {
    $sudden = @(); $button = 0; $withBsod = 0
    foreach ($ev in $kp) {
      $m = Get-EventDataMap $ev
      $bc = [string]$m['BugcheckCode']; $pb = [string]$m['PowerButtonTimestamp']
      if ($bc -and $bc -ne '0') { $withBsod++ }
      elseif ($pb -and $pb -ne '0') { $button++ }
      else { $sudden += $ev }
    }
    $f = ("원인 없이 갑자기 꺼지거나 재시작된 기록 {0}회" -f $sudden.Count)
    if ($button) { $f += (", 전원 버튼을 길게 눌러 끈 기록 {0}회" -f $button) }
    if ($sudden.Count) { $f += (" (가장 최근 {0})" -f ($sudden | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated.ToString('yyyy-MM-dd HH:mm')) }
    if ($sudden.Count -eq 0) {
      Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_OK $f ''
    } elseif ($sudden.Count -le 2) {
      Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_INFO $f '정전, 멀티탭 전원 차단, 리셋 버튼, 부품 교체 후 부팅 실패 같은 경우라면 괜찮습니다.'
    } else {
      Add-Result $cat '갑자기 꺼짐(최근 30일)' $S_WARN $f '정전이나 강제 종료가 아닌데 게임 중 화면이 꺼지며 재부팅되는 일이 반복된다면 파워(PSU) 용량·노후, 그래픽카드 보조전원 케이블, CPU·그래픽카드 온도, 오버클럭·XMP(D.O.C.P.) 설정을 의심해 볼 수 있습니다.'
    }
  }

  # --- 하드웨어 오류 (WHEA) ---
  $wh = Get-EventsSafe 'System' 'Microsoft-Windows-WHEA-Logger' @()
  if ($null -eq $wh) {
    Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_NA '기록을 읽지 못했습니다.' ''
  } else {
    if ($wh.Count -eq 0) {
      Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_OK '없음' ''
    } else {
      $fatal = @($wh | Where-Object { $_.Level -le 2 })
      $ids = @($wh | Group-Object Id | Sort-Object Count -Descending)
      $idText = (($ids | ForEach-Object { "ID {0} {1}회" -f $_.Name, $_.Count }) -join ', ')
      $advs = @()
      $idList = @($wh | ForEach-Object { [int]$_.Id })
      if ($idList -contains 19 -or $idList -contains 18) { $advs += 'CPU 쪽 오류(ID 18·19)는 오버클럭·언더볼트(커브 옵티마이저)·램 고속 설정(XMP/D.O.C.P.)이 불안정할 때 흔합니다. 이런 설정을 쓰고 있다면 기본값으로 돌려 보세요.' }
      if ($idList -contains 47) { $advs += '메모리 오류(ID 47)는 램 고속 설정을 끄거나 램을 다시 꽂아 확인해 보세요.' }
      if ($idList -contains 17) { $advs += 'PCIe 연결 오류(ID 17)는 그래픽카드·SSD·연장 보드 쪽에서 생긴 것으로, 대부분 자동으로 고쳐지지만 많이 쌓이면 해당 카드를 다시 꽂아 보세요.' }
      if ($advs.Count -eq 0) { $advs += '하드웨어가 스스로 보고한 오류입니다. 자주 생기면 오버클럭 설정을 기본값으로 돌리고 부품 연결을 확인하세요.' }
      $cntText = ("{0}회" -f $wh.Count)
      if ($wh.Count -ge 300) { $cntText = '300회 이상'; $idText = '최근 300개 중 ' + $idText }
      $f = ("{0} ({1}, 가장 최근 {2})" -f $cntText, $idText, ($wh | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated.ToString('yyyy-MM-dd HH:mm'))
      if ($fatal.Count) {
        Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_BAD ($f + (". 심각한 오류 {0}회 포함" -f $fatal.Count)) ($advs -join ' ')
      } elseif (($idList -contains 19) -or ($idList -contains 47) -or $wh.Count -gt 10) {
        Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_WARN ($f + '. 자동으로 고쳐진 오류입니다.') ($advs -join ' ')
      } else {
        Add-Result $cat '하드웨어 오류 기록(WHEA)' $S_INFO ($f + '. 자동으로 고쳐진 오류입니다.') ($advs -join ' ')
      }
    }
  }

  # --- 그래픽 드라이버 멈춤(TDR) ---
  $tdr = Get-EventsSafe 'System' 'Display' @(4101)
  $nv  = Get-EventsSafe 'System' 'nvlddmkm' @(153)
  if ($null -eq $tdr -and $null -eq $nv) {
    Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $S_NA '기록을 읽지 못했습니다.' ''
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
    if ($evs.Count -gt 0) { Add-Raw '그래픽 드라이버 멈춤 기록' ((@($evs | ForEach-Object { "{0} {1} {2}" -f $_.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'), $_.ProviderName, $_.Id })) -join "`n") }
    if ($cnt -eq 0) {
      Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $S_OK '없음' ''
    } else {
      $last = ($dates | Sort-Object -Descending | Select-Object -First 1).ToString('yyyy-MM-dd HH:mm')
      $recText = ''
      if ($evs.Count -gt $cnt) { $recText = ("기록 {0}개를 같은 때끼리 묶음, " -f $evs.Count) }
      if ($cntTdr -gt 0) {
        $st = $S_WARN
        if ($cntTdr -ge 5) { $st = $S_BAD }
        Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $st ("{0}회 ({1}가장 최근 {2})" -f $cnt, $recText, $last) '게임 중 화면이 잠깐 까맣게 됐다가 돌아오거나 게임이 튕긴 기록입니다. 그래픽 드라이버를 깨끗하게 다시 설치하고, 그래픽카드 오버클럭(MSI Afterburner 등)을 쓰고 있다면 끄세요. 계속되면 그래픽카드 보조전원 케이블과 파워(PSU)를 확인하세요.'
      } else {
        # NVIDIA 오류(153)만 있고 윈도우의 '멈췄다가 복구됨'(Display 4101) 기록은 없음 → 확실하지 않으므로 한 단계 낮게
        $st = $S_INFO
        if ($cnt -ge 5) { $st = $S_WARN }
        Add-Result $cat '그래픽 드라이버 멈춤(최근 30일)' $st ("{0}회 (NVIDIA 오류 기록만 있음, {1}가장 최근 {2})" -f $cnt, $recText, $last) "NVIDIA 드라이버가 오류를 기록했지만, 윈도우의 '드라이버가 멈췄다가 복구됨' 기록은 없습니다. 게임이 튕기거나 화면이 잠깐 까맣게 된 적이 없었다면 크게 신경 쓰지 않아도 됩니다. 그런 일이 있었다면 그래픽 드라이버를 깨끗하게 다시 설치하고, 그래픽카드 오버클럭(MSI Afterburner 등)을 쓰고 있다면 끄세요."
      }
    }
  }

  # --- 부팅 시간 (관리자 권한 필요) ---
  $boot = Get-EventsSafe 'Microsoft-Windows-Diagnostics-Performance/Operational' '' @(100) 10
  if ($null -eq $boot) {
    if ($IsAdmin) { Add-Result $cat '부팅 시간' $S_NA '기록을 읽지 못했습니다.' '' }
    else { Add-Result $cat '부팅 시간' $S_NA '관리자 권한이 있어야 확인할 수 있습니다.' '' }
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
      $f = ("최근 부팅 {0}초 (최근 {1}번 평균 {2}초, 메인보드 로고 이후 바탕 화면이 뜰 때까지)" -f $secs[0], $recent.Count, $avg)
      $adv = '시작 프로그램을 줄이면 빨라집니다.'
      if ($script:SystemDiskMedia -eq 'HDD') { $adv += ' 윈도우가 하드디스크(HDD)에 설치되어 있어, SSD로 옮기는 것이 가장 효과가 큽니다.' }
      elseif ($script:SystemDiskMedia -ne 'SSD') { $adv += ' 윈도우가 하드디스크(HDD)에 있다면 SSD로 옮기는 것이 가장 효과가 큽니다.' }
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
        Add-Result $cat '부팅을 늦춘 프로그램' $S_INFO ((($g | ForEach-Object { "{0} {1}회" -f $_.Name, $_.Count }) -join ', ')) '윈도우가 "평소보다 시작이 오래 걸렸다"고 기록한 프로그램입니다(윈도우·보안 구성 요소는 뺐습니다). 작업 관리자 → [시작 앱]에 있는 프로그램이고 꼭 필요하지 않다면 꺼 두세요. 업데이트 도우미(Google·NVIDIA 등)는 잠깐 실행되는 것이라 그대로 두셔도 됩니다. [시작 앱]에 보이지 않는 프로그램은 그 프로그램의 설정에서 "윈도우 시작 시 실행"을 끄거나, 쓰지 않는 프로그램이면 [설정 → 앱]에서 지우면 됩니다.'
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
  if ($Hvci) { return @{ Found = '켜짐'; Advice = '보안 기능입니다. 게임 성능이 약간 떨어질 수 있지만 보안을 위해 켜 두는 것을 권장하며, 끄는 것은 본인 판단입니다.' } }
  if ($null -ne $VbsStatus -and [int]$VbsStatus -eq 2) { return @{ Found = '꺼짐 (가상화 기반 보안(VBS)은 켜짐)'; Advice = '메모리 무결성은 꺼져 있지만 그 바탕이 되는 가상화 기반 보안(VBS)은 켜져 있습니다. VBS도 게임 성능을 조금 낮출 수 있다는 보고가 있지만, 다른 보안 기능이 쓰고 있을 수 있어 끄는 것은 권장하지 않습니다.' } }
  if ($null -ne $VbsStatus -and [int]$VbsStatus -eq 0) { return @{ Found = '꺼짐 (가상화 기반 보안(VBS)도 꺼짐)'; Advice = '' } }
  return @{ Found = '꺼짐'; Advice = '' }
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
    Add-Result $cat '장치 관리자' $S_OK '오류가 있는 장치가 없습니다.' ''
  } else {
    $names = (($bad | Select-Object -First 8 | ForEach-Object { if ($_.FriendlyName) { $_.FriendlyName } else { $_.InstanceId } }) -join ', ')
    if ($bad.Count -gt 8) { $names += (' 외 {0}개' -f ($bad.Count - 8)) }
    Add-Result $cat '장치 관리자' $S_WARN ("문제가 있는 장치 {0}개: {1}" -f $bad.Count, $names) '드라이버가 없거나 오류가 난 장치입니다(장치 관리자에서 노란 느낌표). 새로 조립한 PC라면 메인보드 제조사 홈페이지에서 칩셋·랜·오디오 드라이버를 설치하세요.'
    Add-Raw '오류 장치' ($bad | Select-Object FriendlyName, Class, Status, InstanceId | Format-Table -AutoSize | Out-String -Width 250)
  }

  # --- 재시작이 필요한 업데이트 ---
  $pending = @()
  if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $pending += '윈도우 구성 요소' }
  if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $pending += '윈도우 업데이트' }
  Add-Link 'winupdate' '윈도우 업데이트 열기' 'ms-settings:windowsupdate' '윈도우 업데이트 설정 화면을 엽니다.' ''
  if ($pending.Count) {
    Add-Result $cat '재시작 대기 중인 업데이트' $S_WARN ("다시 시작해야 끝나는 업데이트가 있습니다 ({0})." -f ($pending -join ', ')) '업데이트가 반쯤 적용된 상태라 느려지거나 불안정할 수 있습니다. 작업을 저장하고 PC를 [다시 시작]하세요.'
  } else {
    Add-Result $cat '재시작 대기 중인 업데이트' $S_OK '없음' ''
  }

  # --- 마지막 재시작 ---
  try {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $days = [math]::Floor(((Get-Date) - $os.LastBootUpTime).TotalDays)
    $fast = Get-FastStartupState
    Add-Raw '빠른 시작' $fast
    if ($days -ge 14 -and $fast -ne 'on') {
      Add-Result $cat '마지막 재시작' $S_INFO ("{0}일 전" -f $days) '2주 넘게 PC를 새로 시작하지 않은 상태입니다. 가끔은 [다시 시작]을 눌러 주면 쌓인 문제가 정리됩니다.'
    } elseif ($days -ge 14) {
      Add-Result $cat '마지막 재시작' $S_INFO ("{0}일 전" -f $days) '윈도우의 "빠른 시작" 기능 때문에 [시스템 종료] 후 다시 켜도 완전히 새로 시작한 것이 아닙니다. 가끔은 [다시 시작]을 눌러 주면 쌓인 문제가 정리됩니다.'
    } else {
      Add-Result $cat '마지막 재시작' $S_INFO ("{0}일 전" -f $days) ''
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
    if ($Found -match '현재 x(\d+) \(PCIe (\d+)\.0\)') {
      $w = [int]$Matches[1]; $g = [int]$Matches[2]
      return @{ Text = ("PCIe {0}.0 x{1}" -f $g, $w); Num = (Get-PcieBandwidth $g $w) }
    }
    return $null
  }
  if ($Item -like 'PCIe 연결: *') {
    if ($Found -match '현재 x(\d+)') { $w = [int]$Matches[1]; return @{ Text = ("x{0}" -f $w); Num = $w } }
    return $null
  }
  if ($Item -match '^모니터 \d+: ') {
    if ($Found -match '(\d+)x(\d+), 현재 (\d+)Hz') { return @{ Text = ("{0}x{1} {2}Hz" -f $Matches[1], $Matches[2], $Matches[3]); Num = [int]$Matches[3] } }
    return $null
  }
  if ($Item -eq '채널(싱글/듀얼)') {
    $slots = ''
    if ($Found -match '슬롯: (.+)$') { $slots = ' (' + (($Matches[1] -replace '\s*BANK\s*\d+', '').Trim()) + ')' }
    if ($Found -match '듀얼') { return @{ Text = ('듀얼 채널' + $slots); Num = 2 } }
    if ($Found -match '싱글') { return @{ Text = ('싱글 채널' + $slots); Num = 1 } }
    return $null
  }
  if ($Item -like '그래픽 드라이버 멈춤*' -or $Item -like '블루스크린*' -or $Item -like '갑자기 꺼짐*' -or $Item -like '하드웨어 오류 기록*') {
    # 세는 방법이 바뀌거나 30일이 지나 개수가 줄어도 '새로 생긴 기록'이 없으면 변화 없음으로 봄 (마지막 기록이 더 최근 = 나빠짐)
    # 예전 결과에는 날짜만 있으므로, 한쪽에 시각이 없으면 날짜끼리 비교 (Short)
    if ($Found -match '가장 최근 (\d{4})-(\d{2})-(\d{2})(?: (\d{2}):(\d{2}))?') {
      $y = $Matches[1]; $mo = $Matches[2]; $dd = $Matches[3]; $hh = $Matches[4]; $mi = $Matches[5]
      $day = @{ Text = ("마지막 기록 {0}-{1}-{2}" -f $y, $mo, $dd); Num = -[double]($y + $mo + $dd); Level = 'day' }
      if ($hh) { return @{ Text = ("마지막 기록 {0}-{1}-{2} {3}:{4}" -f $y, $mo, $dd, $hh, $mi); Num = -[double]($y + $mo + $dd + $hh + $mi); Level = 'min'; Short = $day } }
      return $day
    }
    return $null
  }
  if ($Item -like '램 속도*') {
    if ($Found -match '현재 (\d+) MT/s') { return @{ Text = ("{0} MT/s" -f $Matches[1]); Num = [int]$Matches[1] } }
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
    try { return (Read-BaselineJson $hp) } catch { Add-Raw '이전 기록 읽기 오류' $_.Exception.Message }
  }
  $txt = $null
  try { $txt = Find-BaselineTxt } catch { }
  try {
    if ($txt) { return (Read-BaselineTxt $txt.FullName) }
  } catch {
    Add-Raw '이전 결과 읽기 오류' $_.Exception.Message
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
      else { $from = $old.Status; $to = $r.Status }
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
  if (-not $t) { $t = '날짜 모름' }
  $v = $Baseline.Version
  if ($v) { return ("{0} 결과 (v{1})" -f $t, $v) }
  return ("{0} 결과" -f $t)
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
  return (($c.Keys | ForEach-Object { "{0} {1}개" -f $_, $c[$_] }) -join ' · ')
}

function Write-ConsoleReport {
  Write-Host ''
  Write-Host '==================== 진단 결과 ====================' -ForegroundColor White
  Write-Host (Get-CountsText)
  foreach ($c in $CategoryOrder) {
    $items = @($Results | Where-Object { $_.Category -eq $c })
    if ($items.Count -eq 0) { continue }
    Write-Host ''
    Write-Host ("■ " + $c) -ForegroundColor White
    foreach ($r in $items) {
      Write-Host ("  [{0}] " -f $r.Status) -ForegroundColor (Get-StatusColor $r.Status) -NoNewline
      Write-Host ("{0}: {1}" -f $r.Item, $r.Found)
      if ($r.Advice -and $r.Status -ne $S_OK) { Write-Host ("        → " + $r.Advice) -ForegroundColor DarkGray }
    }
  }

  Write-Host ''
  Write-Host '==================== 지난번과 비교 ====================' -ForegroundColor White
  if (-not $Baseline) {
    Write-Host '이전 결과가 없어 비교하지 않았습니다. 다음 실행부터 지난번과 비교해 보여 줍니다.' -ForegroundColor DarkGray
  } else {
    Write-Host ("기준: " + (Get-BaselineLabel)) -ForegroundColor DarkGray
    if ($Changes.Count -eq 0) {
      Write-Host '  지난번과 달라진 점이 없습니다.'
    } else {
      foreach ($c in $Changes) {
        Write-Host ("  [{0}] " -f $c.Dir) -ForegroundColor (Get-DirColor $c.Dir) -NoNewline
        Write-Host ("{0}: {1} → {2}" -f $c.Item, $c.From, $c.To)
      }
    }
  }
}

function Get-CardHtml($r) {
  $h = '<div class="card ' + (Get-StatusClass $r.Status) + '"><div class="row"><span class="badge">' + (HtmlEnc $r.Status) + '</span><span class="item">' + (HtmlEnc $r.Item) + '</span></div>'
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
'@

function Build-Html {
  $sb = New-Object System.Text.StringBuilder
  if ($IsAdmin) { $adminText = '관리자 권한으로 실행' } else { $adminText = '일반 권한으로 실행(일부 항목 확인 불가)' }
  [void]$sb.Append('<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>PC 진단 보고서</title><style>')
  [void]$sb.Append($ReportCss)
  [void]$sb.Append('</style></head><body><main>')
  [void]$sb.Append('<h1>PC 진단 보고서</h1>')
  [void]$sb.Append('<p class="meta">' + (HtmlEnc ("{0} · PC 진단 v{1} · {2}" -f $RunTime, $ScriptVersion, $adminText)) + '</p>')

  $c = Get-Counts
  [void]$sb.Append('<div class="chips">')
  foreach ($k in $c.Keys) {
    [void]$sb.Append('<span class="chip ' + (Get-StatusClass $k) + '">' + (HtmlEnc $k) + '<b>' + $c[$k] + '</b></span>')
  }
  [void]$sb.Append('</div>')

  [void]$sb.Append('<h2>지난번과 비교</h2>')
  if (-not $Baseline) {
    [void]$sb.Append('<p class="empty">이전 결과가 없어 비교하지 않았습니다. 다음 실행부터 지난번과 비교해 보여 줍니다.</p>')
  } else {
    [void]$sb.Append('<p class="meta">기준: ' + (HtmlEnc (Get-BaselineLabel)) + '</p>')
    if ($Changes.Count -eq 0) {
      [void]$sb.Append('<p class="empty">지난번과 달라진 점이 없습니다.</p>')
    } else {
      foreach ($ch in $Changes) {
        [void]$sb.Append('<div class="chg ' + (Get-DirClass $ch.Dir) + '"><span class="dir">' + (HtmlEnc $ch.Dir) + '</span><span class="citem">' + (HtmlEnc $ch.Item) + '</span><span class="ft">' + (HtmlEnc ("{0} → {1}" -f $ch.From, $ch.To)) + '</span></div>')
      }
    }
  }

  [void]$sb.Append('<h2>PC 정보</h2><table class="sys">')
  foreach ($k in $Sys.Keys) {
    [void]$sb.Append('<tr><th>' + (HtmlEnc $k) + '</th><td>' + (HtmlEnc ([string]$Sys[$k])) + '</td></tr>')
  }
  [void]$sb.Append('</table>')

  [void]$sb.Append('<h2>먼저 확인할 항목</h2>')
  $top = @($Results | Where-Object { $_.Status -eq $S_BAD }) + @($Results | Where-Object { $_.Status -eq $S_WARN })
  if ($top.Count -eq 0) {
    [void]$sb.Append('<p class="empty">문제나 확인이 필요한 항목이 없습니다.</p>')
  } else {
    foreach ($r in $top) { [void]$sb.Append((Get-CardHtml $r)) }
  }

  [void]$sb.Append('<h2>고칠 수 있는 항목</h2>')
  if ($FixItems.Count -eq 0) {
    [void]$sb.Append('<p class="empty">이 프로그램이 바로 고칠 수 있는 항목이 없습니다.</p>')
  } else {
    [void]$sb.Append('<p class="meta">이 보고서를 연 뒤 뜨는 "고치기" 창에서 고를 수 있습니다. [자동 최적화]는 초록색 "자동 최적화" 표시가 있는 안전한 항목만 바꿉니다. 바꾸기 전 원래 값을 저장하므로 되돌릴 수 있습니다.</p>')
    foreach ($f in $FixItems) {
      if ($f.Safe) { $tag = '<span class="ftag auto">자동 최적화</span>' } else { $tag = '<span class="ftag">직접 선택</span>' }
      $rbh = ''
      if ($f.Reboot) { $rbh = '<span class="rb">재시작 필요</span>' }
      [void]$sb.Append('<div class="fix">' + $tag + '<span class="citem">' + (HtmlEnc $f.Title) + '</span><span class="ft">' + (HtmlEnc ("{0} → {1}" -f $f.From, $f.To)) + '</span>' + $rbh + '</div>')
    }
  }
  if ($FixNeedAdmin -gt 0) { [void]$sb.Append('<p class="meta">' + (HtmlEnc ("관리자 권한 없이 실행해서 {0}개 항목은 고치기 목록에서 빠졌습니다." -f $FixNeedAdmin)) + '</p>') }

  [void]$sb.Append('<h2>전체 결과</h2>')
  foreach ($cat in $CategoryOrder) {
    $items = @($Results | Where-Object { $_.Category -eq $cat })
    if ($items.Count -eq 0) { continue }
    [void]$sb.Append('<h3>' + (HtmlEnc $cat) + '</h3>')
    foreach ($r in $items) { [void]$sb.Append((Get-CardHtml $r)) }
  }

  [void]$sb.Append('<h2>드라이버·BIOS 확인</h2>')
  [void]$sb.Append('<p class="meta">이 프로그램은 드라이버와 BIOS를 직접 설치하거나 바꾸지 않습니다. 아래 공식 페이지에서 확인하세요.</p>')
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
    [void]$sb.Append('<p class="meta">지금 BIOS: ' + (HtmlEnc $bv) + '</p>')
  }
  [void]$sb.Append('<div class="caution"><b>⚠ BIOS 주의사항</b><ul>')
  foreach ($c in $BiosCaution) { [void]$sb.Append('<li>' + (HtmlEnc $c) + '</li>') }
  [void]$sb.Append('</ul></div>')

  [void]$sb.Append('<details><summary>원본 데이터 (문제 해결용)</summary><pre>')
  [void]$sb.Append((HtmlEnc ($RawLog -join "`n")))
  [void]$sb.Append('</pre></details>')
  [void]$sb.Append('<p class="foot">점검은 PC 설정을 바꾸지 않고 정보만 읽어서 만들었습니다. 설정은 점검 뒤에 뜨는 "고치기" 창에서 직접 고른 항목만 바뀌고, 바꾸기 전 값을 저장해 되돌릴 수 있습니다. BIOS와 드라이버는 직접 바꾸지 않습니다. "추정"이라고 적힌 항목은 확실하지 않을 수 있습니다.</p>')
  [void]$sb.Append('</main></body></html>')
  return $sb.ToString()
}

function Build-Txt {
  $sb = New-Object System.Text.StringBuilder
  if ($IsAdmin) { $adminText = '예' } else { $adminText = '아니요' }
  [void]$sb.AppendLine(("PC 진단 결과 (v{0})" -f $ScriptVersion))
  [void]$sb.AppendLine(("생성: {0}, 관리자 권한: {1}" -f $RunTime, $adminText))
  [void]$sb.AppendLine(("요약: {0}" -f (Get-CountsText)))
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('[지난번과 비교]')
  if (-not $Baseline) {
    [void]$sb.AppendLine('이전 결과가 없어 비교하지 않았습니다.')
  } else {
    [void]$sb.AppendLine(("기준: {0}" -f (Get-BaselineLabel)))
    if ($Changes.Count -eq 0) {
      [void]$sb.AppendLine('달라진 점 없음')
    } else {
      foreach ($ch in $Changes) { [void]$sb.AppendLine(("  {0} - {1}: {2} → {3}" -f $ch.Dir, $ch.Item, $ch.From, $ch.To)) }
    }
  }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('[PC 정보]')
  foreach ($k in $Sys.Keys) { [void]$sb.AppendLine(("{0}: {1}" -f $k, $Sys[$k])) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('[결과]')
  foreach ($cat in $CategoryOrder) {
    $items = @($Results | Where-Object { $_.Category -eq $cat })
    if ($items.Count -eq 0) { continue }
    [void]$sb.AppendLine(("■ {0}" -f $cat))
    foreach ($r in $items) {
      [void]$sb.AppendLine(("  [{0}] {1}: {2}" -f $r.Status, $r.Item, $r.Found))
      if ($r.Advice -and $r.Status -ne $S_OK) { [void]$sb.AppendLine(("      → {0}" -f $r.Advice)) }
    }
    [void]$sb.AppendLine('')
  }
  [void]$sb.AppendLine('[고칠 수 있는 항목]')
  if ($FixItems.Count -eq 0) { [void]$sb.AppendLine('  없음') }
  foreach ($f in $FixItems) {
    if ($f.Safe) { $tag = '자동 최적화' } else { $tag = '직접 선택' }
    $rbt = ''
    if ($f.Reboot) { $rbt = ' (재시작 필요)' }
    [void]$sb.AppendLine(("  - ({0}) {1}: {2} → {3}{4}" -f $tag, $f.Title, $f.From, $f.To, $rbt))
  }
  if ($FixNeedAdmin -gt 0) { [void]$sb.AppendLine(("  (관리자 권한 없이 실행해서 {0}개 항목은 빠짐)" -f $FixNeedAdmin)) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('[드라이버·BIOS 확인]')
  foreach ($l in @($OpenLinks | Where-Object { ([string]$_.Target) -match '^https://' })) { [void]$sb.AppendLine(("  - {0}: {1}" -f $l.Title, $l.Target)) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('[BIOS 주의사항]')
  foreach ($c in $BiosCaution) { [void]$sb.AppendLine(("  - {0}" -f $c)) }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('[원본 데이터]')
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
            TopBox(null, "열지 못했습니다: " + ex.Message, "PC 진단", MessageBoxButtons.OK, MessageBoxIcon.Information);
            return false;
        }
    }

    static string ListText(List<PcFixRow> rows) {
        StringBuilder sb = new StringBuilder();
        int n = 0;
        foreach (PcFixRow r in rows) {
            n++;
            if (n > 14) { sb.AppendLine("- … 외 " + (rows.Count - 14) + "개"); break; }
            sb.Append("- ").Append(r.Title).Append(": ").Append(r.From).Append(" → ").Append(r.To);
            if (r.Reboot) sb.Append(" (재시작 후 적용)");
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
            DialogResult d = TopBox(b.FindForm(), l.Caution + "\r\n\r\n위 내용을 읽었다면 [확인]을 눌러 페이지를 여세요.", "주의 - " + l.Title, MessageBoxButtons.OKCancel, MessageBoxIcon.Warning);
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
        f.Text = "PC 진단 - 고치기";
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
        lv.Columns.Add("분류", S(165));
        lv.Columns.Add("항목", S(300));
        lv.Columns.Add("지금", S(115));
        lv.Columns.Add("바꾼 뒤", S(165));
        lv.Columns.Add("자동 최적화", S(90));
        lv.Columns.Add("재시작", S(60));
        int safeCount = 0;
        foreach (PcFixRow r in rows) {
            ListViewItem it = new ListViewItem(r.Category);
            it.SubItems.Add(r.Title);
            it.SubItems.Add(r.From);
            it.SubItems.Add(r.To);
            it.SubItems.Add(r.Safe ? "포함" : "-");
            it.SubItems.Add(r.Reboot ? "필요" : "-");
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
            ? "항목을 클릭하면 무엇이 바뀌는지 자세한 설명이 여기에 나옵니다."
            : "지금 이 프로그램이 바로 고칠 수 있는 항목은 없습니다. 아래 버튼으로 드라이버·BIOS 확인 페이지는 열 수 있습니다.";
        lv.SelectedIndexChanged += delegate {
            if (lv.SelectedItems.Count == 0) return;
            PcFixRow r = (PcFixRow)lv.SelectedItems[0].Tag;
            string s = r.Title + "  (" + r.From + " → " + r.To + ")\r\n" + r.Note;
            if (r.Reboot) s += "\r\n※ PC를 다시 시작해야 적용됩니다.";
            if (r.Safe) s += "\r\n※ 자동 최적화에 포함되는 안전한 항목입니다.";
            detail.Text = s;
        };
        t.Controls.Add(detail, 0, 2);

        Label ll = new Label();
        ll.Text = "확인·설정 열기  (공식 페이지나 윈도우 설정 화면만 엽니다. 드라이버·BIOS를 직접 설치하지 않습니다.)";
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
        Button bClose = Btn("닫기", false);
        Button bApply = Btn("선택한 항목 적용", false);
        Button bAuto = Btn("자동 최적화 (안전한 항목 " + safeCount + "개)", true);
        Button bUndo = Btn("지난번 변경 되돌리기", false);
        Button bNone = Btn("모두 해제", false);
        Button bSafe = Btn("안전한 항목만 체크", false);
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
        t.Controls.Add(bp, 0, 5);

        bClose.Click += delegate { f.Close(); };
        bNone.Click += delegate { foreach (ListViewItem it in lv.Items) it.Checked = false; };
        bSafe.Click += delegate { foreach (ListViewItem it in lv.Items) it.Checked = ((PcFixRow)it.Tag).Safe; };

        bAuto.Click += delegate {
            List<PcFixRow> sel = rows.FindAll(delegate (PcFixRow r) { return r.Safe; });
            if (sel.Count == 0) return;
            string msg = "자동 최적화는 아래의 안전한 항목만 바꿉니다.\r\n\r\n" + ListText(sel)
                + "\r\n바꾸기 전 원래 값을 저장해 두므로 나중에 [지난번 변경 되돌리기]로 되돌릴 수 있습니다.\r\n진행할까요?";
            if (TopBox(f, msg, "자동 최적화", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) {
                choice.Action = "auto";
                choice.Ids = sel.ConvertAll(delegate (PcFixRow r) { return r.Id; }).ToArray();
                f.Close();
            }
        };

        bApply.Click += delegate {
            List<PcFixRow> sel = new List<PcFixRow>();
            foreach (ListViewItem it in lv.Items) if (it.Checked) sel.Add((PcFixRow)it.Tag);
            if (sel.Count == 0) {
                TopBox(f, "바꿀 항목 왼쪽의 네모 칸에 체크한 뒤 눌러 주세요.", "선택한 항목 적용", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            string msg = "아래 " + sel.Count + "개 항목을 바꿉니다.\r\n\r\n" + ListText(sel)
                + "\r\n바꾸기 전 원래 값을 저장해 두므로 나중에 [지난번 변경 되돌리기]로 되돌릴 수 있습니다.\r\n진행할까요?";
            if (TopBox(f, msg, "선택한 항목 적용", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) {
                choice.Action = "apply";
                choice.Ids = sel.ConvertAll(delegate (PcFixRow r) { return r.Id; }).ToArray();
                f.Close();
            }
        };

        bUndo.Click += delegate {
            string msg = undoText + "\r\n\r\n진행할까요?";
            if (TopBox(f, msg, "지난번 변경 되돌리기", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) {
                choice.Action = "undo";
                f.Close();
            }
        };

        f.ShowDialog();
        f.Dispose();
        return choice;
    }

    // 화면 설정을 바꾼 뒤 "유지할까요?" (시간이 지나면 자동으로 되돌림)
    public static bool ConfirmKeep(string text, int seconds) {
        Init();
        Form f = new Form();
        f.Text = "PC 진단 - 화면 확인";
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
        keep.Text = "유지";
        keep.AutoSize = true;
        keep.MinimumSize = new Size(S(120), S(36));
        Button back = new Button();
        back.Text = "되돌리기";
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
        c.Text = left + "초 뒤 원래대로 돌아갑니다.";
        System.Windows.Forms.Timer tm = new System.Windows.Forms.Timer();
        tm.Interval = 1000;
        tm.Tick += delegate {
            left--;
            if (left <= 0) { tm.Stop(); f.Close(); }
            else c.Text = left + "초 뒤 원래대로 돌아갑니다.";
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
  if ($LASTEXITCODE -ne 0) { throw ('powercfg 오류: ' + (($o | ForEach-Object { [string]$_ }) -join ' ')) }
}

function Get-TrimValue {
  $fs = (@(fsutil behavior query DisableDeleteNotify 2>&1) | ForEach-Object { [string]$_ }) -join "`n"
  if ($fs -match 'NTFS\s+DisableDeleteNotify\s*=\s*(\d)') { return [int]$Matches[1] }
  if ($fs -match 'DisableDeleteNotify\s*=\s*(\d)') { return [int]$Matches[1] }
  return $null
}

function Set-TrimValue([int]$Value) {
  $o = @(fsutil behavior set DisableDeleteNotify $Value 2>&1)
  if ($LASTEXITCODE -ne 0) { throw ('fsutil 오류: ' + (($o | ForEach-Object { [string]$_ }) -join ' ')) }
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
  try { Start-Process $Target -ErrorAction Stop } catch { Write-Host ('열지 못했습니다: ' + $_.Exception.Message) -ForegroundColor Yellow }
}

function Read-UserLine([string]$Prompt) {
  $a = Read-Host $Prompt
  if ($null -eq $a) { return '' }
  return ([string]$a).Trim()
}

# 시스템 복원 지점 (윈도우가 24시간에 1개만 허용하거나, 시스템 보호가 꺼져 있으면 만들어지지 않습니다)
function New-RestorePointSafe {
  if (-not $IsAdmin) { return '복원 지점: 관리자 권한이 없어 만들지 않았습니다. 대신 바꾼 항목의 원래 값을 저장해 두었습니다.' }
  $out = ''
  try {
    $job = Start-Job -ScriptBlock {
      $w = @()
      try {
        Checkpoint-Computer -Description 'PC 진단 고치기 전' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop -WarningVariable w -WarningAction SilentlyContinue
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
  if ($out -like 'OK*') { return '시스템 복원 지점을 만들었습니다.' }
  if ($out -like 'WARN*') { return '최근 24시간 안에 만든 복원 지점이 있어 새로 만들지 않았습니다(윈도우 제한). 대신 바꾼 항목의 원래 값을 저장해 두었습니다.' }
  if ($out -eq 'TIMEOUT') { return '복원 지점을 만드는 데 너무 오래 걸려 건너뛰었습니다. 대신 바꾼 항목의 원래 값을 저장해 두었습니다.' }
  return '복원 지점을 만들지 못했습니다(시스템 보호가 꺼져 있을 수 있음). 대신 바꾼 항목의 원래 값을 저장해 두었습니다.'
}

# 화면 설정을 바꾼 뒤 "유지할까요?" (시간 안에 답하지 않으면 원래대로)
function Confirm-KeepDisplay([string]$Text, [int]$Seconds = 15) {
  if ($script:FixUiMode -eq 'gui') {
    try { return [bool][PcFixUi]::ConfirmKeep($Text, $Seconds) } catch { }
  }
  Write-Host ''
  Write-Host $Text -ForegroundColor Yellow
  Write-Host ("{0}초 안에 Y 키를 누르면 유지합니다. 누르지 않으면 원래대로 돌아갑니다." -f $Seconds) -ForegroundColor Yellow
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
      if (-not $m) { throw '지금 화면 설정을 읽지 못했습니다.' }
      return @{ Kind = 'Display'; Device = [string]$p.Device; Width = $m.Width; Height = $m.Height; Hz = $m.Hz }
    }
    'PowerPlan' {
      $g = Get-ActivePowerGuid
      if (-not $g) { throw '지금 전원 관리 옵션을 읽지 못했습니다.' }
      return @{ Kind = 'PowerPlan'; Guid = $g }
    }
    'Trim' {
      $v = Get-TrimValue
      if ($null -eq $v) { throw '지금 TRIM 설정을 읽지 못했습니다.' }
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
  throw ('알 수 없는 항목 종류: ' + $Item.Kind)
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
      return @{ Status = 'applied'; Message = '게임을 다시 켜면 적용됩니다.' }
    }
    'Pagefile' {
      Set-AutoPagefile
      return @{ Status = 'applied'; Message = 'PC를 다시 시작하면 적용됩니다.' }
    }
    'Display' {
      $dev = [string]$p.Device
      $old = Get-DisplayModeNow $dev
      if (-not $old) { throw '지금 화면 설정을 읽지 못했습니다.' }
      $w = [int]$p.Width; $h = [int]$p.Height; $hz = [int]$p.Hz
      if ($p.HzOnly) {
        # 주사율만 올림: 적용하는 시점의 해상도에서 가능한 최대값 (해상도 항목과 함께 골라도 꼬이지 않게)
        $w = $old.Width; $h = $old.Height
        $hz = Get-MaxHzAtRes $dev $w $h
        if ($hz -le $old.Hz) { return @{ Status = 'skipped'; Message = '이미 최대 주사율이라 바꿀 필요가 없었습니다.' } }
      }
      $t = Set-DisplayModeRaw $dev $w $h $hz 'test'
      if ($t -ne 0) { return @{ Status = 'failed'; Message = ("이 모니터가 지원하지 않는 설정이라 바꾸지 않았습니다 (코드 {0})." -f $t) } }
      $bitsBefore = Get-DisplayBitsNow $dev
      # 먼저 저장하지 않고 잠깐만 바꿈. [유지]를 누르기 전에 전원을 꺼도 다시 켜면 원래 설정으로 돌아옴
      $r = Set-DisplayModeRaw $dev $w $h $hz 'temp'
      if ($r -eq 1) { return @{ Status = 'skipped'; Message = '이 PC는 화면 설정을 바꾸려면 다시 시작해야 해서, 미리 보여 드릴 수 없어 바꾸지 않았습니다. 윈도우 디스플레이 설정에서 직접 바꿔 주세요.' } }
      if ($r -ne 0) { return @{ Status = 'failed'; Message = ("화면 설정을 바꾸지 못했습니다 (코드 {0})." -f $r) } }
      $bitsAfter = 0
      if ($bitsBefore -gt 0) { Start-Sleep -Milliseconds 800; $bitsAfter = Get-DisplayBitsNow $dev }
      $text = ("{0}을(를) {1}x{2} {3}Hz로 바꿨습니다.`r`n화면이 잘 보이면 [유지]를 누르세요. 화면이 안 나오거나 이상하면 그냥 기다리면 원래대로 돌아갑니다." -f $Item.Title, $w, $h, $hz)
      $depthMsg = ''
      if ($bitsBefore -gt 0 -and $bitsAfter -gt 0 -and $bitsAfter -lt $bitsBefore) {
        $depthMsg = ("색 깊이가 {0}비트에서 {1}비트로 내려갔습니다." -f $bitsBefore, $bitsAfter)
        $text += ("`r`n`r`n주의: {0} 색을 더 중요하게 여기면 [유지]를 누르지 마세요." -f $depthMsg)
      }
      if (Confirm-KeepDisplay $text 15) {
        $sv = Set-DisplayModeRaw $dev $w $h $hz 'save'
        if ($sv -eq 0 -or $sv -eq 1) { return @{ Status = 'applied'; Message = $depthMsg } }
        [void](Set-DisplayModeRaw $dev $old.Width $old.Height $old.Hz 'temp')
        return @{ Status = 'failed'; Message = ("바꾼 화면 설정을 저장하지 못해 원래대로 돌렸습니다 (코드 {0})." -f $sv) }
      }
      $back = Set-DisplayModeRaw $dev $old.Width $old.Height $old.Hz 'temp'
      if ($back -ne 0) { return @{ Status = 'failed'; Message = ("원래 화면 설정으로 바로 돌리지 못했습니다 (코드 {0}). 바뀐 설정은 저장하지 않았으니 PC를 다시 시작하면 원래대로 돌아옵니다." -f $back) } }
      return @{ Status = 'reverted'; Message = '[유지]를 누르지 않아 원래대로 돌렸습니다.' }
    }
    'PowerPlan' {
      Set-ActivePowerGuid ([string]$p.Guid)
      if ((Get-ActivePowerGuid) -ne ([string]$p.Guid).ToLower()) { throw '바꾼 뒤 확인해 보니 적용되지 않았습니다.' }
      return @{ Status = 'applied'; Message = '' }
    }
    'Trim' {
      Set-TrimValue 0
      if ((Get-TrimValue) -ne 0) { throw '바꾼 뒤 확인해 보니 적용되지 않았습니다.' }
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
      return @{ Status = 'applied'; Message = '인터넷이 몇 초 끊겼다가 다시 연결됩니다.' }
    }
  }
  throw ('알 수 없는 항목 종류: ' + $Item.Kind)
}

function Invoke-FixUndoOne($Undo) {
  if ($null -eq $Undo) { throw '되돌리기 정보가 없습니다.' }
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
      if ($r -ne 0 -and $r -ne 1) { throw ("화면 설정을 되돌리지 못했습니다 (코드 {0})." -f $r) }
      return
    }
    'PowerPlan' { Set-ActivePowerGuid ([string]$Undo.Guid); return }
    'Trim'      { Set-TrimValue ([int]$Undo.Value); return }
    'Task'      { Set-TaskEnabled ([string]$Undo.TaskPath) ([string]$Undo.TaskName) ([bool]$Undo.Enabled); return }
    'NicProp'   { Set-NicState ([string]$Undo.Adapter) @($Undo.Props) ([string]$Undo.Pm); return }
  }
  throw ('알 수 없는 되돌리기 종류: ' + $Undo.Kind)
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
    if ($r.Reboot) { $s += ' (재시작 후 적용)' }
    $lines += $s
  }
  return ($lines -join "`r`n")
}

function Get-UndoText($Undo) {
  if (-not $Undo) { return '' }
  $lines = @(("{0}에 바꾼 {1}개 항목을 원래대로 되돌립니다." -f $Undo.Obj.Time, @($Undo.Items).Count))
  foreach ($r in @($Undo.Items)) { $lines += ("- {0}: {1} → {2}" -f $r.Title, $r.To, $r.From) }
  if (@($Undo.Items | Where-Object { $_.Reboot }).Count -gt 0) { $lines += '(일부 항목은 PC를 다시 시작해야 원래대로 돌아갑니다.)' }
  return ($lines -join "`r`n")
}

function Get-FixHeaderText {
  $safe = @($FixItems | Where-Object { $_.Safe }).Count
  $lines = @()
  if ($FixItems.Count -gt 0) {
    $lines += ("점검에서 찾은 것 중 이 프로그램이 바꿔 줄 수 있는 항목이 {0}개 있습니다. 보고서를 먼저 읽어 보셔도 됩니다." -f $FixItems.Count)
    $lines += ("[자동 최적화]는 '자동 최적화' 칸이 '포함'인 안전한 항목 {0}개만 바꿉니다. 원하는 것만 바꾸려면 체크한 뒤 [선택한 항목 적용]을 누르세요." -f $safe)
    $lines += '바꾸기 전 원래 값을 저장하므로 [지난번 변경 되돌리기]로 언제든 되돌릴 수 있습니다. 아무것도 바꾸지 않으려면 [닫기]를 누르세요.'
  } else {
    $lines += '지금 이 프로그램이 바로 고칠 수 있는 항목은 없습니다. 아래 버튼으로 드라이버·BIOS 확인 페이지는 열 수 있습니다.'
  }
  if ($FixNeedAdmin -gt 0) { $lines += ("(관리자 권한 없이 실행해서 {0}개 항목은 여기 나오지 않습니다. 관리자 권한으로 다시 실행하면 고를 수 있습니다.)" -f $FixNeedAdmin) }
  if (-not $HkcuOk) { $lines += '(로그인한 계정과 다른 관리자 계정으로 실행되어, 게임 모드 같은 사용자별 설정은 여기 나오지 않습니다.)' }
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
  return (Test-YesAnswer (Read-UserLine '진행할까요? (Y = 예 / N = 아니요)'))
}

function Show-FixConsole($Undo) {
  $links = Get-SortedLinks
  $undoText = Get-UndoText $Undo
  Write-Host ''
  Write-Host '==================== 고치기 ====================' -ForegroundColor White
  Write-Host (Get-FixHeaderText)
  Write-Host ''
  $i = 0
  foreach ($f in $FixItems) {
    $i++
    $mark = '  '
    if ($f.Safe) { $mark = '★' }
    $rb = ''
    if ($f.Reboot) { $rb = ' (재시작 후 적용)' }
    Write-Host ("  {0,2}. {1} {2}: {3} → {4}{5}" -f $i, $mark, $f.Title, $f.From, $f.To, $rb)
  }
  if ($FixItems.Count -gt 0) { Write-Host '      ★ = 자동 최적화에 포함되는 안전한 항목' -ForegroundColor DarkGray }
  $j = 0
  foreach ($l in $links) {
    $j++
    $w = ''
    if ($l.Caution) { $w = ' (주의사항 먼저 표시)' }
    Write-Host ("  L{0}. {1}{2}" -f $j, $l.Title, $w)
  }
  if ($undoText) { Write-Host '  U. 지난번 변경 되돌리기' }
  $safeIds = @($FixItems | Where-Object { $_.Safe } | ForEach-Object { [string]$_.Id })
  while ($true) {
    Write-Host ''
    $ans = Read-UserLine '입력 (A = 자동 최적화 / 번호 = 직접 선택, 예: 1,3 / L1 = 열기 / U = 되돌리기 / 엔터 = 바꾸지 않고 끝내기)'
    if (-not $ans) { return @{ Action = 'close'; Ids = @() } }
    $u = $ans.ToUpper()
    if ($u -eq 'A' -or $u -eq 'ㅁ') {
      if ($safeIds.Count -eq 0) { Write-Host '자동 최적화할 안전한 항목이 없습니다.' -ForegroundColor Yellow; continue }
      $sel = @($FixItems | Where-Object { $_.Safe })
      if (Confirm-Console ("자동 최적화는 아래의 안전한 항목만 바꿉니다.`r`n" + (Get-FixListText $sel))) { return @{ Action = 'auto'; Ids = $safeIds } }
      continue
    }
    if ($u -eq 'U' -or $u -eq 'ㅕ') {
      if (-not $undoText) { Write-Host '되돌릴 변경이 없습니다.' -ForegroundColor Yellow; continue }
      if (Confirm-Console $undoText) { return @{ Action = 'undo'; Ids = @() } }
      continue
    }
    if ($u -match '^L\s*(\d+)$') {
      $n = [int]$Matches[1]
      if ($n -lt 1 -or $n -gt $links.Count) { Write-Host '없는 번호입니다.' -ForegroundColor Yellow; continue }
      $l = $links[$n - 1]
      if ($l.Caution) {
        if (-not (Confirm-Console ("[주의]`r`n" + $l.Caution))) { continue }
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
    if ($bad -or $ids.Count -eq 0) { Write-Host '잘못 입력했습니다. 예: 1,3' -ForegroundColor Yellow; continue }
    $sel = @($FixItems | Where-Object { $ids -contains $_.Id })
    if (Confirm-Console ("아래 {0}개 항목을 바꿉니다.`r`n{1}" -f $sel.Count, (Get-FixListText $sel))) { return @{ Action = 'apply'; Ids = $ids } }
  }
}

function Show-FixChooser($Undo) {
  $script:FixUiMode = 'console'
  if ($env:PCDIAG_FIXUI -ne 'console') {
    try {
      if (-not ('PcFixUi' -as [type])) { Add-Type -TypeDefinition $FixUiCs -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -ErrorAction Stop }
      $rows = @()
      foreach ($f in $FixItems) {
        $r = New-Object PcFixRow
        $r.Id = [string]$f.Id; $r.Category = [string]$f.Category; $r.Title = [string]$f.Title
        $r.From = [string]$f.From; $r.To = [string]$f.To; $r.Note = [string]$f.Note
        $r.Safe = [bool]$f.Safe; $r.Reboot = [bool]$f.Reboot
        $rows += $r
      }
      $links = @()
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
      Write-Host ('고치기 창을 열지 못해 이 화면에서 진행합니다. (' + $_.Exception.Message + ')') -ForegroundColor Yellow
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
    Write-Host '원래 값을 저장할 폴더를 찾지 못해 아무것도 바꾸지 않았습니다.' -ForegroundColor Red
    return @{ Path = ''; Items = $results; RestorePoint = '' }
  }
  $rp = ''
  if (@($Items | Where-Object { $_.System }).Count -gt 0) {
    Write-Host '시스템 복원 지점을 만드는 중입니다 (1~2분 걸릴 수 있습니다)...' -ForegroundColor DarkGray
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
      $rec.Message = '원래 값을 읽지 못해 바꾸지 않았습니다: ' + $_.Exception.Message
    }
    $backup.Items.Add($rec)
    $saved = Save-FixBackup $path $backup
    if ($readOk -and -not $saved) {
      $rec.Status = 'skipped'
      $rec.Message = '원래 값을 저장하지 못해 바꾸지 않았습니다.'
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
      'applied'  { Write-Host '완료' -ForegroundColor Green }
      'reverted' { Write-Host '원래대로 둠' -ForegroundColor Yellow }
      'skipped'  { Write-Host '건너뜀' -ForegroundColor Yellow }
      default    { Write-Host '실패' -ForegroundColor Red }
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
  $lines += ("바꾼 항목 {0}개, 바꾸지 못한 항목 {1}개, 원래대로 둔 항목 {2}개" -f $ok.Count, $fail.Count, $rev.Count)
  foreach ($f in $fail) { $lines += ("- 바꾸지 못함: {0} ({1})" -f $f.Title, $f.Message) }
  if ($reboot.Count -gt 0) { $lines += ("PC를 다시 시작해야 적용되는 항목: " + (($reboot | ForEach-Object { $_.Title }) -join ', ')) }
  if ($Res.RestorePoint) { $lines += $Res.RestorePoint }
  if ($ok.Count -gt 0 -and $Res.Path) { $lines += ("원래 값은 %LOCALAPPDATA%\PC-Check\{0} 에 저장했습니다. 다음에 실행하면 고치기 창의 [지난번 변경 되돌리기]로 되돌릴 수 있습니다." -f (Split-Path -Leaf $Res.Path)) }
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
      Write-Host '되돌림' -ForegroundColor Green
      if ($r.Reboot) { $reboot += [string]$r.Title }
    } catch {
      $fail++
      $failLines += ("- 되돌리지 못함: {0} ({1})" -f $r.Title, $_.Exception.Message)
      Write-Host ('실패: ' + $_.Exception.Message) -ForegroundColor Red
    }
  }
  try {
    $Undo.Obj.Undone = ($fail -eq 0)
    $Undo.Obj | Add-Member -NotePropertyName 'UndoneTime' -NotePropertyValue (Get-Date -Format 'yyyy-MM-dd HH:mm') -Force
    [System.IO.File]::WriteAllText($Undo.Path, ($Undo.Obj | ConvertTo-Json -Depth 12), (New-Object System.Text.UTF8Encoding($true)))
  } catch { Write-Host '되돌린 기록을 저장하지 못했습니다.' -ForegroundColor Yellow }
  $lines = @(("되돌린 항목 {0}개, 되돌리지 못한 항목 {1}개" -f $ok, $fail)) + $failLines
  if ($reboot.Count -gt 0) { $lines += ('PC를 다시 시작해야 원래대로 돌아가는 항목: ' + ($reboot -join ', ')) }
  Write-Host ''
  foreach ($l in $lines) { Write-Host $l }
  $script:FixSummaryText = ($lines -join "`r`n")
  return ($ok -gt 0)
}

function Start-Recheck {
  if (-not $PSCommandPath) { return $false }
  try {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-NoElevate')
    Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -ErrorAction Stop | Out-Null
    return $true
  } catch {
    Write-Host ('다시 점검을 시작하지 못했습니다: ' + $_.Exception.Message) -ForegroundColor Yellow
    return $false
  }
}

function Request-Recheck {
  $msg = $script:FixSummaryText + "`r`n`r`n바뀐 결과를 보려면 다시 점검하세요. 지금 다시 점검할까요?`r`n(재시작이 필요한 항목은 PC를 다시 시작한 뒤 점검해야 바뀐 것으로 나옵니다.)"
  $yes = $false
  if ($script:FixUiMode -eq 'gui') {
    try { $yes = [bool][PcFixUi]::Ask('PC 진단 - 완료', $msg) } catch { $yes = $false }
  } else {
    Write-Host ''
    $yes = Test-YesAnswer (Read-UserLine '지금 다시 점검할까요? (Y = 예 / 엔터 = 아니요)')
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
    Write-Host '회사·학교 도메인에 가입된 PC라서 고치기 기능은 쓰지 않습니다. 설정 변경은 PC 관리자에게 문의하세요.' -ForegroundColor Yellow
    return
  }
  $undo = $null
  try { $undo = Get-LatestFixBackup } catch { }
  $choice = Show-FixChooser $undo
  if ($script:FixUiMode -eq 'gui') { try { [PcFixUi]::FocusConsole() } catch { } }
  $did = $false
  if ($choice.Action -eq 'auto' -or $choice.Action -eq 'apply') {
    $ids = @($choice.Ids)
    $sel = @($FixItems | Where-Object { $ids -contains $_.Id })
    if ($sel.Count -eq 0) { return }
    Write-Host ''
    if ($choice.Action -eq 'auto') { Write-Host '==================== 자동 최적화 ====================' -ForegroundColor White }
    else { Write-Host '==================== 선택한 항목 적용 ====================' -ForegroundColor White }
    $res = Invoke-FixBatch $sel $choice.Action
    $did = Show-FixSummary $res
  } elseif ($choice.Action -eq 'undo' -and $undo) {
    Write-Host ''
    Write-Host '==================== 지난번 변경 되돌리기 ====================' -ForegroundColor White
    $did = Invoke-FixUndo $undo
  } else {
    Write-Host ''
    Write-Host '아무것도 바꾸지 않았습니다.' -ForegroundColor DarkGray
    return
  }
  if ($did) { $script:Relaunched = [bool](Request-Recheck) }
  elseif ($script:FixUiMode -eq 'gui' -and $script:FixSummaryText) {
    try { [PcFixUi]::Info('PC 진단', $script:FixSummaryText) } catch { }
  }
}

# 테스트용: 함수만 불러오고 여기서 멈춥니다.
if ($env:PCDIAG_TESTMODE -eq '1') { return }

# ============================================================
# 실행
# ============================================================
$IsAdmin = Test-IsAdmin
if (-not $IsAdmin -and -not $NoElevate) {
  Write-Host ''
  Write-Host '더 많은 항목을 확인하려면 관리자 권한이 필요합니다.' -ForegroundColor Yellow
  Write-Host '잠시 후 뜨는 "사용자 계정 컨트롤" 창에서 [예]를 눌러 주세요.' -ForegroundColor Yellow
  Write-Host '([아니요]를 누르면 관리자 권한 없이 가능한 항목만 확인합니다. 점검만으로는 설정이 바뀌지 않습니다.)' -ForegroundColor DarkGray
  try {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-NoElevate')
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -ErrorAction Stop | Out-Null
    exit
  } catch {
    Write-Host '관리자 권한 없이 계속합니다.' -ForegroundColor Yellow
  }
}

try { $Host.UI.RawUI.WindowTitle = 'PC 진단' } catch { }
Write-Host ''
Write-Host '====================================================' -ForegroundColor White
Write-Host ("  PC 진단 v{0}" -f $ScriptVersion) -ForegroundColor White
Write-Host '  점검하는 동안에는 PC 설정을 바꾸지 않고 정보만 읽습니다.' -ForegroundColor White
Write-Host '  점검이 끝나면 고치기 창에서 직접 고른 항목만 바뀝니다.' -ForegroundColor White
Write-Host '====================================================' -ForegroundColor White
if (-not $IsAdmin) { Write-Host '  (일반 권한으로 실행 중: TPM, SSD 수명, 부팅 시간 등 일부 항목은 확인하지 못합니다.)' -ForegroundColor DarkGray }
Write-Host ''

try { $AllPnp = @(Get-PnpDevice -PresentOnly -ErrorAction Stop) } catch { Add-Raw 'Get-PnpDevice 오류' $_.Exception.Message }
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
  Write-Host ("[{0}/{1}] {2} 확인 중..." -f $i, $steps.Count, $s.Name) -ForegroundColor DarkGray
  try {
    & $s.Fn
  } catch {
    Add-Result $s.Name ($s.Name + ' 전체') $S_NA ('확인 중 오류가 났습니다: ' + $_.Exception.Message) ''
    Add-Raw ($s.Name + ' 오류') ($_ | Out-String)
  }
}

# 지난번 결과와 비교 (새 결과 파일을 쓰기 전에 읽어야 함)
Write-Host '지난번 결과와 비교하는 중...' -ForegroundColor DarkGray
try {
  $Baseline = Get-Baseline
  $Changes  = Compare-WithBaseline $Baseline
} catch {
  Add-Raw '비교 오류' $_.Exception.Message
}

Write-ConsoleReport

$stamp  = Get-Date -Format 'yyyyMMdd_HHmm'
$rf = Get-ReportFolder $PSScriptRoot
$outDir = $rf.Dir
$htmlPath = Join-Path $outDir ("PC진단_보고서_{0}.html" -f $stamp)
$txtPath  = Join-Path $outDir ("PC진단_결과_{0}.txt" -f $stamp)
$enc = New-Object System.Text.UTF8Encoding($true)
$htmlText = Build-Html
$txtText  = Build-Txt
$saved = $false
foreach ($tryDir in @($outDir, [Environment]::GetFolderPath('Desktop'))) {
  if ($saved -or -not $tryDir) { continue }
  try {
    $htmlPath = Join-Path $tryDir ("PC진단_보고서_{0}.html" -f $stamp)
    $txtPath  = Join-Path $tryDir ("PC진단_결과_{0}.txt" -f $stamp)
    [System.IO.File]::WriteAllText($htmlPath, $htmlText, $enc)
    [System.IO.File]::WriteAllText($txtPath, $txtText, $enc)
    $saved = $true
  } catch { }
}
if (-not $saved) {
  $outDir   = $env:TEMP
  $htmlPath = Join-Path $outDir ("PC진단_보고서_{0}.html" -f $stamp)
  $txtPath  = Join-Path $outDir ("PC진단_결과_{0}.txt" -f $stamp)
  [System.IO.File]::WriteAllText($htmlPath, $htmlText, $enc)
  [System.IO.File]::WriteAllText($txtPath, $txtText, $enc)
}
Save-History

Write-Host ''
Write-Host '보고서를 저장했습니다.' -ForegroundColor White
Write-Host ("  보고서(HTML): {0}" -f $htmlPath)
Write-Host ("  결과(TXT)   : {0}" -f $txtPath)
if ($rf.InTemp) {
  Write-Host '  (압축을 풀지 않고 실행한 것 같아, 찾기 쉽도록 결과를 바탕화면에 저장했습니다. 다음에는 압축을 먼저 풀고 실행하세요.)' -ForegroundColor Yellow
}
Write-Host ''
Write-Host 'AI(Claude, ChatGPT 등)나 커뮤니티에 물어볼 때는 TXT 파일을 메모장으로 열어 전부 복사(Ctrl+A, Ctrl+C)한 뒤 붙여넣으세요.' -ForegroundColor Yellow
Write-Host '(TXT·HTML에는 와이파이 이름, 시리얼 번호, 사용자 이름, 컴퓨터 이름을 넣지 않았습니다.)' -ForegroundColor DarkGray
try { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $htmlPath) } catch { }

# ---------------- 고치기 ----------------
if ($env:PCDIAG_NOFIX -ne '1') {
  Write-Host ''
  if ($FixItems.Count -gt 0) {
    Write-Host ("고칠 수 있는 항목 {0}개 (자동 최적화 대상 {1}개)" -f $FixItems.Count, @($FixItems | Where-Object { $_.Safe }).Count) -ForegroundColor Yellow
  }
  Write-Host '잠시 후 고치기 창이 열립니다. 아무것도 바꾸지 않으려면 창에서 [닫기]를 누르세요.' -ForegroundColor White
  Start-Sleep -Seconds 2
  try { Invoke-FixMode } catch { Write-Host ('고치기 중 오류가 났습니다: ' + $_.Exception.Message) -ForegroundColor Red }
}
if ($Relaunched) {
  Write-Host ''
  Write-Host '새 창에서 다시 점검합니다. 이 창은 곧 닫힙니다.' -ForegroundColor White
  Start-Sleep -Seconds 2
  exit
}
Write-Host ''
Read-Host '엔터를 누르면 이 창이 닫힙니다' | Out-Null
