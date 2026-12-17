import { cp, mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { transform } from 'esbuild';
import { minify } from 'html-minifier-terser';

const website = dirname(fileURLToPath(import.meta.url));
const root = resolve(website, '../..');
const output = join(root, 'build', 'site');

await mkdir(output, { recursive: true });

// Always assemble the current checkout, including the demonstration faults.
execFileSync('make', ['demo', 'DEMO_DIR=' + output], {
    cwd: root,
    stdio: 'inherit',
});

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

// Catch incomplete or stale artifact images before deployment.
for (const name of [
    'helios.img',
    'helios-no-edd.img',
    'helios-read-error.img',
    'helios-smap-error.img',
    'helios-e820-error.img',
]) {
    const image = await readFile(join(output, name));
    if (
        image.length < 1024 ||
        image.length % 512 !== 0 ||
        image.readUInt16LE(510) !== 0xaa55
    )
        throw new Error('Invalid boot image: ' + name);
}
await writeFile(join(output, '.nojekyll'), '');
console.log('Minified website built in ' + output);
