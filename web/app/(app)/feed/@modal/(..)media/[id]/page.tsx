import { DetailDialog } from "@/components/DetailDialog";
import { MediaDetail } from "@/components/MediaDetail";
import { fetchMediaById } from "@/lib/mediaDetail";
import { createClient } from "@/lib/supabase/server";

interface InterceptedMediaProps {
  params: Promise<{ id: string }>;
}

/**
 * A title opened from the feed.
 *
 * `(..)media` intercepts `/media/[id]` — one segment level above `feed`,
 * since `@modal` is a slot and not a segment. Interception only happens on
 * a client-side navigation from inside the feed, so a shared link, a
 * reload, or a tap from a profile shelf all still get the full page. That
 * is the property a `useState` modal cannot have: one address, two frames,
 * chosen by where you came from.
 *
 * The content is the same `MediaDetail` the page renders. The only thing
 * this file decides is that it arrives in a dialog.
 */
export default async function InterceptedMediaPage({ params }: InterceptedMediaProps) {
  const { id } = await params;

  // Only for the dialog's accessible name, which has to exist before the
  // content streams in. A failure here is not worth taking the dialog
  // down for — the title is also printed inside it.
  const supabase = await createClient();
  const media = await fetchMediaById(supabase, id).catch(() => null);

  return (
    <DetailDialog label={media?.title ?? "Details"}>
      <MediaDetail id={id} />
    </DetailDialog>
  );
}
