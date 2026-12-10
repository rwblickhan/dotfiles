import { join } from "node:path";

const [lib, outfile] = process.argv.slice(2);

const pkg = await Bun.file(join(lib, "package.json")).json();
const root = pkg.exports?.["."] ?? pkg.exports;
const condition = (entry) => (typeof entry === "string" ? entry : (entry?.import ?? entry?.default));
const libEntry = join(lib, condition(condition(root)) ?? pkg.module ?? pkg.main);

const result = await Bun.build({
  entrypoints: [join(import.meta.dir, "main.js")],
  target: "browser",
  format: "iife",
  minify: true,
  plugins: [
    {
      name: "single-codemirror",
      setup(build) {
        build.onResolve({ filter: /^codemirror-helix-keybindings$/ }, () => ({ path: libEntry }));
        build.onResolve({ filter: /^@(codemirror|lezer)\// }, (args) => ({
          path: Bun.resolveSync(args.path, import.meta.dir),
        }));
      },
    },
  ],
});

await Bun.write(outfile, await result.outputs[0].text());
