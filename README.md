# DateCalendar

[GNU GPL 3.0 전용 (GPL-3.0-only)](LICENSE)

macOS 26 이상에서 메뉴 막대 시계로 알림 센터를 열면 한국어 월간 달력이 맨 위에 나타납니다. 시스템 알림 센터 창을 312pt 아래로 이동해 첫 알림과 달력이 겹치지 않게 합니다. 알림 텍스트나 캘린더 일정을 읽지 않습니다.

## Homebrew로 설치

macOS 26 이상에서 Apple Silicon과 Intel Mac을 모두 지원합니다. 개발용 앱을 사용 중이라면 먼저 종료하세요.

```sh
brew tap aodjo/tap
brew trust --cask aodjo/tap/datecalendar
brew install --cask aodjo/tap/datecalendar
open /Applications/DateCalendar.app
```

직접 설치하려면 [최신 릴리스](https://github.com/aodjo/dateCalendar/releases/latest)에서 `DateCalendar-macOS.zip`을 내려받아 압축을 풀고 앱을 응용 프로그램 폴더로 옮기세요.

## 업데이트

앱을 실행할 때와 실행 중 12시간마다 GitHub에서 최신 정식 릴리스를 확인합니다. 설치된 버전보다 새 버전이 있고 macOS용 ZIP이 올라오면 변경 내용을 팝업으로 보여줍니다. 같은 버전은 24시간 동안 자동으로 다시 알리지 않습니다. 설정에서 **업데이트 확인**을 누르면 언제든 다시 확인할 수 있습니다.

업데이트는 직접 설치합니다. Homebrew를 사용한다면 DateCalendar를 종료하고 다음 명령을 실행하세요.

```sh
brew upgrade --cask aodjo/tap/datecalendar
open /Applications/DateCalendar.app
```

직접 설치했다면 팝업에서 **GitHub 릴리스 열기**를 누르고 새 ZIP을 받아 앱을 교체하세요.

## 소스에서 빌드

```sh
swift test
./build.sh "$HOME/Applications/DateCalendar.app"
open "$HOME/Applications/DateCalendar.app"
```

## 첫 실행과 권한 설정

1. DateCalendar에서 **설정하기**를 누르세요. macOS 27.0~27.2에서는 ‘기기 제어 및 데이터 접근’, macOS 26에서는 ‘손쉬운 사용’이 열립니다.
2. 목록에 DateCalendar가 없으면 설정 창 아래 안내 바의 달력 아이콘을 위 목록으로 드래그하세요.
3. 목록에서 DateCalendar 스위치를 켜세요. 앱을 추가하는 것만으로 권한이 부여되지는 않습니다.

설정 페이지를 벗어나거나 다른 앱으로 이동하면 안내가 종료됩니다. 다시 표시하려면 DateCalendar에서 **설정하기**를 누르세요. 창 제목을 확인할 수 없으면 안내가 최대 30초 후 닫힙니다. 임시 서명 버전에서 업데이트한 경우 기존 항목의 스위치가 켜져 있어도 권한이 적용되지 않을 수 있습니다. 기존 DateCalendar 항목만 선택해 − 버튼으로 제거하고 현재 앱을 다시 추가한 뒤 스위치를 켜세요. 앱 설정의 ‘접근 허용됨’으로 확인합니다.

## 빌드 서명

첫 빌드에서는 키체인의 첫 번째 유효한 Apple Development 인증서를 선택합니다. 다른 인증서를 쓰려면 `CODE_SIGN_IDENTITY`에 인증서의 SHA-1 지문을 지정하세요. 빌드가 성공하면 선택한 지문을 `~/Library/Application Support/DateCalendar/signing-identity`에 저장해 다음 빌드에도 사용합니다. 인증서를 찾지 못하면 임시 서명으로 바꾸지 않고 빌드를 중단합니다.

## 사용법

- 달력의 화살표로 월을 이동하고 ‘오늘’로 돌아옵니다.
- 오른쪽 위 ∧ 버튼을 누르면 이번에 연 달력만 접히고 알림 센터가 원위치로 돌아옵니다. 시스템 창의 높이가 고정되어 하단 위젯이 화면을 벗어날 때도 이 버튼을 사용하세요.
- 톱니바퀴 또는 실행 중인 앱을 다시 열어 로그인 시 자동 실행을 설정하거나 앱을 종료합니다.

macOS 27.2.1에서 확인했습니다. macOS가 알림 센터 창의 종류나 위치 변경 지원을 바꾸면 동작하지 않을 수 있습니다. 앱은 위치 이동이 확인된 뒤에만 달력을 표시합니다.

## 라이선스

Copyright © 2026 aodjo

DateCalendar는 [GNU General Public License 버전 3](LICENSE)으로 배포합니다. 이 라이선스는 버전 3에 한정됩니다(`SPDX-License-Identifier: GPL-3.0-only`). 라이선스 조건에 따라 프로그램을 수정하고 재배포할 수 있습니다. 관련 법률이 허용하는 범위에서 어떠한 보증도 제공하지 않습니다.

앱 설정에서 라이선스 전문과 소스 코드를 열 수 있습니다. [GitHub 릴리스](https://github.com/aodjo/dateCalendar/releases)에서 설치한 버전을 선택하고 **Source code (zip)**을 내려받으면 해당 버전의 소스와 빌드 스크립트를 받을 수 있습니다.

## GitHub Actions 배포

[`DateCalendar` 워크플로](.github/workflows/release.yml)는 `develop` 푸시와 PR에서 테스트 및 Apple Silicon·Intel 유니버설 빌드만 수행합니다. PR 병합을 포함해 `main`에 새 커밋이 올라오면 GitHub 호스팅 macOS 러너가 배포합니다. 개발용 Mac은 꺼져 있어도 됩니다.

### 최초 설정

저장소 Settings → Environments → [production](https://github.com/aodjo/dateCalendar/settings/environments/31522296483/edit)에서 허용된 배포 브랜치가 `main` 하나인지 확인하세요. 아래 값은 모두 이 환경의 **Environment secrets**에 등록합니다.

| 이름 | 등록할 값 |
| --- | --- |
| `DEVELOPER_ID_P12` | 키체인 접근에서 배포용 Developer ID Application 인증서와 개인 키를 암호로 보호해 내보낸 .p12 파일의 Base64 값 |
| `P12_PASSWORD` | .p12 내보내기에 사용한 암호 |
| `APPLE_ID` | 해당 개발자 팀에서 공증에 사용할 Apple 계정 이메일 |
| `APPLE_APP_PASSWORD` | 이 배포를 위해 별도로 발급한 [Apple 앱 암호](https://support.apple.com/ko-kr/102654) |
| `HOMEBREW_TAP_DEPLOY_KEY` | `aodjo/homebrew-tap`에만 쓰기 권한을 부여한 전용 SSH 배포 키의 개인 키 |

GitHub CLI를 사용하면 값을 대화창이나 셸 명령 기록에 남기지 않고 등록할 수 있습니다. 아래 예시는 .p12 파일을 저장소 밖에 보관한 경우입니다. 세 가지 계정 및 암호 값은 명령의 입력 프롬프트에 입력하세요.

```sh
base64 -i "$HOME/DeveloperID.p12" | gh secret set DEVELOPER_ID_P12 -R aodjo/dateCalendar --env production
gh secret set P12_PASSWORD -R aodjo/dateCalendar --env production
gh secret set APPLE_ID -R aodjo/dateCalendar --env production
gh secret set APPLE_APP_PASSWORD -R aodjo/dateCalendar --env production
gh secret set HOMEBREW_TAP_DEPLOY_KEY -R aodjo/dateCalendar --env production < "$HOME/datecalendar-tap-key"
```

탭의 [Deploy keys](https://github.com/aodjo/homebrew-tap/settings/keys)에 같은 키 쌍의 공개 키가 쓰기 가능으로 등록되어 있어야 합니다. 배포 키를 교체할 때는 새 키로 푸시 권한을 확인한 뒤 이전 키를 삭제하세요. [GitHub 배포 키 안내](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/managing-deploy-keys)

Base64는 인코딩일 뿐입니다. 파일과 인코딩한 값은 모두 개인 키로 취급하세요. Apple 계정 로그인 암호를 입력하지 마세요. 서명 러너는 빌드와 분리되며 임시 키체인을 삭제합니다. 배포 워크플로 자체는 시크릿을 사용할 수 있으므로 병합 전 변경 사항을 검토하세요. [GitHub Actions 보안 지침](https://docs.github.com/en/actions/reference/security/secure-use)

### 버전과 재시도

- [버전 계산 스크립트](Tools/release-version.sh)가 현재 이력의 가장 높은 정식 태그에서 패치 번호를 하나 올립니다. 예를 들어 `v1.0.0` 다음은 `v1.0.1`입니다. 앱의 빌드 번호는 커밋 수입니다.
- Developer ID 서명, Apple 공증, 공증 티켓 첨부와 Gatekeeper 확인을 통과한 뒤 해당 커밋에 GitHub 릴리스와 `DateCalendar-macOS.zip`을 게시합니다. 직전 태그 이후의 커밋 제목이 앱의 업데이트 안내에 표시됩니다.
- GitHub가 기록한 ZIP의 SHA-256을 확인한 뒤 `aodjo/homebrew-tap`의 `Casks/datecalendar.rb`에서 버전과 체크섬을 갱신합니다.
- 배포가 실패하면 [Actions](https://github.com/aodjo/dateCalendar/actions)에서 원인을 해결한 뒤 최신 `main` 실행을 다시 실행하세요. 이미 같은 커밋의 릴리스가 게시됐다면 기존 파일을 유지한 채 탭 갱신을 재시도합니다. 오래된 커밋으로 되돌리거나 같은 버전의 체크섬을 덮어쓰지 않습니다.
