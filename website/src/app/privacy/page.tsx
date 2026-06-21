import type { Metadata } from "next";
import Link from "next/link";
import { Navbar } from "@/components/Navbar";
import { Logo } from "@/components/Logo";

export const metadata: Metadata = {
  title: "Privacy Policy — Rayclip",
  description:
    "Privacy policy for Rayclip, the Mac and Android clipboard, screenshot, and file sharing app.",
};

const dataRows = [
  {
    title: "Pairing and device details",
    body:
      "Rayclip uses a pairing room ID, pairing token, random device ID, and the device name you set so your Mac and Android phone can recognize each other. Your device name and random device ID may be visible to the relay server as routing metadata and to your paired device.",
  },
  {
    title: "Clipboard text",
    body:
      "When you send clipboard text, Rayclip encrypts it on your device and sends it only to your paired device. When both devices can reach each other on the same Wi-Fi, Rayclip tries local transfer first. If local transfer is unavailable, encrypted clipboard text may pass through the Rayclip relay server.",
  },
  {
    title: "Screenshots and images",
    body:
      "If you enable screenshot sync, Rayclip may read newly created screenshots so it can send them to your paired Mac. Screenshot data is encrypted before transfer. Rayclip may use local Wi-Fi first and the relay server as a fallback when local transfer is not available.",
  },
  {
    title: "Files and folders you choose to share",
    body:
      "Rayclip only accesses files or folders that you explicitly drag into the Mac notch, pick from Downloads, or share to Rayclip from Android. File bytes are encrypted and transferred directly between your paired devices over the local network where possible.",
  },
  {
    title: "Connection and device status",
    body:
      "Rayclip may process local network information, local peer endpoints, charging state, and battery percentage so it can show connection status, battery status, and transfer progress between paired devices.",
  },
];

const permissions = [
  "Display over other apps: used only to show the floating send button on Android.",
  "Notifications and foreground service: used for sync status, send confirmations, screenshot prompts, and received-file alerts.",
  "Photos and media: used only when screenshot sync is enabled, so Rayclip can detect and send new screenshots.",
  "Network and Wi-Fi state: used to discover paired devices on the same Wi-Fi and keep transfers reliable.",
  "Wake lock and battery optimization controls: used to keep active transfers and background sync from being interrupted.",
  "Boot completed: used to restart sync after the phone restarts if you are paired and sync is enabled.",
];

export default function PrivacyPolicyPage() {
  return (
    <>
      <Navbar />
      <main className="bg-background px-5 pt-28 text-foreground sm:px-6 xl:px-8">
        <article className="mx-auto max-w-[880px] pb-24">
          <p className="text-[13px] font-medium uppercase tracking-[0.12em] text-muted-2">
            Privacy Policy
          </p>
          <h1 className="mt-3 text-[44px] font-semibold leading-[50px] tracking-normal sm:text-[64px] sm:leading-[70px]">
            Rayclip Privacy Policy
          </h1>
          <p className="mt-5 max-w-[68ch] text-[17px] leading-8 text-muted">
            Last updated: June 20, 2026. Rayclip is built to move clipboard text,
            screenshots, and files between your own paired Mac and Android
            devices. We do not sell your data, show ads, or require an account.
          </p>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">Who We Are</h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              This policy applies to the Rayclip macOS app, Android app, relay
              server, and website at rayclip.app. For privacy questions, contact
              the developer through the public GitHub repository at{" "}
              <a
                href="https://github.com/RustyRishii/RayClip/issues"
                className="link-underline text-foreground"
                target="_blank"
                rel="noopener noreferrer"
              >
                github.com/RustyRishii/RayClip/issues
              </a>
              .
            </p>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              Data Rayclip Handles
            </h2>
            <div className="mt-5 grid gap-4">
              {dataRows.map((row) => (
                <div key={row.title} className="rounded-[6px] border border-divider bg-panel p-5">
                  <h3 className="text-[17px] font-semibold leading-6">
                    {row.title}
                  </h3>
                  <p className="mt-2 text-[15px] leading-7 text-muted">
                    {row.body}
                  </p>
                </div>
              ))}
            </div>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              How Transfers Work
            </h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              Rayclip uses end-to-end encryption for clipboard, screenshot, and
              file contents. The relay server is designed to route encrypted
              data and cannot read decrypted clipboard text, screenshots, or
              file contents after pairing. During pairing, the relay creates a
              short-lived room key and gives it to the two devices; after
              pairing finishes, that key is discarded by the server.
            </p>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              File sharing is initiated by you and is intended to use the local
              network between your paired devices. Clipboard and screenshot sync
              may use the relay server as a fallback when local Wi-Fi transfer
              is not available.
            </p>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              Android Permissions
            </h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              Rayclip asks for permissions only when a feature needs them:
            </p>
            <ul className="mt-4 space-y-3 text-[15px] leading-7 text-muted">
              {permissions.map((item) => (
                <li key={item} className="flex gap-3">
                  <span className="mt-[0.7em] h-1.5 w-1.5 shrink-0 rounded-full bg-foreground" />
                  <span>{item}</span>
                </li>
              ))}
            </ul>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              Sharing With Others
            </h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              Rayclip does not sell personal or sensitive user data. Rayclip
              shares data only as needed to provide the service: with your paired
              device, with the relay hosting provider for encrypted relay
              traffic, and with platform services such as Google Play services
              for QR-code scanning on Android. The website may use Vercel
              Analytics to understand aggregate website traffic; the Android and
              Mac apps do not use an advertising SDK.
            </p>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              Retention and Deletion
            </h2>
            <div className="mt-4 space-y-4 text-[16px] leading-8 text-muted">
              <p>
                Pairing details are stored locally on your devices until you
                unpair, uninstall Rayclip, or clear the app data. Received files
                are saved in your device downloads location until you delete
                them.
              </p>
              <p>
                The relay server stores pairing sessions only briefly while
                pairing is active. Encrypted clipboard relay data is temporary,
                encrypted image relay data is short-lived, and local peer
                endpoint data expires quickly. The relay does not use a
                permanent user account database.
              </p>
              <p>
                To stop syncing and delete local pairing data, use Unpair in the
                Rayclip app on either device. If the paired device is online,
                Rayclip also asks the relay to drop the room. You can also delete
                the app to remove local app data from that device.
              </p>
            </div>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">Security</h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              Rayclip uses encrypted transport and encrypted payloads for synced
              content. Local credentials are stored in the operating system&apos;s
              local app storage mechanisms. No system can be guaranteed
              perfectly secure, but Rayclip is designed to keep content readable
              only by the paired devices.
            </p>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              Children&apos;s Privacy
            </h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              Rayclip is not directed to children and does not knowingly collect
              personal information from children.
            </p>
          </section>

          <section className="mt-12 border-t border-divider pt-10">
            <h2 className="text-[28px] font-semibold leading-9">
              Changes to This Policy
            </h2>
            <p className="mt-4 text-[16px] leading-8 text-muted">
              We may update this policy as Rayclip changes. The updated version
              will be posted on this page with a new &quot;Last updated&quot; date.
            </p>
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
