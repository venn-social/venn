/**
 * The icon set.
 *
 * Inline SVG rather than emoji or text glyphs, for three reasons that all
 * bit us: emoji render as a different picture on every platform and can't
 * be recoloured; `♥`/`♡` swap glyph *shape* between states rather than
 * just filling, and on systems that give U+2665 emoji presentation the
 * outline heart turns into a red emoji heart mid-interaction; and neither
 * can be sized against the surrounding type.
 *
 * These are the web counterparts of iOS's SF Symbols — same shapes, same
 * meanings (CLAUDE.md rule 17). Everything inherits `currentColor`, so
 * colour is the caller's business.
 */

interface IconProps {
  /** Rendered square size in px. Defaults to the size of body text. */
  size?: number;
  className?: string;
}

interface FillableIconProps extends IconProps {
  /** Solid when true, outline when false. */
  filled?: boolean;
}

/** Shared wrapper: one place for the viewBox and the a11y default. */
function Svg({ size = 18, className, children }: IconProps & { children: React.ReactNode }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      // Icons here are always paired with a text label or an aria-label on
      // the control, so announcing them again is noise.
      aria-hidden="true"
      focusable="false"
      className={className}
    >
      {children}
    </svg>
  );
}

/** Likes. Outline until liked, then solid — the shape never changes. */
export function HeartIcon({ filled = false, ...props }: FillableIconProps) {
  return (
    <Svg {...props}>
      {/* A plain heart, drawn plump. Wide round lobes, sides that curve
          the whole way down rather than running straight, and a tip that
          is the meeting of two curves instead of a corner. */}
      <path
        d="M12 20.6c-.5 0-.9-.2-1.3-.5C7.3 17.3 2.6 13.4 2.6 9.2 2.6 6.3 4.9 4 7.8 4c1.7 0 3.3.8 4.2 2.1C12.9 4.8 14.5 4 16.2 4c2.9 0 5.2 2.3 5.2 5.2 0 4.2-4.7 8.1-8.1 10.9-.4.3-.8.5-1.3.5Z"
        fill={filled ? "currentColor" : "none"}
        stroke="currentColor"
        strokeWidth={filled ? 0 : 1.8}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

export function CommentIcon({ filled = false, ...props }: FillableIconProps) {
  return (
    <Svg {...props}>
      {/* A plain speech bubble, drawn round: an oval body rather than a
          rounded rectangle, and a tail that grows out of the curve instead
          of being a triangle stuck to it. */}
      <path
        d="M12 4.4c-4.8 0-8.6 3.2-8.6 7.2 0 2.2 1.2 4.2 3 5.5-.1 1.4-.6 2.7-1.6 3.7 1.9-.2 3.6-.9 4.9-2 .7.1 1.5.2 2.3.2 4.8 0 8.6-3.2 8.6-7.4 0-4-3.8-7.2-8.6-7.2Z"
        fill={filled ? "currentColor" : "none"}
        stroke="currentColor"
        strokeWidth={filled ? 0 : 1.8}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

export function StarIcon({ filled = true, ...props }: FillableIconProps) {
  return (
    <Svg {...props}>
      <path
        d="m12 3 2.7 5.6 6.1.9-4.4 4.3 1 6.1-5.4-2.9-5.4 2.9 1-6.1L3.2 9.5l6.1-.9L12 3Z"
        fill={filled ? "currentColor" : "none"}
        stroke="currentColor"
        strokeWidth={filled ? 0 : 1.8}
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/**
 * The one thumb. Every thumb icon below is this path at an angle, or two of
 * it — so the five recommendation tiers are one drawing, not five.
 *
 * It was already written out twice before the scale grew to five, which is
 * exactly the duplication rule 16 asks you to extract before copying again.
 */
const THUMB_PATH =
  "M7 10v10H4a1 1 0 0 1-1-1v-8a1 1 0 0 1 1-1h3Zm0 0 4.6-7.3a1 1 0 0 1 1.8.5V8h5.3a2 2 0 0 1 2 2.4l-1.4 7A2 2 0 0 1 17.3 19H7";

/**
 * `strokeWidth` is pre-divided by any enclosing `scale`, because SVG scales
 * the stroke along with the shape. A pair of thumbs at 0.58 would otherwise
 * draw at a hairline while a single one drew at 1.8, and the pair would read
 * as "fainter" rather than as "two".
 */
function Thumb({ strokeWidth = 1.8 }: { strokeWidth?: number }) {
  return (
    <path
      d={THUMB_PATH}
      fill="none"
      stroke="currentColor"
      strokeWidth={strokeWidth}
      strokeLinejoin="round"
    />
  );
}

/** Half the thumb's size, so two fit side by side, and its stroke upright. */
const PAIR_SCALE = 0.58;
const PAIR_STROKE = 1.8 / PAIR_SCALE;

/**
 * Two thumbs, side by side with a gap rather than overlapping.
 *
 * Overlapping would read better at display size and falls apart everywhere
 * else: these are stroke-only outlines, so a pair that overlaps needs the
 * front hand to occlude the back one, which needs either a fill in the page
 * colour (wrong — the mark also sits on artwork, over a dark scrim) or a
 * masked silhouette per instance.
 *
 * The gap does the job anyway, because legibility here never required
 * resolving two hands. A single thumb is one mark filling the box; a pair is
 * two smaller marks with air between them. Those silhouettes stay apart long
 * after the fingers stop being readable, which is the distinction that has
 * to survive — it is the one gating the Favorites prompt.
 */
function ThumbPair() {
  return (
    <>
      <g transform={`translate(-0.44 5.43) scale(${PAIR_SCALE})`}>
        <Thumb strokeWidth={PAIR_STROKE} />
      </g>
      <g transform={`translate(10.66 5.43) scale(${PAIR_SCALE})`}>
        <Thumb strokeWidth={PAIR_STROKE} />
      </g>
    </>
  );
}

/** "Worth It". Mirrors iOS's `hand.thumbsup`. */
export function ThumbsUpIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <Thumb />
    </Svg>
  );
}

/** "Not For Me" — the same shape, turned over. */
export function ThumbsDownIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <g transform="rotate(180 12 12)">
        <Thumb />
      </g>
    </Svg>
  );
}

/**
 * "Maybe" — the same shape again, a quarter turn.
 *
 * Thumb to the right rather than the left: the row reads left to right, and
 * a thumb pointing back the way you came looks like a mistake. SF Symbols
 * has no sideways thumb, so iOS rotates `hand.thumbsup` by the same 90°.
 */
export function ThumbsSidewaysIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <g transform="rotate(90 12 12)">
        <Thumb />
      </g>
    </Svg>
  );
}

