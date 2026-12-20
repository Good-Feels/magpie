# URL Enrichment Plan

## Goal

Make copied URLs more useful at recall time by enriching them with context automatically, while keeping Magpie lightweight and passive.

This should improve the core experience of scrolling back through history and remembering why a link mattered, without forcing users into an explicit bookmarking workflow.

## Product framing

Copied URLs are a strong intent signal. When someone copies a link, they are usually marking it as relevant in that moment. Magpie already captures that signal. Enrichment is about making the captured signal easier to understand and easier to revisit later.

The near-term objective is not to build a full URL management product. The near-term objective is to improve recognition, recall, and retrieval inside clipboard history.

## Available in Magpie 1.0.23

Single HTTP and HTTPS links show their domain. Magpie saves a browser-provided title with the clip when available. The user can request the title for an eligible HTTPS link directly from its website. There is no automatic network lookup. The original copied data remains intact.

Titles are stored in the clip row, follow its retention rules and are searchable alongside the URL in history and MCP. A failed lookup leaves the original link usable. The [user guide](guide.html#links) describes the workflow.

## Future retrieval improvements

### 1. Add a URL-only filter or view

Why this is helpful:
- Users often want to recover a link specifically, not any clipboard item.
- A filtered view reduces noise in long histories.
- It strengthens the feeling that copied links are useful artifacts, not just raw text blobs.

### 2. Improve list presentation for URL clips

Why this is helpful:
- Better hierarchy makes scanning faster.
- Richer presentation helps links stand out among plain text clips.
- This reinforces the overall goal of making copied URLs recognizable at a glance.

### 3. Group repeated copies of the same URL

Why this is helpful:
- Repeated copies create clutter.
- Grouping improves signal quality without losing history.
- Repeat copies may also indicate importance, which could become useful later.

### 4. Emphasize time context

Examples:
- Copied today
- Copied yesterday
- Exact timestamp

Why this is helpful:
- Time is often part of how users remember a copied link.
- It helps reconstruct the original context of use.
- It supports recall without adding new workflows.

## Additional relevance signals

Examples:
- Re-copied URLs
- Frequently revisited URLs
- Recently copied clusters

Why this is helpful:
- Repetition is a useful proxy for importance.
- These signals can help Magpie highlight what mattered without creating a formal bookmark flow.
- It moves the product toward intent-aware recall while staying passive.

## Later to think about

These ideas are interesting, but they should follow proof that basic enrichment and retrieval are already valuable.

### Summarizer

Why it could be helpful:
- Some titles are vague, generic, or SEO-heavy.
- A one-line summary could better answer the question, "Why did I copy this?"
- It could make Magpie feel significantly smarter for content-heavy links.

Why it should come later:
- It adds cost, latency, and privacy considerations.
- Summaries can be wrong or low quality.
- Basic metadata may solve most of the recall problem without introducing AI-specific complexity.

### URL manager

Why it could be helpful:
- A dedicated view for collected links could create a stronger revisit workflow.
- Organization features such as tagging, categorization, or reading-list style behavior may appeal to power users.
- It could open a broader product direction around passive bookmarking.

Why it should come later:
- It risks turning Magpie into a different product category.
- Saved-link products often suffer from low revisit rates, so the value needs to be proven carefully.
- The current opportunity is stronger around effortless capture plus recall than active link management.

## Guiding principles

- Enrichment should feel passive, fast, and low-friction.
- The first job is recall, not content consumption.
- Retrieval should improve before Magpie takes on heavier organizational behavior.
- Each phase should strengthen Magpie's identity as a clipboard tool.
