---
name: port-drafts-to-notes
description: Use this skill when the user asks to port, import, or process Drafts (the iOS/Mac app, via its MCP server) notes tagged "obsidian" into the Obsidian vault. Trigger on requests like "port my obsidian drafts", "process the drafts tagged obsidian", "clear out my drafts inbox into notes", or "send my saved links to the vault".
---

# Port Drafts to Notes Skill

This skill moves scratch notes captured in the Drafts app (usually a pasted link, sometimes with a quote or comment) — tagged `obsidian` to mark them as "destined for the vault" — into the Obsidian vault at `~/Documents/Obsidian Vaults/notes/` (this repo's `notes/` directory *is* the vault; it's the git/jj-backed working copy).

## Workflow

1. **List candidates.** `mcp__drafts__drafts_get_tag(name: "obsidian")` returns summaries of every draft tagged `obsidian`. This is a to-process queue, not an archive — every draft found here should end up either merged into the vault or explicitly skipped, then removed from Drafts.

2. **Read each draft in full.** `mcp__drafts__drafts_get_draft(uuid)`. Content is typically just a markdown link (`[Title](url)`), sometimes with a trailing blockquote or a line of the user's own commentary — preserve any commentary, don't discard it when porting.

3. **Understand the link before classifying it.** A title alone is often misleading (e.g. "Infinite Digest" is a David Foster Wallace companion site, not a newsletter tool). Use `WebFetch` on the URL with a prompt like "what is this site/project? one-sentence summary" to get an accurate description — this also gives you the wording for the list entry's description.

4. **Find the target `List of ...` note.**
   - Enumerate candidates: `find ~/Documents/"Obsidian Vaults"/notes -maxdepth 1 -iname "List of*.md"`.
   - Match by topic, not just title keywords — check a note's frontmatter tags for the topic taxonomy (see the `obsidian-tags` skill) and skim 1-2 sections of plausible list notes before picking one. Related items are sometimes already there under a specific `##` subsection (e.g. e-reader apps live under "Media & Entertainment" in `List of productivity software.md`, not a dedicated e-reader list) — grep for a keyword from the link first (`rg -il -- "<keyword>" notes/*.md`) to find precedent instead of guessing the top-level category. Note the `--`: some filenames in this vault start with `-` (e.g. `-eutechnia- (noun).md`) and get parsed as flags without it.
   - If genuinely nothing fits, **create a new standalone note** instead of forcing a bad merge — follow the vault's typical atomic-note format: YAML frontmatter with a `tags` list matching the taxonomy, then a `*Written by Claude.*` line (see `Keyboard differences between Windows and Macs.md`), then body content, with `[Title](url)` links inline or under a trailing `## References` section (see any short existing note for the pattern, e.g. `Infinite Jest Extraction.md`).

5. **Insert in the right spot.** List notes use `- [Title](url): One-sentence description.` and are case-insensitively alphabetical *within their section* (top-of-file entries in some lists, like `List of Rust resources.md`, aren't strictly ordered — check neighboring entries before assuming). Don't renumber or reorder existing entries, just slot the new one in.

6. **Trash the ported draft.** `mcp__drafts__drafts_trash(uuid)` — this is a soft delete (recoverable from Drafts' trash), so no need to ask for per-draft confirmation once the vault-side edit is done; just do it as the last step of each item.

7. **Report** what was ported, and to which note/section — a short list is enough, e.g. "Free Ink → List of productivity software.md (Media & Entertainment)".

## Notes

- This skill is specifically for the `obsidian` tag queue. Don't touch other tags or folders (inbox/archive) in Drafts.
- Don't `git`/`jj` commit the vault changes unless asked — this repo appears to have its own periodic-checkpoint automation.
- This pairs with [[consolidate-list-notes]]: that skill cleans up *existing* vault notes that should have been list entries; this one handles *incoming* links before they ever become standalone notes.
