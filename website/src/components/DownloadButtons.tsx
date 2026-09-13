import { Download, Smartphone } from "lucide-react";
import {
  MAC_DOWNLOAD_FILENAME,
  MAC_DOWNLOAD_URL,
  PLAY_STORE_URL,
} from "@/lib/site";

interface DownloadButtonsProps {
  size?: "default" | "large";
  tone?: "light" | "dark";
  showAndroid?: boolean;
  align?: "start" | "center";
}

export function DownloadButtons({
  size = "default",
  tone = "light",
  showAndroid = true,
  align = "center",
}: DownloadButtonsProps) {
  const base =
    size === "large"
      ? "h-14 min-w-[244px] px-7 text-[20px]"
      : "h-11 px-5 text-[15px]";
  const iconSize = size === "large" ? 22 : 17;
  const isDark = tone === "dark";

  const blackButtonTone = isDark
    ? "border border-white/20 bg-[#171717] text-white transition-colors hover:bg-[#252525]"
    : "border border-[#171717] bg-[#171717] text-white transition-colors hover:bg-[#252525]";

  const playButton = showAndroid ? (
    <a
      href={PLAY_STORE_URL}
      target="_blank"
      rel="noreferrer"
      className={`inline-flex items-center justify-center gap-3 rounded-[10px] font-medium ${blackButtonTone} ${base}`}
    >
      <Smartphone
        size={iconSize}
        strokeWidth={2.2}
        className="text-white"
      />
      <span className="text-white">Get on Google Play</span>
    </a>
  ) : null;

  const macButton = (
    <a
      href={MAC_DOWNLOAD_URL}
      download={MAC_DOWNLOAD_FILENAME}
      rel="nofollow"
      className={`inline-flex items-center justify-center gap-3 rounded-[10px] font-medium ${blackButtonTone} ${base}`}
    >
      <Download size={iconSize} strokeWidth={2.2} className="text-white" />
      <span className="text-white">Download Mac app</span>
    </a>
  );

  const alignClass =
    align === "start"
      ? "sm:justify-start"
      : "sm:justify-center";

  return (
    <div
      className={`flex flex-col items-stretch gap-3 sm:flex-row sm:items-center ${alignClass}`}
    >
      {playButton}
      {macButton}
    </div>
  );
}