/** "Don't Miss It". */
export function DoubleThumbsUpIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <ThumbPair />
    </Svg>
  );
}

/** "Don't Bother". */
export function DoubleThumbsDownIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <g transform="rotate(180 12 12)">
        <ThumbPair />
      </g>
    </Svg>
  );
}

/** Accept, and the "username is free" tick. */
export function CheckIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="m4.5 12.5 5 5 10-11"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Reject, and the "username is taken" cross. */
export function CrossIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M6 6l12 12M18 6L6 18"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
      />
    </Svg>
  );
}

/** The compose action. */
export function PlusIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M12 5v14M5 12h14"
        fill="none"
        stroke="currentColor"
        strokeWidth={2.2}
        strokeLinecap="round"
      />
    </Svg>
  );
}

/** Move a list item up. */
export function ChevronUpIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="m6 15 6-6 6 6"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Move a list item down. */
export function ChevronDownIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="m6 9 6 6 6-6"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Scroll a horizontal row back. */
export function ChevronLeftIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="m15 6-6 6 6 6"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Scroll a horizontal row on. */
export function ChevronRightIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="m9 6 6 6-6 6"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** The feed as a single column. */
export function ListLayoutIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <rect x="4" y="5" width="16" height="4" rx="1.5" fill="currentColor" />
      <rect x="4" y="11" width="16" height="4" rx="1.5" fill="currentColor" opacity="0.55" />
      <rect x="4" y="17" width="16" height="3" rx="1.5" fill="currentColor" opacity="0.3" />
    </Svg>
  );
}

/** The feed as a plane that carries on in every direction. */
export function PlaneLayoutIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <rect x="3" y="4" width="7" height="9" rx="1.5" fill="currentColor" />
      <rect x="13" y="7" width="7" height="9" rx="1.5" fill="currentColor" opacity="0.7" />
      <rect x="3" y="16" width="7" height="5" rx="1.5" fill="currentColor" opacity="0.45" />
      <rect x="13" y="19" width="7" height="2" rx="1" fill="currentColor" opacity="0.25" />
    </Svg>
  );
}

