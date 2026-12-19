<p align="center"><img src="../assets/hero.jpg" alt="codex-handoff" width="100%"></p>

<h3 align="center">Claude가 맡기고, Codex가 만들고, Claude가 확인합니다.</h3>

<p align="center"><a href="../README.md">English</a> · 한국어 · <a href="README.ru.md">Русский</a></p>

codex-handoff는 Claude와 OpenAI의 코딩 AI인 Codex가 한 팀으로 일하게 해 주는 Claude Code 스킬(Claude에 추가하는 기능)입니다. 사용자는 Claude와만 대화하면 됩니다. Claude가 큰 작업을 Codex에 맡기고, 결과물을 직접 테스트하고, 되돌리기 어려운 결정을 내리기 전에는 Codex의 의견도 들어 봅니다.

## 설치

컴퓨터용 Claude 앱에서 **Code** 탭을 열고 **Local**을 선택한 다음, 아래 문장을 그대로 붙여 넣으세요. 일반 채팅이나 휴대폰 앱에서는 설치되지 않습니다. 필요한 것을 Claude가 모두 준비해 주고, 무언가를 설치하기 전에는 먼저 물어봅니다.

```
https://raw.githubusercontent.com/fshadrin/skills/main/plugins/codex-handoff/SETUP.md 를 읽고 codex-handoff를 설치해 줘. 설명은 한국어로 쉽게 해 줘.
```

