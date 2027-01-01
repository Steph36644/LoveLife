#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

print_help() {
    cat <<'EOF'
Usage: sh Scripts/install-app.sh [--dest-dir <absolute-dir>] [--desktop-dir <absolute-dir>]

Builds LoveLife.app with its icon, ad-hoc signs it, installs it into
<dest-dir>/LoveLife.app (default: /Applications) and creates a Finder alias
at <desktop-dir>/爱生活 (default: $HOME/Desktop).
EOF
}

arg_fail() {
    printf 'install-app: %s\n' "$1" >&2
    exit 2
}

dest_dir="/Applications"
desktop_dir="${HOME:+${HOME}/Desktop}"

while [ $# -gt 0 ]; do
    case "$1" in
        --help|-h)
            print_help
            exit 0
            ;;
        --dest-dir|--desktop-dir)
            [ $# -ge 2 ] || arg_fail "missing value for option"
            if [ "$1" = "--dest-dir" ]; then
                dest_dir="$2"
            else
                desktop_dir="$2"
            fi
            shift 2
            ;;
        *)
            arg_fail "unknown or unsupported argument"
            ;;
    esac
done

validate_dir_arg() {
    vda_p="$1"
    [ -n "$vda_p" ] || arg_fail "directory argument must not be empty"
    [ "$vda_p" != "/" ] || arg_fail "root directory is not allowed"
    case "$vda_p" in
        //*) arg_fail "directory argument must not start with double slash" ;;
    esac
    case "$vda_p/" in
        */../*) arg_fail "directory argument must not contain .. path segments" ;;
    esac
    case "$vda_p" in
        /*) ;;
        *) arg_fail "directory argument must be an absolute path" ;;
    esac
    vda_raw="$(LC_ALL=C printf '%s' "$vda_p" | wc -c | tr -d ' ')"
    vda_clean="$(LC_ALL=C printf '%s' "$vda_p" | LC_ALL=C tr -d '\n\r\t' | wc -c | tr -d ' ')"
    [ "$vda_raw" = "$vda_clean" ] || arg_fail "directory argument contains forbidden control characters"
}

[ -n "$desktop_dir" ] || arg_fail "desktop directory is empty (HOME unset)"
validate_dir_arg "$dest_dir"
validate_dir_arg "$desktop_dir"

installed_app="$dest_dir/LoveLife.app"
desktop_entry="$desktop_dir/爱生活"
work_tmp=""
tmp_stage=""
backup_dir=""
tmp_desk=""
install_verified=0

try_quiet() {
    if "$@" >/dev/null 2>&1; then :; fi
}

cleanup_install() {
    ci_rc=$?
    trap - EXIT
    ci_restored=1
    if [ -n "${backup_dir:-}" ] && [ -d "$backup_dir/LoveLife.app" ] && [ "${install_verified:-0}" != "1" ]; then
        if [ -e "$installed_app" ] || [ -L "$installed_app" ]; then
            if [ -n "${tmp_stage:-}" ] && [ -d "$tmp_stage" ]; then
                try_quiet mv "$installed_app" "$tmp_stage/rollback-unverified.app"
            fi
            if [ -e "$installed_app" ] || [ -L "$installed_app" ]; then
                try_quiet rm -rf "$installed_app"
            fi
        fi
        if mv "$backup_dir/LoveLife.app" "$installed_app" 2>/dev/null; then
            ci_restored=1
        else
            ci_restored=0
        fi
    fi
    for ci_dir in "${tmp_stage:-}" "${tmp_desk:-}"; do
        case "$ci_dir" in
            */.lovelife-stage.*|*/.lovelife-install.*)
                if [ -n "$ci_dir" ] && [ -d "$ci_dir" ]; then try_quiet rm -rf "$ci_dir"; fi
                ;;
        esac
    done
    case "${backup_dir:-}" in
        */.lovelife-backup.*)
            if [ "${install_verified:-0}" = "1" ] || [ ! -e "$backup_dir/LoveLife.app" ]; then
                if [ -d "$backup_dir" ]; then try_quiet rm -rf "$backup_dir"; fi
            elif [ "$ci_restored" -eq 0 ]; then
                printf 'install-app: backup retained at %s\n' "$backup_dir" >&2
            fi
            ;;
    esac
    try_quiet rm -f ".build/tools/.make-finder-alias.tmp.$$"
    if [ -n "${work_tmp:-}" ] && [ "$work_tmp" != "/" ] && [ -d "$work_tmp" ]; then
        try_quiet rm -rf "$work_tmp"
    fi
    return "$ci_rc"
}

trap cleanup_install EXIT
on_signal() {
    printf 'install-app: interrupted by signal\n' >&2
    exit 1
}
trap on_signal HUP INT TERM

