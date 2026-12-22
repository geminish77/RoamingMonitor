# Wi-Fi Roaming Monitor

[한국어](#한국어) · [English](#english) · [PKG](https://github.com/geminish77/RoamingMonitor/raw/refs/heads/main/dist/RoamingMonitor-1.2.1-universal.pkg) · [Demo](DEMO-045F60C0)

## 한국어

MacBook을 들고 사무실을 걸을 때 **어느 지점에서 Wi-Fi 연결 대상이 바뀌었고, 그때 통신이 얼마나 끊겼을까요?** Wi-Fi Roaming Monitor는 Mac에서 관측한 BSSID 전환과 신호 세기, 지연 시간, 패킷 손실을 같은 시간축에서 비교하는 macOS용 무선랜 진단 도구입니다.

기업용 WLAN 현장 테스트나 구축 전후 품질 비교에 사용할 수 있습니다. Mac에 연결된 Wi-Fi를 측정하므로 특정 AP 제조사의 컨트롤러가 필요하지 않습니다.

![모의 로밍 전후 화면. 같은 SSID에서 BSSID가 바뀌고 RSSI가 −70에서 −58 dBm으로 개선된 예](docs/roaming-demo.png)

**데모 예시** · 위쪽은 전환 전, 아래쪽은 전환 직후입니다. 신호는 12 dB 강해졌지만 [예시 세션](DEMO-045F60C0/summary.json)에서 UDP 응답이 복구되기까지 205 ms가 걸렸습니다. 신호 세기와 서비스 중단 시간을 함께 확인하는 이유입니다.

| 확인하려는 항목 | 앱에서 보는 위치 |
|---|---|
| 동일 SSID에서의 BSSID 전환, 재연결, 핑퐁 | 상단 배너와 Event log |
| RSSI, SNR, 잡음, 채널, 주파수 대역 | 그래프와 현재 연결 |
| 게이트웨이 및 외부망의 ICMP 응답 지연과 손실 | Ping Test |
| 로밍 전후 UDP 지연, 손실률, 중단 시간 | Roam summary와 Session details |

[설치](#클릭해서-설치하기) · [첫 실행](#첫-실행) · [실측](#실측) · [측정값 해석](#kpi와-파일)

**1.2.1 · macOS 14 이상 · Apple Silicon 및 Intel**

## 클릭해서 설치하기

[**Roaming Monitor 1.2.1 설치 패키지 다운로드 (.pkg)**](https://github.com/geminish77/RoamingMonitor/raw/refs/heads/main/dist/RoamingMonitor-1.2.1-universal.pkg) · [SHA-256](dist/RoamingMonitor-1.2.1-universal.pkg.sha256)

1. 실행 중인 앱에서 측정을 저장하고 ⌘Q로 종료하세요.
2. 다운로드한 PKG를 더블클릭하고 **계속 → 설치 → 관리자 인증 → 닫기** 순서로 진행하세요.
3. 응용 프로그램 폴더에서 **Roaming Monitor**를 실행하세요. 개발 도구는 필요하지 않습니다.

**보안 안내**  PKG는 미서명이고 앱은 로컬 서명 상태입니다. Apple 공증을 받지 않아 개인용 Mac에서도 설치 또는 실행이 차단될 수 있습니다. 이 경우 아래의 로컬 빌드 방법을 참고하세요. 두 가지 방법 중 하나만 선택하면 됩니다. 이미 Roaming Monitor Local이 작동한다면 PKG를 추가 설치할 필요가 없습니다.

## 터미널 한 줄로 설치하기 (권장)

macOS 14 이상 · Apple Silicon 또는 Intel · 인터넷 연결 필요

1. 실행 중인 Roaming Monitor가 있으면 측정을 저장하고 ⌘Q로 종료합니다. 별도의 설치 파일은 필요하지 않습니다.
2. ⌘ + 스페이스를 누르고 ‘터미널’을 검색해 엽니다. [설치 스크립트](https://github.com/geminish77/RoamingMonitor/blob/6a8e007d02651e2279b3120081010f54008bbf49/install-local.sh)를 확인하고 신뢰하는 경우에만 아래 한 줄을 복사해 터미널에 붙여넣고 Return을 누르세요. sudo는 사용하지 마세요.

```bash
f=$(mktemp) && curl -fsSL https://raw.githubusercontent.com/geminish77/RoamingMonitor/6a8e007d02651e2279b3120081010f54008bbf49/install-local.sh -o "$f" && /bin/bash "$f"
```

3. 설치가 끝날 때까지 터미널을 열어 두세요. Apple 개발 도구 설치 창이 뜨면 **설치**를 선택합니다. 설치 후 자동으로 이어집니다. 30분이 지나면 도구 설치를 마친 후 같은 명령을 다시 실행하세요.
4. 설치가 끝나면 `~/Applications/Roaming Monitor Local.app`이 열립니다. Finder에서 ⇧⌘G로 `~/Applications`를 입력하면 찾을 수 있습니다. 처음 실행할 때 SSID와 BSSID 확인용 위치 권한을 허용하세요.

이 명령은 [1.2.1 소스](https://github.com/geminish77/RoamingMonitor/tree/ec3e196f299d566b8c97406c1a0cffc4515c0216)를 고정된 커밋으로 받아 해당 Mac의 CPU용 앱을 빌드하고 로컬 서명을 검증합니다. 무료 Command Line Tools 또는 Xcode와 macOS 14 이상 SDK가 필요합니다. 유료 개발자 계정이나 GitHub 로그인은 필요하지 않습니다. macOS 보안 설정을 변경하지 않으며 회사 정책에 따라 설치가 제한될 수 있습니다.

- 이전 Local 앱은 `~/Library/Application Support/RoamingMonitor/Backups`에 백업합니다. 다른 설치본과 측정 데이터는 삭제하지 않습니다.
- 저장소를 이미 내려받았다면 폴더에서 `bash install-local.sh`를 실행해도 됩니다. 이 경우에도 고정 버전의 소스를 GitHub에서 다시 받습니다.
- 실행 없이 설치하려면 `bash install-local.sh --no-launch`, 임시 폴더에서 검증하려면 `bash install-local.sh --test-install`을 사용합니다.
- 이 명령은 1.2.1 전용입니다. 새 버전은 해당 버전의 README 명령을 사용하세요.

## 로밍 표시

상단에는 SSID, BSSID, RSSI, 로밍 횟수가 표시됩니다. 오른쪽 Ping Test를 선택하거나 그래프를 과거로 이동해도 실측 중에는 최신 연결 정보가 유지됩니다. 기록을 열면 마지막 샘플이 표시됩니다.

동일 SSID에서 단절 없이 BSSID가 바뀌면 상단과 그래프 테두리가 3.5초 동안 주황색으로 강조됩니다. 이전·새 BSSID, RSSI 변화와 주파수 대역을 확인하세요. 일시정지와 기록 불러오기에는 효과가 나오지 않습니다. macOS 동작 줄이기 설정을 켜면 색상이 즉시 전환됩니다. DEMO의 첫 전환은 약 9초 후에 나타납니다.

## 첫 실행

1. **Start → DEMO → Start DEMO**로 모의 측정을 시작합니다. 주황색 DEMO 배너를 확인하세요. 40초 주기의 고정된 합성 시나리오입니다. 약 9초에 −70 → −58 dBm 전환, 13초에 복귀, 19.5초에 단절, 26초에 전환이 나옵니다. DEMO는 500 ms RF, 100 ms 모의 probe, 500 ms timeout으로 고정됩니다.
2. 그래프 왼쪽에서 지표를 선택합니다. 30s, 60s, 5m, All로 범위를 바꾸고 아래 슬라이더로 이동하세요. 이벤트 선 근처에 마우스를 올리거나 하단 행을 클릭하세요. 긴 행은 가로 스크롤됩니다. Live는 최신 구간으로 돌아갑니다.
3. **Mark**로 현장 지점을 기록합니다. Pause는 수집과 송신을 멈춥니다. 경과 시간에는 일시정지가 포함되지만 재개 시 상태 및 outage 구간을 나눕니다. 시스템 sleep/wake도 별도 사건으로 처리합니다.
4. **Stop** 후 전체 로그를 다시 읽어 판정합니다. Roam summary의 오른쪽과 Session details를 확인합니다. **Open**에서 저장소에서 내려받은 [DEMO-045F60C0](DEMO-045F60C0)을 선택해도 됩니다. 재열기는 정적 탐색이며 실시간 재생은 DEMO를 사용합니다.
5. **Export**에서 폴더 또는 폴더와 ZIP을 선택합니다. 압축을 풀고 session.json과 raw.ndjson이 함께 있는 폴더를 열면 됩니다. 식별자 가리기는 SSID, BSSID, 호스트를 세션 내 가명으로 바꾸고 IP, AP 이름, 장비명, 메모 등을 제거합니다. 시각과 RF 정보는 남습니다. 공유 전 내용을 확인하세요. CSV를 스프레드시트에서 열 때 외부 SSID 등의 문자열은 수식이 실행되지 않도록 텍스트로 불러오세요.

## 실측

- 앱은 권한이 미결정일 때 각 사용자 계정에서 처음 활성화된 시점에 한 번 자동 요청합니다. 거부하면 자동으로 다시 묻지 않습니다. 직접 변경하려면 **위치 설정**을 누르거나 시스템 설정의 개인정보 보호 및 보안 → 위치 서비스에서 앱을 확인하세요. 앱은 좌표를 요청하거나 저장하지 않습니다. 재빌드하면 로컬 서명이 달라져 재승인이 필요할 수 있습니다.
- **Start**에서 DEMO를 끄고 테스트명, 장소, VLAN, 인증, 펌웨어, 이동 경로, 임계값을 입력합니다. UDP 대상을 비워 두면 RF만 측정합니다. 설정은 세션별입니다. 기본 프로파일은 Voice이며 Data의 loss도 편의상 1%로 시작합니다. 계약 기준에 맞추세요.
- 연결된 기본 Wi-Fi 인터페이스 하나를 자동 선택합니다. 위치 권한이 없으면 표시 가능한 RSSI 등은 오른쪽에 남고 식별자를 확인할 수 없는 구간은 그래프에 연결하지 않습니다. 전원 꺼짐, 인터페이스 상태와 채널 등으로 확인한 down, 식별 불가, 재조회 중 불일치를 구분합니다. 공개 API에서 누락된 전환은 복원할 수 없습니다.
- 선택적으로 Load AP JSON에서 [Tools/inventory.json](Tools/inventory.json)과 같은 배열을 읽습니다. band는 문자열 2.4, 5, 6을 사용합니다. EIRP는 BSSID와 band가 일치하고 source 및 UTC timestamp가 있는 최근 과거 레코드만 표시합니다. age는 초 단위이며 자동 만료가 없으므로 데이터의 유효기간은 직접 확인하세요. 한 장비의 여러 라디오는 같은 alias를 지정해 비교하세요. AP 물리적 동일성은 자동 판정하지 않습니다.
- Client Tx는 CoreWLAN의 mW 원값과 10 log10(mW)입니다. 이번 Mac이 반환한 1496 mW는 별도 교정되지 않은 드라이버 보고값입니다. AP EIRP가 아닙니다. Tx PHY는 처리량이 아니며 SNR은 동일 샘플의 RSSI와 noise 차입니다. Security는 SDK 열거형 숫자입니다. 단일 BSSID 관측만으로 FT, MLO 링크, k/v 사용 여부를 확인할 수 없습니다.

## UDP echo

권한이 있는 동일 VLAN의 유선 서버에서 [UDP 에코 서버](Tools/echo.py)를 Python 3으로 실행하세요. 첫 인수는 서버의 LAN IPv4, 두 번째는 허용할 Mac의 Wi-Fi IPv4입니다. 예시 주소를 현장 값으로 바꾸세요.

```sh
python3 Tools/echo.py 192.168.10.20 192.168.10.31 --port 7070
```

방화벽에서 해당 클라이언트만 허용하고 인터넷에 노출하지 마세요. 종료는 Ctrl+C입니다. 앱 Primary에 서버 IP, Port에 7070을 입력합니다. Secondary는 같은 포트의 별도 대상입니다. 로컬 네트워크 접근이 요청되면 현장 정책에 따라 허용하세요. 96바이트 UDP를 전송합니다. 먼저 정지 상태에서 5분 동안 응답을 확인하세요. 앱은 Wi-Fi 경로를 요구하므로 localhost는 실측 대상으로 적합하지 않습니다. Network 프레임워크에서 확인한 인터페이스 및 경로를 기록하지만 터널과 실제 패킷 경로를 완전히 증명하지 못합니다. 연결 자체가 실패하면 대상과 경로를 확인하고 세션을 다시 시작하세요.

## KPI와 파일

- 동일 SSID의 연속 유효 BSSID 변경을 Roam으로 셉니다. 재연결, SSID 전환, 불명확한 관측은 제외합니다. pingPercent는 복귀 전환 수 / Roam 수입니다. Sticky?는 약한 신호 지속 후보입니다. transition은 직전 샘플과의 간격이며 FT 지연이 아닙니다. downMS는 관측 경계 간격입니다.
- RTT는 단조 시계 왕복 ms입니다. p50, p95는 nearest rank를 사용합니다. variation은 연속 유효 RTT 차의 절댓값 평균입니다. 만료된 누락과 late는 손실이고 pending과 invalid는 분모에서 제외합니다. 만료 후 30초까지 늦은 응답을 구분합니다. raw.ndjson의 같은 id에 대한 후속 기록은 재열기 시 마지막 값을 사용합니다. outage는 첫 실패 예정 시각부터 복구 응답까지이며 goodGaps는 마지막 정상 응답부터 복구까지입니다. 미복구는 unresolved로 남습니다. 서버 문제도 손실을 일으킬 수 있습니다.
- 전환 전후 5초의 주 대상 통계를 summary.json의 reviews에 기록합니다. PASS/FAIL은 전환 후 첫 RF, 후속 손실 및 관측 outage를 예시 기준과 비교합니다. 표본 부족, 불안정한 기준선, 긴 송신 간격 등은 Insufficient, 지표 미제공은 N/A입니다. 전환이 없으면 판정이 없습니다. 통신사나 IEEE 인증 결과가 아닙니다.
- 원본은 ~/Library/Application Support/RoamingMonitor/세션UUID 아래에 저장합니다. 자동 삭제하지 않습니다. 실시간 화면은 최근 약 14,000~16,000행을 유지하며 종료 후에는 전체 세션을 메모리에 읽습니다. 매우 긴 세션은 재열기와 내보내기 시 메모리 사용량이 커질 수 있습니다. 앱 종료 전 Stop을 사용하세요.
- session.json에 설정과 기능, raw.ndjson에 원본, samples.csv, events.csv, probes.csv에 관측값, summary.json에 집계가 있습니다. t, sent, scheduled, reply, callback, transition, downMS의 단위는 ms입니다. observedAtUtc는 기록 시각입니다. CSV의 빈 값은 누락 또는 해당 없음이며 reason과 permission을 함께 확인하세요. 원본에는 네트워크 식별자가 포함됩니다.

## 빌드 및 검증

```sh
bash build.sh
bash test.sh
```

설치된 Command Line Tools와 macOS SDK로 Universal 2 앱을 만듭니다. 빌드 후 `bash package.sh`로 dist 폴더에 버전이 포함된 PKG와 SHA-256 체크섬을 생성합니다. Developer ID 인증서 보유 시 SIGN_IDENTITY는 앱 서명에, INSTALLER_IDENTITY는 패키지 서명에 사용합니다. 공증은 별도 절차입니다. Xcode에서는 RoamingMonitor.xcodeproj를 열고 My Mac에서 실행하세요. App Sandbox를 사용하지 않는 로컬 ad hoc 서명입니다. 배포용 공증이나 제한 entitlement가 없습니다. com.apple.wifi.events가 없으면 polling으로 동작합니다. 위치 권한 요청 여부는 UserDefaults에 기록하며 실제 허용 상태는 Core Location에서 읽습니다. 테스트는 임시 폴더를 사용합니다. Tests/Radio.swift는 Sources/Analysis.swift 및 Sources/Collectors.swift와 함께 별도 컴파일하는 실장비 확인용입니다.

### 이 Mac에서 확인한 범위

- arm64, Swift 6.4, macOS 26 계열에서 swiftc 빌드, codesign 검증, 앱 실행 및 프로세스 확인. Xcode 본체가 없어 프로젝트 파일은 plutil 문법 검사만 수행했습니다.
- CoreWLAN 실측 3회에서 6 GHz, RSSI −36~−37 dBm, noise −90 dBm. 권한 미결정으로 SSID/BSSID 미확인. 이벤트 권한 없이 polling 사용.
- 자동 시험 통과 항목은 연결과 전환, 중복, 재연결, 네트워크 전환, 권한 공백, 복귀, 시각 변경, UDP 응답 순서와 만료, 구간 분리, 저장 및 재열기, 식별자 제거와 ZIP입니다. 7,200 RF + 36,000 probe 행의 가속 저장 및 읽기를 확인했습니다. 샘플 폴더의 모의 결과는 전환 3회, 재연결 1회, 손실 0.5%, 최대 outage 205 ms입니다. Python 서버의 96바이트 루프백 응답도 확인했습니다.
- 실제 GUI 클릭 및 지표 전환, 권한 허용과 철회, 실 AP 왕복 및 UDP Wi-Fi 경로는 검증하지 않았습니다. 현장에서는 동일 SSID AP 2대 이상으로 10회 이상 왕복하고 컨트롤러 기록과 대조하세요. 60분 연속 CPU·메모리·간격 시험, Wi-Fi 전원, VPN, Ethernet, 실제 sleep/wake, 서버 장애, FT 조건별 비교와 hybrid 권한 빌드도 남아 있습니다. Intel 및 macOS 14 실기 검증은 하지 않았습니다.
- PDF, CSV 형식 AP 목록, 컨트롤러 직접 연동, 패킷 캡처는 제공하지 않습니다. DEMO는 녹화된 현장 데이터가 아닌 합성 fixture입니다.

## Ping Test

오른쪽 상단에서 **현재 연결 / Ping Test**를 전환합니다. 실측 전 또는 실측 중에 로컬 게이트웨이와 외부 168.126.63.1 스위치를 개별적으로 켤 수 있습니다. 둘 다 기본은 꺼짐입니다. Start로 세션을 시작하면 선택한 대상에 ICMP Echo를 전송합니다. UDP 서버 입력은 필요 없습니다. 현재 연결 화면으로 돌아가도 선택한 측정은 계속됩니다. 끄거나 Pause 또는 Stop을 누르면 추가 전송을 중지합니다. 종료 후에는 기록을 보여주며 다음 세션 대상은 초기화됩니다.

- Wi-Fi 인터페이스의 IPv4 라우터를 매번 확인하고 해당 인터페이스에 소켓을 바인딩합니다. 외부 대상은 IPv4 주소로 직접 Ping하므로 DNS 조회 성능은 측정하지 않습니다.
- 대상마다 1초 간격, 응답 제한 900 ms입니다. 활성 구간과 주소가 같은 최근 최대 60건의 RTT와 손실률을 표시합니다. 측정 불가 항목은 분모에서 제외합니다. 응답 제한을 넘기면 손실로 처리합니다. ICMP 차단 또는 응답 제한도 손실로 보일 수 있습니다.
- Stop 후 Export에서 pings.csv 및 summary.json의 pings 항목을 확인하세요. UDP 로밍 판정에는 합산하지 않습니다. DEMO 모드에서는 두 대상 모두 가상 데이터이며 패킷을 보내지 않습니다.
- Tests/PingSmoke.swift 는 Wi-Fi 게이트웨이 존재 여부와 로컬 루프백 ICMP 응답을 확인합니다. Sources/Analysis.swift, Storage.swift, Session.swift, Collectors.swift, Ping.swift와 함께 컴파일하세요.

---

## English

**Wi-Fi Roaming Monitor for macOS** helps network engineers run WLAN walk tests with a MacBook. Follow BSSID changes on a timeline, then check whether each transition coincided with packet loss, higher latency or a service interruption. The app uses Apple's CoreWLAN framework and works without an access point controller.

[Install](#installation) · [Try the demo](#try-the-demo) · [Field testing](#field-testing) · [Interpret results](#interpret-results) · [Build](#build-and-test) · [한국어](#한국어)

![Demo showing a BSSID transition from 5 to 6 GHz with a 12 dB increase in signal strength](docs/roaming-demo.png)

In the [synthetic example](DEMO-045F60C0/summary.json), the signal improves from −70 to −58 dBm. Yet the UDP probes show **205 ms of service interruption**. The signal chart shows where the Mac changed radios. The probe results show what happened to traffic.

### Installation

Version 1.2.1 supports macOS 14 or later on Apple Silicon and Intel. Save your session and quit any running copy with ⌘Q. Choose one installation method.

**Build locally with Terminal**

Review the [installer script](https://github.com/geminish77/RoamingMonitor/blob/6a8e007d02651e2279b3120081010f54008bbf49/install-local.sh). If you trust it, open Terminal with Spotlight and run the following command without `sudo`.

```bash
f=$(mktemp) && curl -fsSL https://raw.githubusercontent.com/geminish77/RoamingMonitor/6a8e007d02651e2279b3120081010f54008bbf49/install-local.sh -o "$f" && /bin/bash "$f"
```

Keep Terminal open. Approve the Apple Command Line Tools installation if prompted. If it takes longer than 30 minutes, finish installing the tools and run the command again. The script fetches the [pinned source revision](https://github.com/geminish77/RoamingMonitor/tree/ec3e196f299d566b8c97406c1a0cffc4515c0216), compiles for your Mac, checks the local signature and opens `~/Applications/Roaming Monitor Local.app`. Previous local builds are backed up under `~/Library/Application Support/RoamingMonitor/Backups`. No paid developer membership or GitHub account is required.

**Use the macOS installer**

[Download the Universal 2 package](https://github.com/geminish77/RoamingMonitor/raw/refs/heads/main/dist/RoamingMonitor-1.2.1-universal.pkg) · [Verify SHA-256](dist/RoamingMonitor-1.2.1-universal.pkg.sha256)

Double-click the PKG, choose **Continue → Install**, authenticate as an administrator, then open **Roaming Monitor** from Applications. The package is unsigned and the app has an ad hoc signature. Apple has not notarized this build. Gatekeeper may block installation or launch. Follow your organization's software policies.

### Try the demo

1. Select **Start → DEMO → Start DEMO**. The orange DEMO label identifies simulated data. The first transition occurs around 9 seconds, followed by a return at 13 seconds, a disconnect at 19.5 seconds and another transition at 26 seconds.
2. Switch between RSSI, SNR, noise and Tx PHY rate. Choose a time range, drag the slider or select an event to inspect it. **Live** returns to the latest samples. The connection banner stays current while you scroll. A roam highlights the banner and chart border for 3.5 seconds.
3. Press **Mark** to record a waypoint. **Pause** stops sampling and probe traffic. Resuming starts a new measurement segment, so the pause does not count as an outage.
4. Press **Stop** to calculate the final results. Look at **Roam summary** and **Session details**. To explore a saved session, download the [demo folder](DEMO-045F60C0) and select it with **Open**.

### Field testing

Allow Location Services when prompted so macOS can expose SSID and BSSID. The app does not collect geographic coordinates. If identifiers are missing, check **System Settings → Privacy & Security → Location Services**. The app leaves gaps where it cannot verify the association.

Turn DEMO off. Enter the test name, site, firmware, authentication method, VLAN and walking route. Choose thresholds appropriate for the site. The Voice and Data profiles are examples. Monitor a stationary baseline for five minutes, then walk the same route in both directions and mark the same landmarks.

| Measurement | How to use it |
|---|---|
| Wi-Fi signal and BSSID | Leave UDP targets blank and Ping Test off for passive monitoring of the Mac's current Wi-Fi interface. |
| ICMP ping | Open **Ping Test** and select the Wi-Fi IPv4 gateway, the external address `168.126.63.1`, or both. Each target receives one ping per second with a 900 ms timeout. The sidebar summarizes up to 60 recent observations. ICMP filtering can affect results. |
| UDP echo | Use an authorized wired server to measure round-trip time, packet loss and recovery during a roam. The default interval is 100 ms and the timeout is 500 ms. |
| AP inventory | Use **Load AP JSON** with the [sample format](Tools/inventory.json). AP EIRP requires an external value matching BSSID and band, with a source and timestamp. Check its age before use. |

#### Set up UDP echo

Run the [Python 3 responder](Tools/echo.py) on an authorized wired host on the same VLAN. Replace the first address with the server's LAN IPv4 address and the second with the Mac's Wi-Fi IPv4 address.

```sh
python3 Tools/echo.py 192.168.10.20 192.168.10.31 --port 7070
```

Restrict the firewall to the test Mac. Keep the responder off the public internet and stop it with Ctrl+C. Enter the server address in **Primary** and set **Port** to 7070. **Secondary** accepts another endpoint on the same port. The app sends 96-byte UDP payloads over a required Wi-Fi path. Check the server, routing and VPN state before attributing a timeout to roaming.

### Interpret results

- **Roam** counts an observed BSSID change on the same SSID with no observed disconnect or uncertain sample in between. Reconnects and SSID switches are counted separately. Ping-pong marks a return to a previous BSSID within the configured window.
- **Signal** uses RSSI and noise in dBm. SNR is their difference in dB. Tx PHY rate describes the link rate. Client Tx power is the Mac's driver-reported value. Neither metric measures AP EIRP.
- **Timing** uses the interval between observations. It cannot establish 802.11r handshake latency, use of 802.11k/v or individual Wi-Fi 7 MLO link changes. Compare with controller logs or an independent capture for protocol analysis.
- **Loss and recovery** count missing and late UDP replies as losses. Pending and invalid observations are excluded. Outage starts at the scheduled time of the first failed probe and ends at the first recovery reply. RTT variation is the mean absolute difference between consecutive valid round-trip times.
- **Roam reviews** use five seconds of primary-target data on either side of each transition. Insufficient samples or an unstable baseline can prevent a verdict. A session without transitions cannot establish a roaming pass.

### Save and share results

Sessions stay under `~/Library/Application Support/RoamingMonitor/`. Stop before quitting. **Export** writes a folder and optionally a ZIP. Reopen the folder containing `session.json` and `raw.ndjson`. Use `samples.csv`, `events.csv`, `probes.csv` and `pings.csv` for analysis and `summary.json` for aggregate metrics. Elapsed times and RTTs are in milliseconds.

Review exported files before sharing. Redacted exports replace identifiers and remove IP addresses, aliases and notes, but retain timestamps and RF data. Import external text fields as text when opening CSVs in a spreadsheet.

### Build and test

```sh
bash build.sh
bash test.sh
bash package.sh
```

The build creates a Universal 2 app. The packaging script produces a versioned PKG and checksum. You can also open [RoamingMonitor.xcodeproj](RoamingMonitor.xcodeproj) in Xcode. Without the Wi-Fi events entitlement, the app uses polling.

The local build and launch were checked on Apple Silicon. Tests cover transition classification, packet ordering and loss, session replay, redacted exports and a simulated workload of 7,200 Wi-Fi samples and 36,000 probes. Intel hardware, macOS 14 hardware, a full hour of continuous field operation and controlled multi-AP roaming still need independent validation.
