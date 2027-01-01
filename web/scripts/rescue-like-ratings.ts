/**
 * Move the old "Like" ratings off the value that now means "Maybe".
 *
 * venn's rating used to be three-way, and "Like" was written as `3`. It is
 * now five tiers, and `3` means *Maybe* — "it was fine". So on the day the
 * new scale ships, every Like anybody ever gave silently becomes a shrug.
 * Nobody said that. This says what they said: `3` → `4`, *Worth It*.
 *
 * Why `4` and not something cleverer: the old three-point scale had exactly
 * one positive tier below Love, and the new five-point scale has exactly one
 * positive tier below Don't Miss It. They are the same claim, so the mapping
 * is forced. There is nothing to infer and nothing to guess.
 *
 *   old 5  (Love)    → new 5  Don't Miss It   — unchanged, no row to touch
 *   old 3  (Like)    → new 4  Worth It        — what this script does
 *   old 1  (Dislike) → new 1  Don't Bother    — unchanged, no row to touch
 *
 * **Run it before deploying the new scale, not after.** Afterwards a `3` is
 * ambiguous: it could be an old Like or a new, deliberate Maybe, and no
 * amount of SQL can tell those apart. Running it early is harmless — `4`
 * already displays as the positive tier under the old code too.
 *
 * Deliberately a script and not a migration (CLAUDE.md rule 14: schema in
 * migrations, data corrections in a re-runnable script). It is also honestly
 * one-shot rather than idempotent-forever: re-running it after the new scale
 * is live would promote genuine Maybes to Worth It, which is why it refuses
 * to run without `--before-deploy` saying out loud that the new code is not
 * live yet.
 *
 * Usage, from `web/`:
 *
 *     SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... npx tsx scripts/rescue-like-ratings.ts
 *     …same, with --apply --before-deploy to actually write
 *
 * Dry by default. It prints every row it would change and writes nothing
 * until asked twice.
 */

import { createClient } from "@supabase/supabase-js";

const APPLY = process.argv.includes("--apply");
const CONFIRMED = process.argv.includes("--before-deploy");

/** What a three-way "Like" was stored as. */
const OLD_LIKE = 3;
/** The tier that claim maps to on the five-point scale: Worth It. */
const NEW_WORTH_IT = 4;

const url = process.env.SUPABASE_URL ?? process.env.NEXT_PUBLIC_SUPABASE_URL;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!url) {
  console.error("Needs SUPABASE_URL.");
  process.exit(1);
}
// Posts are rewritten across every author, which no client key can do: the
// UPDATE policy on `posts` is scoped to `author_id = auth.uid()`, and that is
// the point of it.
if (!serviceKey) {
  console.error("Needs SUPABASE_SERVICE_ROLE_KEY — this rewrites other people's rows.");
  process.exit(1);
}
if (APPLY && !CONFIRMED) {
  console.error(
    "--apply also needs --before-deploy.\n\n" +
      "Once the five-tier scale is live, a rating of 3 may be a deliberate " +
      "Maybe, and this script cannot tell that apart from an old Like. Pass " +
      "--before-deploy only while the old code is still the code in production."
  );
  process.exit(1);
}

const client = createClient(url, serviceKey, { auth: { persistSession: false } });

async function main(): Promise<void> {
  const { data, error } = await client
    .from("posts")
    .select("id, author_id, rating, media:media!inner(title)")
    .eq("rating", OLD_LIKE);

  if (error) {
    console.error("Could not read posts:", error.message);
    process.exit(1);
  }

  const rows = (data ?? []) as unknown as {
    id: string;
    author_id: string;
    media: { title: string } | null;
  }[];

  if (rows.length === 0) {
    console.log(`Nothing to do: no post is rated ${OLD_LIKE}.`);
    return;
  }

  console.log(
    `${rows.length} post(s) rated ${OLD_LIKE} → ${NEW_WORTH_IT} ("Worth It"):\n`
  );
  for (const row of rows) {
    console.log(`  ${row.media?.title ?? "(unknown title)"}  [author ${row.author_id}]`);
  }

  if (!APPLY) {
    console.log("\nDry run. Re-run with --apply --before-deploy to write.");
    return;
  }

  // One statement rather than a loop: a half-applied rescue would leave the
  // same column meaning two different things, which is the exact problem.
  const { error: writeError } = await client
    .from("posts")
    .update({ rating: NEW_WORTH_IT })
    .eq("rating", OLD_LIKE);

  if (writeError) {
    console.error("Write failed:", writeError.message);
    process.exit(1);
  }

  console.log(`\nUpdated ${rows.length} post(s).`);
}

void main();
