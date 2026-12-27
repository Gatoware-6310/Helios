const $ = (id) => document.getElementById(id);
const viewport = $('viewport'),
    screen = $('screen'),
    keyboard = $('keyboard'),
    load = $('load'),
    status = $('status'),
    message = $('boot-message');
let vm = null,
    ready = false,
    shift = false,
    caps = false,
    busy = false;
const rows = [
    [
        'Esc',
        '1',
        '2',
        '3',
        '4',
        '5',
        '6',
        '7',
        '8',
        '9',
        '0',
        '-',
        '=',
        'Backspace',
    ],
    ['Tab', 'q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p', '[', ']', '\\'],
    ['Caps', 'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', ';', "'", 'Enter'],
    ['Shift', 'z', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.', '/', 'Shift'],
    ['Space'],
];
const scancodes = {
    Esc: 1,
    1: 2,
    2: 3,
    3: 4,
    4: 5,
    5: 6,
    6: 7,
    7: 8,
    8: 9,
    9: 10,
    0: 11,
    '-': 12,
    '=': 13,
    Backspace: 14,
    Tab: 15,
    q: 16,
    w: 17,
    e: 18,
    r: 19,
    t: 20,
    y: 21,
    u: 22,
    i: 23,
    o: 24,
    p: 25,
    '[': 26,
    ']': 27,
    Enter: 28,
    a: 30,
    s: 31,
    d: 32,
    f: 33,
    g: 34,
    h: 35,
    j: 36,
    k: 37,
    l: 38,
    ';': 39,
    "'": 40,
    '\\': 43,
    z: 44,
    x: 45,
    c: 46,
    v: 47,
    b: 48,
    n: 49,
    m: 50,
    ',': 51,
    '.': 52,
    '/': 53,
    Space: 57,
};
const shifted = {
    1: '!',
    2: '@',
    3: '#',
    4: '$',
    5: '%',
    6: '^',
    7: '&',
    8: '*',
    9: '(',
    0: ')',
    '-': '_',
    '=': '+',
    '[': '{',
    ']': '}',
    '\\': '|',
    ';': ':',
    "'": '"',
    ',': '<',
    '.': '>',
    '/': '?',
};
const special = new Set([
    'Esc',
    'Backspace',
    'Tab',
    'Enter',
    'Caps',
    'Shift',
    'Space',
]);
for (const row of rows) {
    const line = document.createElement('div');
    line.className = 'keyrow';
    for (const name of row) {
        const key = document.createElement('button');
        key.type = 'button';
        key.dataset.key = name;
        key.className =
            'key' +
            (name === 'Space' ? ' space' : special.has(name) ? ' wide' : '');
        key.textContent = name;
        key.setAttribute('aria-label', name);
        key.disabled = true;
        key.addEventListener('pointerdown', (e) => e.preventDefault());
        key.addEventListener('click', () => sendKey(name));
        line.append(key);
    }
    keyboard.append(line);
}
function labels() {
    for (const key of keyboard.querySelectorAll('button')) {
        const name = key.dataset.key;
        key.textContent = special.has(name)
            ? name === 'Backspace'
                ? '⌫'
                : name
            : /^[a-z]$/.test(name)
              ? shift !== caps
                  ? name.toUpperCase()
                  : name
              : shift
                ? shifted[name] || name
                : name;
        key.setAttribute(
            'aria-label',
            special.has(name) ? name : key.textContent,
        );
        key.classList.toggle(
            'active',
            (name === 'Shift' && shift) || (name === 'Caps' && caps),
        );
        key.disabled = !ready;
    }
}
function capture() {
    viewport.focus({ preventScroll: true });
    vm?.keyboard_set_status?.(true);
}
function sendKey(name) {
    if (!ready) return;
    if (name === 'Shift') {
        shift = !shift;
        labels();
        return;
    }
    if (name === 'Caps') {
        caps = !caps;
        labels();
        return;
    }
    const code = scancodes[name];
    if (!code) return;
    const useShift = /^[a-z]$/.test(name) ? shift !== caps : shift;
    vm.keyboard_send_scancodes(
        useShift ? [42, code, code | 128, 170] : [code, code | 128],
    );
    if (shift) {
        shift = false;
        labels();
    }
    capture();
}
function fit() {
    const el =
        screen.querySelector('canvas').style.display === 'none'
            ? screen.firstElementChild
            : screen.querySelector('canvas');
    const w = el.offsetWidth,
        h = el.offsetHeight;
    if (w && h) {
        const x = viewport.clientWidth < 650 ? 16 : 28;
        screen.style.transform =
            'scale(' +
            Math.min(
                1,
                (viewport.clientWidth - x) / w,
                (viewport.clientHeight - 22) / h,
            ) +
            ')';
    }
}
new ResizeObserver(fit).observe(viewport);
viewport.addEventListener('click', capture);
viewport.addEventListener('focus', () => vm?.keyboard_set_status?.(true));
viewport.addEventListener('blur', () => vm?.keyboard_set_status?.(false));
const extendedDisk = $('extended-disk'),
    diskReads = $('disk-reads'),
    smap = $('smap'),
    e820 = $('e820'),
    configNote = $('config-note'),
    architectureOptions = Array.from(document.querySelectorAll('input[name="architecture"]'));
let currentArchitecture = null;
const selectedArchitecture = () => architectureOptions.find((option) => option.checked).value;
const setArchitectureDisabled = (disabled) => architectureOptions.forEach((option) => (option.disabled = disabled));
const emulator32 = window.V86;
let currentBios = null;
function selectedBios() {
    if (!extendedDisk.checked) return 'demo-bios/seabios-no-edd.bin';
    if (!diskReads.checked) return 'demo-bios/seabios-read-error.bin';
    if (!e820.checked) return 'demo-bios/seabios-e820-error.bin';
    if (!smap.checked) return 'demo-bios/seabios-smap-error.bin';
    return 'emulator/seabios.bin';
}
function updateConfig() {
    configNote.textContent =
        ready && (selectedBios() !== currentBios || selectedArchitecture() !== currentArchitecture)
            ? 'Reboot to apply changes!'
            : '';
}
extendedDisk.addEventListener('change', updateConfig);
diskReads.addEventListener('change', updateConfig);
smap.addEventListener('change', updateConfig);
e820.addEventListener('change', updateConfig);
architectureOptions.forEach((option) => option.addEventListener('change', updateConfig));
async function start() {
    if (busy) return;
    const bios = selectedBios();
    const architecture = selectedArchitecture();
    if (ready && bios === currentBios && architecture === currentArchitecture) {
        vm.restart();
        vm.run();
        caps = false;
        shift = false;
        labels();
        capture();
        return;
    }
    busy = true;
    ready = false;
    load.disabled = true;
    extendedDisk.disabled = true;
    diskReads.disabled = true;
    smap.disabled = true;
    e820.disabled = true;
    setArchitectureDisabled(true);
    status.textContent = 'Loading…';
    message.textContent = 'Loading system…';
    message.hidden = false;
    labels();
    try {
        if (vm) {
            await vm.destroy();
            vm = null;
        }
        screen.replaceChildren(
            document.createElement('div'),
            document.createElement('canvas'),
        );
        screen.lastElementChild.style.display = 'none';
        const response = await fetch('helios.img');
        if (!response.ok) throw new Error('Disk image unavailable');
        const disk = new Uint8Array(16 * 1024 * 1024);
        disk.set(new Uint8Array(await response.arrayBuffer()));
        // The original v86 cannot execute long mode. The 64-bit fork
        // exposes the same embedding API but requires a separate JS/WASM pair.
        const Constructor = architecture === '64'
            ? await load64BitEmulator()
            : emulator32;
        vm = new Constructor({
            wasm_path: architecture === '64'
                ? 'emulator64/v86.wasm'
                : 'emulator/v86.wasm',
            memory_size: 32 * 1024 * 1024,
            vga_memory_size: 2 * 1024 * 1024,
            screen_container: screen,
            bios: { url: bios },
            vga_bios: { url: 'emulator/vgabios.bin' },
            hda: { buffer: disk.buffer },
            boot_order: 0x132,
            autostart: true,
            disable_mouse: true,
        });
        vm.add_listener('emulator-ready', () => {
            currentBios = bios;
            currentArchitecture = architecture;
            ready = true;
            busy = false;
            caps = false;
            shift = false;
            load.disabled = false;
            load.textContent = 'Reboot';
            extendedDisk.disabled = false;
            diskReads.disabled = false;
            smap.disabled = false;
            e820.disabled = false;
            setArchitectureDisabled(false);
            message.hidden = true;
            status.textContent = '';
            labels();
            updateConfig();
            fit();
            capture();
        });
        vm.add_listener('screen-set-size', () => requestAnimationFrame(fit));
        vm.add_listener('screen-put-char', () => requestAnimationFrame(fit));
        vm.add_listener('download-error', () =>
            fail('Could not load emulator assets'),
        );
    } catch (e) {
        fail(e.message);
    }
}
function fail(error) {
    busy = false;
    ready = false;
    load.disabled = false;
    extendedDisk.disabled = false;
    diskReads.disabled = false;
    smap.disabled = false;
    e820.disabled = false;
    setArchitectureDisabled(false);
    load.textContent = 'Retry';
    status.textContent = 'Error';
    message.hidden = false;
    message.textContent = error;
    labels();
    updateConfig();
}
load.addEventListener('click', start);
labels();

// Load the x86-64-capable emulator only when requested. Keep the original
// v86 constructor available so switching back to 32-bit doesn't require reload.
let emulator64Promise;
function load64BitEmulator() {
    if (!emulator64Promise) {
        emulator64Promise = new Promise((resolve, reject) => {
            const script = document.createElement('script');
            script.src = 'emulator64/libv86.js';
            script.onload = () => window.V86
                ? resolve(window.V86)
                : reject(new Error('64-bit emulator failed to initialize'));
            script.onerror = () => reject(new Error('64-bit emulator unavailable'));
            document.head.append(script);
        }).catch((error) => {
            emulator64Promise = null;
            throw error;
        });
    }
    return emulator64Promise;
}
