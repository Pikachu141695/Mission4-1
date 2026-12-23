# 권한 거부 재현과 복구 기록

읽기 거부, 실행 거부, 디렉토리 진입 거부를 `/srv/practice` 안에서 일반 계정 `labuser`로 만들고, 원인을 확인한 뒤 복구한 기록입니다. `root`나 `sudo`로는 읽기 거부와 진입 거부가 생기지 않으므로 일반 계정을 썼습니다.

## 한눈에 보기

| 상황 | 거부를 만든 명령 | 오류 메시지 원문 | 원인 확인 명령어 | 복구 명령어 |
|---|---|---|---|---|
| 읽기 거부 | `chmod u-r notes.txt` | `cat: notes.txt: Permission denied` | `whoami; id`, `stat`, `namei -l` | `chmod u+r notes.txt` |
| 실행 거부 | `chmod u-x run.sh` | `-bash: ./run.sh: Permission denied` (종료 코드 126) | `ls -l`, `namei -l` | `chmod u+x run.sh` |
| 디렉토리 진입 거부 | `chmod u-x box` | `-bash: cd: box: Permission denied` | `ls -ld`, `namei -l` | `chmod u+x box` |

`u-r`은 소유자(u)의 읽기(r)를 빼고, `u+x`는 소유자의 실행(x)을 더한다는 뜻입니다.

## 1. 읽기 거부

**재현**

```text
labuser@m41-lab:/srv/practice$ cd /srv/practice
labuser@m41-lab:/srv/practice$ echo "secret note" > notes.txt
labuser@m41-lab:/srv/practice$ chmod 644 notes.txt; ls -l notes.txt
-rw-r--r-- 1 labuser labuser 12 Dec 23 08:43 notes.txt
labuser@m41-lab:/srv/practice$ cat notes.txt
secret note
labuser@m41-lab:/srv/practice$ chmod u-r notes.txt; ls -l notes.txt
--w-r--r-- 1 labuser labuser 12 Dec 23 08:43 notes.txt
labuser@m41-lab:/srv/practice$ cat notes.txt
cat: notes.txt: Permission denied
labuser@m41-lab:/srv/practice$ echo $?
1
```

**원인 확인**

```text
labuser@m41-lab:/srv/practice$ whoami; id
labuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
labuser@m41-lab:/srv/practice$ stat -c '%a %A %U %G %n' notes.txt
244 --w-r--r-- labuser labuser notes.txt
labuser@m41-lab:/srv/practice$ namei -l /srv/practice/notes.txt
f: /srv/practice/notes.txt
drwxr-xr-x root    root    /
drwxr-xr-x root    root    srv
drwxr-xr-x labuser labuser practice
--w-r--r-- labuser labuser notes.txt
```

- `stat`의 244(`--w-r--r--`): 소유자 자리가 `-w-`라서 r이 없습니다.
- `labuser`는 이 파일의 소유자이므로 소유자 자리만 적용됩니다. 그룹과 기타에 r이 있어도 소용없습니다.
- `namei -l`은 경로를 한 칸씩 보여 줍니다. 중간 디렉토리에는 모두 x가 있으므로 문제는 마지막의 파일입니다.

**복구와 재확인**

```text
labuser@m41-lab:/srv/practice$ chmod u+r notes.txt; ls -l notes.txt
-rw-r--r-- 1 labuser labuser 12 Dec 23 08:43 notes.txt
labuser@m41-lab:/srv/practice$ cat notes.txt
secret note
```

## 2. 실행 거부

`run.sh`는 자기 계정 이름을 출력하는 2줄짜리 셸 파일입니다. 먼저 실행 권한을 주고 정상 동작을 확인했습니다.

```text
labuser@m41-lab:/srv/practice$ printf '#!/bin/bash\nwhoami\n' > run.sh
labuser@m41-lab:/srv/practice$ cat run.sh
#!/bin/bash
whoami
labuser@m41-lab:/srv/practice$ ls -l run.sh
-rw-rw-r-- 1 labuser labuser 19 Dec 23 08:44 run.sh
labuser@m41-lab:/srv/practice$ chmod u+x run.sh; ls -l run.sh
-rwxrw-r-- 1 labuser labuser 19 Dec 23 08:44 run.sh
labuser@m41-lab:/srv/practice$ ./run.sh
labuser
labuser@m41-lab:/srv/practice$ echo $?
0
```