/** Edit — shown over your own avatar. */
export function PencilIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M4 20h4L19 9a2.8 2.8 0 0 0-4-4L4 16v4Z"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Saved for later. */
export function BookmarkIcon({ filled = false, ...props }: FillableIconProps) {
  return (
    <Svg {...props}>
      <path
        d="M6 4h12v16l-6-4-6 4V4Z"
        fill={filled ? "currentColor" : "none"}
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Settings. Sliders rather than a cog — a cog at 19px reads as a sun. */
export function GearIcon(props: IconProps) {
  return (
    <Svg {...props}>
      {/* A cog, not a set of sliders — which is what this drew before, and
          why the settings link never looked like settings. Eight teeth as
          short radial strokes rather than a toothed outline: an outline
          with real teeth turns to mush at the nineteen pixels this is
          actually rendered at. */}
      <circle cx="12" cy="12" r="6.6" fill="none" stroke="currentColor" strokeWidth={2} />
      <circle cx="12" cy="12" r="2.4" fill="none" stroke="currentColor" strokeWidth={2} />
      <path
        d="M18.60 12.00L21.30 12.00 M16.67 16.67L18.58 18.58 M12.00 18.60L12.00 21.30 M7.33 16.67L5.42 18.58 M5.40 12.00L2.70 12.00 M7.33 7.33L5.42 5.42 M12.00 5.40L12.00 2.70 M16.67 7.33L18.58 5.42"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
      />
    </Svg>
  );
}

/** Last 12 Months. An arrow round a circle: the year, wound back. */
export function HistoryIcon(props: IconProps) {
  return (
    <Svg {...props}>
      {/* Nearly a full turn, anticlockwise, with the head at the top left
          where the gap is. Drawn as an arc rather than a circle plus a
          separate arrow so the head sits exactly on the path's end. */}
      <path
        d="M3.5 8.5A9 9 0 1 1 3 12"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
      />
      <path
        d="M8.5 8.5H3.2V3.2"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Lists. */
export function ListIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
      />
    </Svg>
  );
}

/** Activity. */
export function BellIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M18 8a6 6 0 1 0-12 0c0 7-3 8-3 8h18s-3-1-3-8M13.7 21a2 2 0 0 1-3.4 0"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

/** Last 12 Months. */
export function ChartIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M4 20V10m5 10V4m5 16v-7m5 7V8"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
      />
    </Svg>
  );
}

/** Opens the secondary-surfaces panel. */
export function MenuIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M4 7h16M4 12h16M4 17h16"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
      />
    </Svg>
  );
}

/** Overflow control on artwork. */
export function MoreIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <circle cx={5} cy={12} r={1.75} fill="currentColor" />
      <circle cx={12} cy={12} r={1.75} fill="currentColor" />
      <circle cx={19} cy={12} r={1.75} fill="currentColor" />
    </Svg>
  );
}

/**
 * How the collection wall is arranged.
 *
 * Three descending rules — the shape of iOS's
 * `line.3.horizontal.decrease`, which is what the same control uses there.
 * Deliberately not an up/down arrow pair: those read as "reverse the
 * order", and this picks what the order *is*.
 */
export function ArrangeIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M4 7h16M6.5 12h11M9.5 17h5"
        fill="none"
        stroke="currentColor"
        strokeWidth={2}
        strokeLinecap="round"
      />
    </Svg>
  );
}

/**
 * What kind of thing this is — film, show, book, album.
 *
 * Four glyphs rather than one, because the question an "All" search raises
 * is "which of these is the book". Cover art does not answer it: a film
 * poster and a book jacket are both a portrait rectangle with a title on
 * it, and an album sleeve and a paperback are hard to tell apart at 40px.
 *
 * Shapes follow the SF Symbols iOS already uses for the same job, so the
 * two clients mark a kind the same way: `film`, `tv`, `book.closed`,
 * `music.note` (see `MediaKind.systemImage`).
 */
export function FilmIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M3 5.5h18v13H3zM8 5.5v13M16 5.5v13M3 12h18"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.8}
        strokeLinejoin="round"
      />
    </Svg>
  );
}

export function ShowIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M3 8h18v11H3zM8.5 3.5 12 8l3.5-4.5"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.8}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

export function BookIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M6 3.5h11a2 2 0 0 1 2 2v15H8a2 2 0 0 1-2-2zM6 17.5h13"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.8}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

export function AlbumIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path
        d="M10 18V5l9-1.5V16"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.8}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <circle cx="7.5" cy="18" r="2.5" fill="none" stroke="currentColor" strokeWidth={1.8} />
      <circle cx="16.5" cy="16" r="2.5" fill="none" stroke="currentColor" strokeWidth={1.8} />
    </Svg>
  );
}

/**
 * The page you are reading about something, as opposed to logging it.
 *
 * An "i" in a circle rather than a chevron: a chevron means "go deeper into
 * this list", and this leaves the list for a different screen.
 */
export function InfoIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" strokeWidth={1.8} />
      <path
        d="M12 11v5.5"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.8}
        strokeLinecap="round"
      />
      <circle cx="12" cy="7.75" r="1.1" fill="currentColor" />
    </Svg>
  );
}
