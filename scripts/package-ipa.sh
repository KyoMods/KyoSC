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

unzip -q "$sourceIPA" "$main" "$app/Info.plist" "$app/AppIcon60x60@2x.png" "$app/AppIcon76x76@2x~ipad.png"
unzip -q "$sourceIPA" "$app/PlugIns/*.appex/Info.plist" 2>/dev/null || true
unzip -q "$sourceIPA" "$app/Watch/*.app/Info.plist" "$app/Watch/*.app/PlugIns/*.appex/Info.plist" 2>/dev/null || true
mkdir -p "$app/Frameworks"
cp "$out/KyoSC.dylib" "$lib"

# Copy rendered KyoCloud app icon PNGs (KyoSign format: 60x60@2x, 60x60@3x, 76x76@2x~ipad, 83.5x83.5@2x~ipad)
# and save SoundCloud's original icon under SoundCloudOriginal* so it stays selectable in Settings.
icon_files=()
if [[ -d "$root/Assets/AppIcons/PNG" ]]; then
    # Preserve original SoundCloud primary icon as an alternate icon (decodes Apple CgBI PNGs)
    python3 - "$app" <<'PY'
import io, pathlib, struct, sys, zlib
from PIL import Image

def decode_png(data: bytes) -> Image.Image:
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('Not a PNG file')
    pos = 8
    is_cgbi = False
    idat = bytearray()
    width = height = color_type = 0
    while pos < len(data):
        length = struct.unpack_from('>I', data, pos)[0]
        ctype = data[pos + 4:pos + 8]
        cdata = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if ctype == b'CgBI':
            is_cgbi = True
        elif ctype == b'IHDR':
            width, height, _, color_type = struct.unpack_from('>IIBB', cdata)
        elif ctype == b'IDAT':
            idat.extend(cdata)
        elif ctype == b'IEND':
            break
    if not is_cgbi:
        return Image.open(io.BytesIO(data)).convert('RGBA')
    raw = zlib.decompress(bytes(idat), -15)
    bpp = 4 if color_type == 6 else 3
    stride = width * bpp
    out = bytearray()
    p = 0
    prev = bytearray(stride)
    for _ in range(height):
        flt = raw[p]; p += 1
        row = bytearray(raw[p:p + stride]); p += stride
        if flt == 1:
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif flt == 2:
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif flt == 3:
            for i in range(stride):
                a = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((a + prev[i]) >> 1)) & 0xFF
        elif flt == 4:
            for i in range(stride):
                a = row[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                pr = a + b - c
                pa, pb, pc = abs(pr - a), abs(pr - b), abs(pr - c)
                k = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                row[i] = (row[i] + k) & 0xFF
        prev = row
        swapped = bytearray(row)
        for i in range(0, stride, bpp):
            swapped[i], swapped[i + 2] = row[i + 2], row[i]
        out.extend(swapped)
    return Image.frombytes('RGBA' if color_type == 6 else 'RGB', (width, height), bytes(out)).convert('RGBA')

app_dir = pathlib.Path(sys.argv[1])
src76 = app_dir / 'AppIcon76x76@2x~ipad.png'
src60 = app_dir / 'AppIcon60x60@2x.png'
rgba = decode_png((src76 if src76.is_file() else src60).read_bytes())
base = Image.new('RGB', rgba.size, (0, 0, 0))
base.paste(rgba, mask=rgba.getchannel('A'))
for suffix, px in (
    ('60x60@2x.png', 120),
    ('60x60@3x.png', 180),
    ('76x76@2x~ipad.png', 152),
    ('83.5x83.5@2x~ipad.png', 167),
):
    base.resize((px, px), Image.Resampling.LANCZOS).save(app_dir / f'SoundCloudOriginal{suffix}', format='PNG', optimize=True)
PY
    for orig in "$app"/SoundCloudOriginal*.png; do
        [[ -f "$orig" ]] && icon_files+=("$orig")
    done

    for icon in "$root/Assets/AppIcons/PNG"/KyoCloud*.png; do
        [[ -f "$icon" ]] || continue
        base=$(basename "$icon")
        cp "$icon" "$app/$base"
        icon_files+=("$app/$base")
    done
fi

ldid -r "$main"
ldid -r "$lib"

version=$(python3 - "$main" "$app/Info.plist" "$root/Assets/AppIcons/PNG" "$app" "${TARGET_BUNDLE_ID:-app.kyosc.ios}" "${TARGET_DISPLAY_NAME:-KyoSC}" <<'PY'
import sys, struct, plistlib, pathlib

exe, info, icons_dir, app_dir = map(pathlib.Path, sys.argv[1:5])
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

# Use unified KyoSC Bundle ID (override with TARGET_BUNDLE_ID=... if needed).
target_bundle_id = sys.argv[5] if len(sys.argv) > 5 and sys.argv[5] else 'app.kyosc.ios'
if p.get('CFBundleIdentifier') != target_bundle_id:
    p['CFBundleIdentifier'] = target_bundle_id
    plist_dirty = True

# Use unified KyoSC display name (override with TARGET_DISPLAY_NAME=... if needed).
target_display_name = sys.argv[6] if len(sys.argv) > 6 and sys.argv[6] else 'KyoSC'
for name_key in ('CFBundleDisplayName', 'CFBundleName'):
    if p.get(name_key) != target_display_name:
        p[name_key] = target_display_name
        plist_dirty = True

# Disable legacy UI compatibility mode so iOS 26/27 renders real Liquid Glass
# (Liquid Glass plist).
if p.get('UIDesignRequiresCompatibility') is not False:
    p['UIDesignRequiresCompatibility'] = False
    plist_dirty = True

# Expose KyoSC's Documents folder in the Files app so downloaded MP3s are reachable.
if p.get('UIFileSharingEnabled') is not True:
    p['UIFileSharingEnabled'] = True
    plist_dirty = True
if p.get('LSSupportsOpeningDocumentsInPlace') is not True:
    p['LSSupportsOpeningDocumentsInPlace'] = True
    plist_dirty = True

# SoundCloud ships CFBundleDevelopmentRegion as an array ['en']; normalize to a string
# (matching KyoTok/KyoSign) so CoreServices/LSIconAlertManager resolves bundle metadata cleanly.
if isinstance(p.get('CFBundleDevelopmentRegion'), list):
    p['CFBundleDevelopmentRegion'] = str(p['CFBundleDevelopmentRegion'][0]) if p['CFBundleDevelopmentRegion'] else 'en'
    plist_dirty = True

# Configure KyoCloud Classic as CFBundlePrimaryIcon (NO CFBundleIconName so iOS ignores
# SoundCloud's Assets.car!) and register all 8 alternate KyoCloud icons + SoundCloudOriginal
# matching KyoTok's exact 60x60 / 76x76 schema with UIPrerenderedIcon = True.
if icons_dir.is_dir():
    alt_prefixes = sorted({
        f.name.split('60x60')[0]
        for f in icons_dir.glob('KyoCloud*60x60@2x.png')
        if not f.name.startswith('KyoCloudPrimary')
    })
    if (app_dir / 'SoundCloudOriginal60x60@2x.png').is_file():
        alt_prefixes.append('SoundCloudOriginal')

    p['CFBundleIcons'] = {
        'CFBundlePrimaryIcon': {
            'CFBundleIconFiles': ['KyoCloudPrimary60x60'],
            'UIPrerenderedIcon': True,
        },
        'CFBundleAlternateIcons': {
            name: {
                'CFBundleIconFiles': [f'{name}60x60'],
                'UIPrerenderedIcon': True,
            }
            for name in alt_prefixes
        },
    }
    p['CFBundleIcons~ipad'] = {
        'CFBundlePrimaryIcon': {
            'CFBundleIconFiles': ['KyoCloudPrimary60x60', 'KyoCloudPrimary76x76'],
            'UIPrerenderedIcon': True,
        },
        'CFBundleAlternateIcons': {
            name: {
                'CFBundleIconFiles': [f'{name}60x60', f'{name}76x76'],
                'UIPrerenderedIcon': True,
            }
            for name in alt_prefixes
        },
    }
    plist_dirty = True

if plist_dirty:
    info.write_bytes(plistlib.dumps(p, fmt=plistlib.FMT_BINARY))

# Rewrite CFBundleIdentifier and any com.soundcloud.TouchApp references in PlugIns/*.appex/Info.plist.
def rewrite_bundle_refs(obj, old_id, new_id):
    changed = False
    if isinstance(obj, dict):
        for k, v in obj.items():
            nv, c = rewrite_bundle_refs(v, old_id, new_id)
            if c:
                obj[k] = nv
                changed = True
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            nv, c = rewrite_bundle_refs(v, old_id, new_id)
            if c:
                obj[i] = nv
                changed = True
    elif isinstance(obj, str) and (obj == old_id or obj.startswith(old_id + '.')):
        return new_id + obj[len(old_id):], True
    return obj, changed

plugins_dir = app_dir / 'PlugIns'
if plugins_dir.is_dir():
    for ext_info in sorted(plugins_dir.glob('*.appex/Info.plist')):
        ep = plistlib.loads(ext_info.read_bytes())
        _, ep_dirty = rewrite_bundle_refs(ep, 'com.soundcloud.TouchApp', target_bundle_id)
        if ep_dirty:
            ext_info.write_bytes(plistlib.dumps(ep, fmt=plistlib.FMT_BINARY))

watch_dir = app_dir / 'Watch'
if watch_dir.is_dir():
    watch_infos = sorted(watch_dir.glob('*.app/Info.plist')) + sorted(watch_dir.glob('*.app/PlugIns/*.appex/Info.plist'))
    for w_info in watch_infos:
        wp = plistlib.loads(w_info.read_bytes())
        _, wp_dirty = rewrite_bundle_refs(wp, 'com.soundcloud.TouchApp', target_bundle_id)
        if wp_dirty:
            w_info.write_bytes(plistlib.dumps(wp, fmt=plistlib.FMT_BINARY))

print(version)
PY
)

ext_plists=()
while IFS= read -r -d '' f; do
    ext_plists+=("$f")
done < <(find "$app/PlugIns" -maxdepth 2 -path '*.appex/Info.plist' -print0 2>/dev/null | sort -z || true)
while IFS= read -r -d '' f; do
    ext_plists+=("$f")
done < <(find "$app/Watch" -maxdepth 4 \( -path '*.app/Info.plist' -o -path '*.app/PlugIns/*.appex/Info.plist' \) -print0 2>/dev/null | sort -z || true)

zip -q "$sourceIPA" --out unsigned.ipa -d "$app/_CodeSignature/*" "$app/PlugIns/*.appex/_CodeSignature/*" "$app/Watch/*.app/_CodeSignature/*" "$app/Watch/*.app/PlugIns/*.appex/_CodeSignature/*"
zip -q unsigned.ipa "$main" "$lib" "$app/Info.plist" "${icon_files[@]}" "${ext_plists[@]}"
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
