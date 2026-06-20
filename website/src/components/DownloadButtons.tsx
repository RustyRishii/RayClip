import { Download } from "lucide-react";

export const DOWNLOAD_URL =
  "https://wetransfer.com/previews/158b086e3b01b313ca840cafa7fb732f20260620055126/8e79f2";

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
        target="_blank"
        rel="noopener noreferrer"
        className={`inline-flex items-center justify-center gap-3 rounded-[10px] font-medium ${buttonTone} ${base}`}
        style={{ color: "#fff" }}
      >
        <Download
          size={iconSize}
          strokeWidth={2.2}
          color="#fff"
          className="text-white"
        />
        <span className="text-white">Download Rayclip</span>
      </a>
    </div>
  );
}