mktemp_or_die() {
    mtd_label="$1"
    mtd_tpl="$2"
    if [ -n "$mtd_tpl" ]; then
        if ! mtd_out="$(mktemp -d "$mtd_tpl" 2>&1)"; then
            printf 'install-app: %s failed\n' "$mtd_label" >&2
            printf '%s\n' "$mtd_out" >&2
            exit 1
        fi
    else
        if ! mtd_out="$(mktemp -d 2>&1)"; then
            printf 'install-app: %s failed\n' "$mtd_label" >&2
            printf '%s\n' "$mtd_out" >&2
            exit 1
        fi
    fi
    printf '%s\n' "$mtd_out"
}

run_or_fail() {
    rof_label="$1"
    shift
    if ! "$@" >"$work_tmp/step.out" 2>"$work_tmp/step.err"; then
        printf 'install-app: %s failed\n' "$rof_label" >&2
        cat "$work_tmp/step.err" >&2
        exit 1
    fi
}

work_tmp="$(mktemp_or_die "create work tmp directory" "")"

compile_alias_tool() {
    if command -v xcrun >/dev/null 2>&1; then
        xcrun clang "$@"
    else
        clang "$@"
    fi
}

c_src="$work_tmp/make-finder-alias.c"
cat > "$c_src" <<'EOF'
#include <CoreServices/CoreServices.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>

static int fail_msg(const char *msg) {
    fprintf(stderr, "make-finder-alias: %s\n", msg);
    return 1;
}

static int do_create(const char *targetPath, const char *outPath) {
    struct stat lst;
    if (lstat(outPath, &lst) == 0) return fail_msg("output path already exists");
    char parentPath[4096];
    size_t len = strlen(outPath);
    if (len == 0 || len >= sizeof(parentPath)) return fail_msg("output path too long");
    memcpy(parentPath, outPath, len + 1);
    char *slash = strrchr(parentPath, '/');
    if (!slash || slash == parentPath || !*(slash + 1)) return fail_msg("invalid output path");
    const char *fileName = slash + 1;
    *slash = '\0';

    FSRef targetRef, parentRef, newRef;
    AliasHandle aliasH = NULL;
    CFStringRef cfName = NULL;
    UniChar *uBuf = NULL;
    Boolean fileCreated = false;
    Boolean resFileOpen = false;
    ResFileRefNum refNum = 0;
    OSErr st;

    st = FSPathMakeRef((const UInt8 *)targetPath, &targetRef, NULL);
    if (st != noErr) { (void)fail_msg("target FSPathMakeRef failed"); goto cleanup; }
    st = FSPathMakeRef((const UInt8 *)parentPath, &parentRef, NULL);
    if (st != noErr) { (void)fail_msg("parent FSPathMakeRef failed"); goto cleanup; }
    st = FSNewAliasMinimal(&targetRef, &aliasH);
    if (st != noErr || aliasH == NULL) { (void)fail_msg("FSNewAliasMinimal failed"); goto cleanup; }

    cfName = CFStringCreateWithCString(NULL, fileName, kCFStringEncodingUTF8);
    if (!cfName) { (void)fail_msg("CFStringCreate failed"); goto cleanup; }
    UniCharCount uCount = CFStringGetLength(cfName);
    if (uCount <= 0 || uCount > 255) { (void)fail_msg("invalid name length"); goto cleanup; }
    uBuf = malloc(sizeof(UniChar) * (size_t)uCount);
    if (!uBuf) { (void)fail_msg("malloc failed"); goto cleanup; }
    CFStringGetCharacters(cfName, CFRangeMake(0, uCount), uBuf);

    HFSUniStr255 rStr;
    if (FSGetResourceForkName(&rStr) != noErr) { (void)fail_msg("FSGetResourceForkName failed"); goto cleanup; }

    st = FSCreateResourceFile(&parentRef, uCount, uBuf, 0, NULL, rStr.length, rStr.unicode, &newRef, NULL);
    if (st != noErr) { (void)fail_msg("FSCreateResourceFile failed"); goto cleanup; }
    fileCreated = true;

    FSCatalogInfo info;
    st = FSGetCatalogInfo(&newRef, kFSCatInfoFinderInfo, &info, NULL, NULL, NULL);
    if (st != noErr) { (void)fail_msg("FSGetCatalogInfo failed"); goto cleanup; }
    FInfo fi;
    memset(&fi, 0, sizeof(fi));
    fi.fdType = 'alis';
    fi.fdCreator = 'MACS';
    fi.fdFlags = 0x8000;
    memcpy(info.finderInfo, &fi, sizeof(FInfo));
    st = FSSetCatalogInfo(&newRef, kFSCatInfoFinderInfo, &info);
    if (st != noErr) { (void)fail_msg("FSSetCatalogInfo failed"); goto cleanup; }

    st = FSOpenResourceFile(&newRef, rStr.length, rStr.unicode, fsRdWrPerm, &refNum);
    if (st != noErr) { (void)fail_msg("FSOpenResourceFile failed"); goto cleanup; }
    resFileOpen = true;

    UseResFile(refNum);
    if (ResError() != noErr) { (void)fail_msg("UseResFile error"); goto cleanup; }
    AddResource((Handle)aliasH, 'alis', 0, NULL);
    OSErr addErr = ResError();
    if (addErr != noErr) { (void)fail_msg("AddResource error"); goto cleanup; }
    aliasH = NULL;
    CloseResFile(refNum);
    resFileOpen = false;

    free(uBuf);
    CFRelease(cfName);
    return 0;

cleanup:
    if (resFileOpen) {
        OSErr savedResErr = ResError();
        (void)savedResErr;
        CloseResFile(refNum);
        resFileOpen = false;
    }
    if (aliasH != NULL) DisposeHandle((Handle)aliasH);
    if (uBuf != NULL) free(uBuf);
    if (cfName != NULL) CFRelease(cfName);
    if (fileCreated) (void)unlink(outPath);
    return 1;
}