유료 Claude 요금제와 ChatGPT Plus 이상의 요금제가 필요합니다. 변경할 때마다 Windows, Mac, Linux에서 설치 과정과 스크립트를 [자동으로 테스트합니다](https://github.com/fshadrin/skills/actions/workflows/test.yml).

<details>
<summary><b>터미널을 사용하시나요?</b></summary>

Git과 [Codex CLI](https://learn.chatgpt.com/docs/codex/cli)가 이미 설치되어 있고 Codex에 ChatGPT 계정으로 로그인했다면, 터미널에서 실행한 Claude Code에 아래 명령어를 한 줄씩 입력하세요. Claude 플러그인 스토어가 아니라 이 GitHub 저장소에서 바로 설치됩니다.

```
/plugin marketplace add fshadrin/skills
/plugin install codex-handoff@fshadrin-skills
```

</details>

## 왜 AI 모델을 두 개 쓰나요?

AI도 자기가 한 일을 스스로 검사하면 실수를 놓치기 쉽습니다. 이 프로젝트가 바로 그런 예입니다. Claude가 공개 준비를 마쳤고 테스트 22개도 모두 통과했습니다. 그런데 Codex는 내용을 읽어 보고 **STOP**(중단) 판정을 내렸습니다. 공개 전에 꼭 고쳐야 할 문제가 여섯 개 있었고, 그중 세 개는 다음과 같습니다.

| Claude가 만든 버전 | Codex가 찾은 문제 |
|---|---|
| Git이 있으면 "준비 완료"로 표시 | 새 Mac에서는 Git이 있어도 작동하지 않을 수 있음 |
| Codex에 로그인되어 있으면 "준비 완료"로 표시 | API 키(개발자용 인증 키)로 로그인한 경우 사용한 만큼 요금이 따로 청구됨 |
| 폴더 이름의 대문자와 소문자를 구분하지 않음 | 시스템에 따라 대소문자만 달라도 서로 다른 폴더로 취급됨 |

## 작동 방식

<p align="center"><img src="../assets/relay-ko.jpg" alt="Claude가 요청을 정리하고, Codex가 만들고, Claude가 확인하고, 새 Codex가 검토한 뒤 Claude가 결과를 전달합니다" width="100%"></p>

1. **요청 정리.** Claude가 목표와 제한 사항, 완료 여부를 확인할 기준을 적습니다.
2. **제작.** Codex가 별도의 작업 공간(Git worktree)에서 작업하므로 원래 파일은 그대로 유지됩니다.
3. **확인.** Claude가 변경 내용을 읽고, 테스트를 돌리고, 결과물을 직접 사용해 봅니다.
4. **검토.** 대부분의 모드(아래 '사용 방법' 참고)에서는 제작에 참여하지 않은 AI가 새 대화에서 한 번 더 검토합니다.
5. **수정.** 문제가 있으면 만든 쪽이 고치고, 고친 부분을 다시 확인합니다.

마지막에는 결과와 함께 Codex의 답변 전문을 볼 수 있습니다. 작고 안전한 수정은 이 과정을 거치지 않고 Claude가 바로 처리합니다.

큰 결정을 할 때는 두 모델이 서로의 의견을 보지 않고 각자 제안을 먼저 씁니다. 두 모델의 의견이 일치하거나 사용자가 결정을 내려야 제작을 시작합니다. 창작 작업의 방향을 정할 때는 두 모델이 각자 시안을 만들고, 누가 만들었는지 모르는 상태로 평가합니다.

## 사용 방법

작업이 충분히 크면 어떤 프로젝트에서든 Claude가 알아서 이 스킬을 사용합니다. 이때 Codex가 그 프로젝트의 파일을 읽으며, 읽은 내용은 OpenAI로 전송됩니다. 확실하게 쓰고 싶다면 이름을 넣어 말하세요.

```
codex-handoff를 사용해서 보고서 페이지에 CSV 내보내기 기능을 추가해 줘.
```
```
codex-handoff를 사용해서 사용자 데이터를 어떻게 저장할지 Codex와 함께 결정해 줘.
```
```
codex-handoff를 사용해서 홈페이지 디자인 시안을 세 가지 만들어 줘.
```
```
Codex에게 이 계획을 반박해 보라고 해 줘. 가장 먼저 문제가 될 부분이 어디야?
```

### 구독 플랜 알려 주기

처음 사용할 때 Claude가 어떤 Claude 플랜과 ChatGPT 플랜을 쓰는지, 둘 중 어느 쪽 사용량이 먼저 바닥나는지 묻습니다. 그런 다음 맞는 모드를 추천하고 선택을 저장합니다. 나중에 `이제 Codex가 먼저 바닥나`처럼 말하면 바꿀 수 있습니다.

- ChatGPT가 먼저 바닥나면 Codex가 계획하고 검토하며, Claude가 만들고 테스트합니다.
- Claude가 먼저 바닥나면 Codex가 만들고 Claude가 확인합니다.
- 사용 중인 Claude 모델에도 맞춥니다. 작은 모델을 쓰고 있으면 계획과 검토는 Codex와, 검토용으로 정한 Claude 모델(따로 정하지 않으면 가장 강한 모델)이 맡습니다.
- Codex 사용량도 살핍니다. 한 주 한도보다 빨리 쓰고 있고 아껴야 할 플랜이 Codex 쪽이라면, 일반 작업을 만드는 일은 Claude로 옮기고 Codex는 검토에 쓰다가, 더 빨라지면 큰 결정과 사용자가 Max quality로 지정한 작업에만 씁니다. 아껴야 할 플랜이 Claude 쪽이라면 먼저 사용자에게 묻습니다. 한도에 도달하면 멈추고, 작업을 저장한 뒤 사용자에게 묻습니다. 기다리고 싶지 않다면 `Codex가 바닥나면 Claude로 계속해`라고 말하세요. 그러면 일반 작업은 Claude 혼자 계속하고 Codex가 검토하지 않았다고 표시하며, 크거나 위험하거나 창작적인 작업, 그리고 사용자가 Max quality로 지정한 작업은 여전히 사용자를 기다립니다.

### 사용량 조절하기

| 이렇게 말하세요 | 달라지는 점 |
|---|---|
| `Codex-first로 해 줘` | Codex가 계획하고 만듭니다. Claude 사용량을 가장 아낄 수 있습니다 |
| `Claude-first로 해 줘` | Claude가 계획하고 만듭니다. ChatGPT 사용량을 아낄 수 있습니다 |
| `best value로 해 줘` | 사용량을 줄입니다. 수정은 한 번만 하고, Claude가 Opus 이상으로 실행 중이면 일반 작업에는 추가 검토가 없습니다 |
| `max quality로 해 줘` | 가장 깊이 생각하고, 두 모델이 모두 검토합니다 |

크거나 위험한 작업과 창작 작업에는 항상 max quality가 적용됩니다. 원하지 않으면 그 작업에서만 꺼 달라고 말하면 됩니다.

### 누가 이끌지 정하기

| 이렇게 말하세요 | 달라지는 점 |
|---|---|
| `planner mode로 해 줘` | 방법이 분명하지 않은 일은 Codex가 계획하고 검토합니다. Claude가 만들고 테스트합니다 |
| `supervisor mode로 해 줘` | Claude가 계획하고 만듭니다. Codex는 검토하고, 문제가 있으면 진행을 막을 수 있습니다 |
| `lead mode로 해 줘` | Codex가 긴 프로젝트를 계획하고 여러 단계로 나누어 만듭니다. Claude가 단계마다 확인합니다 |

### 명령어와 정지 보호

Claude Code에서는 플러그인이 명령어 네 개를 추가합니다. `/codex-handoff:limits`는 Codex 사용량과 정지 여부를 보여 주고, `/codex-handoff:plans`는 저장된 플랜을 보여 주거나 바꾸며, `/codex-handoff:mode`는 모드를 보여 주거나 바꿉니다. `/codex-handoff:restart-check`는 컴퓨터나 Claude를 다시 시작하면 중단될 Codex 실행이 지금 진행 중인지, 그리고 다시 시작한 뒤 어떤 작업을 이어서 해야 하는지 알려 줍니다. 이 확인은 Codex 실행만 봅니다. Claude 세션이 지금 하고 있는 일은 볼 수 없습니다.

Codex가 한도에 도달해 정지된 동안에는, 사용자가 다시 실행해도 된다고 말할 때까지 Claude의 셸에서 실행하는 일반 `codex` 명령이 거부됩니다. 이것은 정지 사실을 잊은 세션을 위한 알림이지 잠금장치가 아닙니다. 전체 경로로 호출하면 지나갈 수 있으며, 스크립트 자체의 정지 확인은 그대로 적용됩니다. 또 알릴 내용이 있으면 세션을 시작할 때 한 줄로 알려 줍니다. Codex가 정지 상태라는 것, 또는 마지막으로 기록된 실행 뒤에 한도를 얼마나 썼는지입니다. 이 기능들은 플러그인이 있어야 합니다. 스킬 폴더만 복사한 경우에는 명령어도 알림도 없습니다.

## 사용자가 직접 결정하는 것

- 프로젝트에 필요한 것을 구매하거나, 결과물을 배포(실제로 공개)하거나, 무언가를 삭제하거나, 목표를 바꿀 때는 항상 먼저 사용자의 허락을 받습니다.
- 커밋(Git에 저장)하지 않은 `.env` 파일은 Codex에 전달되지 않습니다. 커밋된 파일 중에 흔히 쓰이는 키 파일 이름이 발견되면 작업을 멈춥니다. 파일 안의 내용까지 검사하지는 않습니다.
- Codex는 ChatGPT 로그인으로만 실행됩니다. 사용한 만큼 요금이 청구되는 API 키는 거부합니다. ChatGPT에서 추가 크레딧을 구매했거나 자동 충전을 켜 두었다면, 요금제 한도를 다 쓴 뒤에는 따로 묻지 않고 크레딧이 사용되거나 자동으로 구매될 수 있습니다.

작업할 때마다 Claude와 ChatGPT 두 요금제의 사용 한도에서 차감됩니다. 요청 내용, 답변, 작업 공간은 홈 폴더(내 사용자 이름으로 된 폴더) 안의 `codex-handoff` 폴더에 저장됩니다. 실행 기록, 검토마다 찾아낸 내용, 프로젝트별 짧은 교훈 목록도 같은 폴더에 저장됩니다. 교훈 목록은 다음 요청에 함께 들어가 같은 실수를 반복하지 않게 합니다. 다른 곳에 두려면 환경 변수 `CODEX_HANDOFF_HOME`에 전체 경로를 지정하세요. 작업 공간만 따로 두려면 `CODEX_HANDOFF_WORKTREES`도 지정하면 됩니다.

## 업데이트

데스크톱 앱에서 설치했다면 설치할 때 쓴 문장을 다시 붙여 넣으세요. 터미널에서 설치했다면 Claude Code에 아래 명령어를 입력하세요.

```
/plugin marketplace update fshadrin-skills
```

<sub>[MIT](../../../LICENSE) 라이선스 · [변경 내역](../CHANGELOG.md)(영어). 개인 프로젝트이며 Anthropic이나 OpenAI가 만들거나 보증하지 않습니다.</sub>
