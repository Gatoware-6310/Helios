import { cp, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { transform } from 'esbuild';
import { minify } from 'html-minifier-terser';

const website = dirname(fileURLToPath(import.meta.url));
const root = resolve(website, '../..');
const output = join(root, 'build', 'site');
// A fixed upstream revision keeps the 64-bit emulator build reproducible.
const emulator64Revision = '7f56102f19054d2fba042870647fd6cc0f7ea2f7';

await rm(output, { recursive: true, force: true });
await mkdir(output, { recursive: true });

// Assemble the normal boot image and the separately named A20 failure demo.
execFileSync('make', ['demo', 'DEMO_DIR=' + output], {
    cwd: root,
    stdio: 'inherit',
});

// BIOS service faults live in separate SeaBIOS ROMs.
execFileSync(
    'python3',
    [join(website, 'demo-bios', 'build.py'), join(output, 'demo-bios')],
    { cwd: root, stdio: 'inherit' },
);

// Exercise the real BIOS interrupts in the pinned v86 version before publishing.
execFileSync(
    process.execPath,
    [join(website, 'demo-bios', 'test.mjs'), join(output, 'demo-bios')],
    { cwd: root, stdio: 'inherit' },
);

const html = await readFile(join(website, 'index.html'), 'utf8');
await writeFile(
    join(output, 'index.html'),
    await minify(html, {
        collapseWhitespace: true,
        collapseBooleanAttributes: true,
        removeAttributeQuotes: true,
        removeComments: true,
        removeRedundantAttributes: true,
        minifyJS: true,
        minifyCSS: true,
    }),
);

for (const name of ['app.js', 'style.css', 'helios.css']) {
    const source = await readFile(join(website, name), 'utf8');
    const { code } = await transform(source, {
        loader: name.endsWith('.css') ? 'css' : 'js',
        minify: true,
        legalComments: 'inline',
    });
    await writeFile(join(output, name), code);
}

// Build the 64-bit-capable fork separately. Keep the original 32-bit
// v86 package and its BIOS integration tests completely unchanged.
const temporary = await mkdtemp(join(tmpdir(), 'helios-v86-64-'));
try {
    const fork = join(temporary, 'v86_64');
    execFileSync('git', [
        'clone', '--filter=blob:none', 'https://github.com/portlandhodl/v86_64.git', fork,
    ], { stdio: 'inherit' });
    execFileSync('git', ['checkout', emulator64Revision], {
        cwd: fork, stdio: 'inherit',
    });
    execFileSync('make', ['build/libv86.js', 'build/v86.wasm', 'WASM_OPT=false'], {
        cwd: fork, stdio: 'inherit',
    });
    const destination = join(output, 'emulator64');
    await mkdir(destination, { recursive: true });
    await cp(join(fork, 'build', 'libv86.js'), join(destination, 'libv86.js'));
    await cp(join(fork, 'build', 'v86.wasm'), join(destination, 'v86.wasm'));
} finally {
    await rm(temporary, { recursive: true, force: true });
}

await cp(join(website, 'fonts'), join(output, 'fonts'), { recursive: true });
await cp(join(website, 'emulator'), join(output, 'emulator'), {
    recursive: true,
});
for (const name of ['libv86.js', 'v86.wasm', 'v86-fallback.wasm']) {
    await cp(
        join(website, 'node_modules', 'v86', 'build', name),
        join(output, 'emulator', name),
    );
}

// Verify the deployed disk image is bootable and byte-for-byte identical
// to the normal build artifact.
const image = await readFile(join(output, 'helios.img'));
const original = await readFile(join(root, 'build', 'helios.img'));
if (
    !image.equals(original) ||
    image.length < 1024 ||
    image.length % 512 !== 0 ||
    image.readUInt16LE(510) !== 0xaa55
)
    throw new Error('Invalid or modified boot image: helios.img');
const failureImage = await readFile(join(output, 'helios-a20-failure.img'));
if (
    failureImage.equals(image) ||
    failureImage.length !== image.length ||
    failureImage.readUInt16LE(510) !== 0xaa55
)
    throw new Error('Invalid A20 failure demo image');
await writeFile(join(output, '.nojekyll'), '');
console.log('Minified website built in ' + output);
