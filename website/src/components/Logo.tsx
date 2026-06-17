interface LogoProps {
  size?: "sm" | "md";
}

export function Logo({ size = "md" }: LogoProps) {
  const isSm = size === "sm";
  const textSize = isSm ? "text-sm" : "text-[15px]";
  const markSize = isSm ? 16 : 18;
  const iconSize = isSm ? 9 : 10;

  return (
    <span className={`inline-flex items-center gap-2 font-semibold tracking-tight text-foreground ${textSize}`}>
      <span
        className="inline-flex items-center justify-center rounded-[6px] bg-foreground text-background"
        style={{ width: markSize, height: markSize }}
        aria-hidden="true"
      >
        {/* Minimal geometric paperclip mark — crisp at small sizes */}
        <svg
          width={iconSize}
          height={iconSize}
          viewBox="0 0 16 16"
          fill="none"
          stroke="currentColor"
          strokeWidth="1.75"
          strokeLinecap="round"
          strokeLinejoin="round"
        >
          <path d="M10.25 6.75v4.5a2.25 2.25 0 01-2.25 2.25h-.5a2.25 2.25 0 01-2.25-2.25v-5.5" />
          <path d="M8.5 5.5V4a1.5 1.5 0 00-3 0v3.25" />
        </svg>
      </span>
      RayClip
    </span>
  );
}
