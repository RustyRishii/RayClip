import { DownloadButtons } from "./DownloadButtons";
import { HeroSyncVisual } from "./visuals/HeroSyncVisual";

export function CTAFooter() {
  return (
    <footer id="download" className="px-6 py-20 md:py-28">
      <div className="mx-auto max-w-[1100px]">
        <div className="rounded-[12px] border border-divider bg-panel px-7 py-9 md:px-12 md:py-12 text-center">
          <div className="max-w-[460px] mx-auto mb-8 opacity-75 scale-[0.96] pointer-events-none">
            <HeroSyncVisual />
          </div>

          <h3 className="text-xl sm:text-2xl font-semibold tracking-tight">Ready to connect your devices?</h3>
          <p className="mt-2 text-sm text-muted">Free forever. No sign-up. Open source.</p>

          <div className="mt-6 flex justify-center">
            <DownloadButtons size="large" />
          </div>

          <p className="mt-7 text-xs text-muted">
            <a
              href="https://github.com/RustyRishii/RayClip"
              target="_blank"
              rel="noopener noreferrer"
              className="underline underline-offset-4 decoration-divider hover:decoration-foreground transition-colors text-foreground/90"
            >
              github.com/RustyRishii/RayClip
            </a>
            {" · "}Self-hostable relay
          </p>
        </div>
      </div>
    </footer>
  );
}
