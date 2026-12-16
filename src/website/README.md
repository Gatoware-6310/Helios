# Helios website

From the repository root, install NASM, Node.js and npm, then:

```sh
npm ci --prefix src/website
npm run build --prefix src/website
python3 -m http.server 8000 --directory build/site
```

Visit http://localhost:8000. The build compiles all three boot images from the current Stage 1 and Stage 2 sources, minifies HTML, CSS and JavaScript, and copies the pinned emulator and local assets into build/site.

Both BIOS toggles are enabled by default. Uncheck one and reboot to inject a failure at the corresponding Stage 1 BIOS call. This exercises Helios' actual error handling rather than changing the BIOS implementation.

GitHub Pages: enable GitHub Actions as the publishing source in Settings > Pages. On every push to main (or manual workflow dispatch), the Pages workflow builds and deploys build/site. No generated images or node_modules are committed.
