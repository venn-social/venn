import { supabaseUrl } from "@/lib/supabase/env";

/**
 * The public URL of one object, built without a Supabase client.
 *
 * `client.storage.from(bucket).getPublicUrl(path)` is the usual way, and it
 * is what the upload paths use — but the place that needs this most is
 * `toMedia()`, a pure row-to-model mapping with no client to hand, called
 * from server components, client components and tests alike. Threading a
 * client through it would change every call site in order to build a string
 * whose shape is fixed and public.
 *
 * So: the shape, in one place, derived from the same env var the client is
 * built from. If the env var is missing, this returns null rather than
 * throwing — a cover is not worth taking a page down for, and the fallback
 * (the provider's own `cover_url`) is usually right there.
 *
 * Mirrors ios/Venn/Utils/StoragePublicURL.swift.
 */
export function publicObjectUrl(bucket: string, path: string): string | null {
  if (!path) return null;
  let base: string;
  try {
    base = supabaseUrl();
  } catch {
    return null;
  }
  const origin = base.replace(/\/+$/, "");
  const encoded = path
    .split("/")
    .map((segment) => encodeURIComponent(segment))
    .join("/");
  return `${origin}/storage/v1/object/public/${bucket}/${encoded}`;
}