**재현**: 실행 권한을 빼고 실행한 직후 `echo $?`로 종료 코드를 읽었습니다.

```text
labuser@m41-lab:/srv/practice$ chmod u-x run.sh; ls -l run.sh
-rw-rw-r-- 1 labuser labuser 19 Dec 23 08:44 run.sh
labuser@m41-lab:/srv/practice$ ./run.sh
-bash: ./run.sh: Permission denied
labuser@m41-lab:/srv/practice$ echo $?
126
```

**원인 확인**: `bash run.sh`는 성공합니다. 이때 실행되는 프로그램은 `bash`이고 `run.sh`는 읽기만 하는 데이터라서 r만 있으면 됩니다. 즉 내용과 읽기 권한은 정상이고, `namei -l`에 보이는 것처럼 파일에 x가 없는 것이 원인입니다.

```text
labuser@m41-lab:/srv/practice$ bash run.sh
labuser
labuser@m41-lab:/srv/practice$ namei -l /srv/practice/run.sh
f: /srv/practice/run.sh
drwxr-xr-x root    root    /
drwxr-xr-x root    root    srv
drwxr-xr-x labuser labuser practice
-rw-rw-r-- labuser labuser run.sh
```

**복구와 재확인**

```text
labuser@m41-lab:/srv/practice$ chmod u+x run.sh; ls -l run.sh
-rwxrw-r-- 1 labuser labuser 19 Dec 23 08:44 run.sh
labuser@m41-lab:/srv/practice$ ./run.sh
labuser
labuser@m41-lab:/srv/practice$ echo $?
0
```

### sudo로 실행하면 1과 command not found

x가 아무에게도 없는 같은 상태(`-rw-rw-r--`)에서 실행 방법을 바꿔 확인했습니다. 복구 전에 확인한 기록입니다.

```text
labuser@m41-lab:/srv/practice$ sudo -u devuser ./run.sh
sudo: ./run.sh: command not found
labuser@m41-lab:/srv/practice$ echo $?
1
labuser@m41-lab:/srv/practice$ su - devuser
Password: 
devuser@m41-lab:~$ cd /srv/practice
devuser@m41-lab:/srv/practice$ ./run.sh
-bash: ./run.sh: Permission denied
devuser@m41-lab:/srv/practice$ echo $?
126
devuser@m41-lab:/srv/practice$ exit
logout
labuser@m41-lab:/srv/practice$ sudo ./run.sh
sudo: ./run.sh: command not found
labuser@m41-lab:/srv/practice$ echo $?
1
```

| 실행 방법 | 실행 계정 | 메시지 | 종료 코드 |
|---|---|---|---|
| `./run.sh` | `labuser` | `-bash: ./run.sh: Permission denied` | 126 |
| `su - devuser` 뒤 `./run.sh` | `devuser` | `-bash: ./run.sh: Permission denied` | 126 |
| `sudo -u devuser ./run.sh` | `devuser` | `sudo: ./run.sh: command not found` | 1 |
| `sudo ./run.sh` | `root` | `sudo: ./run.sh: command not found` | 1 |

- 126은 셸이 "파일은 찾았지만 실행할 수 없다"고 알리는 코드입니다. 명령을 찾지 못하면 127입니다.
- `sudo`는 실행하기 전에 x가 하나라도 켜진 파일인지 먼저 확인합니다. x가 없으면 실행 파일로 보지 않아 `command not found`라고 알리고, `sudo` 자신의 실패 코드 1로 끝납니다.
- 파일은 실제로 있으므로 이 문구만 보고 파일이 없다고 판단하면 안 되고 `ls -l`로 x를 확인해야 합니다.
- x가 소유자, 그룹, 기타 누구에게도 없는 파일은 `root`도 `./run.sh`처럼 바로 실행할 수 없습니다.

