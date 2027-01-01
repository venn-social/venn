/**
 * Prepares a picked picture for upload: downscale to a sane pixel budget and
 * re-encode as JPEG.
 *
 * Two reasons, and the second is the important one.
 *
 * A photo straight off a phone is ~12MP and would be refused by the 4 MB
 * ceiling — on the bucket, where it is actually enforced — after a minute of
 * uploading. 1200px is past anything a cover renders at.
 *
 * And it strips the metadata. A picture of a book jacket taken on a phone
 * carries the GPS coordinates of wherever it was taken, which is usually
 * somebody's home, and this bucket is public-read. Drawing the image to a
 * canvas and exporting it keeps the pixels and nothing else: EXIF does not
 * survive the round trip. iOS has always done this — `AvatarImage.jpegData`
 * goes through `UIGraphicsImageRenderer` — and web was uploading the file
 * exactly as it came off the disk.
 *
 * Mirrors ios/Venn/Utils/AvatarImage.swift (rule 17).
 */

/** Past anything a cover is rendered at, on any surface on either platform. */
export const COVER_MAX_DIMENSION = 1200;

const QUALITY = 0.8;

export class CoverUnreadableError extends Error {
  constructor() {
    super("That picture couldn't be read. Try a different one.");
    this.name = "CoverUnreadableError";
  }
}

/**
 * Returns a JPEG blob with no metadata on it. Throws
 * {@link CoverUnreadableError} for anything the browser cannot decode, which
 * is also the check that the file is really a picture and not something
 * wearing an image content type.
 */
export async function prepareCover(file: File): Promise<Blob> {
  const bitmap = await decode(file);
  try {
    const largest = Math.max(bitmap.width, bitmap.height);
    const factor = largest > COVER_MAX_DIMENSION ? COVER_MAX_DIMENSION / largest : 1;
    const width = Math.max(1, Math.floor(bitmap.width * factor));
    const height = Math.max(1, Math.floor(bitmap.height * factor));

    const canvas = document.createElement("canvas");
    canvas.width = width;
    canvas.height = height;
    const context = canvas.getContext("2d");
    if (!context) throw new CoverUnreadableError();
    context.drawImage(bitmap, 0, 0, width, height);

    const blob = await new Promise<Blob | null>((resolve) =>
      canvas.toBlob(resolve, "image/jpeg", QUALITY)
    );
    if (!blob) throw new CoverUnreadableError();
    return blob;
  } finally {
    bitmap.close?.();
  }
}

async function decode(file: File): Promise<ImageBitmap> {
  // `createImageBitmap` is the one that exists everywhere this app runs and
  // decodes off the main thread. jsdom has neither it nor a canvas, which is
  // why the pure part of this — the dimension arithmetic — is exported
  // separately and tested on its own.
  if (typeof createImageBitmap !== "function") throw new CoverUnreadableError();
  try {
    return await createImageBitmap(file);
  } catch {
    throw new CoverUnreadableError();
  }
}

/**
 * The size the picture comes out at, given the size it went in at. Separate
 * from {@link prepareCover} so the rule can be tested without a canvas.
 */
export function coverTargetSize(
  width: number,
  height: number
): { width: number; height: number } {
  const largest = Math.max(width, height);
  if (largest <= COVER_MAX_DIMENSION) return { width, height };
  const factor = COVER_MAX_DIMENSION / largest;
  return {
    width: Math.max(1, Math.floor(width * factor)),
    height: Math.max(1, Math.floor(height * factor))
  };
}
