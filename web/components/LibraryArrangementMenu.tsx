"use client";

import { useEffect, useRef, useState } from "react";
import { ArrangeIcon, CheckIcon } from "@/components/Icon";
import {
  ARRANGEMENT_LABEL,
  type LibraryArrangement
} from "@/lib/libraryArrangement";

interface LibraryArrangementMenuProps {
  selected: LibraryArrangement;
  onSelect: (arrangement: LibraryArrangement) => void;
  /**
   * The arrangements this shelf can actually tell apart, from
   * `availableArrangements`. Fewer than two means there is nothing to
   * choose between and the control hides itself.
   */
  available: readonly LibraryArrangement[];
}

/**
 * The control that re-cuts the collection wall.
 *
 * A glyph that opens a menu, not a second row of tabs. The kind filter
 * already owns a tab row directly above, and stacking another one turns
 * the top of a profile into a control panel — the wall is the point, so
 * the thing that rearranges it stays out of its way until asked.
 *
 * Mirrors ios/Venn/Components/LibraryArrangementMenu.swift, which is the
 * same glyph opening the same list in the same order.
 */
export function LibraryArrangementMenu({
  selected,
  onSelect,
  available
}: LibraryArrangementMenuProps) {
  const [open, setOpen] = useState(false);
  const containerRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;

    function onPointerDown(event: MouseEvent) {
      if (!containerRef.current?.contains(event.target as Node)) setOpen(false);
    }
    function onKey(event: KeyboardEvent) {
      if (event.key === "Escape") setOpen(false);
    }
    window.addEventListener("mousedown", onPointerDown);
    window.addEventListener("keydown", onKey);
    return () => {
      window.removeEventListener("mousedown", onPointerDown);
      window.removeEventListener("keydown", onKey);
    };
  }, [open]);

  if (available.length < 2) return null;

  return (
    <div ref={containerRef} className="relative shrink-0">
      <button
        type="button"
        // Names the current arrangement, not just the control: a lone glyph
        // tells a screen reader nothing about what the wall is doing.
        aria-label={`Arranged by ${ARRANGEMENT_LABEL[selected].toLocaleLowerCase()}. Change`}
        aria-haspopup="menu"
        aria-expanded={open}
        onClick={() => setOpen((wasOpen) => !wasOpen)}
        className={[
          "flex h-7 w-7 items-center justify-center rounded-pill transition-colors",
          // Lit while something other than the shelf's own order is in
          // force, so a rearranged wall always says so somewhere.
          selected === "recent"
            ? "text-(--color-text-secondary) hover:text-(--color-text-primary)"
            : "text-(--color-accent)"
        ].join(" ")}
      >
        <ArrangeIcon size={18} />
      </button>

      {open && (
        <div
          role="menu"
          aria-label="Arrange by"
          className="absolute top-8 right-0 z-20 min-w-44 overflow-hidden rounded-md border border-(--color-separator) bg-(--color-background) py-1 shadow-lg"
        >
          {available.map((arrangement) => {
            const active = arrangement === selected;
            return (
              <button
                key={arrangement}
                type="button"
                role="menuitemradio"
                aria-checked={active}
                onClick={() => {
                  setOpen(false);
                  onSelect(arrangement);
                }}
                className="flex w-full items-center justify-between gap-3 px-3 py-2 text-left text-sm text-(--color-text-primary) hover:bg-(--color-surface)"
              >
                <span className={active ? "font-semibold" : ""}>
                  {ARRANGEMENT_LABEL[arrangement]}
                </span>
                {/* The tick is the only state marker. A radio dot would be a
                    second control vocabulary for the same idea. */}
                {active && <CheckIcon size={14} />}
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
