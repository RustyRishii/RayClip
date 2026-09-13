import type { Metadata } from "next";
import Link from "next/link";
import { Check, ShieldCheck } from "lucide-react";
import { DownloadButtons } from "@/components/DownloadButtons";
import { Logo } from "@/components/Logo";
import { Navbar } from "@/components/Navbar";
import { SiteFooter } from "@/components/SiteFooter";
import { PLAY_STORE_URL } from "@/lib/site";

export const metadata: Metadata = {
  title: "Pricing — Rayclip",
  description:
    "Rayclip pricing for Mac and Android. One-time purchase with lifetime access on the Play Store account used to buy.",
  alternates: {
    canonical: "/pricing",
  },
};

const details = [
  "Sync clipboard text between Mac and Android",
  "Move screenshots and files between your own devices",
  "Lifetime access on the Play Store account used for purchase",
];

export default function PricingPage() {
  return (
    <>
      <Navbar />
      <main className="min-h-screen bg-background px-5 pb-20 pt-28 sm:px-6 lg:pt-32 xl:px-8">
        <section className="mx-auto grid w-full max-w-[1100px] gap-10 lg:grid-cols-[1fr_420px] lg:items-center">
          <div>
            <div className="inline-flex items-center gap-3 rounded-full border border-divider bg-panel px-3 py-1.5 text-[13px] font-medium text-muted">
              <Logo size="sm" />
              Limited launch pricing
            </div>
            <h1 className="mt-8 max-w-[11ch] text-[56px] font-semibold leading-[1] text-foreground sm:text-[72px]">
              Simple pricing.
            </h1>
            <p className="mt-6 max-w-[620px] text-[18px] leading-7 text-muted sm:text-[20px] sm:leading-8">
              Buy once on Google Play, then pair with the free Mac app. Your
              purchase stays with the Play Store account you bought it from.
            </p>
            <div className="mt-9">
              <DownloadButtons size="large" align="start" />
            </div>
          </div>

          <div className="rounded-[8px] border border-divider bg-panel p-6 shadow-[0_18px_60px_rgba(0,0,0,0.08)] sm:p-8">
            <div className="flex items-start justify-between gap-6">
              <div>
                <p className="text-[13px] font-medium uppercase tracking-[0.14em] text-muted-2">
                  Current offer
                </p>
                <h2 className="mt-3 text-[30px] font-semibold leading-9 text-foreground">
                  Lifetime access
                </h2>
              </div>
              <ShieldCheck size={28} strokeWidth={1.8} />
            </div>

            <div className="mt-8 flex items-end gap-4">
              <span className="text-[72px] font-semibold leading-none text-foreground">
                $5
              </span>
              <span className="pb-2 text-[24px] font-medium leading-8 text-muted-2 line-through">
                $10
              </span>
            </div>

            <p className="mt-4 text-[15px] leading-6 text-muted">
              One-time payment. Lifetime access on the Play Store account from
              which you purchased Rayclip.
            </p>

            <ul className="mt-8 space-y-4">
              {details.map((detail) => (
                <li key={detail} className="flex gap-3 text-[15px] leading-6 text-foreground">
                  <span className="mt-0.5 inline-flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-foreground text-background">
                    <Check size={13} strokeWidth={2.4} />
                  </span>
                  <span>{detail}</span>
                </li>
              ))}
            </ul>

            <a
              href={PLAY_STORE_URL}
              target="_blank"
              rel="noreferrer"
              className="btn-primary mt-8 inline-flex h-12 w-full items-center justify-center rounded-[8px] px-5 text-[15px] font-medium"
            >
              Get Rayclip on Play Store
            </a>
            <Link
              href="/#download"
              className="btn-secondary mt-3 inline-flex h-12 w-full items-center justify-center rounded-[8px] px-5 text-[15px] font-medium"
            >
              Download Mac app
            </Link>
          </div>
        </section>
      </main>
      <SiteFooter />
    </>
  );
}
