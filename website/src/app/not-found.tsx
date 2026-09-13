import Link from "next/link";
import { Navbar } from "@/components/Navbar";
import { SiteFooter } from "@/components/SiteFooter";

const recoveryMarkdown = `# 404 - Page not found

Rayclip could not find this path.

## Where to look next

- Homepage: https://rayclip.app/
- Sitemap: https://rayclip.app/sitemap.xml
- Agent guide: https://rayclip.app/llms.txt
- Pricing: https://rayclip.app/pricing
- About: https://rayclip.app/about
- Contact: https://rayclip.app/contact
- Privacy: https://rayclip.app/privacy
`;

export default function NotFound() {
  return (
    <>
      <Navbar />
      <main className="min-h-screen bg-background px-5 pb-20 pt-28 text-foreground sm:px-6 lg:pt-32 xl:px-8">
        <section className="mx-auto max-w-[760px]">
          <p className="text-[13px] font-medium uppercase tracking-[0.12em] text-muted-2">
            404
          </p>
          <h1 className="mt-3 text-[44px] font-semibold leading-[50px] tracking-normal sm:text-[64px] sm:leading-[70px]">
            This Rayclip page does not exist.
          </h1>
          <p className="mt-5 text-[17px] leading-8 text-muted">
            The page you requested was not found. Use the recovery links below
            or the machine-readable sitemap and agent guide to find the right
            Rayclip resource.
          </p>

          <div className="mt-8 grid gap-3 sm:grid-cols-2">
            <Link className="btn-primary inline-flex h-12 items-center justify-center rounded-[8px] px-5 text-[15px] font-medium" href="/">
              Go home
            </Link>
            <Link className="btn-secondary inline-flex h-12 items-center justify-center rounded-[8px] px-5 text-[15px] font-medium" href="/llms.txt">
              Agent guide
            </Link>
          </div>

          <pre className="mt-8 overflow-auto rounded-[8px] border border-divider bg-panel-2 p-5 text-left font-mono text-[12px] leading-5 text-muted">
            {recoveryMarkdown}
          </pre>
        </section>
      </main>
      <SiteFooter />
    </>
  );
}