## 3. 디렉토리 진입 거부

**재현**: `box`에서 소유자의 x를 뺐습니다. 안의 `data.txt`는 읽기 권한이 있는 664 그대로입니다.

```text
labuser@m41-lab:/srv/practice$ mkdir box
labuser@m41-lab:/srv/practice$ echo "file inside box" > box/data.txt
labuser@m41-lab:/srv/practice$ ls -ld box; ls -l box/data.txt
drwxrwxr-x 2 labuser labuser 4096 Dec 23 08:44 box
-rw-rw-r-- 1 labuser labuser 16 Dec 23 08:44 box/data.txt
labuser@m41-lab:/srv/practice$ chmod u-x box; ls -ld box
drw-rwxr-x 2 labuser labuser 4096 Dec 23 08:44 box
labuser@m41-lab:/srv/practice$ cd box
-bash: cd: box: Permission denied
labuser@m41-lab:/srv/practice$ echo $?
1
labuser@m41-lab:/srv/practice$ cat box/data.txt
cat: box/data.txt: Permission denied
labuser@m41-lab:/srv/practice$ ls -l box/data.txt
ls: cannot access 'box/data.txt': Permission denied
```

**원인 확인**

```text
labuser@m41-lab:/srv/practice$ namei -l /srv/practice/box/data.txt
f: /srv/practice/box/data.txt
drwxr-xr-x root    root    /
drwxr-xr-x root    root    srv
drwxr-xr-x labuser labuser practice
drw-rwxr-x labuser labuser box
                           data.txt - Permission denied
```

- `drw-rwxr-x`(675): 소유자 자리에 x가 없습니다. `labuser`는 소유자라서 이 자리가 적용됩니다.
- `namei -l`은 `box`까지 보여 주고 `data.txt`에서 멈춥니다. 원인은 `data.txt`가 아니라 바로 위의 `box`입니다.
- 디렉토리에 x가 없으면 `cd`뿐 아니라 그 안의 파일을 읽거나 정보를 보는 것도 거부됩니다.

**복구와 재확인**

```text
labuser@m41-lab:/srv/practice$ chmod u+x box; ls -ld box
drwxrwxr-x 2 labuser labuser 4096 Dec 23 08:44 box
labuser@m41-lab:/srv/practice$ cd box
labuser@m41-lab:/srv/practice/box$ cat data.txt; pwd
file inside box
/srv/practice/box
labuser@m41-lab:/srv/practice/box$ cd /srv/practice
```

## 4. 같은 문구 다른 원인

`Permission denied`는 권한 검사에 걸렸다는 것만 알려 주는 문구입니다. 어느 권한이 어느 위치에서 부족한지는 따로 확인해야 합니다.

### cat의 거부: 파일의 r 또는 디렉토리의 x

두 원인을 동시에 만들면 메시지 모양이 같습니다.

```text
labuser@m41-lab:/srv/practice$ chmod u-r notes.txt; chmod u-x box
labuser@m41-lab:/srv/practice$ cat notes.txt
cat: notes.txt: Permission denied
labuser@m41-lab:/srv/practice$ cat box/data.txt
cat: box/data.txt: Permission denied
labuser@m41-lab:/srv/practice$ ls -l notes.txt box/data.txt
ls: cannot access 'box/data.txt': Permission denied
--w-r--r-- 1 labuser labuser 12 Dec 23 08:43 notes.txt
labuser@m41-lab:/srv/practice$ ls -ld box
drw-rwxr-x 2 labuser labuser 4096 Dec 23 08:44 box
```

구분은 `ls -l`에서 갈립니다. `notes.txt`는 정보가 나오므로 경로에는 문제가 없고 파일의 r이 원인입니다. `box/data.txt`는 정보조차 읽지 못하므로(`cannot access`) 경로 중간 디렉토리의 x가 원인입니다. `namei -l`로 멈추는 위치를 확정합니다.

