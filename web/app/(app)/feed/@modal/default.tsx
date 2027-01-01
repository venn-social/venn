/**
 * Nothing is open over the feed.
 *
 * Required: a parallel slot with no match falls back to `default`, and
 * without this file a reload on any URL that does not fill the slot is a
 * 404 rather than a plain feed.
 */
export default function Default() {
  return null;
}
