import type { Metadata } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import { Analytics } from "@vercel/analytics/next";
import { SpeedInsights } from "@vercel/speed-insights/next";
import { SITE_DESCRIPTION, SITE_NAME, SITE_URL, absoluteUrl } from "@/lib/site";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  applicationName: SITE_NAME,
  title: "Rayclip — Mac and Android clipboard & file sync",
  description: SITE_DESCRIPTION,
  alternates: {
    canonical: "/",
    types: {
      "text/markdown": "/",
    },
  },
  openGraph: {
    title: "Rayclip — Mac and Android clipboard & file sync",
    description: SITE_DESCRIPTION,
    url: SITE_URL,
    siteName: SITE_NAME,
    type: "website",
    images: [
      {
        url: absoluteUrl("/rayclip-icon.png"),
        width: 512,
        height: 512,
        alt: "Rayclip app icon",
      },
    ],
  },
  twitter: {
    card: "summary",
    title: "Rayclip — Mac and Android clipboard & file sync",
    description: SITE_DESCRIPTION,
    images: [absoluteUrl("/rayclip-icon.png")],
  },
  robots: {
    index: true,
    follow: true,
  },
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html
      lang="en"
      suppressHydrationWarning
      className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}
    >
      <body
        suppressHydrationWarning
        className="min-h-full flex flex-col bg-background text-foreground"
      >
        {children}
        <Analytics />
        <SpeedInsights />
      </body>
    </html>
  );
}
