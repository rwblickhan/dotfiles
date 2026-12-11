import { type ExtensionAPI, getAgentDir } from "@earendil-works/pi-coding-agent";
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";

const TAGGED_ROLES = new Set(["user", "assistant", "toolResult"]);

type Match = {
	path: string;
	sessionId: string;
	name?: string;
	firstPrompt: string;
	count: number;
	lastEntryId: string;
	lastTimestamp: string;
};

async function listSessionFiles(dir: string): Promise<string[]> {
	const files: string[] = [];
	for (const d of await readdir(dir, { withFileTypes: true }).catch(() => [])) {
		const p = join(dir, d.name);
		if (d.isDirectory()) files.push(...(await listSessionFiles(p)));
		else if (d.name.endsWith(".jsonl")) files.push(p);
	}
	return files;
}

function textOf(content: unknown): string {
	if (typeof content === "string") return content;
	if (!Array.isArray(content)) return "";
	return content
		.filter((c) => c?.type === "text")
		.map((c) => c.text)
		.join(" ");
}

async function findSessions(changeId: string): Promise<Match[]> {
	const matches: Match[] = [];
	for (const path of await listSessionFiles(join(getAgentDir(), "sessions"))) {
		const raw = await readFile(path, "utf8").catch(() => "");
		if (!raw.includes(changeId)) continue;
		let sessionId = "";
		let name: string | undefined;
		let firstPrompt = "";
		let count = 0;
		let lastEntryId = "";
		let lastTimestamp = "";
		for (const line of raw.split("\n")) {
			if (!line) continue;
			let e;
			try {
				e = JSON.parse(line);
			} catch {
				continue;
			}
			if (e.type === "session") sessionId = e.id;
			else if (e.type === "session_info") name = e.name;
			else if (e.type === "message" && e.message?.jjChangeId === changeId) {
				count++;
				lastEntryId = e.id;
				lastTimestamp = e.timestamp;
				if (!firstPrompt && e.message.role === "user") firstPrompt = textOf(e.message.content);
			}
		}
		if (count) matches.push({ path, sessionId, name, firstPrompt, count, lastEntryId, lastTimestamp });
	}
	return matches.sort((a, b) => b.lastTimestamp.localeCompare(a.lastTimestamp));
}

function describe(m: Match): string {
	const title = (m.name || m.firstPrompt || "(no prompt)").replace(/\s+/g, " ").slice(0, 60);
	const when = m.lastTimestamp.slice(0, 16).replace("T", " ");
	return `${when}  ${title}  (${m.count} msgs, ${m.sessionId.slice(0, 8)})`;
}

export default function (pi: ExtensionAPI) {
	async function currentChangeId(cwd: string): Promise<string | undefined> {
		try {
			const r = await pi.exec(
				"jj",
				["log", "--no-graph", "--no-pager", "--ignore-working-copy", "-r", "@", "-T", "change_id"],
				{ cwd, timeout: 3000 },
			);
			const id = r.code === 0 ? r.stdout.trim() : "";
			return id || undefined;
		} catch {
			return undefined;
		}
	}

	pi.on("message_end", async (event, ctx) => {
		if (!TAGGED_ROLES.has(event.message.role)) return;
		const jjChangeId = await currentChangeId(ctx.cwd);
		if (!jjChangeId) return;
		return { message: { ...event.message, jjChangeId } };
	});

	pi.registerCommand("jj-find", {
		description: "Find the session/messages that worked on a jj change (usage: /jj-find [rev], default @)",
		handler: async (args, ctx) => {
			const rev = args.trim() || "@";
			const r = await pi.exec(
				"jj",
				["log", "--no-graph", "--no-pager", "--ignore-working-copy", "-r", rev, "-T", 'change_id ++ "\\n"'],
				{ cwd: ctx.cwd, timeout: 5000 },
			);
			const ids = r.code === 0 ? r.stdout.split("\n").filter(Boolean) : [];
			if (ids.length !== 1) {
				ctx.ui.notify(
					ids.length ? `${rev} resolves to ${ids.length} changes` : `jj: ${r.stderr.trim() || "no change"}`,
					"error",
				);
				return;
			}
			const changeId = ids[0];

			const matches = await findSessions(changeId);
			if (!matches.length) {
				ctx.ui.notify(`No pi messages found for ${changeId.slice(0, 8)}`, "warning");
				return;
			}

			let match = matches[0];
			if (matches.length > 1) {
				const labels = matches.map(describe);
				const choice = await ctx.ui.select(`Sessions for ${changeId.slice(0, 8)}`, labels);
				if (!choice) return;
				match = matches[labels.indexOf(choice)];
			}

			await ctx.waitForIdle();
			const { path, lastEntryId } = match;
			if (path === ctx.sessionManager.getSessionFile()) {
				await ctx.navigateTree(lastEntryId, { summarize: false });
				return;
			}
			await ctx.switchSession(path, {
				withSession: async (ctx) => {
					await ctx.navigateTree(lastEntryId, { summarize: false });
				},
			});
		},
	});

	pi.on("agent_settled", async (_event, ctx) => {
		for (const entry of ctx.sessionManager.getBranch()) {
			if (entry.type !== "message") continue;
			const id = (entry.message as { jjChangeId?: string }).jjChangeId;
			if (!id || ctx.sessionManager.getLabel(entry.id)) continue;
			pi.setLabel(entry.id, `jj:${id.slice(0, 8)}`);
		}
	});
}
