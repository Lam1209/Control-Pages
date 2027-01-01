#!/bin/bash
# Chạy tweak trong SpringBoard của iPhone X ảo, iOS 16.4.  chay.sh <thư viện> <thư mục kết quả> [phần]
set -u
lib=$1; out=$2; part=${3:-}; mkdir -p "$out"; echo "$part" > "$out/phan"
runtime=$(xcrun simctl list runtimes | grep 'iOS 16' | grep -o 'com.apple.*' | tail -1)
id=$(xcrun simctl create X com.apple.CoreSimulator.SimDeviceType.iPhone-X "$runtime")
xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b | tail -1; sleep 5
in_sim() { xcrun simctl spawn "$id" "$@"; }
restart() { in_sim launchctl kill SIGKILL system/com.apple.SpringBoard || in_sim launchctl stop com.apple.SpringBoard; }
in_sim launchctl setenv CP_OUT "$out"
in_sim launchctl setenv DYLD_INSERT_LIBRARIES "$lib"
xcrun simctl io "$id" recordVideo --codec h264 --force "$out/quay.mp4" > "$out/quay.txt" 2>&1 & video=$!
restart
end=$((SECONDS + 330))
while [ $SECONDS -lt $end ] && [ ! -e "$out/xong" ]; do
  for request in "$out"/*.req; do
    [ -e "$request" ] || continue
    xcrun simctl io "$id" screenshot "${request%.req}.png" > /dev/null 2>&1; rm -f "$request"
  done
  # SpringBoard đã sập thì dừng ngay để đọc báo cáo, khỏi chờ hết giờ
  [ -n "$(find ~/Library/Logs/DiagnosticReports -name 'SpringBoard*' -newer "$out/quay.txt" 2>/dev/null | head -1)" ] && { echo "SpringBoard sập giữa chừng"; sleep 4; break; }
  # Kịch bản đứng yên quá 60 giây (không ghi thêm dòng nào) thì cũng dừng
  if [ -e "$out/ket-qua.txt" ] && [ $(( $(date +%s) - $(stat -f %m "$out/ket-qua.txt") )) -gt 60 ]; then echo "Kịch bản đứng giữa chừng"; break; fi
  sleep 0.1
done
kill -INT $video 2>/dev/null; wait $video 2>/dev/null
# Lượt hai: SpringBoard cố ý sập hai lần thì tweak phải tự tắt
need_crash=0; [ -z "$part" ] || [ "$part" = mo-rong ] && need_crash=1
if [ $need_crash = 1 ] && [ -e "$out/xong" ]; then
  touch "$out/sap"; restart
  end=$((SECONDS + 120))
  while [ $SECONDS -lt $end ] && [ ! -e "$out/xong-sap" ]; do sleep 1; done
fi
cp ~/Library/Logs/DiagnosticReports/SpringBoard* "$out/" 2>/dev/null
cat "$out/ket-qua.txt"; [ $need_crash = 0 ] || echo "== Tự tắt khi sập"; cat "$out/an-toan.txt" 2>/dev/null
[ "$(cat "$out/xong" 2>/dev/null)" = dat ] || { echo "::error::Có phần chưa đạt, xem ket-qua.txt"; exit 1; }
[ $need_crash = 0 ] && exit 0
[ -e "$out/xong-sap" ] && [ "$(wc -l < "$out/an-toan.txt")" -eq 3 ] || { echo "::error::Phần tự tắt chưa đúng"; exit 1; }
