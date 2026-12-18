# Demo-only BIOS fault injection

**Disclaimer: This directory is only for the website demonstration. It is not part of the Helios bootloader, has nothing to do with its implementation, and is not required to build or run Helios on real hardware.** The ROMs here are test firmware, not production BIOS firmware.

The website always boots the exact same unmodified `helios.img`. Turning off a checkbox selects a modified SeaBIOS ROM, not a different disk image. With all options enabled, the original v86 SeaBIOS ROM is used.

| Firmware variant | BIOS behavior |
| --- | --- |
| `no-edd` | INT 13h / AH=41h returns CF=1, AH=01h |
| `read-error` | INT 13h / AH=42h returns CF=1, AH=20h |
| `smap-error` | INT 15h / AX=E820h completes with CF=0 but returns an invalid EAX signature |
| `e820-error` | INT 15h / AX=E820h returns CF=1, AH=86h |

The BIOS's initial CHS boot-sector read (INT 13h / AH=02h) is unaffected. If multiple checks are disabled, the demo selects the earliest error in the boot sequence: EDD, extended reads, E820, then SMAP. Each custom ROM injects only the selected fault.

## Build

The normal website build invokes this directory's build script automatically. To build just the demo ROMs (from the repository root):

```sh
python3 src/website/demo-bios/build.py build/demo-bios
```

Requires Python 3.12+, curl, make, GCC and binutils. The script fetches the pinned SeaBIOS 1.16.2 source archive, verifies its SHA-256 checksum, and modifies the named C handlers in a temporary checkout; it never reads or patches the bootloader. The resulting binaries and corresponding source archive, configuration, build script, and upstream licenses are distributed together. For offline rebuilding, supply `--archive path/to/seabios-source.tar.gz`.

Run the independent firmware integration test after installing the website npm dependencies:

```sh
node src/website/demo-bios/test.mjs build/demo-bios
```

The test uses a standalone boot-sector probe (not Helios) in the pinned version of v86 and checks all four BIOS functions with the original ROM and each fault ROM. It runs automatically before website deployment.

SeaBIOS upstream: https://github.com/coreboot/seabios/tree/ea1b7a0733906b8425d948ae94fba63c32b1d425 (see COPYING and COPYING.LESSER in the source distribution). The configuration is based on v86's SeaBIOS configuration: https://github.com/copy/v86/blob/cc37f35c43bf14865d74ad76879ecf9410f69eb1/bios/seabios.config.
