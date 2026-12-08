// Reasoning-tag handling for assistant-visible text.
//
// Model output may embed reasoning in <think>…</think> style tags (also
// <thinking>, <thought>, <reasoning>) and wrap the visible answer in
// <final>…</final>. This module strips that scaffolding before display:
//
// - Paired reasoning blocks are removed entirely.
// - Unpaired reasoning tags are removed but their text is kept in
//   "preserve" mode; in "strict" mode an unpaired opening tag also drops
//   the remainder of the text (treated as unterminated reasoning).
// - <final> tags are always removed and their content is kept.
// - Incomplete tags (no closing ">", e.g. a stream split mid-tag) are
//   left untouched.

export type StripReasoningTagsMode = "preserve" | "strict";
export type StripReasoningTagsTrim = "none" | "start" | "end" | "both";

export interface StripReasoningTagsOptions {
  mode?: StripReasoningTagsMode;
  trim?: StripReasoningTagsTrim;
}

const REASONING_TAG_NAMES = ["think", "thinking", "thought", "reasoning"];
const REASONING_ALT = REASONING_TAG_NAMES.join("|");
const PAIRED_REASONING_RE = new RegExp(
  `<(${REASONING_ALT})(\\s[^>]*)?>[\\s\\S]*?<\\/\\1>`,
  "gi",
);
const ANY_REASONING_TAG_RE = new RegExp(`<\\/?(${REASONING_ALT})(\\s[^>]*)?>`, "gi");
const OPEN_REASONING_TAG_RE = new RegExp(`<(${REASONING_ALT})(\\s[^>]*)?>`, "i");
const FINAL_TAG_RE = /<\/?final(\s[^>]*)?>/gi;

export function stripReasoningTagsFromText(
  text: string,
  options: StripReasoningTagsOptions = {},
): string {
  const mode = options.mode ?? "preserve";
  let out = text.replace(PAIRED_REASONING_RE, "");
  if (mode === "strict") {
    const open = OPEN_REASONING_TAG_RE.exec(out);
    if (open) {
      out = out.slice(0, open.index);
    }
  }
  out = out.replace(ANY_REASONING_TAG_RE, "");
  out = out.replace(FINAL_TAG_RE, "");
  switch (options.trim) {
    case "start":
      return out.trimStart();
    case "end":
      return out.trimEnd();
    case "both":
      return out.trim();
    default:
      return out;
  }
}
