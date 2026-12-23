#!/usr/bin/env bash
# 실습 상태(계정, 그룹, /srv/practice)를 만듭니다. 여러 번 실행해도 결과가 같습니다.
# 사용법: sudo를 쓸 수 있는 "일반 계정"으로 bash scripts/setup.sh
set -euo pipefail

# root는 권한 검사를 건너뛰므로 실습 파일의 소유자와 결과가 달라집니다. 그래서 막습니다.
if [ "$(id -u)" -eq 0 ]; then
  echo "일반 계정으로 실행해 주세요. (root로는 권한 거부를 확인할 수 없습니다)" >&2
  exit 1
fi
base=/srv/practice

# /srv는 root 소유라서 sudo로 만든 뒤, 소유자를 자기 계정으로 바꿉니다.
sudo mkdir -p "$base"
sudo chown "$(id -un):$(id -gn)" "$base"
chmod 755 "$base"

# 그룹과 계정은 없을 때만 만듭니다. devuser는 그룹 안, guestuser는 그룹 밖입니다.
getent group devteam >/dev/null || sudo groupadd devteam
id devuser >/dev/null 2>&1 || sudo useradd -m -s /bin/bash devuser
sudo usermod -aG devteam devuser
id guestuser >/dev/null 2>&1 || sudo useradd -m -s /bin/bash guestuser
if id -nG guestuser | grep -qw devteam; then sudo gpasswd -d guestuser devteam; fi

# su 전환에는 암호가 필요합니다. 암호가 아직 없는 계정만, 터미널에서 물어봅니다.
# (암호는 파일에 적지 않습니다.)
for user in devuser guestuser; do
  if [ -t 0 ] && sudo passwd -S "$user" | grep -q "^$user L "; then
    echo "$user 계정의 암호를 정합니다."
    # 두 번 입력한 값이 다르면 passwd가 실패합니다. 그래도 아래의 shared 설정까지는 진행합니다.
    sudo passwd "$user" || echo "$user 암호가 정해지지 않았습니다. 나중에 sudo passwd $user 로 정하세요." >&2
  fi
done

# 공유 디렉토리: 개인이 아닌 root가 소유하고 devteam만 씁니다.
# 2770 = setgid(2) + 소유자 rwx(7) + 그룹 rwx(7) + 기타 없음(0)
sudo mkdir -p "$base/shared"
sudo chown root:devteam "$base/shared"
sudo chmod 2770 "$base/shared"

# 권한 거부 실습 대상. 권한은 "복구를 마친 상태"로 둡니다.
# 실습 중 권한을 뺀 채 다시 실행해도 되도록, 소유자 권한부터 돌려 놓습니다.
for item in notes.txt run.sh box box/data.txt; do
  if [ -e "$base/$item" ]; then chmod u+rwx "$base/$item"; fi
done
echo "secret note" > "$base/notes.txt"
chmod 644 "$base/notes.txt"
printf '#!/bin/bash\nwhoami\n' > "$base/run.sh"
chmod 764 "$base/run.sh"
mkdir -p "$base/box"
echo "file inside box" > "$base/box/data.txt"
chmod 775 "$base/box"
chmod 664 "$base/box/data.txt"

# 만든 결과를 바로 보여 줍니다.
ls -ld "$base" "$base/shared"
id devuser
id guestuser