static int do_resolve(const char *aliasPath) {
    FSRef ref;
    OSStatus st = FSPathMakeRef((const UInt8 *)aliasPath, &ref, NULL);
    if (st != noErr) return fail_msg("resolve FSPathMakeRef failed");
    Boolean isDir = false, wasAliased = false;
    st = FSResolveAliasFile(&ref, false, &isDir, &wasAliased);
    if (st != noErr || !wasAliased) return fail_msg("path is not a resolvable alias");
    UInt8 buf[4096];
    st = FSRefMakePath(&ref, buf, sizeof(buf));
    if (st != noErr) return fail_msg("resolve FSRefMakePath failed");
    printf("%s\n", (const char *)buf);
    return 0;
}

static int do_is_alias(const char *path) {
    FSRef ref;
    if (FSPathMakeRef((const UInt8 *)path, &ref, NULL) != noErr) return 1;
    FSCatalogInfo info;
    if (FSGetCatalogInfo(&ref, kFSCatInfoFinderInfo, &info, NULL, NULL, NULL) != noErr) return 1;
    FInfo fi;
    memset(&fi, 0, sizeof(fi));
    memcpy(&fi, info.finderInfo, sizeof(FInfo));
    if (fi.fdType == 'alis' && (fi.fdFlags & 0x8000) != 0) return 0;
    return 1;
}

int main(int argc, char **argv) {
    if (argc == 4 && strcmp(argv[1], "create") == 0) return do_create(argv[2], argv[3]);
    if (argc == 3 && strcmp(argv[1], "resolve") == 0) return do_resolve(argv[2]);
    if (argc == 3 && strcmp(argv[1], "is-alias") == 0) return do_is_alias(argv[2]);
    fprintf(stderr, "make-finder-alias: invalid arguments\n");
    return 2;
}
EOF

alias_tool=".build/tools/make-finder-alias"
tmp_tool=".build/tools/.make-finder-alias.tmp.$$"
run_or_fail "mkdir tools dir" mkdir -p .build/tools
run_or_fail "compile finder alias tool" compile_alias_tool -O2 -Wno-deprecated-declarations -framework CoreServices -framework Foundation "$c_src" -o "$tmp_tool"
run_or_fail "install finder alias tool" mv "$tmp_tool" "$alias_tool"

if [ -e "$dest_dir" ] && [ ! -d "$dest_dir" ]; then
    printf 'install-app: dest dir exists but is not a directory\n' >&2
    exit 1
fi
if [ -L "$installed_app" ]; then
    printf 'install-app: install target is a symbolic link, refusing to overwrite\n' >&2
    exit 1
fi
if [ -e "$installed_app" ] && [ ! -d "$installed_app" ]; then
    printf 'install-app: install target exists and is not a directory, refusing to overwrite\n' >&2
    exit 1
