---
name: merge-newsletter-drafts
description: Use this skill when the user asks to merge, collect, or append Drafts (the iOS/Mac app, via its MCP server) notes tagged "newsletter" into their single "Newsletter" draft of article ideas. Trigger on requests like "merge my newsletter drafts", "add the newsletter-tagged drafts to the newsletter note", "process the newsletter tag", or "collect my article ideas".
---

# Merge Newsletter Drafts Skill

The user keeps every article idea they're considering for their newsletter in one draft in the Drafts app, titled "Newsletter". Ideas captured elsewhere get tagged `newsletter`; this skill appends them to that draft and removes the originals.

## Workflow

1. **Find the Newsletter draft by title, never by a remembered UUID.** The user sometimes uses Drafts' built-in "merge" function, which creates a new draft and trashes the old ones, so the UUID changes over time. Run `mcp__drafts__drafts_search(query: "Newsletter")` and pick the draft whose title is exactly `Newsletter` and whose `folder` is `inbox` (trashed copies with the same title are common; ignore them). If there are zero or several inbox candidates, stop and ask the user which to use.

2. **List tagged drafts.** `mcp__drafts__drafts_get_drafts(tag: "newsletter")`. Ignore any in `trash`. Exclude the Newsletter draft itself if it happens to carry the tag. If none remain, report that and stop.

3. **Read everything in full.** `mcp__drafts__drafts_get_draft(uuid)` for the Newsletter draft and each tagged draft. Re-read the Newsletter draft right before writing, so edits the user made since aren't clobbered.

4. **Append each tagged draft as a new section.** Sections are separated by a `---` line surrounded by blank lines:

   ```
   <existing content, trailing whitespace trimmed>

   ---

   <tagged draft content, trimmed>
   ```

   - Append in creation-date order (oldest first), at the end of the draft.
   - Keep each draft's content verbatim (often just a `[Title](url)` link, sometimes a one-line idea or a few lines of notes).
   - Don't normalize existing separators: older sections sometimes use `—` (em dash, from autocorrect) or `---` without blank lines. Leave them as they are.
   - Skip a tagged draft whose content already appears in the Newsletter draft (e.g. from a previous partial run), but still trash it.
   - End the content with a single trailing newline.

5. **Write once.** `mcp__drafts__drafts_update_draft(uuid, content)` with the full combined content, then `get_draft` again to verify every appended item is present.

6. **Trash the merged drafts.** Only after verifying, `mcp__drafts__drafts_trash(uuid)` each merged tagged draft. This matches how Drafts' own merge behaves and is recoverable from Drafts' trash, so no per-draft confirmation is needed.

7. **Report** the items appended (title or first line of each) and that the originals were trashed.

## Notes

- Only touch the Newsletter draft and drafts tagged `newsletter`. Don't modify flags, tags, or other drafts.
- Related: [[port-drafts-to-notes]] handles the `obsidian` tag queue the same way.
