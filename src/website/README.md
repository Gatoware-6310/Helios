# Helios website

From the repository root, install NASM, Node.js, npm, Python 3.12+, curl, make, GCC, binutils, git, Java, Rust with the wasm32-unknown-unknown target, and Clang, then:

```sh
npm ci --prefix src/website
npm run build --prefix src/website
python3 -m http.server 8000 --directory build/site
```

Visit http://localhost:8000. The build assembles the unmodified boot image and a separate A20 failure demo image, builds the demo-only BIOS ROMs, minifies HTML, CSS and JavaScript, and copies the pinned emulator and local assets into build/site.

The CPU architecture switch defaults to 32-bit (the original v86), which reaches Helios's unsupported-long-mode path. Select 64-bit and reboot to run the same image in the experimental x86-64-capable v86_64 fork. The build compiles the fork from a pinned Git revision and serves its JavaScript and WebAssembly files locally.

All options are enabled by default. Uncheck a BIOS service option and reboot to simulate its error. Uncheck A20 gate to simulate all A20 verification attempts failing, using a separate demo-only image rather than modifying the normal boot image. See [demo-bios/README.md](demo-bios/README.md) for details.

GitHub Pages: enable GitHub Actions as the publishing source in Settings > Pages. On every push to main (or manual workflow dispatch), the Pages workflow builds and deploys build/site. No generated images or node_modules are committed.
