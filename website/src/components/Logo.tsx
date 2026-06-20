import Image from "next/image";

interface LogoProps {
  size?: "sm" | "md";
  tone?: "light" | "dark";
}

export function Logo({ size = "md", tone = "light" }: LogoProps) {
  const isSm = size === "sm";
  const textSize = isSm ? "text-sm" : "text-[15px]";
  const markSize = isSm ? 18 : 22;
  const textTone = tone === "dark" ? "text-background" : "text-foreground";
  const borderTone = tone === "dark" ? "border-white/20" : "border-divider";

  return (
    <span className={`inline-flex items-center gap-2 font-semibold ${textTone} ${textSize}`}>
      <span
        className={`inline-flex items-center justify-center overflow-hidden rounded-[6px] border bg-foreground ${borderTone}`}
        style={{ width: markSize, height: markSize }}
        aria-hidden="true"
      >
        <Image
          src="/rayclip-icon.png"
          alt=""
          width={22}
          height={22}
          className="h-full w-full"
        />
      </span>
      RayClip
    </span>
  );
}
