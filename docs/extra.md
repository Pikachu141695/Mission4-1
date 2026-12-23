# 추가 확인: umask, setgid, root, ACL, sudo 규칙, 팀이 늘어날 때

[README](../README.md)의 필수 실험 밖에서 확인한 것입니다. 프롬프트가 `m41-lab2`인 출력은 같은 이미지로 만든 별도 컨테이너에서 얻었습니다([실습 환경](../README.md#실습-환경)). 777과 sticky bit는 [README의 추가 확인](../README.md#추가-확인)에 있습니다.

## umask와 chmod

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

## setgid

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

## root로 작업하면 위험한 이유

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

2026-12-24(한국 시각, 출력의 시각은 컨테이너의 UTC)에 Ubuntu 22.04.5 LTS의 새 컨테이너(sudo 1.9.9, bash 5.1.16)에서 두 가지를 더 확인했습니다. x가 하나도 없는 `run.sh`는 `root` 셸에서도 실행되지 않고, x가 없는 디렉토리 안의 파일은 `sudo`로 읽힙니다.

```text
labuser@m41-lab:/srv/practice$ chmod u-x run.sh; ls -l run.sh
-rw-rw-r-- 1 labuser labuser 19 Dec 23 20:25 run.sh
labuser@m41-lab:/srv/practice$ sudo bash -c './run.sh'; echo $?
bash: line 1: ./run.sh: Permission denied
126
labuser@m41-lab:/srv/practice$ chmod u+x run.sh
labuser@m41-lab:/srv/practice$ chmod u-x box; ls -ld box
drw-rwxr-x 2 labuser labuser 4096 Dec 23 20:25 box
labuser@m41-lab:/srv/practice$ cat box/data.txt
cat: box/data.txt: Permission denied
labuser@m41-lab:/srv/practice$ sudo cat box/data.txt
file inside box
labuser@m41-lab:/srv/practice$ chmod u+x box
```

## ACL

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

## sudo 권한도 필요한 만큼만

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
