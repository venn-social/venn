"use client";

import { useState } from "react";
import { LIST_TITLE_LIMIT } from "@/lib/listTitle";
import type { UserList } from "@/lib/lists";
import { FIELD_CLASS } from "@/lib/formField";

interface AddToListBodyProps {
  lists: UserList[] | null;
  added: Record<string, boolean>;
  busyId: string | null;
  creating: boolean;
  error: string;
  onAdd: (list: UserList) => void;
  onCreate: (title: string) => void;
}

/**
 * The rows and the new-list field — everything inside an add-to-list
 * surface that is not the surface itself.
 *
 * Shared by the composer's inline panel and the feed's dialog so the two
 * cannot drift. Each owns its own framing; this owns what is in it.
 */
export function AddToListBody({
  lists,
  added,
  busyId,
  creating,
  error,
  onAdd,
  onCreate
}: AddToListBodyProps) {
  const [title, setTitle] = useState("");
  const busy = busyId !== null || creating;

  return (
    <>
      {lists === null && <p className="text-sm text-(--color-text-secondary)">Loading…</p>}

      {lists?.length === 0 && (
        <p className="text-sm text-(--color-text-secondary)">
          No lists yet — name one below.
        </p>
      )}

      {lists?.map((list) => (
        <button
          key={list.id}
          type="button"
          disabled={busy || added[list.id]}
          onClick={() => onAdd(list)}
          className="flex items-center justify-between text-left text-sm text-(--color-text-primary) disabled:opacity-60"
        >
          <span className="truncate">{list.title}</span>
          <span className="shrink-0 pl-3 text-(--color-text-secondary)">
            {added[list.id] ? "Added" : busyId === list.id ? "Adding…" : "Add"}
          </span>
        </button>
      ))}

      {/* Not a <form>: the composer's panel already sits inside one, and a
          nested form is invalid HTML whose submit goes to the outer one. */}
      <div className="flex gap-2 pt-1">
        <input
          type="text"
          value={title}
          maxLength={LIST_TITLE_LIMIT}
          onChange={(event) => setTitle(event.target.value)}
          onKeyDown={(event) => {
            if (event.key !== "Enter") return;
            event.preventDefault();
            onCreate(title);
            setTitle("");
          }}
          placeholder="New list"
          aria-label="New list name"
          className={`${FIELD_CLASS} min-w-0 flex-1 text-sm`}
        />
        <button
          type="button"
          disabled={busy || title.trim().length === 0}
          onClick={() => {
            onCreate(title);
            setTitle("");
          }}
          className="shrink-0 text-sm font-semibold text-(--color-accent) disabled:opacity-50"
        >
          {creating ? "Making…" : "Create"}
        </button>
      </div>

      {error && <p className="text-sm text-red-500">{error}</p>}
    </>
  );
}
