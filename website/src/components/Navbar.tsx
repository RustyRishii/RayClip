"use client";

import { Menu, X } from "lucide-react";
import Link from "next/link";
import { useEffect, useState } from "react";
import { PLAY_STORE_URL } from "@/lib/site";
import { Logo } from "./Logo";

const links = [
  { href: "/#what-moves", label: "What Moves" },
  { href: "/#how-it-works", label: "How It Works" },
  { href: "/#security", label: "Security" },
  { href: "/pricing", label: "Pricing" },
  { href: "/about", label: "About" },
  { href: "/contact", label: "Contact" },
  { href: "/privacy", label: "Privacy" },
];

export function Navbar() {
  const [open, setOpen] = useState(false);
  const [scrolled, setScrolled] = useState(false);

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 8);
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  return (
    <header
      className={`fixed inset-x-0 top-0 z-50 transition-colors duration-150 ${
        scrolled
          ? "border-b border-divider bg-background/90 backdrop-blur-xl"
          : "border-b border-divider bg-background/70 backdrop-blur-xl"
      }`}
    >
      <nav className="mx-auto flex w-full max-w-[1200px] items-center justify-between px-5 py-4 sm:px-6 xl:px-8">
        <Link href="/" className="rounded-[6px] transition-opacity hover:opacity-70">
          <Logo />
        </Link>

        <button
          type="button"
          className="ml-auto inline-flex h-10 w-10 items-center justify-center rounded-[6px] text-foreground md:hidden"
          onClick={() => setOpen(!open)}
          aria-label={open ? "Close menu" : "Open menu"}
        >
          {open ? <X size={20} /> : <Menu size={20} />}
        </button>

        <div className="hidden items-center gap-6 md:ml-12 md:flex">
          {links.map((link) => (
            <Link
              key={link.href}
              href={link.href}
              className="link-underline rounded-[6px] text-[14px] leading-5 text-muted transition-colors hover:text-foreground"
            >
              {link.label}
            </Link>
          ))}
        </div>

        <div className="hidden items-center gap-2 md:ml-auto md:flex">
          <a
            href={PLAY_STORE_URL}
            target="_blank"
            rel="noreferrer"
            className="btn-primary hidden h-10 items-center rounded-[6px] px-2.5 text-[14px] font-medium md:inline-flex"
          >
            Get on Play
          </a>
        </div>
      </nav>

      <div
        className={`overflow-hidden border-divider bg-background/95 backdrop-blur-xl transition-[max-height,opacity] duration-200 md:hidden ${
          open ? "max-h-80 border-t opacity-100" : "max-h-0 opacity-0"
        }`}
      >
        <div className="mx-auto flex max-w-[1200px] flex-col px-5 py-3 sm:px-6">
          {links.map((link) => (
            <Link
              key={link.href}
              href={link.href}
              className="rounded-[6px] py-3 text-[14px] text-muted transition-colors hover:text-foreground"
              onClick={() => setOpen(false)}
            >
              {link.label}
            </Link>
          ))}
          <a
            href={PLAY_STORE_URL}
            target="_blank"
            rel="noreferrer"
            onClick={() => setOpen(false)}
            className="btn-primary mt-2 inline-flex h-10 items-center justify-center rounded-[6px] px-2.5 text-[14px] font-medium"
          >
            Get on Play
          </a>
        </div>
      </div>
    </header>
  );
}
