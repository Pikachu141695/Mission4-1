# Mission 4-1 · 아무나 내 문서를 삭제하지 못하게 하기

여럿이 함께 쓰는 리눅스 서버에서 남이 내 파일을 읽거나 지우지 못하게 하려고, 사용자와 그룹을 만들고 파일과 디렉토리의 권한을 바꿔 가며 서버가 누구에게 무엇을 허용하는지 확인한 기록입니다. 결론은 **파일을 지울 수 있는지는 파일의 권한이 아니라 그 파일이 들어 있는 디렉토리의 권한(쓰기 w와 들어가기 x, 그리고 sticky bit)이 정한다**는 것입니다.

## 한눈에 보기

| 항목 | 내용 |
| --- | --- |
| 만든 것 | 점검 체크리스트 1장, 거부 3종의 복구 기록, 계정별 접근 범위 표, 스크립트 2개 |
| 사용 기술 | Linux 계정과 그룹, 파일 권한(`chmod`, `chown`), `sudo`, Bash, Docker 컨테이너 |
| 확인한 환경 | Ubuntu 22.04.5 LTS 컨테이너, sudo를 쓸 수 있는 일반 계정 `labuser` |
| 필수 요구사항 | 달성표의 필수 31개 중 30개 충족, 1개 일부 충족(만든 컨테이너를 다음 미션에서 이어 쓰기) |
| 보너스 과제 | 1개 중 1개 완료 (계정별 접근 범위 표) |
| 자동 확인 | `scripts/check.sh`의 20개 항목이 새 컨테이너에서 모두 통과 |
| 결과 링크 | [체크리스트](docs/checklist.md), [거부와 복구](docs/failure-recovery.md), [접근 범위 표](docs/bonus.md) |

## 둘러보는 순서

위에서부터 차례로 보면 계정 만들기에서 삭제 실험, 공유 디렉토리, 거부 원인 찾기까지 이어집니다.

