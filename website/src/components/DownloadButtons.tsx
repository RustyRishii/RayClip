import { Download, Smartphone } from "lucide-react";

export const DOWNLOAD_URL =
  "/downloads/Rayclip.dmg";
export const DOWNLOAD_FILENAME = "Rayclip.dmg";
export const PLAY_STORE_URL =
  "https://play.google.com/store/apps/details?id=com.rayclip.app";

interface DownloadButtonsProps {
  size?: "default" | "large";
  tone?: "light" | "dark";
  showAndroid?: boolean;
}

export function DownloadButtons({
  size = "default",
  tone = "light",
  showAndroid = true,
}: DownloadButtonsProps) {
  const base =
    size === "large"
      ? "h-14 min-w-[244px] px-7 text-[20px]"
      : "h-11 px-5 text-[15px]";
  const iconSize = size === "large" ? 22 : 17;
  const isDark = tone === "dark";

  const buttonTone = isDark
    ? "border border-white/20 bg-[#171717] text-white shadow-[0_0_0_1px_rgba(255,255,255,0.06)] transition-colors hover:bg-[#252525]"
    : "border border-[#171717] bg-[#171717] text-white transition-colors hover:bg-[#252525]";

  return (
    <div className="flex flex-col items-stretch gap-3 sm:flex-row sm:items-center sm:justify-center">
      <a
        href={DOWNLOAD_URL}
        download={DOWNLOAD_FILENAME}
        className={`inline-flex items-center justify-center gap-3 rounded-[10px] font-medium ${buttonTone} ${base}`}
        style={{ color: "#fff" }}
      >
        <Download
          size={iconSize}
          strokeWidth={2.2}
          color="#fff"
          className="text-white"
        />
        <span className="text-white">Download for Mac</span>
      </a>
      {showAndroid ? (
        <a
          href={PLAY_STORE_URL}
          target="_blank"
          rel="noreferrer"
          className={`inline-flex items-center justify-center gap-3 rounded-[10px] font-medium ${
            isDark
              ? "border border-white/20 bg-white text-[#171717] transition-colors hover:bg-[#f2f2f2]"
              : "border border-[#171717] bg-white text-[#171717] transition-colors hover:bg-[#f4f4f4]"
          } ${base}`}
        >
          <Smartphone size={iconSize} strokeWidth={2.2} />
          <span>Install from Play Store</span>
        </a>
      ) : null}
    </div>
  );
}
