# Helios website

From the repository root, install NASM, Node.js, npm, Python 3.12+, curl, make, GCC and binutils, then:

```sh
npm ci --prefix src/website
npm run build --prefix src/website
python3 -m http.server 8000 --directory build/site
```

Visit http://localhost:8000. The build assembles one unmodified boot image from Stage 1 and Stage 2, builds the demo-only BIOS ROMs, minifies HTML, CSS and JavaScript, and copies the pinned emulator and local assets into build/site.

All four BIOS options are enabled by default. Uncheck one and reboot to select a BIOS that simulates that error. These custom ROMs are strictly for the website demonstration; they are not part of the Helios bootloader. See [demo-bios/README.md](demo-bios/README.md) for details.

GitHub Pages: enable GitHub Actions as the publishing source in Settings > Pages. On every push to main (or manual workflow dispatch), the Pages workflow builds and deploys build/site. No generated images or node_modules are committed.
