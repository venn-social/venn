import Link from "next/link";
import { ScrollRow } from "@/components/ScrollRow";
import type { UserList } from "@/lib/lists";

interface ProfileListsProps {
  lists: UserList[];
  /** Only your own profile offers making one. */
  canEdit?: boolean;
}

/**
 * The owner's lists, named, on the profile.
 *
 * Lists have existed since August and a tester asked for them as a new
 * feature — they were reachable only as one unlabelled glyph in a menu you
 * have to open, which is indistinguishable from not existing. The fix is
 * not another tab to click but the names themselves on the page people
 * already visit to find their own things.
 *
 * Names rather than covers: a cover mosaic would be one query per list on
 * a page that already makes four, and "girls night" says more about a list
 * than four thumbnails from it do.
 */
export function ProfileLists({ lists, canEdit = false }: ProfileListsProps) {
  if (lists.length === 0 && !canEdit) return null;

  return (
    <section className="flex flex-col gap-2">
      <div className="flex items-baseline justify-between gap-3">
        <h2 className="text-sm font-semibold text-(--color-text-primary)">Lists</h2>
        {canEdit && (
          <Link href="/lists" className="text-sm font-semibold text-(--color-accent)">
            {lists.length === 0 ? "Make one" : "All"}
          </Link>
        )}
      </div>

      {lists.length === 0 ? (
        <p className="text-sm text-(--color-text-secondary)">
          Group your logs however you like — a night, a mood, a year.
        </p>
      ) : (
        <ScrollRow label="Lists">
          {lists.map((list) => (
            <Link
              key={list.id}
              href={`/lists/${list.id}`}
              className="shrink-0 rounded-pill bg-(--color-surface) px-3 py-1.5 text-sm text-(--color-text-primary)"
            >
              {list.title}
            </Link>
          ))}
        </ScrollRow>
      )}
    </section>
  );
}
