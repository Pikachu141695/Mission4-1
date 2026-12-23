# 보너스: 계정별 접근 범위

요구사항 1과 3에서 만든 계정과 디렉토리를 그대로 썼습니다. "자기 계정"은 `labuser`이며 `devteam` 구성원이 아닙니다. 각 칸은 다음 명령으로 확인했습니다.

- 목록 읽기: `ls 디렉토리`
- 파일 만들기: `touch 디렉토리/by_계정이름.txt` (만들어진 파일은 확인 뒤 삭제)
- 진입: `cd 디렉토리`

## 접근 범위 표

| 계정 | 디렉토리 | 목록 읽기 | 파일 만들기 | 진입 |
|---|---|---|---|---|
| 자기 계정 | /srv/practice | 됨 | 됨 | 됨 |
| 자기 계정 | /srv/practice/shared | `ls: cannot open directory '/srv/practice/shared': Permission denied` | `touch: cannot touch '/srv/practice/shared/by_labuser.txt': Permission denied` | `-bash: cd: /srv/practice/shared: Permission denied` |
| devuser | /srv/practice | 됨 | `touch: cannot touch '/srv/practice/by_devuser.txt': Permission denied` | 됨 |
| devuser | /srv/practice/shared | 됨 | 됨 | 됨 |
| guestuser | /srv/practice | 됨 | `touch: cannot touch '/srv/practice/by_guestuser.txt': Permission denied` | 됨 |
| guestuser | /srv/practice/shared | `ls: cannot open directory '/srv/practice/shared': Permission denied` | `touch: cannot touch '/srv/practice/shared/by_guestuser.txt': Permission denied` | `-bash: cd: /srv/practice/shared: Permission denied` |

## 실행 기록

### 자기 계정 labuser

```text
labuser@m41-lab:~$ cd ~
labuser@m41-lab:~$ whoami
labuser
labuser@m41-lab:~$ ls /srv/practice
box  notes.txt  run.sh  shared
labuser@m41-lab:~$ touch /srv/practice/by_labuser.txt; ls -l /srv/practice/by_labuser.txt
-rw-rw-r-- 1 labuser labuser 0 Dec 23 08:44 /srv/practice/by_labuser.txt
labuser@m41-lab:~$ cd /srv/practice && pwd; cd ~
/srv/practice
labuser@m41-lab:~$ ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
labuser@m41-lab:~$ touch /srv/practice/shared/by_labuser.txt
touch: cannot touch '/srv/practice/shared/by_labuser.txt': Permission denied
labuser@m41-lab:~$ cd /srv/practice/shared
-bash: cd: /srv/practice/shared: Permission denied
labuser@m41-lab:~$ rm /srv/practice/by_labuser.txt
```

### devuser

```text
labuser@m41-lab:~$ su - devuser
Password: 
devuser@m41-lab:~$ whoami
devuser
devuser@m41-lab:~$ ls /srv/practice
box  notes.txt  run.sh  shared
devuser@m41-lab:~$ touch /srv/practice/by_devuser.txt
touch: cannot touch '/srv/practice/by_devuser.txt': Permission denied
devuser@m41-lab:~$ cd /srv/practice && pwd; cd ~
/srv/practice
devuser@m41-lab:~$ ls /srv/practice/shared
memo.txt
devuser@m41-lab:~$ touch /srv/practice/shared/by_devuser.txt; ls -l /srv/practice/shared/by_devuser.txt
-rw-rw-r-- 1 devuser devteam 0 Dec 23 08:44 /srv/practice/shared/by_devuser.txt
devuser@m41-lab:~$ cd /srv/practice/shared && pwd; cd ~
/srv/practice/shared
devuser@m41-lab:~$ rm /srv/practice/shared/by_devuser.txt
devuser@m41-lab:~$ exit
logout
```

### guestuser

```text
labuser@m41-lab:~$ su - guestuser
Password: 
guestuser@m41-lab:~$ whoami
guestuser
guestuser@m41-lab:~$ ls /srv/practice
box  notes.txt  run.sh  shared
guestuser@m41-lab:~$ touch /srv/practice/by_guestuser.txt
touch: cannot touch '/srv/practice/by_guestuser.txt': Permission denied
guestuser@m41-lab:~$ cd /srv/practice && pwd; cd ~
/srv/practice
guestuser@m41-lab:~$ ls /srv/practice/shared
ls: cannot open directory '/srv/practice/shared': Permission denied
guestuser@m41-lab:~$ touch /srv/practice/shared/by_guestuser.txt
touch: cannot touch '/srv/practice/shared/by_guestuser.txt': Permission denied
guestuser@m41-lab:~$ cd /srv/practice/shared
-bash: cd: /srv/practice/shared: Permission denied
guestuser@m41-lab:~$ exit
logout
```

## 표 읽기

두 디렉토리의 소유자, 그룹, 권한은 다음과 같습니다.

```text
labuser@m41-lab:/srv/practice$ ls -ld /srv/practice /srv/practice/shared
drwxr-xr-x 3 labuser labuser 4096 Dec 23 08:43 /srv/practice
drwxrws--- 2 root    devteam 4096 Dec 23 08:43 /srv/practice/shared
```

계정마다 적용되는 자리가 다릅니다.

| 계정 | /srv/practice (`labuser:labuser`, 755) | /srv/practice/shared (`root:devteam`, 2770) |
|---|---|---|
| labuser | 소유자 자리 7 (`rwx`) | 기타 자리 0 |
| devuser | 기타 자리 5 (`r-x`) | 그룹 자리 7 (`rwx`) |
| guestuser | 기타 자리 5 (`r-x`) | 기타 자리 0 |

- `/srv/practice`의 기타 자리 5에는 w가 없어서 `devuser`와 `guestuser`는 읽고 들어갈 수만 있습니다.
- `shared`를 만든 것은 `labuser`지만 소유자를 `root`로 바꿨기 때문에 `labuser`도 기타입니다. 설정을 바꿀 때는 `sudo`를 쓰고, 안에서 작업해야 한다면 `devteam`에 넣은 뒤 다시 로그인해야 합니다.
- `devuser`는 `shared` 안에는 만들 수 있지만 그 위의 `/srv/practice`에는 만들 수 없습니다. 권한은 디렉토리마다 따로 판단합니다.
