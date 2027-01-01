import { createLocalBashOperations, type ExtensionAPI } from "@earendil-works/pi-coding-agent";

const COMPLETE_SCRIPT = `
commandline --input=$argv[1] -ct | string collect --allow-empty
printf '\\0'
complete --escape --do-complete=$argv[1]
`;

function shellInput(lines: string[], cursorLine: number, cursorCol: number): string | undefined {
	const text = [...lines.slice(0, cursorLine), (lines[cursorLine] ?? "").slice(0, cursorCol)].join("\n");
	return text.match(/^\s*!!?([\s\S]*)$/)?.[1];
}

export default function (pi: ExtensionAPI) {
	let fishPath: string | undefined;

	pi.on("session_start", async (_event, ctx) => {
		const found = await pi.exec("sh", ["-c", "command -v fish"]);
		fishPath = found.code === 0 ? found.stdout.trim() : undefined;
		if (!fishPath) return;
		const fish = fishPath;

		ctx.ui.addAutocompleteProvider((current) => ({
			triggerCharacters: current.triggerCharacters,

			async getSuggestions(lines, cursorLine, cursorCol, options) {
				const input = shellInput(lines, cursorLine, cursorCol);
				if (input === undefined || !options.force) {
					return current.getSuggestions(lines, cursorLine, cursorCol, options);
				}

				const result = await pi.exec(fish, ["-c", COMPLETE_SCRIPT, "--", input], {
					cwd: ctx.cwd,
					signal: options.signal,
					timeout: 3000,
				});
				if (options.signal.aborted) return null;
				const separator = result.stdout.indexOf("\0");
				if (separator < 0) return null;

				const prefix = result.stdout.slice(0, separator).replace(/\n$/, "");
				if (!(lines[cursorLine] ?? "").slice(0, cursorCol).endsWith(prefix)) return null;
				const items = result.stdout
					.slice(separator + 1)
					.split("\n")
					.filter(Boolean)
					.map((line) => {
						const [value, description] = line.split("\t");
						return { value, label: value, description };
					});
				return items.length ? { items, prefix } : null;
			},

			applyCompletion(lines, cursorLine, cursorCol, item, prefix) {
				if (item.trigger || shellInput(lines, cursorLine, cursorCol) === undefined) {
					return current.applyCompletion(lines, cursorLine, cursorCol, item, prefix);
				}
				const line = lines[cursorLine] ?? "";
				const after = line.slice(cursorCol);
				const suffix = /[/=]$/.test(item.value) || /^\s/.test(after) ? "" : " ";
				const before = line.slice(0, cursorCol - prefix.length) + item.value + suffix;
				return {
					lines: lines.with(cursorLine, before + after),
					cursorLine,
					cursorCol: before.length,
				};
			},

			shouldTriggerFileCompletion(lines, cursorLine, cursorCol) {
				if (shellInput(lines, cursorLine, cursorCol) !== undefined) return true;
				return current.shouldTriggerFileCompletion?.(lines, cursorLine, cursorCol) ?? true;
			},
		}));
	});

	pi.on("user_bash", () => {
		if (!fishPath) return;
		return { operations: createLocalBashOperations({ shellPath: fishPath }) };
	});
}
