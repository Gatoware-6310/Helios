# BIOS fault injection

With the A20 gate option enabled, the website boots the exact same unmodified `helios.img` as the normal build. Turning off a BIOS service checkbox selects a modified SeaBIOS ROM. With all options enabled, the original v86 SeaBIOS ROM is used.

| Firmware variant | BIOS behavior |
| --- | --- |
| `no-edd` | INT 13h / AH=41h returns CF=1, AH=01h |
| `read-error` | INT 13h / AH=42h returns CF=1, AH=20h |
| `smap-error` | INT 15h / AX=E820h completes with CF=0 but returns an invalid EAX signature |
| `e820-error` | INT 15h / AX=E820h returns CF=1, AH=86h |
| `a20-query-error` | INT 15h / AX=2402h returns CF=1, AH=86h |
| `a20-enable-error` | INT 15h / AX=2402h reports A20 disabled, then AX=2401h returns CF=1, AH=86h |

The BIOS boots the first sector through its normal CHS read. If multiple BIOS checks are disabled, the demo selects the first disabled option in this order: EDD, extended reads, E820, SMAP. Helios now checks A20 directly and tries other methods if the BIOS cannot enable it. Neither A20 BIOS fault by itself should prevent booting into protected mode, so those ROMs are retained only as regression tests.

The A20 gate checkbox instead selects the separately built `helios-a20-failure.img`. This demo-only image forces the result of every A20 memory check to report disabled, allowing the real enable attempts and Stage 2 failure handler to run. It simulates failed verification, not physical address wrapping. It does not modify the normal boot image. To reach the CPU compatibility error, leave the BIOS checks enabled and select 32-bit.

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

The test uses a standalone boot-sector probe in the pinned version of v86 and checks the BIOS responses with the original ROM and each fault ROM. It also boots the actual Helios image with the original ROM and both A20 fault ROMs, checking that all three reach the 32-bit CPU compatibility message, then verifies that the demo-only failure image reports an A20 failure. It runs automatically before website deployment (run `make demo` first when testing locally).

SeaBIOS upstream: https://github.com/coreboot/seabios/tree/ea1b7a0733906b8425d948ae94fba63c32b1d425 (see COPYING and COPYING.LESSER in the source distribution). The configuration is based on v86's SeaBIOS configuration: https://github.com/copy/v86/blob/cc37f35c43bf14865d74ad76879ecf9410f69eb1/bios/seabios.config.
