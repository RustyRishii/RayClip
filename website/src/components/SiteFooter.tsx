import Link from "next/link";
import { FooterMarkSection } from "./FooterMarkSection";
import { Logo } from "./Logo";

export function SiteFooter() {
  const year = new Date().getFullYear();

  return (
    <>
      <footer className="border-t border-divider bg-foreground px-5 text-background sm:px-6 xl:px-8">
        <div className="mx-auto max-w-[1200px]">
          <div className="flex flex-col items-center justify-between gap-4 py-8 sm:flex-row">
            <Logo size="sm" tone="dark" />
            <Link
              href="/"
              className="link-underline text-[13px] leading-5 text-white/60 transition-colors hover:text-white"
            >
              Back to Rayclip
            </Link>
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
