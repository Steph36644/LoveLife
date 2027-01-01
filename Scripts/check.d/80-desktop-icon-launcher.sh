#!/bin/sh
set -eu

cli="$1"
case "$cli" in
    /*) ;;
    *) cli="$(pwd)/$cli" ;;
esac
repo_root="$(CDPATH= cd "$(dirname "$0")/../.." && pwd -P)"
cd "$repo_root"

CURRENT_CASE="setup"
open_test_app_bin=""

fail() {
    echo "FAIL(${CURRENT_CASE}): $*" >&2
    exit 1
}

try_quiet() {
    if "$@" >/dev/null 2>&1; then :; fi
}

app_pids_for_bin() {
    apb_bin="$1"
    ps -axo pid=,comm= | awk -v b="$apb_bin" '
        BEGIN { if (b ~ /^\/private\/var\//) sub(/^\/private\/var\//, "/var/", b) }
        {
            line = $0
            sub(/^[[:space:]]+/, "", line)
            pid = line
            sub(/[^0-9].*$/, "", pid)
            sub(/^[^[:space:]]+[[:space:]]+/, "", line)
            if (line ~ /^\/private\/var\//) sub(/^\/private\/var\//, "/var/", line)
            if (line == b && pid != "") print pid
        }'
}

alive_pids_from_list() {
    for apl_pid in $1; do
        if kill -0 "$apl_pid" 2>/dev/null; then printf '%s\n' "$apl_pid"; fi
    done
}

terminate_test_app() {
    case "${open_test_app_bin:-}" in
        "$scratch"/*) ;;
        *)
            fail "refusing to terminate process outside sandbox scratch: ${open_test_app_bin:-<empty>}"
            ;;
    esac
    st_pids="$(app_pids_for_bin "$open_test_app_bin")"
    for p in $st_pids; do
        if ! kill "$p" 2>/dev/null; then
            if kill -0 "$p" 2>/dev/null; then fail "failed to send TERM to test app pid $p"; fi
        fi
    done
    i=0
    while [ "$i" -lt 16 ]; do
        st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
        [ -z "$st_left" ] && break
        sleep 0.5
        i=$((i + 1))
    done
    st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
    for p in $st_left; do
        if ! kill -KILL "$p" 2>/dev/null; then
            if kill -0 "$p" 2>/dev/null; then fail "failed to send KILL to test app pid $p"; fi
        fi
    done
    j=0
    while [ "$j" -lt 20 ]; do
        st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
        [ -z "$st_left" ] && break
        sleep 0.25
        j=$((j + 1))
    done
    st_left="$(alive_pids_from_list "$st_pids" | tr '\n' ' ')"
    [ -z "$st_left" ] || fail "test app processes still running after TERM+KILL: $st_left"
    open_test_app_bin=""
}

force_cleanup() {
    trap - EXIT
    fc_check=""
    case "${open_test_app_bin:-}" in
        "$scratch"/*)
            fc_pids="$(app_pids_for_bin "$open_test_app_bin")"
            for p in $fc_pids; do
                try_quiet kill "$p"
            done
            sleep 1
            fc_left="$(app_pids_for_bin "$open_test_app_bin")"
            for p in $fc_left; do
                try_quiet kill -KILL "$p"
            done
            fc_n=0
            while [ "$fc_n" -lt 20 ]; do
                fc_check="$(app_pids_for_bin "$open_test_app_bin")"
                [ -z "$fc_check" ] && break
                sleep 0.25
                fc_n=$((fc_n + 1))
            done
            fc_check="$(app_pids_for_bin "$open_test_app_bin")"
            ;;
    esac
    if [ -z "$fc_check" ] && [ -n "${scratch:-}" ] && [ -d "$scratch" ]; then
        try_quiet rm -rf "$scratch"
    fi
}

[ -x "$cli" ] || fail "lovelife CLI not executable (run swift build first): $cli"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap force_cleanup EXIT

stat_val() {
    awk -F= -v k="$2" '$1 == k { print $2 }' "$1"
}

sips_prop() {
    sips -g "$2" "$1" 2>/dev/null | awk -v k="$2" '$1 == k ":" { print $2 }'
}

ICONSET_FILES="icon_16x16.png icon_16x16@2x.png icon_32x32.png icon_32x32@2x.png icon_128x128.png icon_128x128@2x.png icon_256x256.png icon_256x256@2x.png icon_512x512.png icon_512x512@2x.png"

assert_iconset_10() {
    ais_dir="$1"
    [ -d "$ais_dir" ] || fail "iconset dir missing: $ais_dir"
    [ "$(ls "$ais_dir" | wc -l | tr -d ' ')" = "10" ] || fail "iconset must contain exactly 10 files"
    for f in $ICONSET_FILES; do
        [ -s "$ais_dir/$f" ] || fail "iconset missing or empty file: $f"
    done
}

generate_iconset_from() {
    gis_src="$1"
    gis_dir="$2"
    rm -rf "$gis_dir"
    mkdir -p "$gis_dir"
    sips -s format png -z 16 16 "$gis_src" --out "$gis_dir/icon_16x16.png" >/dev/null
    sips -s format png -z 32 32 "$gis_src" --out "$gis_dir/icon_16x16@2x.png" >/dev/null
    sips -s format png -z 32 32 "$gis_src" --out "$gis_dir/icon_32x32.png" >/dev/null
    sips -s format png -z 64 64 "$gis_src" --out "$gis_dir/icon_32x32@2x.png" >/dev/null
    sips -s format png -z 128 128 "$gis_src" --out "$gis_dir/icon_128x128.png" >/dev/null
    sips -s format png -z 256 256 "$gis_src" --out "$gis_dir/icon_128x128@2x.png" >/dev/null
    sips -s format png -z 256 256 "$gis_src" --out "$gis_dir/icon_256x256.png" >/dev/null
    sips -s format png -z 512 512 "$gis_src" --out "$gis_dir/icon_256x256@2x.png" >/dev/null
    sips -s format png -z 512 512 "$gis_src" --out "$gis_dir/icon_512x512.png" >/dev/null
    sips -s format png -z 1024 1024 "$gis_src" --out "$gis_dir/icon_512x512@2x.png" >/dev/null
}

test_master_icon_source() {
    src="Assets/Icon/AppIcon-1024.png"
    [ -f "$src" ] || fail "missing icon asset source"
    [ ! -L "$src" ] || fail "asset source must be a regular file"
    [ "$(sips_prop "$src" pixelWidth)" = "1024" ] || fail "master icon pixelWidth must be 1024"
    [ "$(sips_prop "$src" pixelHeight)" = "1024" ] || fail "master icon pixelHeight must be 1024"
    [ "$(sips_prop "$src" hasAlpha)" = "yes" ] || fail "master icon hasAlpha must be yes"

    is_dir="$scratch/iconset-check/AppIcon.iconset"
    generate_iconset_from "$src" "$is_dir"
    assert_iconset_10 "$is_dir"

    icns_test="$scratch/AppIcon-test.icns"
    iconutil -c icns "$is_dir" -o "$icns_test" >/dev/null 2>&1 || fail "iconutil failed to create icns from master asset"
    [ -s "$icns_test" ] || fail "generated icns is empty"
    [ "$(dd if="$icns_test" bs=4 count=1 2>/dev/null)" = "icns" ] || fail "icns magic header mismatch"
    [ "$(sips_prop "$icns_test" format)" = "icns" ] || fail "sips format for icns must be icns"

    iconutil -c iconset "$icns_test" -o "$scratch/roundtrip.iconset" >/dev/null 2>&1 || fail "iconutil failed to unpack icns back to iconset"
    assert_iconset_10 "$scratch/roundtrip.iconset"
}

assert_plist_keys() {
    pl_file="$1"
    plutil -lint "$pl_file" >/dev/null || fail "Info.plist lint failed"
    [ "$(plutil -extract CFBundleIconFile raw -o - "$pl_file")" = "AppIcon" ] || fail "CFBundleIconFile must be AppIcon"
    [ "$(plutil -extract CFBundleIdentifier raw -o - "$pl_file")" = "local.lovelife.desktop" ] || fail "CFBundleIdentifier mismatch"
    [ "$(plutil -extract CFBundleName raw -o - "$pl_file")" = "LoveLife" ] || fail "CFBundleName mismatch"
    [ "$(plutil -extract CFBundleDisplayName raw -o - "$pl_file")" = "爱生活" ] || fail "CFBundleDisplayName mismatch"
    [ "$(plutil -extract CFBundleExecutable raw -o - "$pl_file")" = "LoveLifeDesktop" ] || fail "CFBundleExecutable mismatch"
    [ "$(plutil -extract CFBundlePackageType raw -o - "$pl_file")" = "APPL" ] || fail "CFBundlePackageType mismatch"
    [ "$(plutil -extract CFBundleShortVersionString raw -o - "$pl_file")" = "0.1.0" ] || fail "CFBundleShortVersionString mismatch"
    [ "$(plutil -extract CFBundleVersion raw -o - "$pl_file")" = "1" ] || fail "CFBundleVersion mismatch"
    [ "$(plutil -extract CFBundleDevelopmentRegion raw -o - "$pl_file")" = "zh_CN" ] || fail "CFBundleDevelopmentRegion mismatch"
    [ "$(plutil -extract LSMinimumSystemVersion raw -o - "$pl_file")" = "14.0" ] || fail "LSMinimumSystemVersion mismatch"
    if plutil -extract LSEnvironment raw -o - "$pl_file" >/dev/null 2>&1; then
        fail "LSEnvironment must not exist in Info.plist"
    fi
}

test_build_app_icon_bundle_and_signature() {
    app=".build/LoveLife.app"
    sh Scripts/build-app.sh >"$scratch/build.out" 2>"$scratch/build.err" || {
        tail -n 20 "$scratch/build.err" >&2
        fail "Scripts/build-app.sh failed"
    }
    assert_plist_keys "$app/Contents/Info.plist"

    icns="$app/Contents/Resources/AppIcon.icns"
    [ -s "$icns" ] || fail "AppIcon.icns missing or empty in Resources"
    [ "$(dd if="$icns" bs=4 count=1 2>/dev/null)" = "icns" ] || fail "bundled icns header mismatch"
    [ "$(sips_prop "$icns" format)" = "icns" ] || fail "bundled icns format must be icns"

    iconutil -c iconset "$icns" -o "$scratch/bundle-roundtrip.iconset" >/dev/null 2>&1 || fail "cannot unpack bundled icns"
    assert_iconset_10 "$scratch/bundle-roundtrip.iconset"
    [ "$(sips_prop "$scratch/bundle-roundtrip.iconset/icon_16x16.png" pixelWidth)" = "16" ] || fail "16x16 icon size mismatch"
    [ "$(sips_prop "$scratch/bundle-roundtrip.iconset/icon_512x512@2x.png" pixelWidth)" = "1024" ] || fail "1024 icon size mismatch"
    codesign --verify --strict "$app" >/dev/null 2>&1 || fail "codesign verify failed after icon bundling"

    stale="$app/Contents/Resources/stale-leftover.txt"
    printf 'stale' > "$stale"
    sh Scripts/build-app.sh >/dev/null 2>"$scratch/build2.err" || fail "second build-app failed"
    [ ! -e "$stale" ] || fail "build-app.sh did not clean stale files before rebuilding bundle"
    codesign --verify --strict "$app" >/dev/null 2>&1 || fail "codesign verify failed on clean rebuild"

    # Early source icon contract: must reject before swift build and leave no .build app behind
    make_source_fixture_repo() {
        mfs_repo="$1"
        mkdir -p "$mfs_repo/Scripts" "$mfs_repo/Assets/Icon"
        cp Scripts/build-app.sh "$mfs_repo/Scripts/build-app.sh"
    }
    for mode in small noalpha missing symlink; do
        repo_s="$scratch/build-src-$mode"
        make_source_fixture_repo "$repo_s"
        dest_icon="$repo_s/Assets/Icon/AppIcon-1024.png"
        case "$mode" in
            small)
                sips -s format png -z 512 512 Assets/Icon/AppIcon-1024.png --out "$dest_icon" >/dev/null 2>&1
                ;;
            noalpha)
                sips -s format jpeg Assets/Icon/AppIcon-1024.png --out "$repo_s/tmp.jpg" >/dev/null 2>&1
                sips -s format png "$repo_s/tmp.jpg" --out "$dest_icon" >/dev/null 2>&1
                rm -f "$repo_s/tmp.jpg"
                ;;
            missing)
                ;;
            symlink)
                cp Assets/Icon/AppIcon-1024.png "$repo_s/real-icon.png"
                ln -s "$repo_s/real-icon.png" "$dest_icon"
                ;;
        esac
        b_rc=0
        ( cd "$repo_s" && sh Scripts/build-app.sh ) >"$scratch/bs-$mode.out" 2>"$scratch/bs-$mode.err" || b_rc=$?
        [ "$b_rc" -ne 0 ] || fail "build-app with bad source icon ($mode) unexpectedly succeeded"
        grep -q 'build-app: Assets/Icon/AppIcon-1024.png' "$scratch/bs-$mode.err" || {
            tail -n 5 "$scratch/bs-$mode.err" >&2
            fail "build-app bad source ($mode) must emit clear build-app: error on stderr"
        }
        [ ! -e "$repo_s/.build" ] || fail "build-app bad source ($mode) ran build/created .build before validating source"
    done
}

expect_arg_error() {
    label="$1"
    shift
    actual=0
    ( cd "$scratch" && HOME="$scratch/fake-home" sh "$repo_root/Scripts/install-app.sh" "$@" ) >"$scratch/arg.out" 2>"$scratch/arg.err" || actual=$?
    [ "$actual" -eq 2 ] || fail "$label: expected exit 2, got $actual"
    [ ! -s "$scratch/arg.out" ] || fail "$label: stdout must be empty"
    [ -s "$scratch/arg.err" ] || fail "$label: stderr must be non-empty"
    [ "$(wc -l < "$scratch/arg.err" | tr -d ' ')" -eq 1 ] || fail "$label: stderr must be one line"
    grep -q '^install-app: ' "$scratch/arg.err" || fail "$label: stderr must start with install-app: "
}

test_install_help_and_invalid_args() {
    [ -f Scripts/install-app.sh ] || fail "missing Scripts/install-app.sh"
    mkdir -p "$scratch/fake-home"

    HOME="$scratch/fake-home" sh Scripts/install-app.sh --help >"$scratch/help.out" 2>"$scratch/help.err" || fail "--help must exit 0"
    grep -q -- '--dest-dir' "$scratch/help.out" || fail "--help missing --dest-dir"
    grep -q -- '--desktop-dir' "$scratch/help.out" || fail "--help missing --desktop-dir"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh -h >"$scratch/help2.out" 2>"$scratch/help2.err" || fail "-h must exit 0"

    expect_arg_error dest-relative --desktop-dir "$scratch/safe-desk" --dest-dir "ll18-relative-test/d"
    expect_arg_error dest-empty --desktop-dir "$scratch/safe-desk" --dest-dir ""
    expect_arg_error dest-root --desktop-dir "$scratch/safe-desk" --dest-dir /
    expect_arg_error desk-relative --dest-dir "$scratch/safe-d" --desktop-dir "ll18-relative-test/desk"
    expect_arg_error desk-empty --dest-dir "$scratch/safe-d" --desktop-dir ""
    expect_arg_error desk-root --dest-dir "$scratch/safe-d" --desktop-dir /
    expect_arg_error dest-lf --desktop-dir "$scratch/safe-desk" --dest-dir "$(printf '%s/bad_lf\npath' "$scratch")"
    expect_arg_error dest-cr --desktop-dir "$scratch/safe-desk" --dest-dir "$(printf '%s/bad_cr\rpath' "$scratch")"
    expect_arg_error dest-tab --desktop-dir "$scratch/safe-desk" --dest-dir "$(printf '%s/bad_tab\tpath' "$scratch")"
    expect_arg_error unknown-flag --dest-dir "$scratch/safe-d" --desktop-dir "$scratch/safe-desk" --unknown-flag
    expect_arg_error missing-dest-value --desktop-dir "$scratch/safe-desk" --dest-dir "$scratch/safe-d" --dest-dir
    expect_arg_error missing-desk-value --dest-dir "$scratch/safe-d" --desktop-dir "$scratch/safe-desk" --desktop-dir
    expect_arg_error positional --dest-dir "$scratch/safe-d" --desktop-dir "$scratch/safe-desk" /some/positional
    expect_arg_error dest-dotdot --desktop-dir "$scratch/safe-desk" --dest-dir "$scratch/parent/../escape"
    expect_arg_error desk-dotdot --dest-dir "$scratch/safe-d" --desktop-dir "$scratch/parent/../desk-escape"
    expect_arg_error dest-doubleslash --desktop-dir "$scratch/safe-desk" --dest-dir "//double-slash-dir"

    [ ! -e "$scratch/fake-home/Desktop" ] || fail "fake-home Desktop must not be created"
    [ ! -e "$scratch/fake-home/Applications" ] || fail "fake-home Applications must not be created"
    [ ! -e "$repo_root/ll18-relative-test" ] || fail "repo relative test dir must not be created"
}

assert_runtime_fail() {
    arf_label="$1"
    shift
    actual=0
    HOME="$scratch/fake-home" sh Scripts/install-app.sh "$@" >"$scratch/rt.out" 2>"$scratch/rt.err" || actual=$?
    [ "$actual" -eq 1 ] || fail "$arf_label: expected exit 1, got $actual"
    [ ! -s "$scratch/rt.out" ] || fail "$arf_label: stdout must be empty on failure"
    [ -s "$scratch/rt.err" ] || fail "$arf_label: stderr must be non-empty"
    IFS= read -r first_line < "$scratch/rt.err"
    case "$first_line" in
        "install-app: "*) ;;
        *) fail "$arf_label: stderr first line must start with install-app: (got: $first_line)" ;;
    esac
}

test_install_to_override_dirs_idempotent() {
    dest="$scratch/dest parent/apps"
    desk="$scratch/desktop parent/new desk"
    [ ! -e "$dest" ] && [ ! -e "$desk" ] || fail "sandbox nested dirs must not pre-exist"

    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$dest" --desktop-dir "$desk" >"$scratch/install1.out" 2>"$scratch/install1.err" || {
        tail -n 30 "$scratch/install1.err" >&2
        fail "first install-app failed"
    }
    [ -d "$dest" ] || fail "dest dir was not auto-created"
    [ -d "$desk" ] || fail "desktop dir was not auto-created"
    [ "$(wc -l < "$scratch/install1.out" | tr -d ' ')" = "2" ] || fail "install stdout must be exactly 2 lines"

    dest_phys="$(cd "$dest" && pwd -P)"
    desk_phys="$(cd "$desk" && pwd -P)"
    [ "$(sed -n '1p' "$scratch/install1.out")" = "$dest_phys/LoveLife.app" ] || fail "stdout line 1 mismatch"
    [ "$(sed -n '2p' "$scratch/install1.out")" = "$desk_phys/爱生活" ] || fail "stdout line 2 mismatch"

    installed="$dest/LoveLife.app"
    [ -d "$installed" ] || fail "installed app dir missing"
    [ -x "$installed/Contents/MacOS/LoveLifeDesktop" ] || fail "installed executable missing"
    codesign --verify --strict "$installed" >/dev/null 2>&1 || fail "installed app codesign invalid"
    assert_plist_keys "$installed/Contents/Info.plist"
    [ -s "$installed/Contents/Resources/AppIcon.icns" ] || fail "installed AppIcon.icns missing"
    [ "$(sips_prop "$installed/Contents/Resources/AppIcon.icns" format)" = "icns" ] || fail "installed icns format invalid"

    link="$desk/爱生活"
    [ -f "$link" ] || fail "desktop alias missing"
    [ ! -L "$link" ] || fail "desktop entry must be Finder alias, not symlink"
    tool_alias="$repo_root/.build/tools/make-finder-alias"
    [ -x "$tool_alias" ] || fail "compiled make-finder-alias tool missing"
    resolved_path="$("$tool_alias" resolve "$link" 2>"$scratch/resolve1.err")" || fail "resolve failed on installed alias"
    [ "$(cd "$resolved_path" && pwd -P)" = "$(cd "$installed" && pwd -P)" ] || fail "resolved alias path does not match installed app"

    mkdir -p "$desk/keep folder"
    printf 'top-keep' > "$desk/keep.txt"
    printf 'nested-keep' > "$desk/keep folder/note.txt"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$dest" --desktop-dir "$desk" >"$scratch/install2.out" 2>"$scratch/install2.err" || {
        tail -n 30 "$scratch/install2.err" >&2
        fail "second idempotent install failed"
    }
    codesign --verify --strict "$installed" >/dev/null 2>&1 || fail "codesign invalid after reinstall"
    [ "$(cat "$desk/keep.txt")" = "top-keep" ] || fail "unrelated desktop file modified"
    [ "$(cat "$desk/keep folder/note.txt")" = "nested-keep" ] || fail "unrelated desktop subdir file modified"
    [ "$(LC_ALL=C ls -A "$desk" | LC_ALL=C sort)" = "$(printf 'keep folder\nkeep.txt\n爱生活' | LC_ALL=C sort)" ] || fail "unexpected leftovers in desktop dir"
    [ "$(ls -A "$dest")" = "LoveLife.app" ] || fail "unexpected leftovers in install parent dir"
}

test_install_collision_protection() {
    deskA="$scratch/deskA"
    mkdir -p "$deskA"
    printf 'USER-DATA' > "$deskA/爱生活"
    destA="$scratch/destA"
    assert_runtime_fail regular-file --dest-dir "$destA" --desktop-dir "$deskA"
    [ "$(cat "$deskA/爱生活")" = "USER-DATA" ] || fail "regular file content was overwritten"
    [ "$(LC_ALL=C ls -A "$deskA")" = "爱生活" ] || fail "regular file case left unexpected desktop entries"
    [ ! -e "$destA/LoveLife.app" ] || fail "precheck must run before app installation on conflict"

    deskB="$scratch/deskB"
    mkdir -p "$deskB/爱生活"
    printf 'DIR-KEEP' > "$deskB/爱生活/inside.txt"
    destB="$scratch/destB"
    assert_runtime_fail directory-conflict --dest-dir "$destB" --desktop-dir "$deskB"
    [ "$(cat "$deskB/爱生活/inside.txt")" = "DIR-KEEP" ] || fail "existing directory was modified"
    [ ! -e "$destB/LoveLife.app" ] || fail "directory conflict must not install app"
    [ "$(ls -A "$deskB")" = "爱生活" ] || fail "directory conflict left desktop temp files"

    deskC="$scratch/deskC"
    mkdir -p "$deskC"
    ln -s "$scratch/some-target" "$deskC/爱生活"
    destC="$scratch/destC"
    assert_runtime_fail symlink-conflict --dest-dir "$destC" --desktop-dir "$deskC"
    [ -L "$deskC/爱生活" ] || fail "existing symlink replaced on conflict"
    [ "$(readlink "$deskC/爱生活")" = "$scratch/some-target" ] || fail "existing symlink target changed"
    [ ! -e "$destC/LoveLife.app" ] || fail "symlink conflict must not install app"

    printf 'plain' > "$scratch/not-a-dir"
    mkdir -p "$scratch/desk-ok"
    assert_runtime_fail dest-parent-file --dest-dir "$scratch/not-a-dir" --desktop-dir "$scratch/desk-ok"
    [ "$(cat "$scratch/not-a-dir")" = "plain" ] || fail "file used as dest parent was modified"
    [ -z "$(ls -A "$scratch/desk-ok")" ] || fail "dest parent conflict must not write desktop"

    d_dest="$scratch/dangling dest"
    d_desk="$scratch/dangling desk"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$d_dest" --desktop-dir "$d_desk" >"$scratch/d1.out" 2>"$scratch/d1.err" || fail "setup install for dangling alias failed"
    mv "$d_dest/LoveLife.app" "$scratch/moved-away-app.app"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$d_dest" --desktop-dir "$d_desk" >"$scratch/d2.out" 2>"$scratch/d2.err" || {
        tail -n 30 "$scratch/d2.err" >&2
        fail "reinstall over dangling alias must succeed"
    }
    d_tool="$repo_root/.build/tools/make-finder-alias"
    d_resolved="$("$d_tool" resolve "$d_desk/爱生活" 2>"$scratch/d-resolve.err")" || fail "resolve failed on replaced dangling alias"
    [ "$(cd "$d_resolved" && pwd -P)" = "$(cd "$d_dest/LoveLife.app" && pwd -P)" ] || fail "dangling alias not replaced to new install path"
    codesign --verify --strict "$d_dest/LoveLife.app" >/dev/null 2>&1 || fail "reinstalled app codesign invalid"

    # Install target identity protection: refuse non-LoveLife dir / regular file / symlink / foreign bundle id
    idesk="$scratch/id-desk"
    mkdir -p "$idesk"

    id1="$scratch/id-nonlove"
    mkdir -p "$id1/LoveLife.app/user-subdir"
    printf 'precious-content' > "$id1/LoveLife.app/user-subdir/precious.txt"
    assert_runtime_fail dest-nonelove-dir --dest-dir "$id1" --desktop-dir "$idesk"
    [ "$(cat "$id1/LoveLife.app/user-subdir/precious.txt")" = "precious-content" ] || fail "non-LoveLife precious.txt was modified or deleted"
    [ "$(ls -A "$id1")" = "LoveLife.app" ] || fail "non-LoveLife dir case left temp/backup dirs or replaced target"

    id2="$scratch/id-regfile"
    mkdir -p "$id2"
    printf 'REG-APP-KEEP' > "$id2/LoveLife.app"
    assert_runtime_fail dest-app-regular-file --dest-dir "$id2" --desktop-dir "$idesk"
    [ "$(cat "$id2/LoveLife.app")" = "REG-APP-KEEP" ] || fail "regular file at LoveLife.app was modified"
    [ "$(ls -A "$id2")" = "LoveLife.app" ] || fail "regular file target case left temp/backup dirs"

    id3="$scratch/id-symlink"
    mkdir -p "$id3"
    ln -s "$scratch/some-dir-for-id3" "$id3/LoveLife.app"
    assert_runtime_fail dest-app-symlink --dest-dir "$id3" --desktop-dir "$idesk"
    [ -L "$id3/LoveLife.app" ] || fail "symlink at LoveLife.app was replaced"
    [ "$(readlink "$id3/LoveLife.app")" = "$scratch/some-dir-for-id3" ] || fail "symlink target changed"

    id4="$scratch/id-other-bid"
    mkdir -p "$id4/LoveLife.app/Contents"
    cp .build/LoveLife.app/Contents/Info.plist "$id4/LoveLife.app/Contents/Info.plist"
    plutil -replace CFBundleIdentifier -string com.example.other "$id4/LoveLife.app/Contents/Info.plist"
    printf 'other-app-data' > "$id4/LoveLife.app/precious.txt"
    assert_runtime_fail dest-other-bundle-id --dest-dir "$id4" --desktop-dir "$idesk"
    [ "$(cat "$id4/LoveLife.app/precious.txt")" = "other-app-data" ] || fail "foreign bundle .app data was modified"
    [ "$(ls -A "$id4")" = "LoveLife.app" ] || fail "foreign bundle id case left temp/backup dirs"

    # Normal existing LoveLife.app still upgrades idempotently (also covered by test 4)
    assert_ok_upgrade_dir="$scratch/id-valid-old"
    mkdir -p "$assert_ok_upgrade_dir"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$assert_ok_upgrade_dir" --desktop-dir "$idesk" >/dev/null 2>"$scratch/valid-upg1.err" || fail "initial valid install failed"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$assert_ok_upgrade_dir" --desktop-dir "$idesk" >/dev/null 2>"$scratch/valid-upg2.err" || fail "valid LoveLife.app upgrade failed"
    codesign --verify --strict "$assert_ok_upgrade_dir/LoveLife.app" >/dev/null 2>&1 || fail "upgraded app signature invalid"

    # C create must refuse an already-existing output path and leave it untouched
    printf 'EXISTING-ALIAS-FILE' > "$scratch/existing-out-alias"
    c_rc=0
    "$d_tool" create "$assert_ok_upgrade_dir/LoveLife.app" "$scratch/existing-out-alias" >/dev/null 2>&1 || c_rc=$?
    [ "$c_rc" -ne 0 ] || fail "C create must refuse pre-existing output path"
    [ "$(cat "$scratch/existing-out-alias")" = "EXISTING-ALIAS-FILE" ] || fail "C create modified pre-existing output file"

    # Final codesign --verify failure on installed path must trigger full rollback of old bundle
    rb_dest="$scratch/rollback dest"
    rb_desk="$scratch/rollback desk"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$rb_dest" --desktop-dir "$rb_desk" >/dev/null 2>"$scratch/rb-init.err" || fail "initial install before rollback test failed"
    rb_app="$rb_dest/LoveLife.app"
    before_inode="$(stat -f '%i' "$rb_app")"
    before_sum="$(shasum -a 256 "$rb_app/Contents/MacOS/LoveLifeDesktop" | awk '{print $1}')"

    shim_dir="$scratch/fake-codesign-bin"
    mkdir -p "$shim_dir"
    cat > "$shim_dir/codesign" <<'SHIM'
#!/bin/sh
is_verify=0
last=""
for a in "$@"; do
    case "$a" in
        --verify|verify) is_verify=1 ;;
    esac
    last="$a"
done
if [ "$is_verify" -eq 1 ] && [ -n "${FAIL_TARGET:-}" ] && [ "$last" = "$FAIL_TARGET" ]; then
    echo "simulated final codesign verify failure" >&2
    exit 1
fi
exec /usr/bin/codesign "$@"
SHIM
    chmod +x "$shim_dir/codesign"

    rb_rc=0
    PATH="$shim_dir:$PATH" HOME="$scratch/fake-home" FAIL_TARGET="$rb_app" sh Scripts/install-app.sh --dest-dir "$rb_dest" --desktop-dir "$rb_desk" >"$scratch/rb.out" 2>"$scratch/rb.err" || rb_rc=$?
    [ "$rb_rc" -eq 1 ] || fail "expected exit 1 on simulated final codesign failure, got $rb_rc"
    [ ! -s "$scratch/rb.out" ] || fail "rollback run stdout must be empty"
    [ -s "$scratch/rb.err" ] || fail "rollback run stderr must be non-empty"
    IFS= read -r rb_first < "$scratch/rb.err"
    case "$rb_first" in
        "install-app: "*) ;;
        *) fail "rollback stderr first line must start with install-app: (got $rb_first)" ;;
    esac
    /usr/bin/codesign --verify --strict "$rb_app" >/dev/null 2>&1 || fail "restored old app failed codesign verify"
    [ "$(stat -f '%i' "$rb_app")" = "$before_inode" ] || fail "restored app inode differs: old bundle was not restored"
    [ "$(shasum -a 256 "$rb_app/Contents/MacOS/LoveLifeDesktop" | awk '{print $1}')" = "$before_sum" ] || fail "restored app binary hash differs"
    [ "$(ls -A "$rb_dest")" = "LoveLife.app" ] || fail "rollback left staging/backup leftovers in install parent"
}

test_desktop_launcher_open_isolated_data_dir() {
    t6_dest="$scratch/t6 dest"
    t6_desk="$scratch/t6 desk"
    HOME="$scratch/fake-home" sh Scripts/install-app.sh --dest-dir "$t6_dest" --desktop-dir "$t6_desk" >"$scratch/t6-install.out" 2>"$scratch/t6-install.err" || {
        tail -n 30 "$scratch/t6-install.err" >&2
        fail "test 6 install-app failed"
    }
    installed="$t6_dest/LoveLife.app"
    link="$t6_desk/爱生活"
    [ -x "$installed/Contents/MacOS/LoveLifeDesktop" ] || fail "test 6 installed binary missing"
    [ -f "$link" ] || fail "test 6 alias missing"

    iso_data="$scratch/open-launch-data"
    [ ! -e "$iso_data/LoveLife.sqlite" ] || fail "isolated db must not pre-exist"
    bin_dir_phys="$(cd "$installed/Contents/MacOS" && pwd -P)"
    open_test_app_bin="$bin_dir_phys/LoveLifeDesktop"

    neg_rc=0
    open -n --env LOVELIFE_DATA_DIR="$iso_data" "$scratch/nonexistent-alias-path" >"$scratch/open-neg.out" 2>"$scratch/open-neg.err" || neg_rc=$?
    [ "$neg_rc" -ne 0 ] || fail "open on nonexistent alias must fail (falsifiability check)"

    open -n --env LOVELIFE_DATA_DIR="$iso_data" "$link" >"$scratch/open.out" 2>"$scratch/open.err" || {
        cat "$scratch/open.err" >&2
        fail "open -n --env on sandbox alias failed"
    }

    v1=""
    v2=""
    n=0
    while [ "$n" -lt 60 ]; do
        if [ -f "$iso_data/LoveLife.sqlite" ]; then
            v1="$(sqlite3 "$iso_data/LoveLife.sqlite" 'PRAGMA user_version;' 2>/dev/null || printf 'err')"
            v2="$(sqlite3 "$iso_data/LoveLife.sqlite" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='tasks';" 2>/dev/null || printf 'err')"
            if [ "$v1" = "2" ] && [ "$v2" = "1" ]; then
                break
            fi
        fi
        sleep 0.5
        n=$((n + 1))
    done
    if [ "${v1:-}" != "2" ] || [ "${v2:-}" != "1" ]; then
        fail "isolated db schema/user_version not ready after timeout (user_version=$v1 tasks_tables=$v2)"
    fi
    [ -f "$iso_data/LoveLife.sqlite" ] || fail "isolated sqlite was not created by launched app"

    t6_pids="$(app_pids_for_bin "$open_test_app_bin")"
    [ -n "$t6_pids" ] || fail "sandbox app process not found by exact comm path"

    new_json="$(env LOVELIFE_DATA_DIR="$iso_data" "$cli" --json add '双击隔离库验证' --date 2027-01-15)"
    tid="$(printf '%s' "$new_json" | plutil -extract id raw -o - -)"
    got_title="$(env LOVELIFE_DATA_DIR="$iso_data" "$cli" --json task "$tid" | plutil -extract title raw -o - -)"
    [ "$got_title" = "双击隔离库验证" ] || fail "CLI could not read task from isolated launched db"

    t6_bin="$open_test_app_bin"
    terminate_test_app
    [ -s "$iso_data/LoveLife.sqlite" ] || fail "isolated db missing after clean shutdown"
    [ -z "$(app_pids_for_bin "$t6_bin")" ] || fail "sandbox app process still running after termination: $(app_pids_for_bin "$t6_bin")"
}

test_readme_documents_install_and_isolation() {
    grep -q 'Scripts/install-app.sh' README.md || fail "README missing Scripts/install-app.sh"
    grep -q -- '--dest-dir' README.md || fail "README missing --dest-dir"
    grep -q -- '--desktop-dir' README.md || fail "README missing --desktop-dir"
    grep -q '/Applications/LoveLife.app' README.md || fail "README missing /Applications/LoveLife.app"
    grep -q 'LOVELIFE_DATA_DIR' README.md || fail "README missing LOVELIFE_DATA_DIR isolation docs"
    grep -q 'AppIcon' README.md || fail "README missing AppIcon icon info"
    grep -q 'Figma' README.md || fail "README must note owner Figma icon source"
    if grep -q '临时占位' README.md; then fail "README must not describe current icon as placeholder"; fi
    grep -q '桌面人工复核入口' README.md || fail "README existing manual review section removed"
}

CURRENT_CASE="test_master_icon_source"
test_master_icon_source
CURRENT_CASE="test_build_app_icon_bundle_and_signature"
test_build_app_icon_bundle_and_signature
CURRENT_CASE="test_install_help_and_invalid_args"
test_install_help_and_invalid_args
CURRENT_CASE="test_install_to_override_dirs_idempotent"
test_install_to_override_dirs_idempotent
CURRENT_CASE="test_install_collision_protection"
test_install_collision_protection
CURRENT_CASE="test_desktop_launcher_open_isolated_data_dir"
test_desktop_launcher_open_isolated_data_dir
CURRENT_CASE="test_readme_documents_install_and_isolation"
test_readme_documents_install_and_isolation
