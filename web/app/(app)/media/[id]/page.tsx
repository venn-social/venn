import { MediaDetail } from "@/components/MediaDetail";

interface MediaPageProps {
  params: Promise<{ id: string }>;
}

/**
 * One title, as its own page. Reached by tapping a title on a profile
 * shelf, in Explorer or in a list — and by opening a link to it, or
 * reloading, from anywhere including the feed.
 *
 * The content is `MediaDetail`, shared with the feed's intercepted dialog
 * at `app/(app)/feed/@modal/(..)media/[id]`. This file only decides that
 * it is a page: a column, a width, and the nav above it.
 */
export default async function MediaPage({ params }: MediaPageProps) {
  const { id } = await params;

  return (
    // `w-full` is load-bearing and asserted by app/__tests__/pageWidth.test.ts:
    // without it this column collapses to its content's width instead of the
    // max-width it claims.
    <main className="w-full mx-auto flex min-h-screen max-w-lg lg:max-w-2xl flex-col gap-6 px-4 py-8">
      <MediaDetail id={id} />
    </main>
  );
}
