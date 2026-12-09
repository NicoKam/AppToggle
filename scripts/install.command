#!/bin/bash
# Standalone internal-test installer. No compiler, network, or private key required.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
readonly identifier=local.apptoggle.mac
readonly leaf=0E9152B441DA60DA0CD4CA7DC515436CCAFDCCDD
readonly requirement="identifier \"$identifier\" and certificate leaf = H\"$leaf\""
readonly destination=/Applications/AppToggle.app
readonly lock=/Applications/.AppToggle-install.lock
script_dir=$(cd -P -- "$(/usr/bin/dirname -- "$0")" && pwd -P)
readonly script="$script_dir/$(/usr/bin/basename -- "$0")"
readonly source_app="$script_dir/AppToggle.app"

fail() { printf '错误：%s\n' "$*" >&2; exit 1; }
usage() {
    printf '%s\n' \
        '用法：双击 install.command，或在终端运行 ./install.command' \
        '      ./install.command --check  只读检查源包、系统和目标，不安装、不启动' \
        '      ./install.command --help   显示说明' \
        '仅安装到 /Applications/AppToggle.app；升级前请退出 AppToggle。' \
        '需要权限时使用系统 sudo 提示；脚本不读取或保存密码。' \
        '仅运行本次明确受信任来源的内测包。先尝试打开 AppToggle；若被 Gatekeeper 拦截，' \
        '在一小时内前往系统设置 → 隐私与安全性 → 安全性 → 打开/仍要打开，' \
        '由你在系统界面输入登录密码以允许，再次启动；脚本不读取或保存密码。' \
        '运行中应用的窗口切换需要你自行允许 AppToggle 的辅助功能权限。' \
        '本包是本地证书签名的内测包，不是 Developer ID 公证包。'
}
[[ $# -le 1 ]] || fail '不支持安装路径或其他参数。'
mode=${1:-install}
case "$mode" in --help) usage; exit 0 ;; install|--check) ;; *) usage; exit 2 ;; esac
[[ $(/usr/bin/uname -s) == Darwin ]] || fail '仅支持 macOS。'
os=$(/usr/bin/sw_vers -productVersion)
major=${os%%.*}
[[ "$major" =~ ^[0-9]+$ && "$major" -ge 13 ]] || fail "需要 macOS 13 或更高版本；当前为 $os。"
if [[ $(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null || true) == 1 ]]; then
    readonly cpu=arm64
else
    readonly cpu=$(/usr/bin/uname -m)
fi
case "$cpu" in arm64|x86_64) ;; *) fail "不支持当前 CPU：$cpu。" ;; esac
[[ -d /Applications && ! -L /Applications ]] || fail '/Applications 不是真实目录；请手动处理，不进行安装。'