fi
if [ -d "$installed_app" ]; then
    target_plist="$installed_app/Contents/Info.plist"
    if [ ! -r "$target_plist" ]; then
        printf 'install-app: existing install target directory has no readable Contents/Info.plist, refusing to overwrite\n' >&2
        exit 1
    fi
    if ! target_bid="$(plutil -extract CFBundleIdentifier raw -o - "$target_plist" 2>"$work_tmp/plutil.err")"; then
        printf 'install-app: cannot extract bundle identifier from existing install target\n' >&2
        cat "$work_tmp/plutil.err" >&2
        exit 1
    fi
    if ! target_exe="$(plutil -extract CFBundleExecutable raw -o - "$target_plist" 2>"$work_tmp/plutil-exe.err")"; then
        printf 'install-app: cannot extract bundle executable from existing install target\n' >&2
        cat "$work_tmp/plutil-exe.err" >&2
        exit 1
    fi
    if [ "$target_bid" != "local.lovelife.desktop" ] || [ "$target_exe" != "LoveLifeDesktop" ]; then
        printf 'install-app: existing install target is not a LoveLife.app bundle, refusing to overwrite\n' >&2
        exit 1
    fi
fi
if [ -e "$desktop_dir" ] && [ ! -d "$desktop_dir" ]; then
    printf 'install-app: desktop dir exists but is not a directory\n' >&2
    exit 1
fi
if [ -L "$desktop_entry" ]; then
    printf 'install-app: desktop entry already exists and is a symlink\n' >&2
    exit 1
fi
if [ -d "$desktop_entry" ]; then
    printf 'install-app: desktop entry already exists and is a directory\n' >&2
    exit 1
fi
if [ -e "$desktop_entry" ]; then
    if "$alias_tool" is-alias "$desktop_entry" >/dev/null 2>&1; then
        :
    else
        printf 'install-app: refusing to overwrite existing non-alias desktop file\n' >&2
        exit 1
    fi
fi

run_or_fail "mkdir dest dir" mkdir -p "$dest_dir"
if ! sh Scripts/build-app.sh >"$work_tmp/build.log" 2>&1; then
    printf 'install-app: build-app failed\n' >&2
    tail -n 40 "$work_tmp/build.log" >&2
    exit 1
fi
if [ ! -x ".build/LoveLife.app/Contents/MacOS/LoveLifeDesktop" ]; then
    printf 'install-app: built app executable missing\n' >&2
    exit 1
fi

tmp_stage="$(mktemp_or_die "create staging dir" "$dest_dir/.lovelife-stage.XXXXXX")"
backup_dir="$(mktemp_or_die "create backup dir" "$dest_dir/.lovelife-backup.XXXXXX")"
run_or_fail "ditto app bundle" ditto ".build/LoveLife.app" "$tmp_stage/LoveLife.app"
run_or_fail "sign staged app" codesign --force --sign - "$tmp_stage/LoveLife.app"
run_or_fail "verify staged app" codesign --verify --strict "$tmp_stage/LoveLife.app"

if [ -e "$installed_app" ]; then
    run_or_fail "move old app to backup" mv "$installed_app" "$backup_dir/LoveLife.app"
fi
run_or_fail "install new app" mv "$tmp_stage/LoveLife.app" "$installed_app"
run_or_fail "verify installed app signature" codesign --verify --strict "$installed_app"
install_verified=1

run_or_fail "clean backup dir" rm -rf "$backup_dir"
backup_dir=""
run_or_fail "clean staging dir" rm -rf "$tmp_stage"
tmp_stage=""

if ! installed_app_phys="$(cd "$installed_app" 2>/dev/null && pwd -P)"; then
    printf 'install-app: cannot resolve physical path of installed app\n' >&2
    exit 1
fi

run_or_fail "mkdir desktop dir" mkdir -p "$desktop_dir"
tmp_desk="$(mktemp_or_die "create desktop tmp dir" "$desktop_dir/.lovelife-install.XXXXXX")"
run_or_fail "create finder alias" "$alias_tool" create "$installed_app_phys" "$tmp_desk/爱生活"
if ! resolved_path="$("$alias_tool" resolve "$tmp_desk/爱生活" 2>"$work_tmp/resolve.err")"; then
    printf 'install-app: alias resolve check failed\n' >&2
    cat "$work_tmp/resolve.err" >&2
    exit 1
fi
if ! resolved_phys="$(cd "$resolved_path" 2>/dev/null && pwd -P)"; then
    printf 'install-app: resolved alias path is not accessible\n' >&2
    exit 1
fi
if [ "$resolved_phys" != "$installed_app_phys" ]; then
    printf 'install-app: resolved alias target does not match installed app\n' >&2
    exit 1
fi

run_or_fail "install desktop alias" mv -f "$tmp_desk/爱生活" "$desktop_entry"
run_or_fail "clean desktop temp" rm -rf "$tmp_desk"
tmp_desk=""

if ! desktop_dir_phys="$(cd "$desktop_dir" 2>/dev/null && pwd -P)"; then
    printf 'install-app: cannot resolve physical path of desktop directory\n' >&2
    exit 1
fi
desktop_entry_phys="$desktop_dir_phys/爱生活"
printf '%s\n%s\n' "$installed_app_phys" "$desktop_entry_phys"
