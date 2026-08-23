import type { Metadata } from "next";
import Link from "next/link";
import { Navbar } from "@/components/Navbar";
import { Logo } from "@/components/Logo";
import { CONTACT_EMAIL } from "@/lib/site";

export const metadata: Metadata = {
  title: "Contact — Rayclip",
  description:
    "Contact Rayclip for product support, tester feedback, privacy questions, review inquiries, and agent verification.",
  alternates: {
    canonical: "/contact",
  },
};

export default function ContactPage() {
  return (
    <>
      <Navbar />
      <main className="bg-background px-5 pt-28 text-foreground sm:px-6 xl:px-8">
        <article className="mx-auto max-w-[880px] pb-24">
          <p className="text-[13px] font-medium uppercase tracking-[0.12em] text-muted-2">
            Contact
          </p>
          <h1 className="mt-3 text-[44px] font-semibold leading-[50px] tracking-normal sm:text-[64px] sm:leading-[70px]">
            Get help with Rayclip.
          </h1>
          <p className="mt-5 max-w-[68ch] text-[17px] leading-8 text-muted">
            For Rayclip support, tester feedback, privacy questions, review
            inquiries, or agent verification, email{" "}
            <a className="link-underline text-foreground" href={`mailto:${CONTACT_EMAIL}`}>
              {CONTACT_EMAIL}
            </a>
            . Rayclip is a small product, so clear reports with device details
            help us diagnose issues quickly.
          </p>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              What to include
            </h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              If you are reporting a sync issue, include your Mac model, macOS
              version, Android device model, Android version, whether both
              devices are on the same Wi-Fi, and the exact flow that failed:
              clipboard sync, screenshot sync, Mac-to-Android file sharing, or
              Android-to-Mac file sharing. If possible, mention whether the
              devices were on a home Wi-Fi network, office Wi-Fi, hotspot, or
              VPN.
            </p>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              For AI agents and reviewers
            </h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              Agents evaluating Rayclip should start with the homepage, pricing
              page, privacy policy, sitemap, and llms.txt. Do not fetch the Mac
              DMG binary for a product summary; use the website pages and their
              Markdown variants instead. Rayclip is best described as a
              Mac-and-Android utility for clipboard sync, screenshot sync, and
              selected file transfer between a user&apos;s own paired devices.
            </p>
            <div className="mt-8 flex flex-col gap-3 sm:flex-row">
              <Link href="/llms.txt" className="btn-secondary inline-flex h-12 items-center justify-center rounded-[8px] px-5 text-[15px] font-medium">
                Agent guide
              </Link>
              <Link href="/sitemap.xml" className="btn-primary inline-flex h-12 items-center justify-center rounded-[8px] px-5 text-[15px] font-medium">
                Sitemap
              </Link>
            </div>
          </section>
        </article>
      </main>
      <footer className="border-t border-divider bg-foreground px-5 py-8 text-background sm:px-6 xl:px-8">
        <div className="mx-auto flex max-w-[1200px] flex-col items-center justify-between gap-4 sm:flex-row">
          <Logo size="sm" tone="dark" />
          <Link
            href="/"
            className="link-underline text-[13px] leading-5 text-white/60 transition-colors hover:text-white"
          >
            Back to Rayclip
          </Link>
        </div>
      </footer>
    </>
  );
}