verify_app() {
    local app=$1 info executable kind
    [[ -d "$app" && ! -L "$app" && -d "$app/Contents" && ! -L "$app/Contents" && -d "$app/Contents/MacOS" && ! -L "$app/Contents/MacOS" ]] || fail "不是合法的独立应用目录：$app"
    info="$app/Contents/Info.plist"
    [[ -f "$info" && ! -L "$info" ]] || fail "缺少合法 Info.plist：$app"
    /usr/bin/plutil -lint "$info" >/dev/null || fail "Info.plist 无效：$app"
    [[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info") == "$identifier" ]] || fail "Bundle ID 不匹配；不会覆盖或删除：$app"
    [[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$info") == APPL ]] || fail "不是 APPL 应用：$app"
    [[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$info") == AppToggle ]] || fail "可执行文件名不匹配：$app"
    [[ $(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$info") == 13.0 ]] || fail "部署目标不匹配：$app"
    executable="$app/Contents/MacOS/AppToggle"
    [[ -f "$executable" && -x "$executable" && ! -L "$executable" ]] || fail "缺少合法可执行文件：$app"
    kind=$(/usr/bin/file -b "$executable")
    [[ "$kind" == *Mach-O* && "$kind" == *executable* && "$kind" == *"$cpu"* ]] || fail "可执行包不支持 $cpu：$app"
    /usr/bin/codesign --verify --deep --strict --all-architectures -R="$requirement" "$app" || fail "严格签名或预期 identifier/leaf 校验失败：$app"
}
check_destination() {
    [[ ! -L "$destination" ]] || fail '目标是符号链接；请先手动处理，不会跟随或替换。'
    if [[ -e "$destination" ]]; then verify_app "$destination"; fi
}
check_running() {
    local status=0
    /usr/bin/pgrep -x AppToggle >/dev/null 2>&1 || status=$?
    case "$status" in
        0) fail 'AppToggle 正在运行。请从菜单栏退出 AppToggle 后重试；不会强制终止。' ;;
        1) ;;
        *) fail '无法安全检查 AppToggle 是否正在运行。' ;;
    esac
}
verify_app "$source_app"
check_destination
check_running
if [[ "$mode" == --check ]]; then
    printf '只读检查通过：macOS %s，CPU %s，源包和已有目标身份/严格签名有效。\n' "$os" "$cpu"
    printf '%s\n' '未安装、未启动、未证明其他 Mac 首次打开或权限已授权。'
    exit 0
fi
if [[ ! -w /Applications || ( -e "$destination" && ! -w "$destination" ) ]]; then
    [[ $EUID -ne 0 ]] || fail '管理员仍无权写入目标；请检查目录权限或系统限制。'
    printf '%s\n' '需要管理员权限，接下来由系统 sudo 提示；密码不经过本脚本。'
    exec /usr/bin/sudo -- /bin/bash "$script"
fi
# A fixed lock serializes this installer; a pre-existing lock is never removed.
/bin/mkdir "$lock" 2>/dev/null || fail '安装锁已存在或权限不足；没有改动应用。确认无其他安装在进行后手动处理 /Applications/.AppToggle-install.lock。'
staging=''
transaction=0
new_placed=0
committed=0
cleanup() {
    local status=$?
    trap - EXIT HUP INT TERM
    set +e
    if [[ "$transaction" == 1 && "$committed" == 0 ]]; then
        if [[ "$new_placed" == 1 && ( -e "$destination" || -L "$destination" ) ]]; then
            /bin/mv "$destination" "$staging/Rejected.app" || printf '无法移出失败安装；请保留恢复目录。\n' >&2
        fi
        if [[ -d "$staging/Previous.app" ]]; then
            if [[ ! -e "$destination" && ! -L "$destination" ]]; then
                if /bin/mv "$staging/Previous.app" "$destination"; then
                    printf '原安装已恢复；本次安装未完成。\n' >&2
                else
                    printf '原安装恢复失败；仍保存在恢复目录，请手动恢复。\n' >&2
                fi
            else
                printf '目标已被占用，不能安全恢复；原安装保留在恢复目录。\n' >&2
            fi
        fi
        printf '未删除恢复目录：%s\n' "$staging" >&2
        [[ "$status" -ne 0 ]] || status=1
    elif [[ -n "$staging" ]]; then
        /bin/rm -rf "$staging" || printf '暂存目录清理失败：%s\n' "$staging" >&2
    fi
    /bin/rmdir "$lock" || printf '安装锁清理失败，请手动检查。\n' >&2
    exit "$status"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
staging=$(/usr/bin/mktemp -d /Applications/.AppToggle-stage.XXXXXX) || fail '无法创建暂存目录；原安装未改变。'
/bin/chmod 700 "$staging"
/usr/bin/ditto --rsrc --extattr --acl "$source_app" "$staging/New.app" || fail '复制失败；原安装未改变。'
verify_app "$staging/New.app"
check_destination
check_running
transaction=1
if [[ -e "$destination" ]]; then
    /bin/mv "$destination" "$staging/Previous.app" || fail '不能暂存原安装；停止安装。'
fi
[[ ! -e "$destination" && ! -L "$destination" ]] || fail '目标被其他操作占用；停止安装并保留原安装。'
/bin/mv "$staging/New.app" "$destination" || fail '不能移入新安装；将恢复原安装。'
new_placed=1
verify_app "$destination"
committed=1
printf '安装已完成并校验签名：%s（版本 %s，构建 %s）\n' "$destination" \
    "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$destination/Contents/Info.plist")" \
    "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$destination/Contents/Info.plist")"
printf '%s\n' \
    '首次系统允许打开与辅助功能授权仍需要你手动操作。' \
    '仅运行本次明确受信任来源的内测包；先尝试打开 AppToggle。' \
    '若被 Gatekeeper 拦截：在尝试打开后一小时内，前往系统设置 → 隐私与安全性 → 安全性 → 打开/仍要打开。' \
    '由你在系统界面输入登录密码以允许，再次启动；脚本不读取或保存密码。' \
    '运行中应用的窗口切换：系统设置中自行允许 AppToggle 的辅助功能权限。' \
    '若辅助功能列表中没有 AppToggle，点击“+”并选择 /Applications/AppToggle.app，再自行开启开关。'
if [[ $EUID -eq 0 ]]; then
    if [[ ${SUDO_UID:-} =~ ^[0-9]+$ && "$SUDO_UID" -ne 0 ]]; then
        if /usr/bin/sudo -u "#$SUDO_UID" -- /usr/bin/open "$destination"; then
            printf '%s\n' '已请求打开；系统接受请求不代表窗口已打开或权限已授予。'
        else
            printf '%s\n' '安装已完成，但打开请求失败；请手动打开 /Applications/AppToggle.app。' >&2
        fi
    else
        printf '%s\n' '安装已完成；请从自己的桌面会话手动打开 /Applications/AppToggle.app。'
    fi
elif /usr/bin/open "$destination"; then
    printf '%s\n' '已请求打开；系统接受请求不代表窗口已打开或权限已授予。'
else
    printf '%s\n' '安装已完成，但打开请求失败；请手动打开 /Applications/AppToggle.app。' >&2
fi
