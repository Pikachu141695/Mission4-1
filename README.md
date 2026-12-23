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

## 실습 환경

- 실습 서버: Docker 컨테이너 1대(`m41-lab`)
- 이미지: `labbase:22.04` (`ubuntu:22.04`에 sudo, procps, acl 등의 패키지를 미리 넣은 이미지)
- 컨테이너 옵션: `--init --cap-add NET_ADMIN`, 포트 20022와 15034 매핑, `tail -f /dev/null`로 종료되지 않게 유지
- 운영체제: Ubuntu 22.04.5 LTS. 컨테이너라서 `systemctl`은 동작하지 않습니다.
- 작업 계정: `labuser`(sudo 그룹). 컨테이너의 첫 계정은 `root`라서 일반 계정을 만든 뒤 그 계정으로 작업했습니다.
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

**한계와 규모.** 소유자 1명, 그룹 1개, 나머지라는 구분으로는 "이 계정 하나만 추가" 같은 요구를 표현할 수 없습니다. 이때는 [ACL](#acl)을 씁니다. 또 `root`는 r과 w 검사를 건너뜁니다.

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

**이렇게 정한 이유.**

- 소유자를 `root`로: 특정 개인이 소유자 권한을 갖지 않고, 접근 범위가 `devteam` 구성원인지로만 정해집니다. 사람이 바뀌면 디렉토리는 두고 그룹 구성원만 바꿉니다.
- setgid(2): 구성원이 만든 파일의 그룹이 `devteam`이 되어, 다른 구성원에게도 그룹 자리(`rw-`)가 적용됩니다.
- 기타 0: 2775였다면 그룹 밖 계정이 목록과 내용을 읽습니다(위 결과). 777이었다면 남의 파일까지 지웁니다([777](#777-권한이-위험한-이유)).

**한계와 규모.** 구성원끼리는 서로의 파일을 지울 수 있습니다(디렉토리에 w가 있음). 막으려면 sticky bit를 더해 3770으로 합니다. 새 파일이 664인 것은 만든 계정의 umask가 0002이기 때문이고, umask가 022인 계정이 만들면 644가 되어 다른 구성원이 내용을 고칠 수 없습니다. 팀이 여러 개이거나 읽기만 하는 구성원이 있으면 ACL이 필요합니다.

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

## 추가 확인

### umask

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

### setgid

디렉토리에 setgid를 켜면, 안에 새로 만든 파일이 만든 사람의 기본 그룹이 아니라 디렉토리의 그룹을 가집니다.

```text
labuser@m41-lab:/srv/practice$ sudo install -d -o root -g devteam -m 0770 /srv/practice/sgid-demo
labuser@m41-lab:/srv/practice$ sudo -u devuser touch /srv/practice/sgid-demo/without-setgid.txt
labuser@m41-lab:/srv/practice$ sudo chmod g+s /srv/practice/sgid-demo
labuser@m41-lab:/srv/practice$ sudo -u devuser touch /srv/practice/sgid-demo/with-setgid.txt
labuser@m41-lab:/srv/practice$ sudo ls -l /srv/practice/sgid-demo
total 0
-rw-rw-r-- 1 devuser devteam 0 Dec 23 08:44 with-setgid.txt
-rw-rw-r-- 1 devuser devuser 0 Dec 23 08:44 without-setgid.txt
```

켜기 전 파일은 `devuser devuser`, 켠 뒤 파일은 `devuser devteam`입니다.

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

```text
user::rw-
user:guestuser:---
group::r--
mask::r--
other::r--
```

ACL은 필수 요구 사항이 아니며, 확인 뒤 실습 디렉토리를 지웠습니다.
