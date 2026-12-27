// Test the firmware independently of Helios using the pinned v86 emulator.
import { V86 } from 'v86';
import { execFileSync } from 'node:child_process';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const website = resolve(here, '..');
const firmware = resolve(process.argv[2] ?? 'build/demo-bios');
const emulator = join(website, 'emulator');
const tmp = await mkdtemp(join(tmpdir(), 'helios-bios-probe-'));

try {
    execFileSync('as', ['--32', join(here, 'probe.S'), '-o', join(tmp, 'probe.o')]);
    execFileSync('ld', ['-m', 'elf_i386', '-Ttext', '0x7c00',
        join(tmp, 'probe.o'), '-o', join(tmp, 'probe.elf')]);
    execFileSync('objcopy', ['-O', 'binary', '-j', '.text',
        join(tmp, 'probe.elf'), join(tmp, 'probe.bin')]);
    const probe = await readFile(join(tmp, 'probe.bin'));
    if (probe.length !== 512 || probe.readUInt16LE(510) !== 0xaa55)
        throw new Error('Invalid firmware probe');

    const cases = [
        [join(emulator, 'seabios.bin'), '000000'],
        [join(firmware, 'seabios-no-edd.bin'), '100000'],
        [join(firmware, 'seabios-read-error.bin'), '010000'],
        [join(firmware, 'seabios-smap-error.bin'), '001000'],
        [join(firmware, 'seabios-e820-error.bin'), '000100'],
        [join(firmware, 'seabios-a20-query-error.bin'), '000010'],
        [join(firmware, 'seabios-a20-enable-error.bin'), '000001'],
    ];
    for (const [bios, expected] of cases) {
        const disk = new Uint8Array(16 * 1024 * 1024);
        disk.set(probe);
        const vm = new V86({
            wasm_path: join(website, 'node_modules/v86/build/v86.wasm'),
            memory_size: 32 * 1024 * 1024,
            vga_memory_size: 2 * 1024 * 1024,
            bios: { url: bios },
            vga_bios: { url: join(emulator, 'vgabios.bin') },
            hda: { buffer: disk.buffer },
            boot_order: 0x132,
            autostart: true,
            disable_mouse: true,
        });
        let timer;
        try {
            const actual = await new Promise((resolve, reject) => {
                let output = '';
                timer = setTimeout(() => reject(new Error('BIOS probe timed out: ' + bios)), 30000);
                vm.add_listener('serial0-output-byte', byte => {
                    output += String.fromCharCode(byte);
                    const match = output.match(/BIOS-PROBE:([01X]{6})\n/);
                    if (match) resolve(match[1]);
                });
            });
            if (actual !== expected)
                throw new Error(bios + ': expected ' + expected + ', got ' + actual);
            console.log(bios + ': PASS (' + actual + ')');
        } finally {
            clearTimeout(timer);
            await vm.destroy();
        }
    }
} finally {
    await rm(tmp, { recursive: true, force: true });
}
