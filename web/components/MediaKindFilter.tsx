"use client";

import { kindPlural, MEDIA_KINDS, type MediaKind } from "@/lib/media";

/** null means "everything" — the default, and always first. */
export type KindFilter = MediaKind | null;

// Labels come from `kindPlural` rather than being spelled out here: the
// kind icon and the arrangement menu need the same four words, and three
// copies of one mapping is how two of them end up disagreeing.
const FILTERS: { kind: KindFilter; label: string }[] = [
  { kind: null, label: "All" },
  ...(MEDIA_KINDS as readonly MediaKind[]).map((kind) => ({ kind, label: kindPlural(kind) })),
];

interface MediaKindFilterProps {
  selected: KindFilter;
  onSelect: (kind: KindFilter) => void;
  /**
   * Kinds actually present in the current shelf. A filter that would show
   * an empty grid is not offered — with four kinds and often one, a row of
   * dead chips is worse than no row.
   */
  available: ReadonlySet<MediaKind>;
}

export function MediaKindFilter({ selected, onSelect, available }: MediaKindFilterProps) {
  const shown = FILTERS.filter((f) => f.kind === null || available.has(f.kind));

  // One kind (or none) means the filter cannot narrow anything.
  if (shown.length <= 2) return null;

  return (
    <div
      role="tablist"
      aria-label="Filter by type"
      className="flex gap-4 overflow-x-auto [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
    >
      {shown.map((filter) => {
        const active = selected === filter.kind;
        return (
          <button
            key={filter.label}
            type="button"
            role="tab"
            aria-selected={active}
            onClick={() => onSelect(filter.kind)}
            // Underline tabs, like every other set of tabs on the site.
            // Filled pills read as competing actions; this is one choice
            // among a few.
            className={
              active
                ? "shrink-0 border-b-2 border-(--color-accent) pb-1.5 text-sm font-semibold text-(--color-text-primary)"
                : "shrink-0 border-b-2 border-transparent pb-1.5 text-sm text-(--color-text-secondary) hover:text-(--color-text-primary)"
            }
          >
            {filter.label}
          </button>
        );
      })}
    </div>
  );
}
