import { Apple, Smartphone } from "lucide-react";

interface DownloadButtonsProps {
  size?: "default" | "large";
  tone?: "light" | "dark";
}

export function DownloadButtons({
  size = "default",
  tone = "light",
}: DownloadButtonsProps) {
  const base =
    size === "large"
      ? "px-6 py-3 text-[15px] min-w-[184px]"
      : "px-5 py-2.5 text-sm";
  const iconSize = size === "large" ? 17 : 15;
  const isDark = tone === "dark";

  // Primary always stays high-contrast against its surface.
  const primary = isDark
    ? "btn-lift btn-sheen bg-white text-[#0a0a0b] shadow-[0_14px_30px_rgba(0,0,0,0.30)] hover:shadow-[0_18px_40px_rgba(0,0,0,0.40)]"
    : "btn-primary btn-sheen";

  const ghost = isDark
    ? "btn-lift border border-white/25 bg-white/10 text-white hover:bg-white/[0.16]"
    : "btn-lift border border-divider bg-panel text-foreground hover:border-muted-2 hover:bg-panel-2";

  return (
    <div className="flex flex-col items-stretch gap-3 sm:flex-row sm:items-center sm:justify-center">
      <a
        href="https://github.com/RustyRishii/RayClip/releases"
        target="_blank"
        rel="noopener noreferrer"
        className={`group inline-flex items-center justify-center gap-2.5 rounded-full font-medium ${primary} ${base}`}
      >
        <Apple
          size={iconSize}
          strokeWidth={2.25}
          className="transition-transform duration-300 group-hover:-translate-y-0.5 group-hover:scale-110"
        />
        Download for Mac
      </a>
      <a
        href="https://github.com/RustyRishii/RayClip/releases"
        target="_blank"
        rel="noopener noreferrer"
        className={`group inline-flex items-center justify-center gap-2.5 rounded-full font-medium ${ghost} ${base}`}
      >
        <Smartphone
          size={iconSize}
          strokeWidth={2.25}
          className="transition-transform duration-300 group-hover:-translate-y-0.5 group-hover:scale-110"
        />
        Get Android APK
      </a>
    </div>
  );
}
