export const SITE_URL = "https://rayclip.app";
export const SITE_NAME = "Rayclip";
export const SITE_LAST_MODIFIED = "2026-09-13";
export const CONTACT_EMAIL = "support@rayclip.app";
export const PLAY_STORE_URL =
  "https://play.google.com/store/apps/details?id=com.rayclip.app";
export const MAC_DOWNLOAD_URL = "/downloads/Rayclip.dmg";
export const MAC_DOWNLOAD_FILENAME = "Rayclip.dmg";

export const SITE_DESCRIPTION =
  "Rayclip syncs clipboard text and shares screenshots and files between your Mac and Android — so you can stop emailing yourself. QR pairing, no accounts, end-to-end encryption.";

export const indexableRoutes = [
  {
    path: "/",
    title: "Rayclip",
    description:
      "Mac and Android clipboard sync and file sharing for people who live on both. Pair once, no accounts, stop sending things to yourself.",
  },
  {
    path: "/pricing",
    title: "Rayclip Pricing",
    description:
      "Current Rayclip launch pricing, one-time purchase details, and download links for Mac and Android.",
  },
  {
    path: "/about",
    title: "About Rayclip",
    description:
      "Why Rayclip exists, what problem it solves, and how the product is built around private Mac and Android sync.",
  },
  {
    path: "/contact",
    title: "Contact Rayclip",
    description:
      "Support and product contact information for Rayclip users, testers, reviewers, and agents.",
  },
  {
    path: "/privacy",
    title: "Rayclip Privacy Policy",
    description:
      "How Rayclip handles pairing data, clipboard text, screenshots, files, permissions, and encrypted transfers.",
  },
] as const;

export function absoluteUrl(path: string) {
  return new URL(path, SITE_URL).toString();
}
