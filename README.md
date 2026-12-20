# DateCalendar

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
