#!/bin/sh
set -eu

GAME_VERSION='1.5'
REPOSITORY_RAW=${CCRAFT_REPOSITORY_RAW:-https://raw.githubusercontent.com/BlitzPythoner/CCraft/main/Linux}
MINIMUM_DISK_KB=102400
assume_yes=0

for argument in "$@"; do
    case "$argument" in
        --yes|-y) assume_yes=1 ;;
        --help|-h)
            printf '%s\n' 'Usage: install.sh [--yes]'
            printf '%s\n' '  --yes  Install without the confirmation prompt.'
            exit 0
            ;;
        *) printf 'Unknown option: %s\n' "$argument" >&2; exit 2 ;;
    esac
done

ok() { printf '  [ OK ] %s\n' "$1"; }
warn() { printf '  [WARN] %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1" >&2; exit 1; }

version_at_least()
{
    awk -v have="$1" -v need="$2" 'BEGIN {
        split(have, h, "."); split(need, n, ".");
        for (i = 1; i <= 4; i++) {
            hv = h[i] + 0; nv = n[i] + 0;
            if (hv > nv) exit 0;
            if (hv < nv) exit 1;
        }
        exit 0;
    }'
}

printf '\nCCraft Adventure %s - Linux Setup\n' "$GAME_VERSION"
printf '%s\n\n' '===================================='

machine=$(uname -m 2>/dev/null || printf unknown)
case "$machine" in
    x86_64|amd64)
        architecture=x64
        minimum_kernel=2.6.32
        minimum_glibc=2.14
        expected_sha256='9dcf2cd8264c81293013ec044c52b16a9c1cf6d042e87ee4e1a69b966621eed1'
        ;;
    i386|i486|i586|i686|x86)
        architecture=x32
        minimum_kernel=2.6.18
        minimum_glibc=2.7
        expected_sha256='6606abb6bb923694c7561c90215c1f3987eaf1ba0553aa20e51d1cab6631a469'
        ;;
    *) fail "Unsupported CPU architecture: $machine (only x86-64 and 32-bit x86 are supported)." ;;
esac
ok "Architecture: $machine -> $architecture package"
ok "Game version: Adventure $GAME_VERSION"

distro='Unknown Linux distribution'
if [ -r /etc/os-release ]; then
    distro=$(sed -n -e 's/^PRETTY_NAME="\([^"]*\)"$/\1/p' -e 's/^PRETTY_NAME=\([^"].*\)$/\1/p' /etc/os-release | head -n 1)
elif [ -r /etc/lsb-release ]; then
    distro=$(sed -n -e 's/^DISTRIB_DESCRIPTION="\([^"]*\)"$/\1/p' -e 's/^DISTRIB_DESCRIPTION=\([^"].*\)$/\1/p' /etc/lsb-release | head -n 1)
fi
[ -n "$distro" ] || distro='Unknown Linux distribution'
ok "Distribution: $distro"

kernel=$(uname -r | sed 's/[^0-9.].*$//')
if version_at_least "$kernel" "$minimum_kernel"; then
    ok "Linux kernel: $kernel (minimum $minimum_kernel)"
else
    fail "Linux kernel $kernel is too old; $architecture requires at least $minimum_kernel."
fi

glibc=''
if command -v getconf >/dev/null 2>&1; then
    glibc=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{print $2}' || true)
fi
if [ -z "$glibc" ] && command -v ldd >/dev/null 2>&1; then
    glibc=$(ldd --version 2>&1 | sed -n '1s/.* \([0-9][0-9.]*\)$/\1/p')
fi
if [ -z "$glibc" ]; then
    fail "glibc could not be detected. CCraft currently requires a glibc-based distribution."
elif version_at_least "$glibc" "$minimum_glibc"; then
    ok "glibc: $glibc (minimum $minimum_glibc)"
else
    fail "glibc $glibc is too old; $architecture requires at least $minimum_glibc."
fi

install_root=${XDG_DATA_HOME:-"$HOME/.local/share"}
install_dir=$install_root/CCraft
bin_dir=$HOME/.local/bin
disk_probe=$install_root
while [ ! -d "$disk_probe" ] && [ "$disk_probe" != / ]; do
    disk_probe=$(dirname "$disk_probe")
done
available_kb=$(df -Pk "$disk_probe" 2>/dev/null | awk 'NR == 2 {print $4}')
case "$available_kb" in ''|*[!0-9]*) fail 'Could not determine available disk space.' ;; esac
if [ "$available_kb" -ge "$MINIMUM_DISK_KB" ]; then
    available_mb=$((available_kb / 1024))
    ok "Free disk space: ${available_mb} MB (minimum 100 MB)"
else
    fail "At least 100 MB of free disk space is required."
fi

if command -v glxinfo >/dev/null 2>&1 && [ -n "${DISPLAY:-}" ]; then
    renderer=$(glxinfo -B 2>/dev/null | sed -n 's/^[[:space:]]*OpenGL renderer string:[[:space:]]*//p' | head -n 1)
    opengl=$(glxinfo -B 2>/dev/null | sed -n 's/^[[:space:]]*OpenGL version string:[[:space:]]*\([0-9][0-9.]*\).*$/\1/p' | head -n 1)
    if [ -n "$opengl" ] && ! version_at_least "$opengl" 2.1; then
        fail "OpenGL $opengl is too old; CCraft requires OpenGL 2.1 or newer."
    elif [ -n "$opengl" ]; then
        ok "OpenGL version: $opengl (minimum 2.1)"
    else
        warn 'The OpenGL version could not be determined (minimum required: 2.1).'
    fi
    if [ -z "$renderer" ]; then
        warn 'OpenGL is present, but the renderer could not be queried.'
    elif printf '%s' "$renderer" | grep -Eiq 'llvmpipe|softpipe|swrast|software raster'; then
        warn "Software OpenGL renderer detected: $renderer"
        warn 'CCraft may run, but performance will be poor.'
    else
        ok "OpenGL renderer: $renderer"
    fi
