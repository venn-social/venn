import Link from "next/link";
import { Avatar } from "@/components/Avatar";
import type { UserProfile } from "@/lib/profile";

interface ProfileRowProps {
  /**
   * Narrowed to the three fields this row reads, so a caller holding a
   * standing or a search hit can pass what it has instead of inventing a
   * bio and a language to satisfy the type. Every existing caller passes a
   * full `UserProfile`, which still fits.
   */
  profile: Pick<UserProfile, "username" | "displayName" | "avatarUrl">;
  /**
   * Replaces the @handle under the name. The handle is the right second
   * line when the question is "who is this"; when the row is answering
   * something else — what they did with a title — the handle is the least
   * interesting thing on it.
   */
  detail?: string;
  /** The right-hand end of the row: a star, a count, a control. */
  trailing?: React.ReactNode;
}

/**
 * One person in a list — avatar, name, and a second line. Ports
 * ProfileRow.swift, which iOS reuses across people search, follow lists,
 * requests, and a title's standings.
 */
export function ProfileRow({ profile, detail, trailing }: ProfileRowProps) {
  const name = profile.displayName ?? profile.username;

  return (
    <Link href={`/${profile.username}`} className="flex items-center gap-3 py-2">
      <Avatar name={name} avatarUrl={profile.avatarUrl} size={44} />
      <span className="flex flex-col">
        <span className="font-medium text-(--color-text-primary)">{name}</span>
        <span className="text-sm text-(--color-text-secondary)">
          {detail ?? `@${profile.username}`}
        </span>
      </span>
      {trailing && <span className="ml-auto">{trailing}</span>}
    </Link>
  );
}
