# 계정과 권한 점검 체크리스트

점검 대상은 Docker 컨테이너 `m41-lab`(Ubuntu 22.04.5 LTS) 1대입니다. 작업 계정은 sudo를 쓸 수 있는 일반 계정 `labuser`이고, 실습에서 만든 계정은 `devuser`(devteam 소속)와 `guestuser`(소속 아님)입니다. 환경 설정은 [README의 실습 환경](../README.md#실습-환경)에 있습니다.

출력은 모두 실제 터미널 기록에서 옮긴 원문입니다. 암호 입력 줄에는 입력한 값이 표시되지 않습니다.

## 1. 점검 체크리스트

| 항목 | 확인 명령어 | 결과 |
|---|---|---|
| 서버 운영체제 | `grep PRETTY_NAME /etc/os-release` | `PRETTY_NAME="Ubuntu 22.04.5 LTS"` |
| 작업 계정 (일반 계정, sudo 가능) | `id labuser` | `uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)` |
| devuser의 그룹 소속 | `id devuser` | `uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)` |
| guestuser의 그룹 소속 | `id guestuser` | `uid=1002(guestuser) gid=1003(guestuser) groups=1003(guestuser)` |
| devteam의 구성원 | `getent group devteam` | `devteam:x:1001:devuser` |
| devuser로 계정 전환 | `su - devuser` 뒤 `whoami` | `devuser` |
| guestuser로 계정 전환 | `su - guestuser` 뒤 `whoami` | `guestuser` |
| 실습 디렉토리의 소유자와 권한 (755) | `ls -ld /srv/practice` | `drwxr-xr-x 4 labuser labuser 4096 Dec 23 08:45 /srv/practice` |
| 읽기 전용 파일 삭제 1차 (디렉토리 755) | `rm report.txt`, `ls -l report.txt` | 삭제됨: `ls: cannot access 'report.txt': No such file or directory` |
| 읽기 전용 파일 삭제 2차 (디렉토리 555) | `rm report.txt`, `ls -l report.txt` | 거부, 파일 남음: `rm: cannot remove 'report.txt': Permission denied` |
| 공유 디렉토리의 소유자와 권한 (2770, devuser로 전환 후) | `ls -ld /srv/practice/shared` | `drwxrws--- 2 root devteam 4096 Dec 23 08:44 /srv/practice/shared` |
| 공유 디렉토리 읽기 (devuser) | `cat /srv/practice/shared/memo.txt` | `memo written by devuser`<br>`second line added by devuser` |
| 공유 디렉토리 쓰기 (devuser) | `touch /srv/practice/shared/by_devuser.txt; ls -l /srv/practice/shared/by_devuser.txt` | `-rw-rw-r-- 1 devuser devteam 0 Dec 23 08:44 /srv/practice/shared/by_devuser.txt` |
| 공유 디렉토리 목록 거부 (guestuser) | `ls /srv/practice/shared` | `ls: cannot open directory '/srv/practice/shared': Permission denied` |
| 공유 디렉토리 쓰기 거부 (guestuser) | `touch /srv/practice/shared/guest.txt` | `touch: cannot touch '/srv/practice/shared/guest.txt': Permission denied` |
| 읽기 거부 대상의 복구 상태 (644) | `ls -l /srv/practice` | `-rw-r--r-- 1 labuser labuser   12 Dec 23 08:43 notes.txt` |
| 실행 거부 대상의 복구 상태 (764) | `ls -l /srv/practice`, `./run.sh` | `-rwxrw-r-- 1 labuser labuser   19 Dec 23 08:44 run.sh`, 실행 출력 `labuser` |
| 진입 거부 대상의 복구 상태 (775) | `ls -ld box` | `drwxrwxr-x 2 labuser labuser 4096 Dec 23 08:44 box` |
| 자기 계정으로 띄운 프로세스의 실행 계정 | `ps -eo user:20,pid,comm \| grep sleep` | `labuser                  428 sleep` |
| sudo로 띄운 프로세스의 실행 계정 | `ps -eo user:20,pid,comm \| grep sleep` | `root                     432 sleep` |
| 일반 계정의 root 프로세스 종료 시도 | `kill 432` | `-bash: kill: (432) - Operation not permitted` |

### 확인 명령어를 고른 이유

같은 것을 볼 수 있는 명령이 여럿이면, 권한 판단에 필요한 값이 빠지지 않고 다음 행동까지 정할 수 있는 쪽을 골랐습니다.

| 확인할 것 | 고른 명령어 | 고른 이유 | 다른 명령어로도 되는가 |
|---|---|---|---|
| 서버 운영체제 | `grep PRETTY_NAME /etc/os-release` | 버전이 적힌 한 줄만 나옴 | `cat /etc/os-release`도 됨. 필요 없는 줄까지 나옴 |
| 계정의 그룹 소속 | `id 계정` | 이름과 함께 커널이 판단에 쓰는 번호(UID, GID), 기본 그룹과 추가 그룹의 구분이 나옴 | `groups 계정`도 소속은 보여 줌. 번호가 없음 |
| 그룹의 구성원 | `getent group devteam` | 계정이 아니라 그룹 쪽에서 구성원을 봄. 서버가 설정한 계정 저장소를 모두 조회함 | `grep devteam /etc/group`도 여기서는 같은 결과. 계정을 중앙 서버에서 관리하면 파일에는 없을 수 있음 |
| 계정 전환 | `su - 계정` 뒤 `whoami` | 프롬프트 모양이 아니라 실제 실행 주체의 이름을 확인 | `id -un`도 같은 이름을 보여 줌 |
| 디렉토리의 소유자와 권한 | `ls -ld` | `-d`가 있어야 안의 목록이 아니라 디렉토리 자신이 나옴 | `stat -c '%a %A %U %G %n'`도 됨. 2770 같은 숫자가 바로 필요할 때 씀 |
| 삭제 결과 | `rm` 뒤 `ls -l 파일` | `rm`의 메시지만 보지 않고 파일이 남았는지 따로 확인 | `test -e 파일; echo $?`도 됨. 남은 파일의 권한은 안 보임 |
| 공유 디렉토리의 허용과 거부 | 그 계정으로 `cat`, `touch`, `ls` 실행 | 권한 값을 읽고 짐작하지 않고 실제로 되는지 확인 | `sudo -u 계정 명령`도 됨. 로그인 없이 명령 하나만 확인할 때 씀 |
| 거부 대상의 복구 상태 | `ls -l`, `ls -ld`, `./run.sh` | 권한 글자가 돌아온 것과 실제로 동작하는 것을 함께 확인 | `namei -l`도 됨. 경로 전체를 볼 때 씀 |
| 프로세스의 실행 계정 | `ps -eo user:20,pid,comm` | 필요한 세 열만 나오고 계정 이름이 잘리지 않음 | `ps aux`도 됨. 여덟 자가 넘는 이름은 잘림 |
| root 프로세스 종료 거부 | `kill PID` | 실행 계정이 다르면 막힌다는 것을 메시지로 확인 | `kill -0 PID`도 됨. 신호를 보내지 않고 보낼 수 있는지만 검사 |

대표로 소속 확인을 비교한 출력입니다. 둘 다 `devteam` 소속을 보여 주지만, 권한 문제에서 번호와 기본 그룹까지 확인할 수 있는 것은 `id`입니다.

```text
$ id devuser
uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)
$ groups devuser
devuser : devuser devteam
```

프로세스 확인에서는 차이가 더 큽니다. `guestuser`는 아홉 글자라서 `ps aux`에서는 `guestus+`로 잘립니다.

```text
$ ps aux | grep '[s]leep 300' | grep -v sudo
guestus+     351  0.0  0.0   2800  1676 ?        S    04:34   0:00 sleep 300
$ ps -eo user:20,pid,comm | grep sleep
guestuser                351 sleep
```

이 비교 출력은 2026-12-30에 `ubuntu:22.04` 새 컨테이너에서 `scripts/setup.sh`를 실행한 뒤 얻었습니다.

## 2. 계정과 그룹

`useradd`의 `-m`은 홈 디렉토리 생성, `-s /bin/bash`는 로그인 셸 지정, `-G devteam`은 추가 그룹 지정입니다. `su`로 전환할 때 필요해서 두 계정에 `passwd`로 암호를 정했습니다.

```text
labuser@m41-lab:~$ sudo groupadd devteam
labuser@m41-lab:~$ sudo useradd -m -s /bin/bash -G devteam devuser
labuser@m41-lab:~$ sudo useradd -m -s /bin/bash guestuser
labuser@m41-lab:~$ sudo passwd devuser
New password: 
Retype new password: 
passwd: password updated successfully
labuser@m41-lab:~$ sudo passwd guestuser
New password: 
Retype new password: 
passwd: password updated successfully
```

`id`로 계정의 소속을, `getent group`으로 그룹의 구성원을 확인했습니다.

```text
labuser@m41-lab:~$ id labuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
labuser@m41-lab:~$ id devuser
uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)
labuser@m41-lab:~$ id guestuser
uid=1002(guestuser) gid=1003(guestuser) groups=1003(guestuser)
labuser@m41-lab:~$ getent group devteam sudo
devteam:x:1001:devuser
sudo:x:27:labuser
```

- `gid=`는 기본 그룹입니다. 계정을 만들 때 같은 이름으로 자동 생성됩니다.
- `groups=`는 소속 그룹 전체입니다. `devuser`에는 `1001(devteam)`이 있고 `guestuser`에는 없습니다.
- 그룹을 먼저 만들었기 때문에 `devteam`이 GID 1001을 가졌고, `devuser`의 기본 그룹은 1002가 되었습니다.

## 3. 계정 전환과 실행 주체 확인

```text
labuser@m41-lab:~$ whoami
labuser
labuser@m41-lab:~$ su - devuser
Password: 
devuser@m41-lab:~$ whoami
devuser
devuser@m41-lab:~$ id
uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)
devuser@m41-lab:~$ umask
0002
devuser@m41-lab:~$ exit
logout
labuser@m41-lab:~$ su - guestuser
Password: 
guestuser@m41-lab:~$ whoami
guestuser
guestuser@m41-lab:~$ id
uid=1002(guestuser) gid=1003(guestuser) groups=1003(guestuser)
guestuser@m41-lab:~$ exit
logout
```

`sudo`와 `su`의 차이도 확인했습니다.

```text
labuser@m41-lab:~$ whoami
labuser
labuser@m41-lab:~$ sudo whoami
root
labuser@m41-lab:~$ sudo -u devuser whoami
devuser
labuser@m41-lab:~$ su devuser -c 'whoami; pwd'
Password: 
devuser
/home/labuser
labuser@m41-lab:~$ su - devuser -c 'whoami; pwd'
Password: 
devuser
/home/devuser
```

| 명령 | 실행 주체 | 특징 |
|---|---|---|
| `su - devuser` | `devuser`의 새 로그인 셸 | `devuser`의 암호 입력, 홈 디렉토리에서 시작 (`/home/devuser`) |
| `su devuser -c 'whoami; pwd'` | `devuser` | 현재 디렉토리를 유지 (`/home/labuser`) |
| `sudo whoami` | `root` | 명령 하나만 관리자 권한으로 실행 |
| `sudo -u devuser whoami` | `devuser` | 명령 하나만 다른 계정으로 실행 |

## 4. 실습 디렉토리 만들기

`/srv`는 `root` 소유(`drwxr-xr-x`)라서 일반 계정은 그 안에 아무것도 만들 수 없습니다. 그래서 `sudo mkdir`로 만든 뒤 `sudo chown`으로 소유자를 `labuser`로 바꿨습니다. 이후 이 안의 작업은 `sudo` 없이 합니다.

```text
labuser@m41-lab:~$ sudo mkdir /srv/practice
[sudo] password for labuser: 
labuser@m41-lab:~$ sudo chown labuser:labuser /srv/practice
labuser@m41-lab:~$ ls -ld /srv /srv/practice
drwxr-xr-x 1 root    root    4096 Dec 23 08:43 /srv
drwxr-xr-x 2 labuser labuser 4096 Dec 23 08:43 /srv/practice
```

## 5. 읽기 전용 파일 삭제 실험

| 시도 | 결과 |
|---|---|
| 실습 디렉토리에 읽기 전용 파일을 만들고 삭제해 본다 | 삭제됨. 확인 물음에 `y`, 종료 코드 0. 다시 조회하면 `ls: cannot access 'report.txt': No such file or directory` |
| 같은 이름의 읽기 전용 파일을 다시 만들고, 그 파일이 들어 있는 디렉토리의 쓰기 권한을 제거한 뒤 삭제해 본다 | 삭제되지 않음. `rm: cannot remove 'report.txt': Permission denied`, 종료 코드 1. `rm -f`도 같음. 파일과 내용이 남아 있음 |

두 시도 모두 일반 계정 `labuser`로 했습니다.

첫 번째 시도: 디렉토리 755, 파일 444

```text
labuser@m41-lab:~$ cd /srv/practice
labuser@m41-lab:/srv/practice$ echo "experiment result v1" > report.txt
labuser@m41-lab:/srv/practice$ chmod 444 report.txt
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice; ls -l report.txt
drwxr-xr-x 2 labuser labuser 4096 Dec 23 08:43 /srv/practice
-r--r--r-- 1 labuser labuser 21 Dec 23 08:43 report.txt
labuser@m41-lab:/srv/practice$ rm report.txt
rm: remove write-protected regular file 'report.txt'? y
labuser@m41-lab:/srv/practice$ echo $?
0
labuser@m41-lab:/srv/practice$ ls -l report.txt
ls: cannot access 'report.txt': No such file or directory
```

두 번째 시도: 디렉토리 555, 파일 444

```text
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
labuser@m41-lab:/srv/practice$ rm -f report.txt
rm: cannot remove 'report.txt': Permission denied
labuser@m41-lab:/srv/practice$ echo $?
1
labuser@m41-lab:/srv/practice$ ls -l report.txt
-r--r--r-- 1 labuser labuser 21 Dec 23 08:43 report.txt
labuser@m41-lab:/srv/practice$ cat report.txt
experiment result v1
```

디렉토리의 쓰기 권한을 되돌린 뒤 파일을 정리했습니다.

```text
labuser@m41-lab:/srv/practice$ chmod 755 /srv/practice
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice
drwxr-xr-x 2 labuser labuser 4096 Dec 23 08:43 /srv/practice
labuser@m41-lab:/srv/practice$ rm -f report.txt; echo $?
0
labuser@m41-lab:/srv/practice$ ls -l report.txt
ls: cannot access 'report.txt': No such file or directory
```

### 두 시도의 결과가 달랐던 이유

파일을 지울 수 있는지는 파일 자체의 권한이 아니라, **파일이 들어 있는 디렉토리의 권한**이 결정합니다.

- 디렉토리는 "파일 이름 → 파일 본체(inode: 권한, 크기, 저장 위치를 적어 둔 기록)"를 모아 둔 목록입니다. 삭제(`rm`)는 파일 내용을 고치는 일이 아니라 이 목록에서 이름 한 줄을 빼는 일입니다.
- 그래서 커널은 목록을 가진 쪽, 즉 디렉토리에 쓰기(w)와 진입(x) 권한이 있는지 검사합니다. 파일의 444는 삭제 검사에 쓰이지 않습니다.
- 두 시도에서 파일 권한은 444로 같았고 디렉토리 권한만 755에서 555로 달랐습니다. 첫 번째는 디렉토리에 w가 있어 삭제됐고, 두 번째는 w가 없어 거부됐습니다.
- `remove write-protected regular file` 물음은 `rm` 프로그램이 쓰기 금지 파일을 정말 지울지 확인하는 것이고, 권한 검사가 아닙니다. 두 시도 모두 `y`라고 답했지만 결과가 달랐고, `-f`로 물음을 건너뛰어도 디렉토리 권한은 넘어서지 못했습니다.

예외가 두 가지 있습니다. `root`는 디렉토리에 w가 없어도 삭제하고([root](extra.md#root로-작업하면-위험한-이유)), sticky bit가 켜진 디렉토리에서는 w가 있어도 남의 파일을 삭제할 수 없습니다([sticky bit](../README.md#sticky-bit)).

### 대조 실험: 파일 권한과 디렉토리 권한 바꿔 보기

디렉토리 555, 파일 644: 내용은 바꿀 수 있지만 삭제, 이름 바꾸기, 새 파일 만들기는 거부됩니다.

```text
labuser@m41-lab:/srv/practice$ mkdir ctrl
labuser@m41-lab:/srv/practice$ echo "v1" > ctrl/data.txt
labuser@m41-lab:/srv/practice$ chmod 644 ctrl/data.txt; chmod 555 ctrl
labuser@m41-lab:/srv/practice$ ls -ld ctrl; ls -l ctrl/data.txt
dr-xr-xr-x 2 labuser labuser 4096 Dec 23 08:43 ctrl
-rw-r--r-- 1 labuser labuser 3 Dec 23 08:43 ctrl/data.txt
labuser@m41-lab:/srv/practice$ echo "v2" >> ctrl/data.txt
labuser@m41-lab:/srv/practice$ cat ctrl/data.txt
v1
v2
labuser@m41-lab:/srv/practice$ rm -f ctrl/data.txt
rm: cannot remove 'ctrl/data.txt': Permission denied
labuser@m41-lab:/srv/practice$ mv ctrl/data.txt ctrl/old.txt
mv: cannot move 'ctrl/data.txt' to 'ctrl/old.txt': Permission denied
labuser@m41-lab:/srv/practice$ touch ctrl/new.txt
touch: cannot touch 'ctrl/new.txt': Permission denied
```

디렉토리 755, 파일 444: 내용은 바꿀 수 없지만 삭제는 됩니다.

```text
labuser@m41-lab:/srv/practice$ chmod 755 ctrl; chmod 444 ctrl/data.txt
labuser@m41-lab:/srv/practice$ ls -ld ctrl; ls -l ctrl/data.txt
drwxr-xr-x 2 labuser labuser 4096 Dec 23 08:43 ctrl
-r--r--r-- 1 labuser labuser 6 Dec 23 08:43 ctrl/data.txt
labuser@m41-lab:/srv/practice$ echo "v3" >> ctrl/data.txt
-bash: ctrl/data.txt: Permission denied
labuser@m41-lab:/srv/practice$ rm -f ctrl/data.txt; echo $?
0
labuser@m41-lab:/srv/practice$ ls -A ctrl; rmdir ctrl
```

마지막 `ls -A ctrl`의 출력이 비어 있는 것은 파일이 지워졌다는 뜻입니다.

| 디렉토리 | 파일 | 내용 덧붙이기 | 삭제 |
|---|---|---|---|
| 555 | 644 | 됨 | 거부 |
| 755 | 444 | 거부 | 됨 |

## 6. rwx 권한 대응표

| 대상 | r로 할 수 있던 것 | w로 할 수 있던 것 | x로 할 수 있던 것 | 숫자 표기 |
|---|---|---|---|---|
| 파일 | 내용 읽기 (`cat f.sh`) | 내용 바꾸기 (`echo '# added' >> f.sh`). 삭제와 이름 바꾸기는 파일의 w와 무관 | 프로그램으로 실행 (`./f.sh`). 셸 스크립트는 r도 필요 | 444 (`r--r--r--`), 555 (`r-xr-xr-x`), 400, 200, 100 |
| 디렉토리 | 안의 이름 목록 읽기 (`ls d`) | 안에서 만들기, 이름 바꾸기, 삭제 (x가 함께 있어야 함) | 안으로 들어가기 (`cd d`), 안의 이름으로 접근 (`cat d/a.txt`) | 555 (`r-xr-xr-x`), 755, 400, 100, 200, 300 |

숫자 표기는 r=4, w=2, x=1을 더한 값이고, 세 자리는 차례대로 소유자, 그룹, 기타입니다. 예: 764는 소유자 `rwx`(4+2+1), 그룹 `rw-`(4+2), 기타 `r--`(4)입니다.

아래는 권한을 바꿔 가며 확인한 결과입니다. `-`는 그 권한에서 시험하지 않은 동작입니다.

### 파일에서 확인한 결과

| 권한 | `cat f.sh` | `>> f.sh` | `./f.sh` |
|---|---|---|---|
| 400 | 됨 | 거부 | 거부 |
| 200 | 거부 | 됨 | 거부 |
| 100 | 거부 | - | 거부 (`/bin/bash`가 내용을 읽지 못함) |
| 444 | 됨 | 거부 | 거부 |
| 555 | - | 거부 | 됨 |

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 400 f.sh; stat -c '%a %A %n' f.sh
400 -r-------- f.sh
labuser@m41-lab:/srv/practice/rwx$ cat f.sh
#!/bin/bash
echo hello
labuser@m41-lab:/srv/practice/rwx$ echo '# added' >> f.sh
-bash: f.sh: Permission denied
labuser@m41-lab:/srv/practice/rwx$ ./f.sh
-bash: ./f.sh: Permission denied
```

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 200 f.sh; stat -c '%a %A %n' f.sh
200 --w------- f.sh
labuser@m41-lab:/srv/practice/rwx$ cat f.sh
cat: f.sh: Permission denied
labuser@m41-lab:/srv/practice/rwx$ echo '# added' >> f.sh; echo $?
0
labuser@m41-lab:/srv/practice/rwx$ ./f.sh
-bash: ./f.sh: Permission denied
```

x만 있는 100에서는 스크립트와 실행 파일(바이너리)의 결과가 다릅니다. 셸 스크립트는 `/bin/bash`가 파일을 읽어서 실행하므로 r이 필요하고, 컴파일된 프로그램(`/bin/true`의 복사본 `prog`)은 x만으로 실행됩니다.

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 100 f.sh; stat -c '%a %A %n' f.sh
100 ---x------ f.sh
labuser@m41-lab:/srv/practice/rwx$ cat f.sh
cat: f.sh: Permission denied
labuser@m41-lab:/srv/practice/rwx$ ./f.sh
/bin/bash: ./f.sh: Permission denied
labuser@m41-lab:/srv/practice/rwx$ cp /bin/true prog; chmod 100 prog; stat -c '%a %A %n' prog; ./prog; echo $?
100 ---x------ prog
0
```

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 444 f.sh; stat -c '%a %A %n' f.sh
444 -r--r--r-- f.sh
labuser@m41-lab:/srv/practice/rwx$ cat f.sh
#!/bin/bash
echo hello
# added
labuser@m41-lab:/srv/practice/rwx$ echo '# added' >> f.sh
-bash: f.sh: Permission denied
labuser@m41-lab:/srv/practice/rwx$ ./f.sh
-bash: ./f.sh: Permission denied
labuser@m41-lab:/srv/practice/rwx$ chmod 555 f.sh; stat -c '%a %A %n' f.sh
555 -r-xr-xr-x f.sh
labuser@m41-lab:/srv/practice/rwx$ ./f.sh; echo '# added' >> f.sh
hello
-bash: f.sh: Permission denied
```

### 디렉토리에서 확인한 결과

디렉토리 `d` 안에 `a.txt`를 둔 상태입니다.

| 권한 | `ls d` | `cat d/a.txt` | `cd d` | `touch d/new.txt` |
|---|---|---|---|---|
| 400 | 이름만 보임 | 거부 | 거부 | - |
| 100 | 거부 | 됨 | 됨 | 거부 |
| 200 | 거부 | - | - | 거부 |
| 300 | 거부 | - | - | 됨 (이름 바꾸기, 삭제도 됨) |
| 555 | 됨 | 됨 | - | 거부 (삭제도 거부) |

r만 있으면 이름은 보이지만 파일 정보는 `?`로 나옵니다. 이름 읽기(r)만 보려고 색 표시를 끈 `ls --color=never`를 썼습니다.

```text
labuser@m41-lab:/srv/practice/rwx$ mkdir d; echo hello > d/a.txt
labuser@m41-lab:/srv/practice/rwx$ chmod 400 d; stat -c '%a %A %n' d
400 dr-------- d
labuser@m41-lab:/srv/practice/rwx$ ls --color=never d
a.txt
labuser@m41-lab:/srv/practice/rwx$ ls -l d
ls: cannot access 'd/a.txt': Permission denied
total 0
-????????? ? ? ? ?            ? a.txt
labuser@m41-lab:/srv/practice/rwx$ cat d/a.txt
cat: d/a.txt: Permission denied
labuser@m41-lab:/srv/practice/rwx$ cd d
-bash: cd: d: Permission denied
```

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 100 d; stat -c '%a %A %n' d
100 d--x------ d
labuser@m41-lab:/srv/practice/rwx$ ls d
ls: cannot open directory 'd': Permission denied
labuser@m41-lab:/srv/practice/rwx$ cat d/a.txt
hello
labuser@m41-lab:/srv/practice/rwx$ cd d && pwd && cd ..
/srv/practice/rwx/d
labuser@m41-lab:/srv/practice/rwx$ touch d/new.txt
touch: cannot touch 'd/new.txt': Permission denied
```

w는 x 없이는 쓸 수 없습니다. 200에서는 거부되고 300에서는 만들기, 이름 바꾸기, 삭제가 됩니다.

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 200 d; stat -c '%a %A %n' d
200 d-w------- d
labuser@m41-lab:/srv/practice/rwx$ touch d/new.txt
touch: cannot touch 'd/new.txt': Permission denied
labuser@m41-lab:/srv/practice/rwx$ ls d
ls: cannot open directory 'd': Permission denied
labuser@m41-lab:/srv/practice/rwx$ chmod 300 d; stat -c '%a %A %n' d
300 d-wx------ d
labuser@m41-lab:/srv/practice/rwx$ touch d/new.txt; echo $?
0
labuser@m41-lab:/srv/practice/rwx$ mv d/new.txt d/renamed.txt && rm d/renamed.txt; echo $?
0
labuser@m41-lab:/srv/practice/rwx$ ls d
ls: cannot open directory 'd': Permission denied
```

```text
labuser@m41-lab:/srv/practice/rwx$ chmod 555 d; stat -c '%a %A %n' d
555 dr-xr-xr-x d
labuser@m41-lab:/srv/practice/rwx$ ls d; cat d/a.txt
a.txt
hello
labuser@m41-lab:/srv/practice/rwx$ touch d/new.txt
touch: cannot touch 'd/new.txt': Permission denied
labuser@m41-lab:/srv/practice/rwx$ rm -f d/a.txt
rm: cannot remove 'd/a.txt': Permission denied
```

## 7. 공유 디렉토리 그룹 경계

`/srv/practice/shared`의 소유자를 `root`, 그룹을 `devteam`, 권한을 2770으로 정했습니다. 맨 앞의 2는 setgid(안에 새로 만든 파일이 디렉토리의 그룹을 이어받는 설정)입니다. `labuser`는 이 디렉토리를 만들었지만 소유자를 `root`로 바꿨고 `devteam`도 아니어서 목록을 읽지 못합니다.

```text
labuser@m41-lab:/srv/practice$ mkdir shared
labuser@m41-lab:/srv/practice$ sudo chown root:devteam shared
labuser@m41-lab:/srv/practice$ sudo chmod 2770 shared
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice /srv/practice/shared
drwxr-xr-x 3 labuser labuser 4096 Dec 23 08:43 /srv/practice
drwxrws--- 2 root    devteam 4096 Dec 23 08:43 /srv/practice/shared
labuser@m41-lab:/srv/practice$ stat -c '%a %A %U %G %n' /srv/practice/shared
2770 drwxrws--- root devteam /srv/practice/shared
labuser@m41-lab:/srv/practice$ ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
```

### devuser 접근: 읽기와 쓰기 성공

```text
labuser@m41-lab:/srv/practice$ su - devuser
Password: 
devuser@m41-lab:~$ whoami; id
devuser
uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)
devuser@m41-lab:~$ cd /srv/practice/shared
devuser@m41-lab:/srv/practice/shared$ echo "memo written by devuser" > memo.txt
devuser@m41-lab:/srv/practice/shared$ cat memo.txt
memo written by devuser
devuser@m41-lab:/srv/practice/shared$ echo "second line added by devuser" >> memo.txt; cat memo.txt
memo written by devuser
second line added by devuser
devuser@m41-lab:/srv/practice/shared$ ls -l
total 4
-rw-rw-r-- 1 devuser devteam 53 Dec 23 08:43 memo.txt
devuser@m41-lab:/srv/practice/shared$ exit
logout
```

`memo.txt`의 그룹이 `devuser`가 아니라 `devteam`인 것이 setgid의 효과입니다.

### guestuser 접근: 거부

```text
labuser@m41-lab:/srv/practice$ su - guestuser
Password: 
guestuser@m41-lab:~$ whoami; id
guestuser
uid=1002(guestuser) gid=1003(guestuser) groups=1003(guestuser)
guestuser@m41-lab:~$ cd /srv/practice/shared
-bash: cd: /srv/practice/shared: Permission denied
guestuser@m41-lab:~$ echo $?
1
guestuser@m41-lab:~$ ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
guestuser@m41-lab:~$ cat /srv/practice/shared/memo.txt
cat: /srv/practice/shared/memo.txt: Permission denied
guestuser@m41-lab:~$ touch /srv/practice/shared/guest.txt
touch: cannot touch '/srv/practice/shared/guest.txt': Permission denied
guestuser@m41-lab:~$ rm -f /srv/practice/shared/memo.txt
rm: cannot remove '/srv/practice/shared/memo.txt': Permission denied
guestuser@m41-lab:~$ exit
logout
```

거부된 동작으로 파일이 생기거나 지워지지 않았는지 그룹 안 계정으로 확인했습니다. `memo.txt` 하나가 그대로 있습니다.

```text
labuser@m41-lab:/srv/practice$ su - devuser
Password: 
devuser@m41-lab:~$ ls -l /srv/practice/shared
total 4
-rw-rw-r-- 1 devuser devteam 53 Dec 23 08:43 memo.txt
devuser@m41-lab:~$ exit
logout
```

### 거부를 만드는 자리

권한 검사는 소유자, 그룹, 기타 가운데 처음 맞는 부류 하나만 봅니다. `guestuser`는 소유자(`root`)가 아니고 `devteam` 구성원도 아니므로 기타 부류이고, **2770의 기타 자리(마지막 0)**가 거부를 만듭니다. 자리를 하나씩 바꿔 확인했습니다.

기타 자리를 5(`r-x`)로 바꾸면 `guestuser`가 읽게 되고, w가 없어 만들기만 거부됩니다.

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

그룹 자리를 5로 바꾸면 `devuser`가 읽기만 하고 만들지 못합니다.

```text
labuser@m41-lab:/srv/practice$ sudo chmod 2750 /srv/practice/shared
labuser@m41-lab:/srv/practice$ sudo -u devuser cat /srv/practice/shared/memo.txt
memo written by devuser
second line added by devuser
labuser@m41-lab:/srv/practice$ sudo -u devuser touch /srv/practice/shared/new.txt
touch: cannot touch '/srv/practice/shared/new.txt': Permission denied
```

2770으로 되돌리면 `guestuser`는 다시 거부됩니다.

```text
labuser@m41-lab:/srv/practice$ sudo chmod 2770 /srv/practice/shared
labuser@m41-lab:/srv/practice$ sudo -u guestuser ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice/shared
drwxrws--- 2 root devteam 4096 Dec 23 08:43 /srv/practice/shared
```

| 권한 | devuser (그룹 자리) | guestuser (기타 자리) |
|---|---|---|
| 2770 | 읽기, 쓰기 됨 | 모두 거부 |
| 2775 | - | 읽기 됨, 만들기 거부 |
| 2750 | 읽기 됨, 만들기 거부 | - |

## 8. 프로세스 실행 계정

프로세스(실행 중인 프로그램)는 실행한 계정의 권한으로 동작합니다. 같은 `sleep 300`을 하나는 그냥, 하나는 `sudo`로 띄웠습니다. `sudo -v`는 백그라운드 명령이 암호 입력에서 멈추지 않도록 먼저 인증하는 명령입니다. `user:20`은 계정 이름 열을 20자로 넓혀 잘리지 않게 합니다.

```text
labuser@m41-lab:~$ sleep 300 &
[1] 428
labuser@m41-lab:~$ sudo -v
labuser@m41-lab:~$ sudo sleep 300 &
[2] 430
labuser@m41-lab:~$ ps -eo user:20,pid,comm | grep sleep
labuser                  428 sleep
root                     432 sleep
```

### 두 프로세스의 차이

| 구분 | 그냥 띄운 sleep (PID 428) | sudo로 띄운 sleep (PID 432) |
|---|---|---|
| 실행 계정 | `labuser` | `root` |
| 할 수 있는 일 | `labuser`에게 허용된 일 | `root`에게 허용된 일 (대부분의 권한 검사를 건너뜀) |
| `labuser`의 `kill` | 됨 | `Operation not permitted` |

시작한 계정(RUSER)과 권한 판단에 쓰는 계정(EUSER)을 함께 보면 구조가 보입니다. `sudo` 프로세스는 `labuser`가 시작했지만(RUSER) `root` 권한으로 동작하고(EUSER), 그 아래의 `sleep`은 둘 다 `root`입니다. `sudo`가 두 개인 것은 `use_pty` 설정(`sudo -l`의 Defaults 줄에 표시)에서는 중간 감시 프로세스가 하나 더 생기기 때문입니다.

```text
labuser@m41-lab:~$ ps -o pid,ppid,ruser,euser,comm -C sleep,sudo
    PID    PPID RUSER    EUSER    COMMAND
    428      45 labuser  labuser  sleep
    430      45 labuser  root     sudo
    431     430 labuser  root     sudo
    432     431 root     root     sleep
```

### 일반 계정으로 종료 시도

```text
labuser@m41-lab:~$ kill 432
-bash: kill: (432) - Operation not permitted
labuser@m41-lab:~$ echo $?
1
labuser@m41-lab:~$ kill 428; echo $?
0
labuser@m41-lab:~$ sudo kill 432
[1]-  Terminated              sleep 300
[2]+  Terminated              sudo sleep 300
```

```text
labuser@m41-lab:~$ ps -eo user:20,pid,comm | grep sleep; echo "grep rc=$?"
grep rc=1
labuser@m41-lab:~$ ls -l /usr/bin/sudo
-rwsr-xr-x 1 root root 232416 Dec 14 16:38 /usr/bin/sudo
```

`/usr/bin/sudo`는 소유자 실행 자리가 `s`(setuid)라서, 누가 실행해도 파일 소유자인 `root` 권한으로 시작합니다. `sudo`가 `root`로 동작하는 원리입니다.

다시 띄운 뒤 이번에는 `sleep`이 아니라 `sudo` 프로세스(442)에 `kill`을 보냈습니다. 이 프로세스의 RUSER가 `labuser`라서 신호를 보낼 수 있고, `sudo`가 받은 신호를 `sleep`에게 전달해 모두 끝났습니다.

```text
labuser@m41-lab:~$ sudo sleep 300 &
[1] 442
labuser@m41-lab:~$ ps -o pid,ppid,ruser,euser,comm -C sleep,sudo
    PID    PPID RUSER    EUSER    COMMAND
    442      45 labuser  root     sudo
    443     442 labuser  root     sudo
    444     443 root     root     sleep
labuser@m41-lab:~$ kill 442; echo $?
0
labuser@m41-lab:~$ sleep 1; ps -eo user:20,pid,comm | grep sleep; echo "grep rc=$?"
[1]+  Terminated              sudo sleep 300
grep rc=1
```

## 9. 마지막 상태 확인

모든 실험과 복구를 마친 뒤의 상태입니다.

```text
labuser@m41-lab:/srv/practice$ cd ~
labuser@m41-lab:~$ ls -ld /srv/practice /srv/practice/run.sh /srv/practice/notes.txt /srv/practice/box
drwxr-xr-x 4 labuser labuser 4096 Dec 23 08:45 /srv/practice
drwxrwxr-x 2 labuser labuser 4096 Dec 23 08:44 /srv/practice/box
-rw-r--r-- 1 labuser labuser   12 Dec 23 08:43 /srv/practice/notes.txt
-rwxrw-r-- 1 labuser labuser   19 Dec 23 08:44 /srv/practice/run.sh
labuser@m41-lab:~$ ls -l /srv/practice
total 16
drwxrwxr-x 2 labuser labuser 4096 Dec 23 08:44 box
-rw-r--r-- 1 labuser labuser   12 Dec 23 08:43 notes.txt
-rwxrw-r-- 1 labuser labuser   19 Dec 23 08:44 run.sh
drwxrws--- 2 root    devteam 4096 Dec 23 08:44 shared
labuser@m41-lab:~$ id labuser; id devuser; id guestuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
uid=1001(devuser) gid=1002(devuser) groups=1002(devuser),1001(devteam)
uid=1002(guestuser) gid=1003(guestuser) groups=1003(guestuser)
labuser@m41-lab:~$ getent group devteam
devteam:x:1001:devuser
```

공유 디렉토리는 `devuser`로 전환한 뒤 확인했습니다.

```text
labuser@m41-lab:~$ su - devuser
Password: 
devuser@m41-lab:~$ whoami
devuser
devuser@m41-lab:~$ ls -ld /srv/practice/shared
drwxrws--- 2 root devteam 4096 Dec 23 08:44 /srv/practice/shared
devuser@m41-lab:~$ ls -l /srv/practice/shared
total 4
-rw-rw-r-- 1 devuser devteam 53 Dec 23 08:43 memo.txt
devuser@m41-lab:~$ cat /srv/practice/shared/memo.txt
memo written by devuser
second line added by devuser
devuser@m41-lab:~$ exit
logout
```
