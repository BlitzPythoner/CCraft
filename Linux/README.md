# CCraft for Linux

This directory contains the official Linux packages for CCraft Adventure 1.5.
The installer automatically selects `x64` or `x32`, checks the system and verifies
the downloaded package with SHA-256 before installing anything.

## Install with curl

```sh
curl -fsSL https://raw.githubusercontent.com/BlitzPythoner/CCraft/main/Linux/install.sh -o /tmp/ccraft-install.sh && sh /tmp/ccraft-install.sh
```

## Install with wget

```sh
wget -q https://raw.githubusercontent.com/BlitzPythoner/CCraft/main/Linux/install.sh -O /tmp/ccraft-install.sh && sh /tmp/ccraft-install.sh
```

CCraft is installed for the current user in
`${XDG_DATA_HOME:-$HOME/.local/share}/CCraft`. The command is installed as
`$HOME/.local/bin/ccraft`. Existing saves are retained when reinstalling.

Requirements:

- x64: x86-64 CPU, Linux 2.6.32 or newer, glibc 2.14 or newer
- x32: 32-bit x86 CPU, Linux 2.6.18 or newer, glibc 2.7 or newer
- SDL2, SDL2_image and a working OpenGL implementation
- at least 100 MB of free disk space

Software OpenGL renderers are not blocked, but the installer shows a prominent
performance warning.
