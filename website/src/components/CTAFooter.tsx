import Link from "next/link";
import { DownloadButtons } from "./DownloadButtons";
import { FadeIn } from "./FadeIn";
import { FooterMarkSection } from "./FooterMarkSection";
import { Logo } from "./Logo";

export function CTAFooter() {
  const year = new Date().getFullYear();

  return (
    <>
      <footer
        id="download"
        className="border-t border-divider bg-foreground px-5 text-background sm:px-6 xl:px-8"
      >
        <div className="mx-auto max-w-[1200px]">
          <FadeIn>
            <div className="grid gap-8 py-16 text-center md:grid-cols-[1fr_auto] md:items-center md:text-left">
              <div>
                <p className="text-[13px] font-medium leading-5 text-white/60">
                  Download
                </p>
                <h2 className="mt-2 text-[32px] font-semibold leading-10 sm:text-[40px] sm:leading-[48px]">
                  Get Rayclip on Google Play.
                </h2>
                <p className="mt-3 max-w-[52ch] text-[15px] leading-6 text-white/65 md:mx-0">
                  One-time purchase on Android. Pair with the free Mac app. No
                  sign-up. Private by design.
                </p>
              </div>
              <div className="flex justify-center md:justify-end">
                <DownloadButtons size="large" tone="dark" />
              </div>
            </div>
          </FadeIn>

          <div className="flex flex-col items-center justify-between gap-4 border-t border-white/10 py-8 sm:flex-row">
            <Logo size="sm" tone="dark" />
            <div className="flex flex-col items-center gap-3 sm:flex-row sm:gap-5">
              <Link
                href="/pricing"
                className="link-underline rounded-[6px] text-[13px] leading-5 text-white/60 transition-colors hover:text-white"
              >
                Pricing
              </Link>
              <Link
                href="/about"
                className="link-underline rounded-[6px] text-[13px] leading-5 text-white/60 transition-colors hover:text-white"
              >
                About
              </Link>
              <Link
                href="/contact"
                className="link-underline rounded-[6px] text-[13px] leading-5 text-white/60 transition-colors hover:text-white"
              >
                Contact
              </Link>
              <Link
                href="/privacy"
                className="link-underline rounded-[6px] text-[13px] leading-5 text-white/60 transition-colors hover:text-white"
              >
                Privacy Policy
              </Link>
            </div>
            <p className="text-[13px] leading-5 text-white/50">
              End-to-end Encrypted
            </p>
          </div>

          <p className="border-t border-white/10 pb-6 pt-6 text-[12px] leading-5 text-white/40">
            © {year} Rayclip. All rights reserved.
          </p>
        </div>
      </footer>
      <FooterMarkSection />
    </>
  );
}
