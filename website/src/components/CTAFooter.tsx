import { DownloadButtons } from "./DownloadButtons";
import { FadeIn } from "./FadeIn";
import { GitHubIcon } from "./GitHubIcon";
import { Logo } from "./Logo";

export function CTAFooter() {
  return (
    <footer id="download" className="px-5 pb-12 sm:px-6">
      <div className="mx-auto max-w-[1080px]">
        <FadeIn>
          <div className="relative overflow-hidden rounded-[24px] border border-divider bg-foreground px-6 py-16 text-center text-background sm:px-12 sm:py-20">
            <div
              className="pointer-events-none absolute inset-0 opacity-[0.06]"
              style={{
                backgroundImage:
                  "radial-gradient(circle at 1px 1px, #fff 1px, transparent 0)",
                backgroundSize: "22px 22px",
              }}
              aria-hidden="true"
            />
            <div className="relative">
              <h2 className="mx-auto max-w-[16ch] text-[1.9rem] font-semibold tracking-[-0.02em] sm:text-[2.5rem]">
                Connect your devices.
              </h2>
              <p className="mt-3 text-[15px] text-background/65">
                Free forever. No sign-up. Open source.
              </p>
              <div className="mt-8 flex justify-center">
                <DownloadButtons size="large" tone="dark" />
              </div>
            </div>
          </div>
        </FadeIn>

        <div className="mt-10 flex flex-col items-center justify-between gap-4 border-t border-divider pt-8 sm:flex-row">
          <Logo size="sm" />
          <a
            href="https://github.com/RustyRishii/RayClip"
            target="_blank"
            rel="noopener noreferrer"
            className="link-underline inline-flex items-center gap-2 text-[13px] text-muted transition-colors hover:text-foreground"
          >
            <GitHubIcon size={15} />
            github.com/RustyRishii/RayClip
          </a>
          <p className="text-[12.5px] text-muted-2">Self-hostable relay</p>
        </div>
      </div>
    </footer>
  );
}
