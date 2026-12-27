#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
export THEOS=${THEOS:-$(realpath .theos)}
export PATH="$THEOS/toolchain/linux/iphone/bin:$PATH"
sourceIPA="${SOURCE_IPA:-$root/SoundCloud_9.3.0.ipa}"
out="$root/build/theos"

"$root/scripts/build-theos.sh"

tmp=$(mktemp -d "$out/pack.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"

app=Payload/SoundCloud.app
main=$app/SoundCloud
lib=$app/Frameworks/KyoSC.dylib

unzip -q "$sourceIPA" "$main" "$app/Info.plist"
mkdir -p "$app/Frameworks"
cp "$out/KyoSC.dylib" "$lib"

# Copy rendered KyoCloud alternate app icon PNGs into Payload/SoundCloud.app/.
icon_files=()
if [[ -d "$root/Assets/AppIcons/PNG" ]]; then
    for icon in "$root/Assets/AppIcons/PNG"/KyoCloud-*.png; do
        [[ -f "$icon" ]] || continue
        base=$(basename "$icon")
        cp "$icon" "$app/$base"
        icon_files+=("$app/$base")
    done
fi

ldid -r "$main"
ldid -r "$lib"

version=$(python3 - "$main" "$app/Info.plist" "$root/Assets/AppIcons/PNG" <<'PY'
import sys, struct, plistlib, pathlib

exe, info, icons_dir = map(pathlib.Path, sys.argv[1:4])
p = plistlib.loads(info.read_bytes())
bundle_id = p.get('CFBundleIdentifier')
executable = p.get('CFBundleExecutable')
version = str(p.get('CFBundleShortVersionString', 'unknown'))
assert bundle_id == 'com.soundcloud.TouchApp', f'Unexpected bundle id: {bundle_id}'
assert executable == 'SoundCloud', f'Unexpected executable: {executable}'
assert p.get('MinimumOSVersion'), 'Missing MinimumOSVersion'

b = bytearray(exe.read_bytes())
magic, cpu, _, kind, n, size = struct.unpack_from('<6I', b)
assert (magic, cpu, kind) == (0xfeedfacf, 0x100000c, 2), f'Unexpected Mach-O header: {hex(magic)} {hex(cpu)} {kind}'

path = b'@executable_path/Frameworks/KyoSC.dylib\0'
length = (24 + len(path) + 7) & ~7
end = 32 + size
pos = 32
limit = len(b)
for _ in range(n):
    cmd, count = struct.unpack_from('<II', b, pos)
    assert count >= 8 and cmd != 0x1d, f'Invalid load command or remaining LC_CODE_SIGNATURE: 0x{cmd:x}'
    if cmd == 0x2c:
        assert struct.unpack_from('<I', b, pos + 16)[0] == 0, 'Binary is FairPlay encrypted (cryptid != 0)'
    if cmd == 0x19:
        for i in range(struct.unpack_from('<I', b, pos + 64)[0]):
            off = struct.unpack_from('<I', b, pos + 72 + i * 80 + 48)[0]
            if off:
                limit = min(limit, off)
    pos += count

assert pos == end, 'Load command table size mismatch'
assert end + length <= limit, 'Insufficient Mach-O header padding for LC_LOAD_DYLIB'
assert not any(b[end:end + length]), 'Non-zero bytes in Mach-O header padding'
assert path not in b, 'Dylib load command already present'

struct.pack_into('<II', b, 16, n + 1, size + length)
struct.pack_into('<6I', b, end, 0xc, length, 24, 2, 0, 0)
b[end + 24:end + 24 + len(path)] = path
exe.write_bytes(b)

plist_dirty = False

# Disable legacy UI compatibility mode so iOS 26/27 renders real Liquid Glass
# (Liquid Glass plist).
if p.get('UIDesignRequiresCompatibility') is not False:
    p['UIDesignRequiresCompatibility'] = False
    plist_dirty = True

# Register KyoCloud alternate app icons in CFBundleIcons and CFBundleIcons~ipad,
# preserving SoundCloud's original alternate icons.
if icons_dir.is_dir():
    icon_names = sorted({
        f.name.split('@')[0]
        for f in icons_dir.glob('KyoCloud-*.png')
        if '@' in f.name
    })
    for key in ('CFBundleIcons', 'CFBundleIcons~ipad'):
        icons_dict = dict(p.get(key) or {})
        alt_dict = dict(icons_dict.get('CFBundleAlternateIcons') or {})
        for name in icon_names:
            alt_dict[name] = {
                'CFBundleIconFiles': [name],
                'UIPrerenderedIcon': False,
            }
        icons_dict['CFBundleAlternateIcons'] = alt_dict
        p[key] = icons_dict
    plist_dirty = True

if plist_dirty:
    info.write_bytes(plistlib.dumps(p, fmt=plistlib.FMT_BINARY))

print(version)
PY
)

zip -q "$sourceIPA" --out unsigned.ipa -d "$app/_CodeSignature/*"
zip -q unsigned.ipa "$main" "$lib" "$app/Info.plist" "${icon_files[@]}"
unzip -tq unsigned.ipa
unzip -p unsigned.ipa "$main" | cmp - "$main"
unzip -p unsigned.ipa "$lib" | cmp - "$lib"
if zipinfo -l unsigned.ipa | awk '$1 ~ /^l/ {found=1} END {exit !found}'; then
    echo 'Unexpected symlink in IPA' >&2
    exit 1
fi
test "$(zipinfo -1 unsigned.ipa | grep -Fc "$lib")" -eq 1
otool -D "$lib" | grep -Fx '@executable_path/Frameworks/KyoSC.dylib'
otool -L "$lib" | awk 'NR > 2 && $1 !~ /^\/(usr\/lib|System\/Library)\// {bad=1; print > "/dev/stderr"} END {exit bad}'
otool -L "$main" > "$out/app-load.txt"
grep -F '@executable_path/Frameworks/KyoSC.dylib ' "$out/app-load.txt"

cd "$out"
{
    lipo -info KyoSC.dylib
    otool -L KyoSC.dylib
    otool -l KyoSC.dylib | grep -E 'minos |sdk |__mod_init_func'
} > verification.txt
outIPA="KyoSC-${version}-inject-only-unsigned.ipa"
mv "$tmp/unsigned.ipa" "$outIPA"
sha256sum "$outIPA"
