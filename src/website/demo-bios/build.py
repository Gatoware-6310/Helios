#!/usr/bin/env python3
"""Demo-only SeaBIOS builds; never read or modify Helios disk images."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile

HERE = Path(__file__).resolve().parent
REVISION = "ea1b7a0733906b8425d948ae94fba63c32b1d425"  # SeaBIOS rel-1.16.2
ARCHIVE_URL = f"https://github.com/coreboot/seabios/archive/{REVISION}.tar.gz"
ARCHIVE_SHA256 = "394aa73d6615184f388702673af7926c1ac2581d43903561cfedc2bc2406cce8"

# Each variant changes exactly one named firmware handler. The initial
# boot-sector read uses the legacy AH=02h service and remains unaffected.
FAULTS = {
    "no-edd": (
        "src/disk.c",
        "disk_1341(struct bregs *regs, struct drive_s *drive_fl)\n{",
        "\n    disk_ret(regs, DISK_RET_EPARAM);\n    return;",
    ),
    "read-error": (
        "src/disk.c",
        "disk_1342(struct bregs *regs, struct drive_s *drive_fl)\n{",
        "\n    disk_ret(regs, DISK_RET_ECONTROLLER);\n    return;",
    ),
    "e820-error": (
        "src/system.c",
        "handle_15e820(struct bregs *regs)\n{",
        "\n    set_code_invalid(regs, RET_EUNSUPPORTED);\n    return;",
    ),
    "smap-error": (
        "src/system.c",
        "    regs->eax = 0x534D4150;",
        "    regs->eax = 0; /* Deliberately invalid SMAP signature. */",
    ),
    "a20-query-error": (
        "src/system.c",
        "handle_152402(struct bregs *regs)\n{",
        "\n    set_code_invalid(regs, RET_EUNSUPPORTED);\n    return;",
    ),
    "a20-enable-error": (
        "src/system.c",
        "handle_1524(struct bregs *regs)\n{",
        "\n    if (regs->al == 2) {\n"
        "        regs->al = 0;\n        set_code_success(regs);\n        return;\n    }\n"
        "    if (regs->al == 1) {\n"
        "        set_code_invalid(regs, RET_EUNSUPPORTED);\n        return;\n    }",
    ),
}


def run(*args, cwd=None):
    subprocess.run(args, cwd=cwd, check=True)


def build(output, archive=None):
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="helios-demo-bios-") as tmp:
        work = Path(tmp)
        source_archive = work / "seabios-source.tar.gz"
        if archive:
            shutil.copyfile(archive, source_archive)
        else:
            run("curl", "-fL", "--retry", "3", ARCHIVE_URL, "-o", str(source_archive))
        if hashlib.sha256(source_archive.read_bytes()).hexdigest() != ARCHIVE_SHA256:
            raise RuntimeError("SeaBIOS source archive checksum mismatch")

        with tarfile.open(source_archive) as tar:
            tar.extractall(work, filter="data")
        source = work / f"seabios-{REVISION}"
        shutil.copyfile(HERE / "seabios.config", source / ".config")

        for name, (filename, anchor, edit) in FAULTS.items():
            path = source / filename
            original = path.read_text()
            if original.count(anchor) != 1:
                raise RuntimeError(f"{name}: expected one firmware patch location")
            replacement = edit if name == "smap-error" else anchor + edit
            path.write_text(original.replace(anchor, replacement, 1))
            try:
                run("make", "clean", cwd=source)
                # SeaBIOS 1.16.2 creates its output directories during Kconfig.
                # Prepare them and autoconf.h before parallel compilation.
                run("make", "-j1", "PYTHON=python3", "out/autoconf.h", cwd=source)
                run("make", "-j" + str(min(4, os.cpu_count() or 1)),
                    "PYTHON=python3", "EXTRAVERSION=-helios-demo-" + name, cwd=source)
                bios = source / "out/bios.bin"
                if bios.stat().st_size not in (65536, 131072, 262144):
                    raise RuntimeError(f"{name}: unexpected BIOS ROM size")
                shutil.copyfile(bios, output / f"seabios-{name}.bin")
            finally:
                path.write_text(original)

        # Distribute corresponding firmware source, modifications/build
        # instructions, and the upstream licenses alongside the ROMs.
        shutil.copyfile(source_archive, output / source_archive.name)
        for name in ("COPYING", "COPYING.LESSER"):
            shutil.copyfile(source / name, output / name)
        for name in ("build.py", "seabios.config", "README.md"):
            shutil.copyfile(HERE / name, output / name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--archive", type=Path, help="Use a previously downloaded source archive")
    args = parser.parse_args()
    build(args.output, args.archive)