| # | 볼 것 | 핵심 |
| --- | --- | --- |
| 1 | [계정과 실행 주체](#목표-1-계정-전환과-실행-주체-확인) | `devuser`는 팀 그룹 안, `guestuser`는 밖입니다. 서버는 번호로 사람을 구분하므로 지금 누구인지부터 확인합니다. |
| 2 | [두 번의 삭제](#두-번의-삭제-결과가-달랐던-이유) | 같은 읽기 전용(444) 파일이 디렉토리에 쓰기 권한이 있으면 지워지고 없으면 남습니다. 파일을 지키려면 디렉토리를 봅니다. |
| 3 | [공유 디렉토리](#목표-3-공유-디렉토리와-권한-세-자리) | 권한 2770은 주인(`root`)과 `devteam`만 쓰게 합니다. 마지막 0 때문에 팀 밖의 `guestuser`는 아무것도 못 합니다. |
| 4 | [같은 문구, 다른 원인](#목표-4-같은-거부-문구와-서로-다른-원인) | 거부 문구가 같아도 원인은 파일일 수도, 위 디렉토리일 수도 있습니다. 확인 명령으로 갈라 필요한 권한만 고칩니다. |
| 5 | [프로세스와 sudo](#목표-5-프로세스-실행-계정과-sudo-범위) | 같은 `sleep`도 `sudo`로 띄우면 `root`의 것이라 일반 계정이 직접 보낸 `kill`은 거부됩니다. 실행 계정이 할 수 있는 일을 정합니다. |
| 6 | [계정별 접근 표](docs/bonus.md#접근-범위-표) | 세 계정이 두 디렉토리에서 목록 보기, 만들기, 들어가기를 어디까지 하는지 한 표로 비교합니다(보너스). |
| 7 | [777과 sticky bit](#777-권한이-위험한-이유) | 모두에게 연 디렉토리(777)에서는 남이 내 파일을 지웁니다. sticky bit(남의 파일을 지키는 표시)를 켜면 거부됩니다. |

### 짧은 시연

[다시 만드는 순서](#스크립트로-다시-만들기)대로 `setup.sh`까지 마친 컨테이너에서 `labuser`로 아래 6줄을 차례로 입력합니다. `sudo`가 암호를 물으면 `labuser`의 암호를 넣습니다.

```bash
cd /srv/practice && echo memo > report.txt && chmod 444 report.txt
sudo -u guestuser rm -f report.txt
chmod 555 /srv/practice; rm -f report.txt; chmod 755 /srv/practice
rm -f report.txt; ls report.txt
sudo -u devuser touch shared/demo.txt; sudo -u devuser ls -l shared
sudo -u guestuser ls shared
```

- 첫째 줄: 아무것도 나오지 않습니다. 444인 `report.txt`를 만듭니다.
- 둘째 줄: `rm: cannot remove 'report.txt': Permission denied`. `guestuser`는 이 디렉토리에 w가 없습니다.
- 셋째 줄: 같은 메시지입니다. 디렉토리의 w를 빼면 주인인 `labuser`도 지우지 못합니다.
- 넷째 줄: `ls: cannot access 'report.txt': No such file or directory`. 둘째 줄과 같은 `rm`을 디렉토리 주인인 `labuser`가 하니 지워집니다.
- 다섯째 줄: `-rw-rw-r-- 1 devuser devteam`. `devuser`가 만든 파일의 그룹이 `devteam`입니다.
- 여섯째 줄: `ls: cannot open directory 'shared': Permission denied`. 그룹 밖 계정은 거부됩니다.

2026-12-24(한국 시각)에 저장소를 새로 복제해 Ubuntu 22.04.5 LTS의 새 컨테이너(sudo 1.9.9, bash 5.1.16)에서 확인했습니다.

## 요구사항 달성표

과제에 적힌 요구사항을 순서대로 옮기고, 실제 출력과 확인할 곳을 붙였습니다. O는 충족, △는 일부 충족, X는 하지 않은 것입니다.

### 최종 결과물과 증거 자료

| 요구사항 | 달성 | 실제 결과 | 확인할 곳 |
| --- | --- | --- | --- |
| 산출물 1: 점검 체크리스트 1장 (항목, 확인 명령어, 결과 3열) | O | 21개 항목을 표 한 장으로 정리 | [체크리스트](docs/checklist.md#1-점검-체크리스트) |
| 산출물 2: 권한 실패 3종의 재현과 복구 기록 | O | 읽기, 실행, 진입 거부를 표로 요약 | [기록](docs/failure-recovery.md#한눈에-보기) |
| 사용자 2개와 그룹 1개 생성, 사용자별 그룹 소속 출력 | O | `groups=1002(devuser),1001(devteam)`, `groups=1003(guestuser)` | [기록](docs/checklist.md#2-계정과-그룹) |
| 파일과 디렉토리를 나눈 rwx 대응표와 설정한 숫자 표기 | O | `444 -r--r--r-- f.sh`, `555 dr-xr-xr-x d` | [대응표](docs/checklist.md#6-rwx-권한-대응표) |
| 읽기 전용 파일 두 번 삭제 결과와 달랐던 이유(디렉토리 권한) | O | 파일은 두 번 다 444, 디렉토리만 755에서 555 | [설명](#두-번의-삭제-결과가-달랐던-이유), [기록](docs/checklist.md#5-읽기-전용-파일-삭제-실험) |
| 공유 디렉토리: 그룹 계정의 성공 화면과 그룹 밖의 거부 화면 | O | 성공은 `-rw-rw-r-- 1 devuser devteam`, 거부는 `Permission denied` | [성공](docs/checklist.md#devuser-접근-읽기와-쓰기-성공), [거부](docs/checklist.md#guestuser-접근-거부) |
| 프로세스의 실행 계정을 확인한 출력 | O | `root                     432 sleep` | [기록](docs/checklist.md#8-프로세스-실행-계정) |
| 각 항목을 확인할 때 사용한 명령어 | O | 체크리스트 둘째 열과 기록의 입력 줄 | [표](docs/checklist.md#1-점검-체크리스트), [고른 이유](docs/checklist.md#확인-명령어를-고른-이유) |
| 읽기, 실행, 진입 거부의 오류 메시지 원문 | O | `cat: notes.txt: Permission denied`, `-bash: cd: box: Permission denied` | [읽기](docs/failure-recovery.md#1-읽기-거부), [실행](docs/failure-recovery.md#2-실행-거부), [진입](docs/failure-recovery.md#3-디렉토리-진입-거부) |
| 각 거부를 복구한 명령어 | O | `chmod u+r notes.txt`, `chmod u+x run.sh`, `chmod u+x box` | [표](docs/failure-recovery.md#한눈에-보기) |
| 같은 메시지의 원인을 가른 확인 명령어와 점검 절차 | O | `namei -l`이 `data.txt - Permission denied`에서 멈춤 | [원인 구분](docs/failure-recovery.md#4-같은-문구-다른-원인), [절차](docs/failure-recovery.md#점검-절차) |
| GitHub 저장소, Markdown 문서, 출력은 텍스트, 암호와 키 없음 | O | 스크린샷 없음. 암호 입력 줄에는 값이 없음 | [저장소](https://github.com/Pikachu141695/Mission4-1), [환경](#실습-환경) |

### 기능 요구 사항

| 요구사항 | 달성 | 실제 결과 | 확인할 곳 |
| --- | --- | --- | --- |
| `/srv/practice`를 `sudo mkdir`로 만들고 `sudo chown`으로 소유자 변경 | O | `drwxr-xr-x 2 labuser labuser 4096 Dec 23 08:43 /srv/practice` | [기록](docs/checklist.md#4-실습-디렉토리-만들기), [코드](scripts/setup.sh#L13-L16) |
| `devuser`는 그룹 안, `guestuser`는 밖, 그룹 이름 `devteam` | O | `devteam:x:1001:devuser` | [기록](docs/checklist.md#2-계정과-그룹), [코드](scripts/setup.sh#L18-L23) |
| `id`로 소속 확인, 새 계정으로 전환한 뒤 `whoami` 확인 | O | `su - devuser` 뒤 `whoami`가 `devuser` | [기록](#목표-1-계정-전환과-실행-주체-확인) |
| 444 파일 삭제 1차: 그대로 삭제 | O | `ls: cannot access 'report.txt': No such file or directory` | [기록](#두-번의-삭제-결과가-달랐던-이유) |
| 2차: 444로 다시 만들고 디렉토리 w를 뺀 뒤 삭제 | O | `rm: cannot remove 'report.txt': Permission denied` | [기록](#두-번의-삭제-결과가-달랐던-이유), [코드](scripts/check.sh#L50-L55) |
| 일반 계정으로 수행, 남은 파일과 메시지로 판정, 뒤에 w 복원 | O | `chmod 755 /srv/practice` 뒤 `drwxr-xr-x` | [기록](docs/checklist.md#5-읽기-전용-파일-삭제-실험) |
| `/srv/practice/shared`를 `devteam` 구성원만 읽고 쓰게 설정 | O | `2770 drwxrws--- root devteam /srv/practice/shared` | [기록](docs/checklist.md#7-공유-디렉토리-그룹-경계), [설명](#목표-3-공유-디렉토리와-권한-세-자리), [코드](scripts/setup.sh#L35-L39) |
| `devuser`의 읽기와 쓰기 성공, `guestuser`의 거부를 모두 기록 | O | `touch: cannot touch '/srv/practice/shared/guest.txt': Permission denied` | [기록](#거부를-만드는-자리), [코드](scripts/check.sh#L37-L43) |
| 읽기, 실행, 진입 거부를 `/srv/practice` 안에서 일반 계정으로 만들고 복구 | O | `cat notes.txt`, `./run.sh`, `cd box`가 거부 후 복구됨 | [기록](docs/failure-recovery.md#1-읽기-거부), [코드](scripts/check.sh#L57-L70) |
| 2줄짜리 `run.sh`에 x를 주고 빼며 종료 코드 확인 | O | `-bash: ./run.sh: Permission denied`는 126, `sudo: ./run.sh: command not found`는 1 | [기록](docs/failure-recovery.md#2-실행-거부) |
| 자기 계정과 `sudo`로 `sleep`을 띄워 실행 계정과 차이 확인 | O | `labuser                  428 sleep`, `root                     432 sleep` | [기록](#실행-계정을-확인해야-하는-이유), [차이](docs/checklist.md#두-프로세스의-차이) |
| 일반 계정으로 root의 `sleep`을 `kill`하고 거부 메시지 기록 | O | `-bash: kill: (432) - Operation not permitted` | [기록](docs/checklist.md#일반-계정으로-종료-시도) |
| 체크리스트 1장으로 정리, 공유 디렉토리는 `devuser`로 전환해 확인 | O | `su - devuser` 뒤 `ls -ld /srv/practice/shared` | [마지막 확인](docs/checklist.md#9-마지막-상태-확인) |

### 제약 사항과 개발 환경

| 요구사항 | 달성 | 실제 결과 | 확인할 곳 |
| --- | --- | --- | --- |
| 일반 계정으로 작업하고 관리자 권한이 필요할 때만 `sudo` | O | 삭제 실험과 거부 재현, 복구는 `sudo` 없이 함 | [sudo 범위](#sudo를-써야-하는-범위) |
| 실행 결과와 오류 메시지는 실제 실행에서 얻기 | O | 모든 출력은 터미널 기록 원문 | [다시 실행한 결과](#스크립트로-다시-만들기) |
| 선택의 이유와 두 시도가 달랐던 이유를 설명으로 작성 | O | 목표마다 "이렇게 정한 이유"를 적음 | [예](#두-번의-삭제-결과가-달랐던-이유) |
| Ubuntu 22.04 컨테이너, `NET_ADMIN`, 포트 20022와 15034, 종료 방지 | O | `CapAdd=[CAP_NET_ADMIN] Init=true` | [실습 환경](#실습-환경) |
| 만든 컨테이너를 삭제하지 않고 다음 미션에서 이어 쓰기 | △ | 4-2는 새 컨테이너로 진행함. 같은 상태는 스크립트로 다시 만듦 | [다시 만들기](#스크립트로-다시-만들기) |
| sudo를 쓸 수 있는 일반 계정으로 시작 (`useradd -G sudo`, `passwd`) | O | `uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)` | [실습 환경](#실습-환경) |

### 보너스 과제

| 요구사항 | 달성 | 실제 결과 | 확인할 곳 |
| --- | --- | --- | --- |
| 계정을 바꿔 가며 같은 디렉토리에 접근해 계정별 범위를 표 1장으로 | O | 계정 3개와 디렉토리 2개를 6줄로 비교 | [표](docs/bonus.md#접근-범위-표) |
| 요구사항 1, 3의 계정과 디렉토리 사용, 칸은 "됨" 또는 거부 원문 | O | `touch: cannot touch '/srv/practice/by_devuser.txt': Permission denied` | [기록](docs/bonus.md#실행-기록) |

## 과제 목표별 설명

| 과제 목표 | 한 문장 답 | 자세히 |
| --- | --- | --- |
| 사용자와 그룹을 만들고 계정을 전환한 뒤, 지금 명령어를 실행하는 주체를 확인할 수 있다 | `su -`나 `sudo -u`로 바꾸고, `whoami`로 이름을, `id`로 서버가 판단에 쓰는 번호와 그룹을 봅니다. | [목표 1](#목표-1-계정-전환과-실행-주체-확인) |
| 파일과 디렉토리에서 rwx 세 자리가 각각 무엇을 결정하는지 구분할 수 있다 | 파일은 내용 읽기, 고치기, 실행이고, 디렉토리는 이름 목록 보기, 이름 만들고 지우기, 들어가기입니다. | [목표 2](#목표-2-파일과-디렉토리의-rwx), [대응표](docs/checklist.md#6-rwx-권한-대응표) |
| 공유 디렉토리를 그룹만 쓰게 하고, 거부가 소유자, 그룹, 기타 중 어느 자리 때문인지 설명할 수 있다 | `guestuser`는 주인도 `devteam`도 아니라서 2770의 마지막 자리(기타) 0 때문에 거부됩니다. | [목표 3](#목표-3-공유-디렉토리와-권한-세-자리) |
| 같은 문구의 거부 메시지가 서로 다른 원인에서 나올 수 있다는 것을 이해한다 | `Permission denied`는 무엇이 모자란지 말해 주지 않아, 파일의 r과 디렉토리의 x가 같은 문구를 냅니다. | [목표 4](#목표-4-같은-거부-문구와-서로-다른-원인) |
| 실행 중인 프로세스의 계정 권한을 확인해야 하는 이유와 sudo를 써야 하는 범위를 설명할 수 있다 | 프로세스가 할 수 있는 일은 실행 계정이 정해서 확인하고, `sudo`는 시스템 설정과 다른 계정 확인에만 씁니다. | [목표 5](#목표-5-프로세스-실행-계정과-sudo-범위) |

## 자주 묻는 질문

### 파일을 읽기 전용(444)으로 했는데 왜 지워지나요?

파일의 권한은 내용을 읽고, 고치고, 실행하는 일을 정합니다. 지우기는 디렉토리의 이름 목록에서 한 줄을 빼는 일이라 서버는 디렉토리의 w와 x를 봅니다. `rm`의 `remove write-protected` 물음은 `rm`의 확인일 뿐이라, 디렉토리에 w가 없으면 `y`를 눌러도 거부됩니다. ([기록](#두-번의-삭제-결과가-달랐던-이유))

### `chmod 777`로 열면 편한데 왜 안 되나요?

누구에게나 디렉토리의 w와 x를 주기 때문입니다. 실험에서는 `devuser`가 444로 만든 결과 파일을 그룹 밖의 `guestuser`가 지웠습니다. 필요한 계정에만 w를 주고(여기서는 2770), 모두가 함께 써야 하면 sticky bit를 켭니다. ([기록](#777-권한이-위험한-이유))

### 팀원끼리도 서로의 파일을 못 지우게 할 수 있나요?

디렉토리에 sticky bit를 켜면(3770) 파일 주인, 디렉토리 주인, `root`만 지우거나 이름을 바꿀 수 있습니다. 이때 거부 문구는 `Operation not permitted`로 달라집니다. 이 실습에서는 남의 파일 내용을 고치는 것은 막히지 않았지만, 커널 설정 `fs.protected_regular`가 2인 서버(Ubuntu 22.04의 기본값)에서는 `>>`로 덧붙이는 것도 거부됩니다. 이 저장소의 `shared`는 구성원이 함께 정리하는 곳이라 2770으로 두었습니다. ([기록](#sticky-bit))

### 같은 팀인데 남이 만든 파일을 못 고치는 건 왜인가요?

setgid(안에 만든 파일이 디렉토리의 그룹을 이어받는 설정)가 없으면 새 파일이 만든 사람의 개인 그룹이 됩니다. 또 umask(새 파일에서 미리 빼는 권한)가 022면 그룹의 w가 빠진 644가 됩니다. 그래서 `shared`는 setgid를 켠 2770으로 두었습니다. `devuser`의 umask는 따로 바꾸지 않아도 0002였습니다. ([setgid](docs/extra.md#setgid), [umask](docs/extra.md#umask와-chmod))

### 그룹이 있는데 ACL은 언제 쓰나요?

파일이나 디렉토리에는 그룹 자리가 하나뿐이라, 다른 팀에 읽기만 주거나 한 사람에게 파일 하나만 열 때 ACL(계정이나 그룹을 따로 적는 권한 목록)을 씁니다. 설정하면 `ls -l` 권한 끝에 `+`가 붙습니다. 팀원이 드나드는 일은 그룹 구성원만 바꾸면 되므로 그룹이 간단합니다. ([기록](docs/extra.md#acl))

### 접근이 거부되면 무엇부터 확인하나요?

`id`로 내가 누구인지 보고, `ls -l`(디렉토리는 `ls -ld`)로 대상의 주인, 그룹, 권한을 봅니다. `ls`까지 `cannot access`로 거부되면 `namei -l 경로`로 어느 디렉토리에서 막히는지 찾습니다. 그다음 소유자, 그룹, 기타 중 나에게 처음 맞는 한 자리만 보고 모자란 권한만 더합니다. ([점검 절차](docs/failure-recovery.md#점검-절차))

### root는 권한을 모두 무시하나요?

파일의 읽기, 쓰기 검사와 디렉토리의 진입 검사는 건너뛰어, 000 파일을 읽고 w 없는 디렉토리의 파일도 지웁니다. 다만 x가 아무에게도 없는 파일은 `root` 셸에서도 실행되지 않았습니다. 그래서 거부 실험은 일반 계정으로 합니다. ([기록](docs/extra.md#root로-작업하면-위험한-이유))

## 문서 구성

| 파일 | 내용 |
|---|---|
| [docs/checklist.md](docs/checklist.md) | 산출물 1: 점검 체크리스트, 삭제 실험, rwx 대응표, 공유 디렉토리, 프로세스 실행 계정 |
| [docs/failure-recovery.md](docs/failure-recovery.md) | 산출물 2: 읽기, 실행, 진입 거부의 재현과 복구, 원인 구분 절차 |
| [docs/bonus.md](docs/bonus.md) | 보너스: 계정별 접근 범위 표 |
| [docs/extra.md](docs/extra.md) | 추가 확인: umask, setgid, root, ACL, sudo 규칙, 팀과 인원이 늘어날 때 |
| [scripts/setup.sh](scripts/setup.sh) | 실습 계정, 그룹, 디렉토리를 만드는 스크립트 |
| [scripts/check.sh](scripts/check.sh) | 만들어진 상태와 거부 동작을 확인하는 스크립트 |

**이렇게 나눈 이유.** 상태를 바꾸는 `setup.sh`와 결과를 확인하는 `check.sh`를 나눴습니다. 한 파일이면 확인만 하려고 해도 계정과 권한을 다시 설정하게 되고, 잘못된 설정이 확인 직전에 고쳐져 문제를 놓칩니다. 문서도 현재 상태(`checklist.md`)와 고장, 복구 과정(`failure-recovery.md`)으로 나눠, 거부가 났을 때 절차만 바로 찾을 수 있습니다.

## 실습 환경

- 실습 서버: Docker 컨테이너 1대(`m41-lab`)
- 이미지: `labbase:22.04` (`ubuntu:22.04`에 sudo, procps, acl 등의 패키지를 미리 넣은 이미지)
- 컨테이너 옵션: `--init --cap-add NET_ADMIN`, 포트 20022와 15034 매핑, `tail -f /dev/null`로 종료되지 않게 유지
- 운영체제: Ubuntu 22.04.5 LTS. 컨테이너라서 `systemctl`은 동작하지 않습니다.
- 작업 계정: `labuser`(sudo 그룹). 컨테이너의 첫 계정은 `root`라서 일반 계정을 만든 뒤 그 계정으로 작업했습니다.
- 추가 확인: 프롬프트가 `m41-lab2`인 출력은 같은 이미지로 만든 별도 컨테이너에서 `setup.sh`를 실행한 뒤 얻은 것입니다. 이 컨테이너에만 `devuser2`, `opsteam` 같은 비교용 계정과 그룹이 있습니다.
- 저장소에는 암호와 키 파일이 없습니다. 기록의 암호 입력 줄에는 값이 표시되지 않습니다.
- 과제는 이 컨테이너를 다음 미션에서도 이어 쓰라고 안내합니다. 같은 상태가 다시 필요하면 [스크립트로 다시 만듭니다](#스크립트로-다시-만들기).

```text
$ docker run -d --name m41-lab --hostname m41-lab --init --cap-add NET_ADMIN -p 20022:20022 -p 15034:15034 labbase:22.04 tail -f /dev/null
f88a65dfabf4af6474fbb80e061a22ed9f4dcaaf04dae556bc2175ba2d924c13
$ docker ps --filter name=m41-lab --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
NAMES     IMAGE           STATUS        PORTS
m41-lab   labbase:22.04   Up 1 second   0.0.0.0:15034->15034/tcp, 0.0.0.0:20022->20022/tcp
$ docker inspect m41-lab --format 'CapAdd={{.HostConfig.CapAdd}} Init={{.HostConfig.Init}}'
CapAdd=[CAP_NET_ADMIN] Init=true
```

```text
root@m41-lab:~# useradd -m -s /bin/bash -G sudo labuser
root@m41-lab:~# passwd labuser
New password: 
Retype new password: 
passwd: password updated successfully
root@m41-lab:~# id labuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
```

## 스크립트로 다시 만들기

새 `ubuntu:22.04` 컨테이너에서 처음부터 만드는 순서입니다. 저장소 폴더에서 시작합니다. Windows에서는 줄 끝 문자가 바뀌면 스크립트가 실행되지 않으므로 `git clone -c core.autocrlf=false https://github.com/Pikachu141695/Mission4-1`로 받습니다.

```bash
# 호스트: 컨테이너 만들기
docker run -d --name m41-lab --hostname m41-lab --init --cap-add NET_ADMIN \
  -p 20022:20022 -p 15034:15034 ubuntu:22.04 tail -f /dev/null
docker exec -it m41-lab bash

# 컨테이너(root): 필요한 도구와 일반 계정
apt-get update && apt-get install -y sudo procps acl
useradd -m -s /bin/bash -G sudo labuser
passwd labuser
exit

# 호스트: 스크립트를 넣고 일반 계정으로 접속
docker cp scripts m41-lab:/home/labuser/scripts
docker exec m41-lab chown -R labuser:labuser /home/labuser/scripts
docker exec -it m41-lab su - labuser

# 컨테이너(labuser)
bash scripts/setup.sh
bash scripts/check.sh
```

- `setup.sh`는 `/srv/practice`, `devteam`, `devuser`, `guestuser`, `shared`(`root:devteam`, 2770), 거부 실습 파일(복구된 상태)을 만듭니다. 여러 번 실행해도 결과가 같고, `root`로 실행하면 멈춥니다. 계정 암호는 실행 중에 입력받습니다.
- `check.sh`는 공유 디렉토리 경계, 삭제 실험, 거부 3종과 복구, 프로세스 계정과 `kill` 거부를 확인합니다. 거부되어야 하는 동작은 거부 메시지까지 나와야 통과합니다.

새 `ubuntu:22.04` 컨테이너에서 실행한 결과입니다. 차례대로 운영체제 확인, `check.sh` 실행, 두 스크립트의 두 번째 실행입니다.

```text
root@m41-lab:~# grep PRETTY_NAME /etc/os-release
PRETTY_NAME="Ubuntu 22.04.5 LTS"
```

```text
labuser@m41-lab:~$ bash scripts/check.sh; echo "exit=$?"
[OK]   devuser는 devteam 소속
[OK]   guestuser는 devteam이 아님
[OK]   shared는 2770 root devteam
[OK]   devuser: shared에 쓰기
[OK]   devuser: shared에서 읽기
[OK]   guestuser: shared 목록 | 종료 코드 2 | ls: cannot open directory '/srv/practice/shared': Permission denied
[OK]   guestuser: shared 파일 읽기 | 종료 코드 1 | cat: /srv/practice/shared/check-375.txt: Permission denied
[OK]   guestuser: shared에 파일 만들기 | 종료 코드 1 | touch: cannot touch '/srv/practice/shared/guest-375': Permission denied
[OK]   디렉토리에 w가 있으면 444 파일도 삭제
[OK]   디렉토리 w를 빼면 삭제 거부 | 종료 코드 1 | rm: cannot remove '/srv/practice/check.CN2Qvq/report.txt': Permission denied
[OK]   w를 되돌리면 삭제
[OK]   읽기 거부: 파일에 r 없음 | 종료 코드 1 | cat: /srv/practice/check.CN2Qvq/notes.txt: Permission denied
[OK]   읽기 복구: chmod u+r
[OK]   실행 거부: 파일에 x 없음 | 종료 코드 126 | scripts/check.sh: line 22: /srv/practice/check.CN2Qvq/run.sh: Permission denied
[OK]   실행 복구: chmod u+x
[OK]   진입 거부: 디렉토리에 x 없음 | 종료 코드 1 | cat: /srv/practice/check.CN2Qvq/box/data.txt: Permission denied
[OK]   진입 복구: chmod u+x
[OK]   자기 계정으로 띄운 sleep이 있음
[OK]   sudo로 띄운 sleep은 root 소유
[OK]   일반 계정은 root의 sleep을 kill 못 함 | 종료 코드 1 | scripts/check.sh: line 22: kill: (454) - Operation not permitted
결과: 모두 통과
exit=0
```

```text
labuser@m41-lab:~$ bash scripts/setup.sh
drwxr-xr-x 4 labuser labuser 4096 Dec 23 08:40 /srv/practice
drwxrws--- 2 root    devteam 4096 Dec 23 08:40 /srv/practice/shared
uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)
uid=1002(guestuser) gid=1003(guestuser) groups=1003(guestuser)
labuser@m41-lab:~$ bash scripts/check.sh | tail -n 2
[OK]   일반 계정은 root의 sleep을 kill 못 함 | 종료 코드 1 | scripts/check.sh: line 22: kill: (597) - Operation not permitted
결과: 모두 통과
```

## 목표 1. 계정 전환과 실행 주체 확인

**정의.** 계정은 이름과 번호(UID)를 가진 사용 주체이고, 그룹은 계정을 묶는 단위(GID)입니다. 커널은 이름이 아니라 번호로 판단합니다. "지금 명령어를 실행하는 주체"는 그 명령을 실행하는 프로세스가 가진 UID, GID, 그룹 목록입니다.

**확인.** `whoami`는 계정 이름, `id`는 번호와 그룹, `getent group`은 그룹 구성원을 보여 줍니다. 같은 셸에서도 `sudo`를 붙이면 그 명령의 주체가 바뀝니다([기록](docs/checklist.md#3-계정-전환과-실행-주체-확인)). 아래는 `su`로 `devuser`에 전환한 출력이며, `guestuser`도 같은 방법으로 확인했습니다.

```text
labuser@m41-lab:~$ su - devuser
Password:
devuser@m41-lab:~$ whoami
devuser
devuser@m41-lab:~$ id
uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)
```

**저장소에서.** `scripts/setup.sh`가 `groupadd`, `useradd`, `usermod -aG`로 계정을 만들고, `scripts/check.sh`의 1번 항목이 `id -nG`로 소속을 검사합니다.

**이렇게 정한 이유.**

- `useradd -G devteam`으로 `devteam`을 추가 그룹으로 넣었습니다. 기본 그룹은 개인 그룹 그대로라서, 공유 디렉토리 밖에서 만든 파일은 팀 그룹이 되지 않습니다.
- 계정 전환은 `su - 계정`을 썼습니다. `-`가 있으면 그 계정으로 새로 로그인한 것과 같은 환경(홈 디렉토리, 그룹 목록)이 됩니다.
- 그룹을 계정보다 먼저 만들었습니다. 없는 그룹을 `useradd -G`에 적으면 계정 생성이 실패합니다.
- 이미 있는 계정을 그룹에 넣을 때는 `usermod -aG`를 씁니다. `-a`를 빼면 적지 않은 추가 그룹에서 모두 빠집니다([확인](docs/extra.md#규모가-커지면-두-번째-팀과-100명)).
- 명령 하나만 다른 계정으로 확인할 때는 `sudo -u 계정 명령`이 간단합니다. 대상 계정의 암호가 필요 없습니다.

**한계와 규모.** 이 서버의 계정과 그룹은 로컬 파일(`/etc/passwd`, `/etc/group`)에서 읽습니다.

```text
labuser@m41-lab:/srv/practice$ grep -E '^(passwd|group):' /etc/nsswitch.conf
passwd:         files
group:          files
```

서버가 여러 대가 되면 계정을 중앙(LDAP, Active Directory 등)에서 관리해 UID와 GID를 맞춰야 합니다. 이 실습에서는 다루지 않았습니다. 또 그룹 변경은 이미 로그인한 셸에는 적용되지 않습니다([확인 기록](docs/failure-recovery.md#5-그룹에-넣었는데도-거부되는-경우)).

**바꾸면.** `-g devteam`으로 기본 그룹을 팀으로 하면 그 계정이 만드는 새 파일이 어디서든 팀 그룹이 되어 공유 범위가 넓어집니다. 암호를 정하지 않으면 일반 계정에서 `su`로 전환할 수 없고 `sudo -u`를 써야 합니다.

## 목표 2. 파일과 디렉토리의 rwx

**정의.** 권한은 소유자, 그룹, 기타 세 부류마다 r(4), w(2), x(1) 세 칸입니다. 같은 글자라도 파일과 디렉토리에서 뜻이 다릅니다.

| 권한 | 파일 | 디렉토리 |
|---|---|---|
| r | 내용 읽기 | 안의 이름 목록 읽기 |
| w | 내용 바꾸기 | 이름 만들기, 바꾸기, 지우기 (x 필요) |
| x | 실행하기 | 들어가기, 안의 이름에 접근하기 |

디렉토리는 방 이름을 적어 둔 장부에 비유할 수 있습니다. r은 장부 읽기, w는 장부 고치기, x는 방으로 들어가는 것입니다.

### 두 번의 삭제 결과가 달랐던 이유

444 파일은 디렉토리가 755일 때는 지워졌고, 555일 때는 `Permission denied`로 남았습니다. 삭제는 파일 내용을 고치는 일이 아니라 디렉토리의 이름 목록에서 한 줄을 빼는 일이라서, 커널은 파일이 아니라 **디렉토리의 w와 x**를 검사합니다. 파일 권한은 두 번 모두 444였으므로 결과를 바꾼 것은 디렉토리의 w입니다.

이어진 한 번의 기록입니다. 앞부분이 1차(디렉토리 755), 뒷부분이 2차(디렉토리 555)입니다.

```text
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice; ls -l report.txt
drwxr-xr-x 2 labuser labuser 4096 Dec 23 08:43 /srv/practice
-r--r--r-- 1 labuser labuser 21 Dec 23 08:43 report.txt
labuser@m41-lab:/srv/practice$ rm report.txt
rm: remove write-protected regular file 'report.txt'? y
labuser@m41-lab:/srv/practice$ echo $?
0
labuser@m41-lab:/srv/practice$ ls -l report.txt
ls: cannot access 'report.txt': No such file or directory
labuser@m41-lab:/srv/practice$ echo "experiment result v1" > report.txt
labuser@m41-lab:/srv/practice$ chmod 444 report.txt
labuser@m41-lab:/srv/practice$ chmod 555 /srv/practice
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice; ls -l report.txt
dr-xr-xr-x 2 labuser labuser 4096 Dec 23 08:43 /srv/practice
-r--r--r-- 1 labuser labuser 21 Dec 23 08:43 report.txt
labuser@m41-lab:/srv/practice$ rm report.txt
rm: remove write-protected regular file 'report.txt'? y
rm: cannot remove 'report.txt': Permission denied
labuser@m41-lab:/srv/practice$ echo $?
1
```

| 디렉토리 | 파일 | 내용 바꾸기 (파일의 w) | 삭제 (디렉토리의 w와 x) |
|---|---|---|---|
| 755 | 444 | 거부 | 됨 |
| 555 | 644 | 됨 | 거부 |

첫 시도에서 나온 `remove write-protected` 물음은 `rm`이 확인하는 것일 뿐 커널의 거부가 아닙니다. 두 번째 시도에서는 파일을 다시 만든 **다음** 디렉토리의 w를 뺐습니다. 순서를 바꾸면 새 이름을 적을 수 없어 파일을 만드는 단계에서 거부됩니다.

전체 기록과 대조 실험은 [체크리스트 5장](docs/checklist.md#5-읽기-전용-파일-삭제-실험)에 있습니다. `scripts/check.sh`의 3번 항목도 같은 두 결과를 검사합니다.

### x가 하는 일

x의 뜻은 100(x만) 디렉토리에 나타납니다. 목록은 못 읽지만 이름을 알면 내용을 읽습니다.

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 100 d; stat -c '%a %A %n' d
100 d--x------ d
labuser@m41-lab:/srv/practice/rwx$ ls d
ls: cannot open directory 'd': Permission denied
labuser@m41-lab:/srv/practice/rwx$ cat d/a.txt
hello
```

**이렇게 정한 이유.** 읽기, 실행, 진입 거부를 만들 때는 `chmod u-r`처럼 한 칸만 바꾸는 기호 표기를, 삭제 실험처럼 상태를 통째로 정할 때는 `chmod 555`, `chmod 2770`처럼 숫자 표기를 썼습니다. 한 칸만 바꿔야 원인이 하나로 좁혀집니다.

**한계와 규모.** 소유자 1명, 그룹 1개, 나머지라는 구분으로는 "이 계정 하나만 추가" 같은 요구를 표현할 수 없습니다. 이때는 [ACL](docs/extra.md#acl)을 씁니다. 또 `root`는 r과 w 검사, 디렉토리의 x 검사를 건너뜁니다([root](docs/extra.md#root로-작업하면-위험한-이유)).

**바꾸면.** 파일 권한을 000으로 해도 디렉토리에 w와 x가 있으면 삭제할 수 있습니다. 파일을 그 자리에서 못 고치게 하려면 파일 권한을, 지우거나 같은 이름으로 바꿔치기하지 못하게 하려면 디렉토리 권한을 제한해야 합니다.

## 목표 3. 공유 디렉토리와 권한 세 자리

**정의.** `shared`의 2770은 특수 자리 2(setgid), 소유자 7, 그룹 7, 기타 0입니다. 커널은 접근하는 계정이 처음 해당하는 부류 하나만 적용합니다.

**저장소에서.** `scripts/setup.sh`의 `chown root:devteam`과 `chmod 2770`이 설정이고, `scripts/check.sh`의 2번 항목이 `devuser` 성공과 `guestuser` 거부를 검사합니다.

### 거부를 만드는 자리

`guestuser`는 소유자(`root`)도 `devteam` 구성원도 아니므로 **기타 자리의 0**이 거부를 만듭니다.

`devuser`(그룹 안)는 `memo.txt`에 덧붙이고 읽습니다. `memo.txt`의 그룹이 `devteam`인 것은 setgid의 효과입니다.

```text
devuser@m41-lab:/srv/practice/shared$ echo "second line added by devuser" >> memo.txt; cat memo.txt
memo written by devuser
second line added by devuser
devuser@m41-lab:/srv/practice/shared$ ls -l
total 4
-rw-rw-r-- 1 devuser devteam 53 Dec 23 08:43 memo.txt
```

`guestuser`(그룹 밖)는 읽기와 만들기가 거부됩니다. 목록, 진입, 지우기의 거부는 [기록](docs/checklist.md#guestuser-접근-거부)에 있습니다.

```text
guestuser@m41-lab:~$ cat /srv/practice/shared/memo.txt
cat: /srv/practice/shared/memo.txt: Permission denied
guestuser@m41-lab:~$ touch /srv/practice/shared/guest.txt
touch: cannot touch '/srv/practice/shared/guest.txt': Permission denied
```

기타 자리만 5로 바꾸면 읽기가 되는 것으로 확인했습니다. 5에는 w가 없어 만들기는 여전히 거부됩니다.

```text
labuser@m41-lab:/srv/practice$ sudo chmod 2775 /srv/practice/shared
labuser@m41-lab:/srv/practice$ sudo -u guestuser ls /srv/practice/shared
memo.txt
labuser@m41-lab:/srv/practice$ sudo -u guestuser cat /srv/practice/shared/memo.txt
memo written by devuser
second line added by devuser
labuser@m41-lab:/srv/practice$ sudo -u guestuser touch /srv/practice/shared/g.txt
touch: cannot touch '/srv/practice/shared/g.txt': Permission denied
```

### 검사 순서: 소유자, 그룹, 기타

커널은 다음 순서로 **한 부류만** 고르고, 그 자리에 권한이 없으면 다음 자리로 넘어가지 않고 거부합니다.

1. 프로세스의 UID가 파일 소유자와 같으면 소유자 자리만 봅니다.
2. 아니고, 프로세스의 그룹 중 하나가 파일의 그룹과 같으면 그룹 자리만 봅니다.
3. 둘 다 아니면 기타 자리를 봅니다.

[ACL](docs/extra.md#acl)이 있으면 그 항목이 기타 자리보다 먼저 적용됩니다.

604 파일에서 `devuser`는 그룹 구성원이라 그룹 자리 0에서 끝나고, 기타인 `guestuser`는 읽습니다. 044에서는 소유자인 `labuser`가 거부되고 `devuser`는 읽습니다. 권한은 세 자리 중 가장 넓은 것이 아니라 처음 맞는 것으로 정해집니다.

```text
labuser@m41-lab2:/srv/practice$ chmod 604 order.txt; ls -l order.txt
-rw----r-- 1 labuser devteam 11 Dec 23 17:37 order.txt
labuser@m41-lab2:/srv/practice$ sudo -u devuser cat order.txt
cat: order.txt: Permission denied
labuser@m41-lab2:/srv/practice$ sudo -u guestuser cat order.txt
order test
labuser@m41-lab2:/srv/practice$ chmod 044 order.txt; ls -l order.txt
----r--r-- 1 labuser devteam 11 Dec 23 17:37 order.txt
labuser@m41-lab2:/srv/practice$ cat order.txt
cat: order.txt: Permission denied
labuser@m41-lab2:/srv/practice$ sudo -u devuser cat order.txt
order test
```

이 검사는 경로의 디렉토리마다 반복됩니다. `shared`가 2770이어도 위의 `/srv/practice`에서 기타의 x를 빼면(750) `devuser`까지 거부됩니다. 그래서 `/srv/practice`는 755입니다.

```text
labuser@m41-lab2:/srv/practice$ chmod 750 /srv/practice; ls -ld /srv/practice
drwxr-x--- 4 labuser labuser 4096 Dec 23 17:37 /srv/practice
labuser@m41-lab2:/srv/practice$ sudo -u devuser cat /srv/practice/shared/memo.txt
cat: /srv/practice/shared/memo.txt: Permission denied
labuser@m41-lab2:/srv/practice$ sudo -u devuser namei -l /srv/practice/shared/memo.txt
f: /srv/practice/shared/memo.txt
drwxr-xr-x root    root    /
drwxr-xr-x root    root    srv
drwxr-x--- labuser labuser practice
                           shared - Permission denied
```

**이렇게 정한 이유.**

- 소유자를 `root`로: 특정 개인이 소유자 권한을 갖지 않고, 접근 범위가 `devteam` 구성원인지로만 정해집니다. 사람이 바뀌면 디렉토리는 두고 그룹 구성원만 바꿉니다.
- setgid(2): 구성원이 만든 파일의 그룹이 `devteam`이 되어, 다른 구성원에게도 그룹 자리(`rw-`)가 적용됩니다. 없으면 같은 팀인데도 서로의 파일을 고치지 못합니다([setgid](docs/extra.md#setgid)).
- 권한은 소유자(또는 `root`)만 바꿀 수 있습니다. 소유자가 `root`라서 구성원이 `shared`를 777로 여는 일도 막힙니다. 결과는 `chmod: changing permissions of '/srv/practice/shared': Operation not permitted`입니다.
- 기타 0: 2775였다면 그룹 밖 계정이 목록과 내용을 읽습니다(위 결과). 777이었다면 남의 파일까지 지웁니다([777](#777-권한이-위험한-이유)).

**한계와 규모.** 구성원끼리는 서로의 파일을 지울 수 있습니다(디렉토리에 w가 있음). 막으려면 sticky bit를 더해 3770으로 합니다([비교](#sticky-bit)). 새 파일이 664인 것은 만든 계정의 umask가 0002이기 때문이고, umask가 022인 계정이 만들면 644가 되어 다른 구성원이 내용을 고칠 수 없습니다([umask와 chmod](docs/extra.md#umask와-chmod)). 팀이나 인원이 늘어날 때는 [규모가 커지면](docs/extra.md#규모가-커지면-두-번째-팀과-100명)에 정리했습니다.

**바꾸면.** 그룹 자리를 5로 바꾸면 구성원도 파일을 만들지 못합니다([확인](docs/checklist.md#거부를-만드는-자리)).

### 권한을 제한해서 생긴 불편

권한을 좁히면 남의 실수와 접근이 막히는 만큼, 일해야 하는 사람도 절차를 더 거쳐야 합니다. 이 실습에서는 다음 불편이 있었습니다.

| 제한 | 높아진 보안 | 실습에서 생긴 불편 | 줄이는 방법 |
|---|---|---|---|
| `shared`를 `root:devteam` 2770으로 설정 | 그룹 밖 계정은 목록도 못 봄 | 디렉토리를 만든 `labuser`도 `ls`가 거부됨 | 필요한 사람을 `devteam`에 추가 |
| 접근을 그룹 소속으로만 허용 | 허용할 사람을 한곳에서 관리 | `devteam`에 추가한 뒤에도 쓰던 셸에서는 계속 거부됨. 새로 로그인해야 함 | 추가한 뒤 바로 다시 로그인 |
| `shared`의 소유자를 `root`로 설정 | 구성원이 777로 열 수 없음 | 권한을 바꿀 때마다 `sudo`가 필요함 | 바꿀 일이 드문 설정에만 적용 |
| 실습 디렉토리를 555로 설정 | 읽기 전용 파일이 지워지지 않음 | 주인인 `labuser`도 파일을 지우거나 새로 만들지 못함. 755로 되돌려야 함 | 보관이 끝난 자료에만 적용 |

두 번째가 가장 알아채기 어려운 불편입니다. `id labuser`에는 `devteam`이 보이는데 접근은 거부됩니다.

```text
labuser@m41-lab:/srv/practice$ sudo usermod -aG devteam labuser
labuser@m41-lab:/srv/practice$ id labuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo),1001(devteam)
labuser@m41-lab:/srv/practice$ id
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
labuser@m41-lab:/srv/practice$ ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
```

불편하다고 777로 열면 [남의 파일이 지워지는 위험](#777-권한이-위험한-이유)이 생깁니다. 그래서 권한을 넓히지 않고, 필요한 사람만 그룹에 넣는 방법을 골랐습니다. 다시 로그인한 뒤 접근된 기록은 [거부 기록 5장](docs/failure-recovery.md#5-그룹에-넣었는데도-거부되는-경우)에 있습니다.

## 목표 4. 같은 거부 문구와 서로 다른 원인

**정의.** `Permission denied`는 권한 검사에 실패했다는 공통 문구입니다. 부족한 것이 어느 파일의 어느 권한인지, 어느 디렉토리의 권한인지는 알려 주지 않습니다.

**확인.** `cat` 두 번의 문구 모양은 같지만 하나는 파일의 r, 하나는 디렉토리의 x가 원인입니다. `ls -l`에서 둘이 갈립니다.

```text
labuser@m41-lab:/srv/practice$ cat notes.txt
cat: notes.txt: Permission denied
labuser@m41-lab:/srv/practice$ cat box/data.txt
cat: box/data.txt: Permission denied
labuser@m41-lab:/srv/practice$ ls -l notes.txt box/data.txt
ls: cannot access 'box/data.txt': Permission denied
--w-r--r-- 1 labuser labuser 12 Dec 23 08:43 notes.txt
```

### 파일의 r, 파일의 x, 디렉토리의 x를 구분하는 법

| 부족한 권한 | 거부되는 동작 | 그래도 되는 동작 (구분 단서) | `ls -l 파일` | 복구 |
|---|---|---|---|---|
| 파일의 r | `cat notes.txt` | `ls -l notes.txt` | 나옴, r 자리가 `-` | `chmod u+r notes.txt` |
| 파일의 x | `./run.sh` (종료 코드 126) | `cat run.sh`, `bash run.sh` | 나옴, x 자리가 `-` | `chmod u+x run.sh` |
| 디렉토리의 x | `cd box`, `cat box/data.txt` | `ls --color=never box` (이름만) | `cannot access` | `chmod u+x box` |
| 디렉토리의 r | `ls box` | `cat box/data.txt` (이름을 아는 경우) | 나옴 | `chmod u+r box` |

실행 거부의 종료 코드 126은 "파일은 찾았지만 실행하지 못함"입니다. 파일이 없으면 127입니다. 아래는 x가 없는 경우, x만 있고 r이 없는 경우, 파일이 없는 경우입니다. 두 번째는 앞의 이름이 `/bin/bash`로 바뀝니다. 스크립트를 읽으려던 `/bin/bash`가 거부됐다는 뜻입니다.

```text
labuser@m41-lab2:/srv/practice$ chmod u+r box; chmod u-x run.sh; ls -l run.sh; ./run.sh; echo $?
-rw-rw-r-- 1 labuser labuser 19 Dec 23 17:37 run.sh
-bash: ./run.sh: Permission denied
126
labuser@m41-lab2:/srv/practice$ chmod u=x run.sh; ls -l run.sh; ./run.sh; echo $?
---xrw-r-- 1 labuser labuser 19 Dec 23 17:37 run.sh
/bin/bash: ./run.sh: Permission denied
126
labuser@m41-lab2:/srv/practice$ ./none.sh; echo $?
-bash: ./none.sh: No such file or directory
127
```

x만 없으면 `chmod u+x run.sh`로 복구됩니다. `./run.sh`가 `labuser`를 출력하고 종료 코드는 0입니다([거부 기록 2장](docs/failure-recovery.md#2-실행-거부)). 바로 위의 `chmod u=x`처럼 r이 없으면 `chmod u+r`이 필요합니다.

**저장소에서.** 구분에 쓴 명령과 순서는 [거부 기록 4장](docs/failure-recovery.md#4-같은-문구-다른-원인)에 있고, `scripts/check.sh`의 `deny` 함수는 실패했다는 것만이 아니라 거부 문구까지 확인합니다.

**이렇게 정한 이유.** 먼저 `ls -l`로 파일 정보를 읽을 수 있는지 보고, 안 되면 `namei -l`로 경로를 한 칸씩 봅니다. 추측으로 `chmod`를 하면 필요 없는 권한까지 열 수 있습니다. 전체 순서는 [점검 절차](docs/failure-recovery.md#점검-절차)에 있습니다.

**한계와 규모.** 세 자리 권한 밖에도 원인이 있습니다. ACL(`ls -l`의 `+`)과 로그인 뒤에 바뀐 그룹 소속은 이 저장소에서 확인했고, sticky bit는 문구가 `Operation not permitted`로 다릅니다. AppArmor 같은 보안 모듈도 거부를 만들 수 있지만 재현하지 않았습니다.

**바꾸면.** 거부를 낸 것이 사람이 아니라 서비스라면, 먼저 `ps`로 실행 계정을 확인하고 그 계정을 기준으로 같은 절차를 따라야 합니다.

## 목표 5. 프로세스 실행 계정과 sudo 범위

**정의.** 프로세스는 실행 중인 프로그램이고, 실행 계정의 UID로 권한 검사를 받습니다. `sudo`는 `/etc/sudoers`에서 허용한 명령을 다른 계정(기본은 `root`)의 권한으로 실행합니다.

### 실행 계정을 확인해야 하는 이유

프로세스가 무엇을 읽고 지울 수 있는지는 프로그램 이름이 아니라 실행 계정이 정합니다. `root`로 도는 서비스에 실수나 취약점이 있으면 서버의 거의 모든 파일이 영향을 받습니다. 같은 `sleep`도 띄운 방법에 따라 계정이 다르고, `root`의 `sleep`에 일반 계정이 직접 보낸 `kill`은 거부됩니다.

```text
labuser@m41-lab:~$ ps -eo user:20,pid,comm | grep sleep
labuser                  428 sleep
root                     432 sleep
```

```text
labuser@m41-lab:~$ kill 432
-bash: kill: (432) - Operation not permitted
labuser@m41-lab:~$ echo $?
1
```

실행 계정은 그 프로세스가 만든 파일의 소유자도 정합니다. `root`로 띄운 프로그램이 만든 로그에는 `labuser`가 기록을 덧붙이지 못합니다. 서비스를 한 번 `sudo`로 잘못 실행한 뒤 원래 계정으로는 실패하는 원인이 됩니다.

```text
labuser@m41-lab2:/srv/practice$ sudo sh -c 'echo started > /srv/practice/app.log'; ls -l app.log
-rw-r--r-- 1 root root 8 Dec 23 17:37 app.log
labuser@m41-lab2:/srv/practice$ echo x >> app.log
-bash: app.log: Permission denied
```

### sudo를 써야 하는 범위

시스템이 소유한 것을 바꿀 때와 다른 계정의 시점으로 확인할 때만 씁니다.

| sudo를 쓴 작업 | 이유 |
|---|---|
| `/srv/practice` 만들기와 `chown` | `/srv`가 `root` 소유 |
| 계정, 그룹, 암호 설정 | 계정 정보 파일은 `root`만 수정 |
| `shared`의 `chown root:devteam`, `chmod 2770` | 그룹 변경과, `root` 소유가 된 디렉토리의 권한 변경 |
| `sudo -u 계정 ...` | 다른 계정의 접근 결과 확인 |
| `sudo sleep`, `sudo kill` | 실행 계정 비교 실험과 정리 |

삭제 실험과 거부 3종의 재현, 복구는 `sudo` 없이 일반 계정으로 했습니다. 실행 거부에서 `sudo`로 실행한 것은 메시지를 비교하기 위해서입니다. `scripts/check.sh`의 4번 항목은 두 `sleep`의 계정과 `kill` 거부를 검사합니다.

**이렇게 정한 이유.** `root`로 계속 작업하지 않고 필요한 명령에만 `sudo`를 붙였습니다. 관리자 권한이 필요한 지점이 명령에 드러나고, 나머지 작업은 권한 검사의 보호를 받습니다.

### sudo가 끝나는 지점

`sudo`의 권한은 바로 뒤의 **명령 하나와 그 명령이 실행하는 것**에만 적용되고, 셸은 `labuser` 그대로입니다. `>`로 파일을 여는 것은 `echo`가 아니라 셸이라서, 앞에 `sudo`를 붙여도 거부됩니다. 파일을 여는 프로그램(`tee`) 앞에 붙여야 합니다.

```text
labuser@m41-lab2:/srv/practice$ sudo echo hi > /srv/ops.txt
-bash: /srv/ops.txt: Permission denied
labuser@m41-lab2:/srv/practice$ echo hi | sudo tee /srv/ops.txt
hi
```

### sudo 권한도 필요한 만큼만

`labuser`는 `(ALL : ALL) ALL`, 곧 모든 명령이 허용된 상태입니다. `devuser`에게 로그 파일 읽기 명령 하나만 허용하는 규칙을 만들자, 다른 명령은 `Sorry, user devuser is not allowed to execute '/usr/bin/cat /etc/shadow' as root on m41-lab.`로 거부되고 기록에도 남았습니다([기록](docs/extra.md#sudo-권한도-필요한-만큼만)).

**한계와 바꾸면.** `(ALL : ALL) ALL`인 계정은 자기 암호만으로 `root`가 되므로 그 계정 자체를 보호해야 합니다. 명령을 좁게 허용해도 그 명령이 다른 명령을 실행할 수 있는 프로그램(편집기 등)이면 `root` 셸까지 열릴 수 있습니다. 모든 작업을 `root`로 하면 권한 거부가 생기지 않아 삭제 실험의 두 결과가 같아집니다([root](docs/extra.md#root로-작업하면-위험한-이유)).

## 추가 확인

필수 요구 사항 밖에서 확인한 것입니다. 삭제를 막는 일과 바로 이어지는 777과 sticky bit는 아래에 두었고, 나머지는 [docs/extra.md](docs/extra.md)에 기록과 함께 있습니다.

| 확인한 것 | 결과 | 기록 |
| --- | --- | --- |
| umask와 `chmod` | umask 022면 새 파일이 644, 002면 664 | [umask와 chmod](docs/extra.md#umask와-chmod) |
| setgid | 켜기 전에 만든 파일의 그룹은 `devuser`, 켠 뒤에는 `devteam` | [setgid](docs/extra.md#setgid) |
| root | 000 파일을 읽고 w 없는 디렉토리의 파일도 삭제 | [root](docs/extra.md#root로-작업하면-위험한-이유) |
| ACL | `guestuser`에게 파일 하나만 읽게 허용 | [ACL](docs/extra.md#acl) |
| 두 번째 팀과 100명 | 구성원이 102명이 되어도 `shared`의 설정은 같음 | [규모가 커지면](docs/extra.md#규모가-커지면-두-번째-팀과-100명) |

### 777 권한이 위험한 이유

777은 누구에게나 w와 x를 줍니다. `devuser`가 읽기 전용(444)으로 만든 결과 파일을 `guestuser`가 지웠습니다. 파일의 읽기 전용 설정은 삭제를 막지 못합니다.

```text
labuser@m41-lab:/srv/practice$ mkdir /srv/practice/open-demo; chmod 777 /srv/practice/open-demo
labuser@m41-lab:/srv/practice$ sudo -u devuser sh -c 'echo "devuser result" > /srv/practice/open-demo/result.txt'
labuser@m41-lab:/srv/practice$ sudo -u devuser chmod 444 /srv/practice/open-demo/result.txt
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice/open-demo; ls -l /srv/practice/open-demo
drwxrwxrwx 2 labuser labuser 4096 Dec 23 08:44 /srv/practice/open-demo
total 4
-r--r--r-- 1 devuser devuser 15 Dec 23 08:44 result.txt
labuser@m41-lab:/srv/practice$ sudo -u guestuser rm -f /srv/practice/open-demo/result.txt; echo $?
0
labuser@m41-lab:/srv/practice$ ls -A /srv/practice/open-demo
```

마지막 `ls -A`는 아무것도 출력하지 않았습니다. 파일이 없어졌다는 뜻입니다.

대책은 필요한 계정에만 w를 주는 것(예: 2770)이고, 여럿이 함께 써야 하면 sticky bit를 켭니다.

### sticky bit

디렉토리에 sticky bit를 켜면, w 권한이 있어도 파일 소유자, 디렉토리 소유자, `root`만 그 파일을 지우거나 이름을 바꿀 수 있습니다. `ls -ld`의 마지막 자리가 `t`로 표시됩니다. 모두가 쓰는 `/tmp`가 대표적인 사용처입니다.

```text
labuser@m41-lab:/srv/practice$ chmod 1777 /srv/practice/open-demo; ls -ld /srv/practice/open-demo
drwxrwxrwt 2 labuser labuser 4096 Dec 23 08:44 /srv/practice/open-demo
labuser@m41-lab:/srv/practice$ sudo -u devuser sh -c 'echo "devuser result" > /srv/practice/open-demo/result.txt'
labuser@m41-lab:/srv/practice$ sudo -u devuser chmod 444 /srv/practice/open-demo/result.txt
labuser@m41-lab:/srv/practice$ sudo -u guestuser rm -f /srv/practice/open-demo/result.txt; echo $?
rm: cannot remove '/srv/practice/open-demo/result.txt': Operation not permitted
1
labuser@m41-lab:/srv/practice$ ls -l /srv/practice/open-demo
total 4
-r--r--r-- 1 devuser devuser 15 Dec 23 08:44 result.txt
```

같은 팀 안에서도 필요합니다. 2770에서는 `devuser2`가 `devuser`의 444 파일을 지웠고, 3770에서는 거부됩니다. 막는 것은 삭제와 이름 바꾸기라서, 이 실습에서는 `memo.txt`(664)의 내용을 함께 고칠 수 있었습니다. 커널 설정 `fs.protected_regular`가 2인 서버(Ubuntu 22.04의 기본값)에서는 sticky 디렉토리 안의 남의 파일에 `>>`로 덧붙이는 것도 `Permission denied`가 됩니다. 기타에 x가 없으면 `t` 대신 대문자 `T`로 표시됩니다.

```text
labuser@m41-lab2:/srv/practice$ ls -ld /srv/practice/shared
drwxrws--- 2 root devteam 4096 Dec 23 17:37 /srv/practice/shared
labuser@m41-lab2:/srv/practice$ sudo -u devuser sh -c 'cd /srv/practice/shared; echo "devuser result" > result.txt; chmod 444 result.txt'
labuser@m41-lab2:/srv/practice$ sudo -u devuser2 rm -f /srv/practice/shared/result.txt; echo $?
0
labuser@m41-lab2:/srv/practice$ sudo chmod 3770 /srv/practice/shared; ls -ld /srv/practice/shared
drwxrws--T 2 root devteam 4096 Dec 23 17:37 /srv/practice/shared
labuser@m41-lab2:/srv/practice$ sudo -u devuser sh -c 'cd /srv/practice/shared; echo "devuser result" > result.txt; chmod 444 result.txt'
labuser@m41-lab2:/srv/practice$ sudo -u devuser2 rm -f /srv/practice/shared/result.txt; echo $?
rm: cannot remove '/srv/practice/shared/result.txt': Operation not permitted
1
labuser@m41-lab2:/srv/practice$ sudo -u devuser2 sh -c 'echo "line by devuser2" >> /srv/practice/shared/memo.txt'; echo $?
0
```

이 저장소의 `shared`는 요구 사항대로 구성원이 함께 쓰고 정리하는 곳이라 2770으로 두었습니다. 서로의 결과를 지우면 안 되는 팀이면 3770이 맞습니다.
