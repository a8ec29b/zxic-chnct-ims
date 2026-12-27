#!/bin/sh
set -e

dir=/mnt/userdata/zxct-ims-start
smsims=/mnt/userdata/smsims
current=$(nv get path_sh)
program=/mnt/userdata/zxct-ims
archive=$program.gz
trap 'rm -f "$archive.next" "$program.next"' 0
tmp_path=$(cd -P /tmp && pwd -P)
tmp_mount_options=$(awk -v path="$tmp_path" '
    ($2 == "/" || $2 == path || index(path, $2 "/") == 1) && length($2) >= length(mountpoint) {
        mountpoint = $2
        options = $4
    }
    END { print options }
' /proc/mounts)
case ",$tmp_mount_options," in
    *,noexec,*)
        gunzip -c < "$archive.next" > "$program.next"
        chmod 700 "$program.next"
        mv "$program.next" "$program"
        rm -f "$archive.next" "$archive"
        echo "/tmp is mounted noexec. Installed the executable at $program."
        ;;
    *)
        mv "$archive.next" "$archive"
        rm -f "$program"
        ;;
esac
mkdir -p "$dir"
(umask 077; mkdir -p "$smsims")
cp "$(dirname "$0")/start.sh" "$dir/start.sh.next"
chmod 700 "$dir/start.sh.next"
mv "$dir/start.sh.next" "$dir/start.sh"
if [ "$current" = /sbin ] || [ "$current" = "$dir" ]; then
    cp "$(dirname "$0")/global.sh" "$dir/global.sh.next"
    chmod 700 "$dir/global.sh.next"
    mv "$dir/global.sh.next" "$dir/global.sh"
    nv set "path_sh=$dir"
    [ "$(nv get path_sh)" = "$dir" ]
else
    script=$current/global.sh
    [ -f "$script" ] && [ ! -L "$script" ] && [ -w "$script" ]
    cp -p "$script" "$script.next"
    sed '/^# zxct-ims startup begin$/,/^# zxct-ims startup end$/d' "$script" > "$script.clean"
    { head -n 1 "$script.clean"; cat "$(dirname "$0")/hook.sh"; sed '1d' "$script.clean"; } > "$script.next"
    rm -f "$script.clean"
    mv "$script.next" "$script"
fi
if [ "$(nv get need_support_sms)" = no ]; then
    nv set need_support_sms=yes
    [ "$(nv get need_support_sms)" = yes ]
fi
# Some firmware versions read the device SMS quota from this key with no default.
if grep -q sms_nv_capability /lib/libzte_pbm.so 2>/dev/null &&
   capacity=$(nv get sms_nv_capability); then
    case "$capacity" in
        ''|0)
            nv set sms_nv_capability=100
            [ "$(nv get sms_nv_capability)" = 100 ]
            echo "Restored the device SMS capacity to 100."
            ;;
    esac
fi
nv save
sync
if [ -f /tmp/zxct-ims-index.html ]; then
    (
        if [ -f "$archive" ]; then
            repair_dir=/tmp/zxct-ims-repair.$$
            (umask 077; mkdir "$repair_dir") || exit 1
            repair=$repair_dir/zxct-ims
            trap 'rm -f "$repair"; rmdir "$repair_dir"' 0
            gunzip -c "$archive" > "$repair" && chmod 700 "$repair" || exit 1
        else
            repair=$program
        fi
        "$repair" --restore-vendor-web
    ) || exit 1
fi
echo "Startup entry installed; it will run after the next reboot."
