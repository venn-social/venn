/**
 * The feed, plus a slot for whatever is open over it.
 *
 * This layout exists only to render `@modal`. Without it the intercepted
 * route beside it has nowhere to appear, and tapping a cover would quietly
 * go back to replacing the feed with a page — the failure mode being that
 * everything still works, just not the part we added.
 */
export default function FeedLayout({
  children,
  modal
}: {
  children: React.ReactNode;
  modal: React.ReactNode;
}) {
  return (
    <>
      {children}
      {modal}
    </>
  );
}
