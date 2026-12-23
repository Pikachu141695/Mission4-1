#!/usr/bin/env bash
# setup.sh로 만든 상태를 확인합니다. 거부되어야 하는 동작은 거부 메시지까지 확인합니다.
# 사용법: sudo를 쓸 수 있는 "일반 계정"으로 bash scripts/check.sh
set -uo pipefail
export LC_ALL=C        # 오류 메시지를 영어 원문으로 고정

[ "$(id -u)" -ne 0 ] || { echo "일반 계정으로 실행해 주세요." >&2; exit 2; }
base=/srv/practice
me=$(id -un)
failed=0

ok()   { printf '[OK]   %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; failed=1; }
# allow 설명 명령... : 성공해야 통과
allow() {
  local title=$1 out; shift
  if out=$("$@" 2>&1); then ok "$title"; else fail "$title -> $out"; fi
}
# deny 설명 명령... : 권한 때문에 실패해야 통과 (다른 이유의 실패는 통과시키지 않음)
deny() {
  local title=$1 out rc; shift
  out=$("$@" 2>&1); rc=$?
  if [ "$rc" -ne 0 ] && grep -qE 'Permission denied|Operation not permitted' <<<"$out"; then
    ok "$title | 종료 코드 $rc | $out"
  else
    fail "$title | 종료 코드 $rc | $out"
  fi
}

sudo -v || exit 2      # 암호를 처음에 한 번만 입력

# 1) 계정과 그룹
allow "devuser는 devteam 소속"            bash -c 'id -nG devuser | grep -qw devteam'
allow "guestuser는 devteam이 아님"        bash -c '! id -nG guestuser | grep -qw devteam'
allow "shared는 2770 root devteam"        test "$(stat -c '%a %U %G' "$base/shared")" = "2770 root devteam"

# 2) 공유 디렉토리 경계
probe=$base/shared/check-$$.txt
allow "devuser: shared에 쓰기"            sudo -u devuser bash -c "echo ok > '$probe'"
allow "devuser: shared에서 읽기"          sudo -u devuser cat "$probe"
deny  "guestuser: shared 목록"            sudo -u guestuser ls "$base/shared"
deny  "guestuser: shared 파일 읽기"       sudo -u guestuser cat "$probe"
deny  "guestuser: shared에 파일 만들기"   sudo -u guestuser touch "$base/shared/guest-$$"
sudo -u devuser rm -f "$probe"

# 3) 삭제 실험과 거부 3종: 임시 디렉토리에서 하고 끝나면 지웁니다.
work=$(mktemp -d "$base/check.XXXXXX") || exit 2
trap 'chmod -R u+rwx "$work" 2>/dev/null; rm -rf "$work"' EXIT

echo data > "$work/report.txt"; chmod 444 "$work/report.txt"
allow "디렉토리에 w가 있으면 444 파일도 삭제"  rm -f "$work/report.txt"
echo data > "$work/report.txt"; chmod 444 "$work/report.txt"; chmod 555 "$work"
deny  "디렉토리 w를 빼면 삭제 거부"            rm -f "$work/report.txt"
chmod 755 "$work"
allow "w를 되돌리면 삭제"                      rm -f "$work/report.txt"

echo data > "$work/notes.txt"; chmod u-r "$work/notes.txt"
deny  "읽기 거부: 파일에 r 없음"               cat "$work/notes.txt"
chmod u+r "$work/notes.txt"
allow "읽기 복구: chmod u+r"                   cat "$work/notes.txt"

printf '#!/bin/bash\nwhoami\n' > "$work/run.sh"; chmod u-x "$work/run.sh"
deny  "실행 거부: 파일에 x 없음"               "$work/run.sh"
chmod u+x "$work/run.sh"
allow "실행 복구: chmod u+x"                   "$work/run.sh"

mkdir "$work/box"; echo data > "$work/box/data.txt"; chmod u-x "$work/box"
deny  "진입 거부: 디렉토리에 x 없음"           cat "$work/box/data.txt"
chmod u+x "$work/box"
allow "진입 복구: chmod u+x"                   cat "$work/box/data.txt"

# 4) 프로세스 실행 계정: 같은 sleep이라도 띄운 방법에 따라 계정이 다릅니다.
sleep 317 &
sudo sleep 317 &
sleep 1
own_pid=$(pgrep -u "$me" -f '^sleep 317$')
root_pid=$(pgrep -u root -f '^sleep 317$')
allow "자기 계정으로 띄운 sleep이 있음"        test -n "$own_pid"
allow "sudo로 띄운 sleep은 root 소유"          test -n "$root_pid"
deny  "일반 계정은 root의 sleep을 kill 못 함"  kill "$root_pid"
kill "$own_pid"
sudo kill "$root_pid"
wait 2>/dev/null

if [ "$failed" -eq 0 ]; then echo "결과: 모두 통과"; else echo "결과: 실패 항목 있음"; fi
exit "$failed"