```text
labuser@m41-lab:/srv/practice$ namei -l /srv/practice/notes.txt /srv/practice/box/data.txt
f: /srv/practice/notes.txt
drwxr-xr-x root    root    /
drwxr-xr-x root    root    srv
drwxr-xr-x labuser labuser practice
--w-r--r-- labuser labuser notes.txt
f: /srv/practice/box/data.txt
drwxr-xr-x root    root    /
drwxr-xr-x root    root    srv
drwxr-xr-x labuser labuser practice
drw-rwxr-x labuser labuser box
                           data.txt - Permission denied
```

```text
labuser@m41-lab:/srv/practice$ chmod u+r notes.txt; chmod u+x box
labuser@m41-lab:/srv/practice$ cat notes.txt box/data.txt
secret note
file inside box
```

### 실행의 거부 126: 파일의 x 또는 디렉토리의 x

`tools/run.sh`는 파일 권한이 755라서 x가 있지만, 위의 `tools`에 x가 없습니다. 메시지와 종료 코드는 `run.sh`(파일에 x 없음)와 같습니다.

```text
labuser@m41-lab:/srv/practice$ mkdir tools; cp run.sh tools/run.sh; chmod 755 tools/run.sh
labuser@m41-lab:/srv/practice$ chmod u-x run.sh; chmod u-x tools
labuser@m41-lab:/srv/practice$ ./run.sh; echo $?
-bash: ./run.sh: Permission denied
126
labuser@m41-lab:/srv/practice$ ./tools/run.sh; echo $?
-bash: ./tools/run.sh: Permission denied
126
labuser@m41-lab:/srv/practice$ ls -l run.sh tools/run.sh
ls: cannot access 'tools/run.sh': Permission denied
-rw-rw-r-- 1 labuser labuser 19 Dec 23 08:44 run.sh
labuser@m41-lab:/srv/practice$ ls -ld tools
drw-rwxr-x 2 labuser labuser 4096 Dec 23 08:44 tools
```

```text
labuser@m41-lab:/srv/practice$ namei -l /srv/practice/tools/run.sh
f: /srv/practice/tools/run.sh
drwxr-xr-x root    root    /
drwxr-xr-x root    root    srv
drwxr-xr-x labuser labuser practice
drw-rwxr-x labuser labuser tools
                           run.sh - Permission denied
```

```text
labuser@m41-lab:/srv/practice$ chmod u+x run.sh tools
labuser@m41-lab:/srv/practice$ ./run.sh; ./tools/run.sh
labuser
labuser
labuser@m41-lab:/srv/practice$ rm -r tools
```

### 다른 계정은 읽는데 소유자만 거부되는 경우

기타에게 r이 있어 `guestuser`는 읽지만, 소유자 `labuser`는 소유자 자리에 r이 없어 거부됩니다. 처음 맞는 부류 하나에서 검사가 끝나기 때문입니다.

```text
labuser@m41-lab:/srv/practice$ chmod u-r notes.txt; ls -l notes.txt
--w-r--r-- 1 labuser labuser 12 Dec 23 08:43 notes.txt
labuser@m41-lab:/srv/practice$ cat notes.txt
cat: notes.txt: Permission denied
labuser@m41-lab:/srv/practice$ sudo -u guestuser cat /srv/practice/notes.txt
secret note
labuser@m41-lab:/srv/practice$ chmod u+r notes.txt; cat notes.txt
secret note
```

### 점검 절차

1. **누구인가**: `whoami`, `id`로 지금 셸의 계정과 그룹을 확인합니다.
2. **무엇을 하다 거부됐나**: 메시지 앞의 이름(`cat`, `ls`, `rm`, `-bash`, `sudo`)과 대상 경로를 확인합니다.
3. **대상 정보**: `ls -l 대상`(디렉토리는 `ls -ld`)을 봅니다. `cannot access ... Permission denied`가 나오면 경로 중간이 막힌 것입니다.
4. **경로 전체**: `namei -l /절대/경로`를 실행해, 멈춘 항목의 바로 위 디렉토리에서 x를 확인합니다.
5. **내 부류 정하기**: 소유자면 첫 자리, 소유자가 아니고 그룹 구성원이면 둘째 자리, 둘 다 아니면 셋째 자리만 봅니다. `ls -l` 권한 끝에 `+`가 있으면 `getfacl`도 봅니다.
6. **필요한 권한 비교**: 파일 읽기는 r, 실행은 x(스크립트는 r도), 진입은 디렉토리 x, 목록은 디렉토리 r, 만들기와 삭제는 디렉토리 w와 x입니다.
7. **복구**: 부족한 권한을 필요한 부류에만 더합니다(`chmod u+r`, `chmod u+x`). `chmod 777`처럼 한꺼번에 열지 않습니다.
8. **재확인**: 같은 명령을 다시 실행하고 `echo $?`가 0인지 봅니다.