else
    warn 'OpenGL hardware acceleration could not be verified (glxinfo or DISPLAY unavailable).'
    warn 'Installation can continue; CCraft will report an error if OpenGL is unavailable.'
fi

if command -v curl >/dev/null 2>&1; then
    downloader=curl
elif command -v wget >/dev/null 2>&1; then
    downloader=wget
else
    fail 'Neither curl nor wget is installed.'
fi
ok "Downloader: $downloader"

if command -v sha256sum >/dev/null 2>&1; then
    checksum_tool=sha256sum
elif command -v openssl >/dev/null 2>&1; then
    checksum_tool=openssl
else
    fail 'SHA-256 verification requires sha256sum or openssl.'
fi
command -v tar >/dev/null 2>&1 || fail 'The tar command is required.'

printf '\nInstallation summary\n'
printf '  Version:       Adventure %s\n' "$GAME_VERSION"
printf '  Architecture:  %s\n' "$architecture"
printf '  Install path:  %s\n' "$install_dir"
printf '  Command:       %s/ccraft\n\n' "$bin_dir"

if [ "$assume_yes" -eq 0 ] && [ -r /dev/tty ]; then
    printf 'Continue with the installation? [Y/n] ' >/dev/tty
    IFS= read -r answer </dev/tty || answer=n
    case "$answer" in n|N|no|NO|No) printf 'Installation cancelled.\n'; exit 0 ;; esac
fi

temporary=$(mktemp -d "${TMPDIR:-/tmp}/ccraft-install.XXXXXX") || fail 'Could not create a temporary directory.'
trap 'rm -rf "$temporary"' EXIT HUP INT TERM
package_name=CCraft-Adventure-$GAME_VERSION-linux-$architecture.tar.gz
package=$temporary/$package_name
url=$REPOSITORY_RAW/$architecture/$package_name

printf 'Downloading CCraft Adventure %s for %s...\n' "$GAME_VERSION" "$architecture"
if [ "$downloader" = curl ]; then
    curl -fsSL "$url" -o "$package" || fail 'Download failed. Check the connection and repository files.'
else
    wget -q "$url" -O "$package" || fail 'Download failed. Check the connection and repository files.'
fi
ok 'Download complete'

if [ "$checksum_tool" = sha256sum ]; then
    actual_sha256=$(sha256sum "$package" | awk '{print $1}')
else
    actual_sha256=$(openssl dgst -sha256 "$package" | sed 's/^.*= //')
fi
[ "$actual_sha256" = "$expected_sha256" ] || fail 'SHA-256 verification failed. The package was not installed.'
ok 'SHA-256 package verification passed'

unpack=$temporary/unpacked
mkdir -p "$unpack"
tar -xzf "$package" -C "$unpack" || fail 'The downloaded package could not be extracted.'
[ -x "$unpack/CCraft" ] || fail 'The package does not contain the CCraft executable.'
[ -f "$unpack/assets/fonts/PixelOperator.ttf" ] || fail 'The package does not contain the required assets.'

missing=$(ldd "$unpack/CCraft" 2>/dev/null | sed -n 's/^[[:space:]]*\([^[:space:]]*\)[[:space:]]*=>[[:space:]]*not found.*$/\1/p' || true)
if [ -n "$missing" ]; then
    printf '  Missing runtime libraries:\n' >&2
    printf '%s\n' "$missing" | sed 's/^/    - /' >&2
    fail 'Install SDL2, SDL2_image and OpenGL runtime libraries for your distribution, then run this installer again.'
fi
ok 'Required runtime libraries are available'

mkdir -p "$install_dir" "$install_dir/saves" "$bin_dir"
rm -f "$install_dir/CCraft.new"
cp "$unpack/CCraft" "$install_dir/CCraft.new"
chmod 755 "$install_dir/CCraft.new"
rm -f "$install_dir/CCraft"
mv "$install_dir/CCraft.new" "$install_dir/CCraft"

assets_new=$install_dir/assets.new.$$
rm -rf "$assets_new"
cp -R "$unpack/assets" "$assets_new"
rm -rf "$install_dir/assets"
mv "$assets_new" "$install_dir/assets"
cp "$unpack/VERSION" "$install_dir/VERSION"
ln -sfn "$install_dir/CCraft" "$bin_dir/ccraft"

applications=$install_root/applications
mkdir -p "$applications"
desktop=$applications/ccraft.desktop
{
    printf '%s\n' '[Desktop Entry]'
    printf '%s\n' 'Type=Application'
    printf '%s\n' 'Name=CCraft'
    printf '%s\n' 'Comment=Play CCraft Adventure'
    printf 'Exec=%s/ccraft\n' "$bin_dir"
    printf '%s\n' 'Icon=applications-games'
    printf '%s\n' 'Terminal=false'
    printf '%s\n' 'Categories=Game;'
} > "$desktop"
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$applications" >/dev/null 2>&1 || true
fi

printf '\nCCraft Adventure %s was installed successfully.\n' "$GAME_VERSION"
printf 'Start it from the application menu or run: %s/ccraft\n' "$bin_dir"
case :$PATH: in
    *:"$bin_dir":*) ;;
    *) warn "$bin_dir is not in PATH. Add it to PATH before using the short command: ccraft" ;;
esac
