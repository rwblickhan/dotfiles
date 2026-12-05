/**
 * Footer that mirrors ~/.claude/statusline-command.sh:
 *   Line 1: model | jj workspace/description/bookmark (or git branch)
 *   Line 2: 🧠 context bar used/size (pct%) | 5h/7d rate limits | $cost
 *
 * Rate limits come from the `claude-code.rate-limit` diagnostic that the
 * pi-claude-code package attaches to each assistant message.
 */

import type { AssistantMessage } from "@earendil-works/pi-ai";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { truncateToWidth } from "@earendil-works/pi-tui";
import { basename } from "node:path";

const CYAN = "\x1b[36m";
const WHITE = "\x1b[97m";
const GREEN = "\x1b[32m";
const YELLOW = "\x1b[33m";
const RED = "\x1b[31m";
const BRGREEN = "\x1b[1;92m";
const PURPLE = "\x1b[1;38;2;188;153;212m";
const DIM = "\x1b[2m";
const RESET = "\x1b[0m";

function makeBar(pct: number): string {
	const color = pct >= 90 ? RED : pct >= 70 ? YELLOW : GREEN;
	const filled = Math.max(0, Math.min(10, Math.floor(pct / 10)));
	return `${color}${"█".repeat(filled)}${"░".repeat(10 - filled)}${RESET}`;
}

function fmtTokens(n: number): string {
	if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1).replace(/\.0$/, "")}M`;
	if (n >= 1000) return `${Math.round(n / 1000)}K`;
	return `${n}`;
}

type Windows = { five_hour?: { utilization?: number }; seven_day?: { utilization?: number } };

function latestRateLimits(entries: ReturnType<ExtensionContext["sessionManager"]["getEntries"]>): Windows | undefined {
	for (let i = entries.length - 1; i >= 0; i--) {
		const e = entries[i];
		if (e.type !== "message" || e.message.role !== "assistant") continue;
		const diags = (e.message as { diagnostics?: { type: string; details?: { unifiedWindows?: Windows } }[] })
			.diagnostics;
		const rl = diags?.find((d) => d.type === "claude-code.rate-limit");
		if (rl?.details?.unifiedWindows) return rl.details.unifiedWindows;
	}
	return undefined;
}

export default function (pi: ExtensionAPI) {
	let repoLine = "";
	let requestRender: (() => void) | undefined;
	let refreshing = false;

	async function run(cwd: string, cmd: string, args: string[]): Promise<string | undefined> {
		try {
			const r = await pi.exec(cmd, args, { cwd, timeout: 3000 });
			return r.code === 0 ? r.stdout : undefined;
		} catch {
			return undefined;
		}
	}

	async function refreshRepo(cwd: string) {
		if (refreshing) return;
		refreshing = true;
		try {
			let line = "";
			const root = (await run(cwd, "jj", ["workspace", "root", "--no-pager"]))?.trim();
			if (root) {
				const name = basename(root);
				const [desc, bm, ws] = await Promise.all([
					run(cwd, "jj", ["log", "--no-graph", "-r", "@", "--template", "description", "--no-pager"]),
					run(cwd, "jj", ["log", "-r", "closest_bookmark(@)", "--no-graph", "-T", 'bookmarks ++ "\\n"', "--no-pager"]),
					run(cwd, "jj", ["workspace", "list", "--no-pager", "-T", 'if(current_workspace, name) ++ "\\n"']),
				]);
				const descLine = desc?.split("\n")[0] ?? "";
				const descPart = descLine ? ` ${GREEN}${descLine}${RESET}` : ` ${DIM}(no description)${RESET}`;

				let bmName = bm?.split("\n").find((l) => l.trim())?.trim().split(/\s+/)[0] ?? "";
				if (bmName.length > 20) bmName = `${bmName.slice(0, 20)}…`;
				const bmPart = bmName ? ` ${PURPLE}(🌿 ${bmName})${RESET}` : "";

				// One line per workspace; only show the name when there's more than one
				const wsLines = (ws ?? "").replace(/\n$/, "").split("\n");
				const wsName = wsLines.length > 1 ? (wsLines.filter((l) => l.trim()).pop() ?? "") : "";
				const wsPart = wsName ? ` ${BRGREEN}${wsName}@${RESET}` : "";

				line = `🛠️ ${WHITE}${name}${RESET}${descPart}${bmPart}${wsPart}`;
			} else {
				const branch = (await run(cwd, "git", ["branch", "--show-current"]))?.trim();
				if (branch) line = `🌿 ${WHITE}${branch}${RESET}`;
			}
			if (line !== repoLine) {
				repoLine = line;
				requestRender?.();
			}
		} finally {
			refreshing = false;
		}
	}

	function install(ctx: ExtensionContext) {
		if (!ctx.hasUI) return;
		ctx.ui.setFooter((tui, _theme, footerData) => {
			requestRender = () => tui.requestRender();
			const unsub = footerData.onBranchChange(() => void refreshRepo(ctx.cwd));
			return {
				dispose() {
					unsub();
					requestRender = undefined;
				},
				invalidate() {},
				render(width: number): string[] {
					const lines: string[] = [];

					// Line 1
					const model = ctx.model?.name || ctx.model?.id || "";
					let line1 = model ? `${CYAN}${model}${RESET}` : "";
					if (repoLine) line1 = line1 ? `${line1} | ${repoLine}` : repoLine;
					if (line1) lines.push(line1);

					// Line 2
					let cost = 0;
					const entries = ctx.sessionManager.getEntries();
					for (const e of entries) {
						if (e.type === "message" && e.message.role === "assistant") {
							cost += (e.message as AssistantMessage).usage?.cost?.total ?? 0;
						}
					}
					const usage = ctx.getContextUsage();
					const pct = Math.floor(usage?.percent ?? 0);
					const size = usage?.contextWindow ?? 0;
					const used = usage?.tokens ?? Math.floor((size * pct) / 100);
					const bar = makeBar(pct);
					const ctxPart =
						size > 0 ? `🧠 ${bar} ${fmtTokens(used)}/${fmtTokens(size)} (${pct}%)` : `🧠 ${bar} ${pct}%`;
					const limits: string[] = [];
					const windows = latestRateLimits(entries);
					for (const [label, w] of [
						["5h", windows?.five_hour],
						["7d", windows?.seven_day],
					] as const) {
						if (typeof w?.utilization !== "number") continue;
						const p = Math.round(w.utilization * 100);
						limits.push(`${label}: ${makeBar(p)} ${p}%`);
					}

					lines.push([ctxPart, ...limits, `${YELLOW}$${cost.toFixed(2)}${RESET}`].join(" | "));

					// Extension statuses (shown by the built-in footer; keep them visible)
					const statuses = [...footerData.getExtensionStatuses().values()].filter(Boolean);
					if (statuses.length) lines.push(statuses.join(" "));

					return lines.map((l) => truncateToWidth(l, width));
				},
			};
		});
		void refreshRepo(ctx.cwd);
	}

	pi.on("session_start", async (_event, ctx) => install(ctx));
	pi.on("agent_end", async (_event, ctx) => {
		requestRender?.();
		void refreshRepo(ctx.cwd);
	});
	pi.on("model_select", async () => requestRender?.());
}
