import { normalise } from "@/lib/sanitize";

/** Mirrors the `lists_title_length` CHECK constraint. */
export const LIST_TITLE_LIMIT = 60;

export type ListTitleCheck = { ok: true; title: string } | { ok: false; error: string };

/**
 * Clean and check a list's name, the one way.
 *
 * There are now three places a list can be born — the full form on
 * `/lists`, the quick create inside the add-to-list dialog, and iOS's
 * equivalent — and the rule they enforce is a database constraint, not a
 * preference. Three copies of a constraint is how two of them end up
 * lenient. Mirrors `ListTitle.swift` (rule 17).
 */
export function validateListTitle(raw: string): ListTitleCheck {
  const title = normalise(raw);
  if (title.length === 0) {
    return { ok: false, error: "Give the list a name." };
  }
  if (title.length > LIST_TITLE_LIMIT) {
    return { ok: false, error: `Names max out at ${LIST_TITLE_LIMIT} characters.` };
  }
  return { ok: true, title };
}
