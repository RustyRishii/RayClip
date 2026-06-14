import { Apple, Smartphone } from "lucide-react";

interface DownloadButtonsProps {
  size?: "default" | "large";
}

export function DownloadButtons({ size = "default" }: DownloadButtonsProps) {
  const base =
    size === "large"
      ? "px-7 py-3.5 text-[15px] min-w-[172px]"
      : "px-5 py-2 text-sm";
  const iconSize = size === "large" ? 17 : 15;

  return (
    <div className="flex flex-col items-stretch gap-3 sm:flex-row sm:items-center sm:justify-center">
      <a
        href="https://github.com/RustyRishii/RayClip/releases"
        target="_blank"
        rel="noopener noreferrer"
        className={`btn-primary inline-flex items-center justify-center gap-2 rounded-[8px] font-semibold shadow-[0_14px_28px_rgba(150,0,25,0.20)] ${base}`}
      >
        <Apple size={iconSize} strokeWidth={2.25} />
        Download for Mac
      </a>
      <a
        href="https://github.com/RustyRishii/RayClip/releases"
        target="_blank"
        rel="noopener noreferrer"
        className={`inline-flex items-center justify-center gap-2 rounded-[8px] border border-divider bg-white/85 font-semibold text-foreground shadow-[0_10px_24px_rgba(15,23,42,0.07)] transition-colors hover:bg-panel-2 ${base}`}
      >
        <Smartphone size={iconSize} strokeWidth={2.25} />
        Get Android APK
      </a>
    </div>
  );
}
