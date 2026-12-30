"use client";

import { BookmarkIcon, CheckIcon } from "@/components/Icon";
import type { MediaCandidate } from "@/lib/catalog/types";
import { SAVED_SHELF, wantLabel } from "@/lib/savedShelf";

interface CandidateListProps {
  candidates: MediaCandidate[];
  onPick: (candidate: MediaCandidate) => void;
  /**
   * Save a result without opening the composer. Omitted where there is
   * nobody to save it for.
   */
  onSave?: (candidate: MediaCandidate) => void;
  /** Ids already saved this session, so the control can say so. */
  savedIds?: ReadonlySet<string>;
  /** The id currently being written, so its control can go quiet. */
  savingId?: string | null;
}

/**
 * Search results — cover thumb, title, "2023 · Celine Song" metadata, and a
 * bookmark.
 *
 * The bookmark is the point of this component now. Saying "I want to read
 * this" used to mean picking the result, waiting for the composer, and then
 * choosing the quieter of two buttons in the row where a confirm/cancel
 * pair normally sits — a flow built around having finished something, used
 * to say you have not started it. The intent belongs on the result itself,
 * next to the thing it refers to.
 *
 * The row stays one button for picking, and the bookmark is its sibling
 * rather than a child: a button inside a button is not valid HTML and the
 * nested one never receives the click.
 */
export function CandidateList({
  candidates,
  onPick,
  onSave,
  savedIds,
  savingId = null
}: CandidateListProps) {
  return (
    <ul className="flex flex-col divide-y divide-(--color-separator)">
      {candidates.map((candidate) => {
        const metadata = [candidate.year?.toString(), candidate.primaryCreator]
          .filter((part): part is string => Boolean(part))
          .join(" · ");
        const saved = savedIds?.has(candidate.id) ?? false;

        return (
          <li key={candidate.id} className="flex items-center gap-1">
            <button
              type="button"
              onClick={() => onPick(candidate)}
              className="flex min-w-0 flex-1 items-center gap-3 py-2 text-left"
            >
              <span className="flex h-[60px] w-[40px] shrink-0 items-center justify-center overflow-hidden rounded-sm bg-(--color-surface-strong)">
                {candidate.coverUrl && (
                  // eslint-disable-next-line @next/next/no-img-element -- see the Phase 3 spec on next/image
                  <img
                    src={candidate.coverUrl}
                    alt=""
                    loading="lazy"
                    className="h-full w-full object-cover"
                  />
                )}
              </span>
              <span className="flex min-w-0 flex-col">
                <span className="truncate font-medium text-(--color-text-primary)">
                  {candidate.title}
                </span>
                {metadata && (
                  <span className="truncate text-sm text-(--color-text-secondary)">{metadata}</span>
                )}
              </span>
            </button>

            {onSave && (
              <button
                type="button"
                disabled={saved || savingId === candidate.id}
                onClick={() => onSave(candidate)}
                // The verb, not the shelf: on a book this reads "Want to
                // read", which is the whole reason the control exists.
                aria-label={saved ? `In ${SAVED_SHELF}` : wantLabel(candidate.kind)}
                title={saved ? `In ${SAVED_SHELF}` : wantLabel(candidate.kind)}
                className={
                  saved
                    ? "flex h-11 w-11 shrink-0 items-center justify-center rounded-pill text-(--color-accent)"
                    : "flex h-11 w-11 shrink-0 items-center justify-center rounded-pill text-(--color-text-secondary) hover:text-(--color-text-primary) disabled:opacity-50"
                }
              >
                {saved ? <CheckIcon size={18} /> : <BookmarkIcon size={18} />}
              </button>
            )}
          </li>
        );
      })}
    </ul>
  );
}