| 메시지 | 가능한 원인 | 구분 방법 |
|---|---|---|
| `cat: 파일: Permission denied` | 파일에 r 없음, 또는 상위 디렉토리에 x 없음 | `ls -l 파일`이 되면 파일, 안 되면 디렉토리 |
| `-bash: ./파일: Permission denied` (126) | 파일에 x 없음, 또는 상위 디렉토리에 x 없음 | `ls -l`, `namei -l` |
| `/bin/bash: ./파일: Permission denied` | 스크립트에 x는 있으나 r 없음 | `ls -l` |
| `sudo: ./파일: command not found` (1) | 파일에 x가 하나도 없음, 또는 파일이 없음 | `ls -l` |
| `sudo: unable to execute ./파일: Permission denied` (1) | 다른 부류에는 x가 있지만 `sudo -u`로 지정한 계정의 부류에는 없음 | `ls -l`, `id 계정` |
| `ls: cannot open directory ...: Permission denied` | 디렉토리에 r 없음, 또는 상위 디렉토리에 x 없음 | `ls -ld 디렉토리`가 되면 r, 안 되면 상위 디렉토리 |
| `rm: cannot remove ...: Permission denied` | 상위 디렉토리에 w나 x 없음 | `ls -ld 상위디렉토리` |
| `rm: cannot remove ...: Operation not permitted` | sticky bit 디렉토리에 있는 남의 파일 | `ls -ld` 권한 끝의 `t` |

## 5. 그룹에 넣었는데도 거부되는 경우

`labuser`를 `devteam`에 추가해도 이미 로그인해 있던 셸에서는 여전히 거부됩니다.

```text
labuser@m41-lab:/srv/practice$ id labuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
labuser@m41-lab:/srv/practice$ ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
labuser@m41-lab:/srv/practice$ sudo usermod -aG devteam labuser
labuser@m41-lab:/srv/practice$ id labuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo),1001(devteam)
labuser@m41-lab:/srv/practice$ id
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
labuser@m41-lab:/srv/practice$ ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
```

- `id labuser`는 계정 정보 파일을 새로 읽으므로 `devteam`이 보입니다.
- 인자 없는 `id`는 지금 셸이 실제로 가진 그룹 목록이고 여기에는 `devteam`이 없습니다.
- 그룹 목록은 로그인할 때 프로세스에 정해지고, 이후 `/etc/group`이 바뀌어도 갱신되지 않습니다.

새로 로그인하면 적용됩니다.

```text
labuser@m41-lab:/srv/practice$ su - labuser
Password: 
labuser@m41-lab:~$ id
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo),1001(devteam)
labuser@m41-lab:~$ ls /srv/practice/shared
memo.txt
labuser@m41-lab:~$ exit
logout
```

실습의 원래 구성(`devuser`만 소속)으로 되돌렸습니다.

```text
labuser@m41-lab:/srv/practice$ sudo gpasswd -d labuser devteam
Removing user labuser from group devteam
labuser@m41-lab:/srv/practice$ id labuser
uid=1000(labuser) gid=1000(labuser) groups=1000(labuser),27(sudo)
labuser@m41-lab:/srv/practice$ getent group devteam
devteam:x:1001:devuser
```

## 6. 복구 후 상태

`notes.txt`(644), `run.sh`(764), `box`(775)가 모두 복구된 상태입니다.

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
```
