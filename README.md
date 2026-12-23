# Mission4-1: 아무나 내 문서를 삭제하지 못하게 하기

리눅스 서버에서 사용자와 그룹을 만들고, 파일과 디렉토리의 권한을 바꿔 가며 서버가 누구에게 무엇을 허용하는지 확인한 기록입니다. 핵심 결론은 하나입니다. **파일을 지울 수 있는지는 파일의 권한이 아니라 그 파일이 들어 있는 디렉토리의 권한(w와 x, 그리고 sticky bit)이 정합니다.**

## 문서 구성

| 파일 | 내용 |
|---|---|
| [docs/checklist.md](docs/checklist.md) | 산출물 1: 점검 체크리스트, 삭제 실험, rwx 대응표, 공유 디렉토리, 프로세스 실행 계정 |
| [docs/failure-recovery.md](docs/failure-recovery.md) | 산출물 2: 읽기, 실행, 진입 거부의 재현과 복구, 원인 구분 절차 |
| [docs/bonus.md](docs/bonus.md) | 보너스: 계정별 접근 범위 표 |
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

새 `ubuntu:22.04` 컨테이너에서 처음부터 만드는 순서입니다. 저장소 폴더에서 시작합니다.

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

## 요구 사항과 증거

| 요구 사항 | 위치 | 결정적인 출력 |
|---|---|---|
| `/srv/practice`를 sudo로 만들고 소유자 변경 | [체크리스트 4장](docs/checklist.md#4-실습-디렉토리-만들기) | `drwxr-xr-x 2 labuser labuser 4096 Dec 23 08:43 /srv/practice` |
| `devuser`, `guestuser`, `devteam` 생성과 `id` 확인 | [체크리스트 2장](docs/checklist.md#2-계정과-그룹) | `uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)` |
| 계정 전환 뒤 `whoami` | [체크리스트 3장](docs/checklist.md#3-계정-전환과-실행-주체-확인) | `devuser`, `guestuser` |
| 444 파일 삭제 1차 | [체크리스트 5장](docs/checklist.md#5-읽기-전용-파일-삭제-실험) | `ls: cannot access 'report.txt': No such file or directory` |
| 444 파일 삭제 2차 (디렉토리 w 제거) | [체크리스트 5장](docs/checklist.md#5-읽기-전용-파일-삭제-실험) | `rm: cannot remove 'report.txt': Permission denied` |
| 결과가 달랐던 이유 (파일 권한과 디렉토리 권한) | [결과가 달랐던 이유](docs/checklist.md#두-시도의-결과가-달랐던-이유) | 2차 때의 디렉토리 `dr-xr-xr-x`, 파일 `-r--r--r--` (1차 때 디렉토리는 `drwxr-xr-x`) |
| rwx 대응표 (파일, 디렉토리, 숫자 표기) | [체크리스트 6장](docs/checklist.md#6-rwx-권한-대응표) | `444 -r--r--r-- f.sh`, `555 dr-xr-xr-x d` |
| 공유 디렉토리: devuser 읽기와 쓰기 | [체크리스트 7장](docs/checklist.md#7-공유-디렉토리-그룹-경계) | `-rw-rw-r-- 1 devuser devteam 53 Dec 23 08:43 memo.txt` |
| 공유 디렉토리: guestuser 거부 | [체크리스트 7장](docs/checklist.md#7-공유-디렉토리-그룹-경계) | `touch: cannot touch '/srv/practice/shared/guest.txt': Permission denied` |
| 읽기 거부 재현과 복구 | [거부 기록 1장](docs/failure-recovery.md#1-읽기-거부) | `cat: notes.txt: Permission denied` |
| 실행 거부와 종료 코드 | [거부 기록 2장](docs/failure-recovery.md#2-실행-거부) | `-bash: ./run.sh: Permission denied` 126, `sudo: ./run.sh: command not found` 1 |
| 디렉토리 진입 거부 | [거부 기록 3장](docs/failure-recovery.md#3-디렉토리-진입-거부) | `-bash: cd: box: Permission denied` |
| 같은 메시지의 원인 구분 | [거부 기록 4장](docs/failure-recovery.md#4-같은-문구-다른-원인) | `namei -l`의 `data.txt - Permission denied` |
| 자기 계정과 sudo 프로세스의 실행 계정 | [체크리스트 8장](docs/checklist.md#8-프로세스-실행-계정) | `labuser                  428 sleep`, `root                     432 sleep` |
| sudo로 띄운 sleep의 kill 거부 | [체크리스트 8장](docs/checklist.md#8-프로세스-실행-계정) | `-bash: kill: (432) - Operation not permitted` |
| 일반 계정으로 작업하고 필요할 때만 sudo 사용 | [sudo를 써야 하는 범위](#sudo를-써야-하는-범위) | `uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)` |
| 규모가 커질 때 (팀 추가, 100명) | [규모가 커지면](#규모가-커지면-두-번째-팀과-100명) | `drwxrws--- 2 root opsteam 4096 Dec 23 17:37 /srv/practice/shared-ops` |
| 3열 점검 체크리스트 | [체크리스트 1장](docs/checklist.md#1-점검-체크리스트) | 항목, 확인 명령어, 결과 |
| 보너스: 계정별 접근 범위 표 | [bonus.md](docs/bonus.md) | `touch: cannot touch '/srv/practice/by_devuser.txt': Permission denied` |
| Ubuntu 22.04, `--cap-add NET_ADMIN`, 포트 매핑 | [실습 환경](#실습-환경) | `CapAdd=[CAP_NET_ADMIN] Init=true` |

## 목표 1. 계정 전환과 실행 주체 확인

> 사용자와 그룹을 만들고 계정을 전환한 뒤, 지금 명령어를 실행하는 주체를 확인할 수 있다.

**정의.** 계정은 이름과 번호(UID)를 가진 사용 주체이고, 그룹은 계정을 묶는 단위(GID)입니다. 커널은 이름이 아니라 번호로 판단합니다. "지금 명령어를 실행하는 주체"는 그 명령을 실행하는 프로세스가 가진 UID, GID, 그룹 목록입니다.

**확인.** `whoami`는 계정 이름, `id`는 번호와 그룹, `getent group`은 그룹 구성원을 보여 줍니다. 같은 셸에서도 `sudo`를 붙이면 그 명령의 주체가 바뀝니다.

```text
labuser@m41-lab:~$ whoami
labuser
labuser@m41-lab:~$ sudo whoami
root
labuser@m41-lab:~$ sudo -u devuser whoami
devuser
```

**저장소에서.** `scripts/setup.sh`가 `groupadd`, `useradd`, `usermod -aG`로 계정을 만들고, `scripts/check.sh`의 1번 항목이 `id -nG`로 소속을 검사합니다.

**이렇게 정한 이유.**

- `useradd -G devteam`으로 `devteam`을 추가 그룹으로 넣었습니다. 기본 그룹은 개인 그룹 그대로라서, 공유 디렉토리 밖에서 만든 파일은 팀 그룹이 되지 않습니다.
- 계정 전환은 `su - 계정`을 썼습니다. `-`가 있으면 그 계정으로 새로 로그인한 것과 같은 환경(홈 디렉토리, 그룹 목록)이 됩니다.
- 그룹을 계정보다 먼저 만들었습니다. 없는 그룹을 `useradd -G`에 적으면 계정 생성이 실패합니다.
- 이미 있는 계정을 그룹에 넣을 때는 `usermod -aG`를 씁니다. `-a`를 빼면 적지 않은 추가 그룹에서 모두 빠집니다([확인](#규모가-커지면-두-번째-팀과-100명)).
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

> 파일과 디렉토리에서 rwx 세 자리가 각각 무엇을 결정하는지 구분할 수 있다.

**정의.** 권한은 소유자, 그룹, 기타 세 부류마다 r(4), w(2), x(1) 세 칸입니다. 같은 글자라도 파일과 디렉토리에서 뜻이 다릅니다.

| 권한 | 파일 | 디렉토리 |
|---|---|---|
| r | 내용 읽기 | 안의 이름 목록 읽기 |
| w | 내용 바꾸기 | 이름 만들기, 바꾸기, 지우기 (x 필요) |
| x | 실행하기 | 들어가기, 안의 이름에 접근하기 |

디렉토리는 방 이름을 적어 둔 장부에 비유할 수 있습니다. r은 장부 읽기, w는 장부 고치기, x는 방으로 들어가는 것입니다.

### 두 번의 삭제 결과가 달랐던 이유

444 파일은 디렉토리가 755일 때는 지워졌고, 555일 때는 `Permission denied`로 남았습니다. 삭제는 파일 내용을 고치는 일이 아니라 디렉토리의 이름 목록에서 한 줄을 빼는 일이라서, 커널은 파일이 아니라 **디렉토리의 w와 x**를 검사합니다. 파일 권한은 두 번 모두 444였으므로 결과를 바꾼 것은 디렉토리의 w입니다.

```text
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

**이렇게 정한 이유.** 거부를 만들 때는 `chmod u-r`처럼 한 칸만 바꾸는 기호 표기를, 상태를 통째로 정할 때는 `chmod 555`, `chmod 2770`처럼 숫자 표기를 썼습니다. 한 칸만 바꿔야 원인이 하나로 좁혀집니다.

**한계와 규모.** 소유자 1명, 그룹 1개, 나머지라는 구분으로는 "이 계정 하나만 추가" 같은 요구를 표현할 수 없습니다. 이때는 [ACL](#acl)을 씁니다. 또 `root`는 r과 w 검사, 디렉토리의 x 검사를 건너뜁니다.

**바꾸면.** 파일 권한을 000으로 해도 디렉토리에 w와 x가 있으면 삭제할 수 있습니다. 파일 내용을 지키려면 파일 권한을, 파일이 없어지지 않게 하려면 디렉토리 권한을 제한해야 합니다.

## 목표 3. 공유 디렉토리와 권한 세 자리

> 공유 디렉토리를 그룹 구성원만 쓰게 설정하고, 그룹에 속하지 않은 계정이 거부되는 것을 확인한 뒤 권한 값의 소유자, 그룹, 기타 세 자리 가운데 어느 자리가 거부를 만드는지 설명할 수 있다.

**정의.** `shared`의 2770은 특수 자리 2(setgid), 소유자 7, 그룹 7, 기타 0입니다. 커널은 접근하는 계정이 처음 해당하는 부류 하나만 적용합니다.

**저장소에서.** `scripts/setup.sh`의 `chown root:devteam`과 `chmod 2770`이 설정이고, `scripts/check.sh`의 2번 항목이 `devuser` 성공과 `guestuser` 거부를 검사합니다.

### 거부를 만드는 자리

`guestuser`는 소유자(`root`)도 `devteam` 구성원도 아니므로 **기타 자리의 0**이 거부를 만듭니다.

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

[ACL](#acl)이 있으면 그 항목이 기타 자리보다 먼저 적용됩니다.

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
- setgid(2): 구성원이 만든 파일의 그룹이 `devteam`이 되어, 다른 구성원에게도 그룹 자리(`rw-`)가 적용됩니다. 없으면 같은 팀인데도 서로의 파일을 고치지 못합니다([setgid](#setgid)).
- 권한은 소유자(또는 `root`)만 바꿀 수 있습니다. 소유자가 `root`라서 구성원이 `shared`를 777로 여는 일도 막힙니다. 결과는 `chmod: changing permissions of '/srv/practice/shared': Operation not permitted`입니다.
- 기타 0: 2775였다면 그룹 밖 계정이 목록과 내용을 읽습니다(위 결과). 777이었다면 남의 파일까지 지웁니다([777](#777-권한이-위험한-이유)).

**한계와 규모.** 구성원끼리는 서로의 파일을 지울 수 있습니다(디렉토리에 w가 있음). 막으려면 sticky bit를 더해 3770으로 합니다([비교](#sticky-bit)). 새 파일이 664인 것은 만든 계정의 umask가 0002이기 때문이고, umask가 022인 계정이 만들면 644가 되어 다른 구성원이 내용을 고칠 수 없습니다([umask와 chmod](#umask와-chmod)). 팀이나 인원이 늘어날 때는 [규모가 커지면](#규모가-커지면-두-번째-팀과-100명)에 정리했습니다.

**바꾸면.** 그룹 자리를 5로 바꾸면 구성원도 파일을 만들지 못합니다([확인](docs/checklist.md#거부를-만드는-자리)).

## 목표 4. 같은 거부 문구와 서로 다른 원인

> 같은 문구의 거부 메시지가 서로 다른 원인에서 나올 수 있다는 것을 이해한다.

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

`chmod u+x run.sh`로 복구한 뒤의 결과입니다.

```text
labuser@m41-lab:/srv/practice$ chmod u+x run.sh; ls -l run.sh
-rwxrw-r-- 1 labuser labuser 19 Dec 23 08:44 run.sh
labuser@m41-lab:/srv/practice$ ./run.sh
labuser
labuser@m41-lab:/srv/practice$ echo $?
0
```

**저장소에서.** 구분에 쓴 명령과 순서는 [거부 기록 4장](docs/failure-recovery.md#4-같은-문구-다른-원인)에 있고, `scripts/check.sh`의 `deny` 함수는 실패했다는 것만이 아니라 거부 문구까지 확인합니다.

**이렇게 정한 이유.** 먼저 `ls -l`로 파일 정보를 읽을 수 있는지 보고, 안 되면 `namei -l`로 경로를 한 칸씩 봅니다. 추측으로 `chmod`를 하면 필요 없는 권한까지 열 수 있습니다. 전체 순서는 [점검 절차](docs/failure-recovery.md#점검-절차)에 있습니다.

**한계와 규모.** 세 자리 권한 밖에도 원인이 있습니다. ACL(`ls -l`의 `+`)과 로그인 뒤에 바뀐 그룹 소속은 이 저장소에서 확인했고, sticky bit는 문구가 `Operation not permitted`로 다릅니다. AppArmor 같은 보안 모듈도 거부를 만들 수 있지만 재현하지 않았습니다.

**바꾸면.** 거부를 낸 것이 사람이 아니라 서비스라면, 먼저 `ps`로 실행 계정을 확인하고 그 계정을 기준으로 같은 절차를 따라야 합니다.

## 목표 5. 프로세스 실행 계정과 sudo 범위

> 실행 중인 프로세스의 계정 권한을 확인해야 하는 이유와 sudo 를 써야 하는 범위를 설명할 수 있다.

**정의.** 프로세스는 실행 중인 프로그램이고, 실행 계정의 UID로 권한 검사를 받습니다. `sudo`는 `/etc/sudoers`에서 허용한 명령을 다른 계정(기본은 `root`)의 권한으로 실행합니다.

### 실행 계정을 확인해야 하는 이유

프로세스가 무엇을 읽고 지울 수 있는지는 프로그램 이름이 아니라 실행 계정이 정합니다. `root`로 도는 서비스에 실수나 취약점이 있으면 서버의 거의 모든 파일이 영향을 받습니다. 같은 `sleep`도 띄운 방법에 따라 계정이 다르고, `root`의 것은 일반 계정이 종료하지 못합니다.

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

`labuser`는 모든 명령이 허용된 상태입니다.

```text
labuser@m41-lab:/srv/practice$ sudo -l
Matching Defaults entries for labuser on m41-lab:
    env_reset, mail_badpass, secure_path=/usr/local/sbin\:/usr/local/bin\:/usr/sbin\:/usr/bin\:/sbin\:/bin\:/snap/bin, use_pty

User labuser may run the following commands on m41-lab:
    (ALL : ALL) ALL
```

`devuser`는 처음에 `sudo`를 쓸 수 없었습니다.

```text
devuser@m41-lab:~$ sudo ls /root
[sudo] password for devuser: 
devuser is not in the sudoers file.  This incident will be reported.
devuser@m41-lab:~$ echo $?
1
```

`devuser`에게 로그 파일 읽기 명령 하나만 허용하는 규칙을 만들고 문법을 검사했습니다.

```text
labuser@m41-lab:/srv/practice$ echo 'devuser ALL=(root) /usr/bin/cat /var/log/sudo.log' | sudo tee -a /etc/sudoers.d/m41-demo
devuser ALL=(root) /usr/bin/cat /var/log/sudo.log
labuser@m41-lab:/srv/practice$ sudo chmod 440 /etc/sudoers.d/m41-demo
labuser@m41-lab:/srv/practice$ sudo visudo -cf /etc/sudoers.d/m41-demo
/etc/sudoers.d/m41-demo: parsed OK
```

허용한 명령 밖의 시도는 거부됩니다.

```text
User devuser may run the following commands on m41-lab:
    (root) /usr/bin/cat /var/log/sudo.log
devuser@m41-lab:~$ sudo cat /etc/shadow
Sorry, user devuser is not allowed to execute '/usr/bin/cat /etc/shadow' as root on m41-lab.
```

규칙 파일에 `logfile`을 지정해 두어 `sudo` 사용 기록이 남았고, 거부된 시도도 기록됐습니다. 확인 뒤 규칙과 로그 파일은 지웠습니다.

```text
Dec 23 08:44:54 : devuser : command not allowed ; TTY=pts/1 ; PWD=/home/devuser
    ; USER=root ; COMMAND=/usr/bin/cat /etc/shadow
Dec 23 08:44:54 : devuser : TTY=pts/1 ; PWD=/home/devuser ; USER=root ;
    COMMAND=/usr/bin/cat /var/log/sudo.log
```

**한계와 바꾸면.** `(ALL : ALL) ALL`인 계정은 자기 암호만으로 `root`가 되므로 그 계정 자체를 보호해야 합니다. 명령을 좁게 허용해도 그 명령이 다른 명령을 실행할 수 있는 프로그램(편집기 등)이면 `root` 셸까지 열릴 수 있습니다. 모든 작업을 `root`로 하면 권한 거부가 생기지 않아 삭제 실험의 두 결과가 같아집니다([root](#root로-작업하면-위험한-이유)).

## 규모가 커지면: 두 번째 팀과 100명

| 바뀌는 조건 | 방법 | 이유 |
|---|---|---|
| 팀이 하나 더 생김 | 그룹(`opsteam`)과 디렉토리(`shared-ops`)를 따로 추가 | 디렉토리의 그룹 자리는 하나뿐. 기존 `shared`는 그대로 |
| 다른 팀에 읽기만 허용 | ACL로 `g:opsteam:rx` 추가 | 기타 자리를 5로 열면 `guestuser`까지 읽음 |
| 사용자가 100명 늘어남 | 계정을 `devteam`에 추가 | 디렉토리 권한은 바꿀 것이 없음 |
| 한 명이 팀을 떠남 | `gpasswd -d 계정 devteam` | 파일마다 고치지 않고 소속만 제거. 로그인해 있던 셸은 끝내야 적용 |

두 팀은 서로의 디렉토리에 쓰지 못합니다.

```text
labuser@m41-lab2:/srv/practice$ ls -ld /srv/practice/shared /srv/practice/shared-ops
drwxrws--- 2 root devteam 4096 Dec 23 17:37 /srv/practice/shared
drwxrws--- 2 root opsteam 4096 Dec 23 17:37 /srv/practice/shared-ops
labuser@m41-lab2:/srv/practice$ sudo -u opsuser touch /srv/practice/shared/x.txt
touch: cannot touch '/srv/practice/shared/x.txt': Permission denied
labuser@m41-lab2:/srv/practice$ sudo -u devuser touch /srv/practice/shared-ops/x.txt
touch: cannot touch '/srv/practice/shared-ops/x.txt': Permission denied
```

ACL을 더하면 `opsteam`은 `shared`를 읽기만 합니다. `d:`는 앞으로 만들 파일에 물려줄 기본값입니다.

```text
labuser@m41-lab2:/srv/practice$ sudo setfacl -m g:opsteam:rx,d:g:opsteam:rx /srv/practice/shared; ls -ld /srv/practice/shared
drwxrws---+ 2 root devteam 4096 Dec 23 17:37 /srv/practice/shared
labuser@m41-lab2:/srv/practice$ sudo -u opsuser cat /srv/practice/shared/memo.txt
memo written by devuser
line by devuser2
labuser@m41-lab2:/srv/practice$ sudo -u opsuser touch /srv/practice/shared/x.txt
touch: cannot touch '/srv/practice/shared/x.txt': Permission denied
```

계정 100개를 더 넣어 구성원이 102명이 되어도 `shared`의 설정은 같고, 소속에서 뺀 계정은 바로 거부됩니다(`sudo -u`는 실행할 때마다 그룹 목록을 새로 읽습니다).

```text
labuser@m41-lab2:/srv/practice$ sudo sh -c 'for i in $(seq -w 1 100); do useradd -G devteam user$i; done'
labuser@m41-lab2:/srv/practice$ getent group devteam | cut -d: -f4 | tr ',' '\n' | wc -l
102
labuser@m41-lab2:/srv/practice$ sudo -u user100 touch /srv/practice/shared/by_user100.txt; echo $?
0
labuser@m41-lab2:/srv/practice$ ls -ld /srv/practice/shared
drwxrws--- 2 root devteam 4096 Dec 23 17:38 /srv/practice/shared
labuser@m41-lab2:/srv/practice$ sudo gpasswd -d user100 devteam
Removing user user100 from group devteam
labuser@m41-lab2:/srv/practice$ sudo -u user100 ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
```

`-a` 없이 `usermod -G`를 쓰면 `devteam`에서 빠집니다. 인원이 많을수록 찾기 어려운 실수입니다.

```text
labuser@m41-lab2:/srv/practice$ sudo usermod -G opsteam user099; id user099
uid=1103(user099) gid=1105(user099) groups=1105(user099),1005(opsteam)
```

## 추가 확인

### umask와 chmod

umask는 새 파일과 디렉토리를 만들 때 끄는 권한 비트입니다. 보통 파일은 666, 디렉토리는 777에서 시작해 umask에 켜진 비트를 끕니다.

```text
labuser@m41-lab:~$ umask
0002
labuser@m41-lab:~$ sudo sh -c 'umask'
0022
```

```text
labuser@m41-lab:~$ mkdir /srv/practice/um; cd /srv/practice/um
labuser@m41-lab:/srv/practice/um$ (umask 022; touch a.txt; mkdir a.dir)
labuser@m41-lab:/srv/practice/um$ (umask 002; touch b.txt; mkdir b.dir)
labuser@m41-lab:/srv/practice/um$ (umask 077; touch c.txt; mkdir c.dir)
labuser@m41-lab:/srv/practice/um$ stat -c '%a %A %n' a.* b.* c.*
755 drwxr-xr-x a.dir
644 -rw-r--r-- a.txt
775 drwxrwxr-x b.dir
664 -rw-rw-r-- b.txt
700 drwx------ c.dir
600 -rw------- c.txt
labuser@m41-lab:/srv/practice/um$ cd /srv/practice; rm -r um
```

파일과 디렉토리는 022에서 644와 755, 002에서 664와 775, 077에서 600과 700이 됩니다. `labuser`의 umask가 0002라서 `run.sh`와 `box`는 처음에 664와 775로 만들어졌습니다. 민감한 파일을 만들 때는 077처럼 좁게 정합니다.

| 구분 | umask | chmod |
|---|---|---|
| 대상 | 앞으로 만들 파일 | 이미 있는 파일 |
| 숫자의 뜻 | **끌** 비트 (022: 그룹과 기타의 w를 끔) | **켤** 비트 전체 (644: 그대로 설정) |
| 적용 범위 | 그 셸과 셸이 실행한 프로세스 | 지정한 파일, 누가 접근하든 |

umask를 077로 바꿔도 이미 있던 `a.txt`는 664 그대로이고, 숫자로 지정한 `chmod`는 umask와 관계없이 적은 값으로 바꿉니다.

```text
labuser@m41-lab2:/srv/practice$ umask; touch a.txt; umask 077; touch b.txt; stat -c "%a %n" a.txt b.txt
0002
664 a.txt
600 b.txt
labuser@m41-lab2:/srv/practice$ chmod 664 b.txt; umask; stat -c "%a %n" a.txt b.txt
0077
664 a.txt
664 b.txt
```

umask 022인 계정이 `shared`에 만든 파일은 그룹이 `devteam`이어도 그룹의 w가 없어 다른 구성원(`devuser2`)이 고치지 못합니다. 이미 만든 파일은 `chmod g+w`로 고치고, 앞으로 만들 파일은 umask를 002로 맞춥니다.

```text
labuser@m41-lab2:/srv/practice$ sudo -u devuser sh -c 'umask 022; echo v1 > /srv/practice/shared/u022.txt'
labuser@m41-lab2:/srv/practice$ sudo ls -l /srv/practice/shared/u022.txt
-rw-r--r-- 1 devuser devteam 3 Dec 23 17:37 /srv/practice/shared/u022.txt
labuser@m41-lab2:/srv/practice$ sudo -u devuser2 sh -c 'echo v2 >> /srv/practice/shared/u022.txt'
sh: 1: cannot create /srv/practice/shared/u022.txt: Permission denied
labuser@m41-lab2:/srv/practice$ sudo -u devuser chmod g+w /srv/practice/shared/u022.txt
labuser@m41-lab2:/srv/practice$ sudo -u devuser2 sh -c 'echo v2 >> /srv/practice/shared/u022.txt'; echo $?
0
```

### setgid

디렉토리에 setgid를 켜면, 안에 새로 만든 파일이 만든 사람의 기본 그룹이 아니라 디렉토리의 그룹을 가집니다.

```text
labuser@m41-lab2:/srv/practice$ sudo install -d -o root -g devteam -m 0770 /srv/practice/demo
labuser@m41-lab2:/srv/practice$ sudo -u devuser sh -c 'echo v1 > /srv/practice/demo/a.txt'
labuser@m41-lab2:/srv/practice$ sudo -u devuser2 sh -c 'echo v2 >> /srv/practice/demo/a.txt'
sh: 1: cannot create /srv/practice/demo/a.txt: Permission denied
labuser@m41-lab2:/srv/practice$ sudo chmod g+s /srv/practice/demo
labuser@m41-lab2:/srv/practice$ sudo -u devuser sh -c 'echo v1 > /srv/practice/demo/b.txt'
labuser@m41-lab2:/srv/practice$ sudo -u devuser2 sh -c 'echo v2 >> /srv/practice/demo/b.txt'; echo $?
0
labuser@m41-lab2:/srv/practice$ sudo ls -l /srv/practice/demo
total 8
-rw-rw-r-- 1 devuser devuser 3 Dec 23 17:37 a.txt
-rw-rw-r-- 1 devuser devteam 6 Dec 23 17:37 b.txt
```

`devuser`와 `devuser2`는 둘 다 `devteam`입니다. setgid가 없을 때 만든 `a.txt`는 그룹이 `devuser`라서 `devuser2`에게는 기타 자리(`r--`)가 적용되어 고치지 못합니다. 켠 뒤 만든 `b.txt`는 그룹이 `devteam`이라 고칠 수 있습니다. 이미 있던 `a.txt`의 그룹은 바뀌지 않으므로 `chgrp devteam a.txt`가 따로 필요합니다.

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

같은 팀 안에서도 필요합니다. 2770에서는 `devuser2`가 `devuser`의 444 파일을 지웠고, 3770에서는 거부됩니다. 삭제와 이름 바꾸기만 막으므로 `memo.txt`(664)의 내용은 함께 고칠 수 있습니다. 기타에 x가 없으면 `t` 대신 대문자 `T`로 표시됩니다.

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

### root로 작업하면 위험한 이유

`root`는 000 파일을 읽고, w가 없는 디렉토리의 파일도 지웁니다. 잘못 입력한 명령을 권한이 막아 주지 않습니다.

```text
labuser@m41-lab:/srv/practice$ mkdir /srv/practice/rootdemo; cd /srv/practice/rootdemo
labuser@m41-lab:/srv/practice/rootdemo$ echo "keep me" > keep.txt; echo "secret" > locked.txt
labuser@m41-lab:/srv/practice/rootdemo$ chmod 000 locked.txt; chmod 444 keep.txt; chmod 555 .
labuser@m41-lab:/srv/practice/rootdemo$ cat locked.txt
cat: locked.txt: Permission denied
labuser@m41-lab:/srv/practice/rootdemo$ sudo cat locked.txt
secret
labuser@m41-lab:/srv/practice/rootdemo$ rm -f keep.txt
rm: cannot remove 'keep.txt': Permission denied
labuser@m41-lab:/srv/practice/rootdemo$ sudo rm -f keep.txt; echo $?
0
labuser@m41-lab:/srv/practice/rootdemo$ ls -A
locked.txt
```

### ACL

ACL은 소유자, 그룹, 기타 밖의 특정 계정이나 그룹에 권한을 따로 주는 목록입니다. `setfacl`로 설정하고 `getfacl`로 읽습니다. 설정된 항목은 `ls -l`에 `+`로만 표시됩니다.

```text
labuser@m41-lab:/srv/practice/acl-demo$ sudo -u guestuser cat /srv/practice/acl-demo/notes.txt
cat: /srv/practice/acl-demo/notes.txt: Permission denied
labuser@m41-lab:/srv/practice/acl-demo$ setfacl -m u:guestuser:x .; setfacl -m u:guestuser:r notes.txt
labuser@m41-lab:/srv/practice/acl-demo$ ls -ld .; ls -l notes.txt
drwxr-x---+ 2 labuser labuser 4096 Dec 23 08:44 .
-rw-r-----+ 1 labuser labuser 14 Dec 23 08:44 notes.txt
```

`guestuser`는 이 파일 하나는 읽지만, 디렉토리에는 x만 받았으므로 목록은 읽지 못합니다.

```text
labuser@m41-lab:/srv/practice/acl-demo$ sudo -u guestuser cat /srv/practice/acl-demo/notes.txt
release notes
labuser@m41-lab:/srv/practice/acl-demo$ sudo -u guestuser ls /srv/practice/acl-demo
ls: cannot open directory '/srv/practice/acl-demo': Permission denied
```

기타에게 r이 있는 644여도, `guestuser` 이름의 항목(`---`)이 먼저 적용되어 거부됩니다.

```text
labuser@m41-lab:/srv/practice/acl-demo$ chmod 644 notes.txt; setfacl -m u:guestuser:--- notes.txt; ls -l notes.txt
-rw-r--r--+ 1 labuser labuser 14 Dec 23 08:44 notes.txt
labuser@m41-lab:/srv/practice/acl-demo$ sudo -u guestuser cat /srv/practice/acl-demo/notes.txt
cat: /srv/practice/acl-demo/notes.txt: Permission denied
```

ACL은 필수 요구 사항이 아니며, 확인 뒤 실습 디렉토리를 지웠습니다.
