"use client";

import { Menu, X } from "lucide-react";
import Link from "next/link";
import { useEffect, useState } from "react";
import { Logo } from "./Logo";

const links = [
  { href: "#home", label: "Home" },
  { href: "#features", label: "Features" },
  { href: "#how-it-works", label: "How it works" },
  { href: "#security", label: "Security" },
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
      className={`fixed inset-x-0 top-0 z-50 transition-[background-color,border-color,backdrop-filter] duration-200 ${
        scrolled
          ? "border-b border-divider/70 bg-white/78 backdrop-blur-xl"
          : "border-b border-transparent bg-transparent"
      }`}
    >
      <nav className="relative mx-auto flex max-w-[1120px] items-center justify-between px-5 py-5 sm:px-6">
        <Link href="/">
          <Logo />
        </Link>

        <div className="absolute left-1/2 hidden -translate-x-1/2 items-center gap-1 rounded-full border border-divider/90 bg-white/82 p-1 shadow-[0_12px_34px_rgba(15,23,42,0.10)] backdrop-blur-xl md:flex">
          {links.map((link, index) => (
            <Link
              key={link.href}
              href={link.href}
              className={`rounded-full px-4 py-2 text-sm transition-colors ${
                index === 0
                  ? "bg-panel-2 text-foreground shadow-[inset_0_0_0_1px_rgba(15,23,42,0.03)]"
                  : "text-muted hover:bg-panel-2 hover:text-foreground"
              }`}
            >
              {link.label}
            </Link>
          ))}
        </div>

        <a
          href="#download"
          className="hidden rounded-[8px] bg-foreground px-4 py-2 text-sm font-semibold text-background transition-colors hover:bg-accent-hover md:inline-flex"
        >
          Download
        </a>

        <button
          type="button"
          className="p-2 text-foreground md:hidden"
          onClick={() => setOpen(!open)}
          aria-label={open ? "Close menu" : "Open menu"}
        >
          {open ? <X size={20} /> : <Menu size={20} />}
        </button>
      </nav>

      {open && (
        <div className="border-t border-divider bg-white/96 backdrop-blur-xl md:hidden">
          <div className="mx-auto flex max-w-[1120px] flex-col px-5 py-4 sm:px-6">
            {links.map((link) => (
              <Link
                key={link.href}
                href={link.href}
                className="py-3 text-sm text-muted"
                onClick={() => setOpen(false)}
              >
                {link.label}
              </Link>
            ))}
            <a
              href="#download"
              onClick={() => setOpen(false)}
              className="mt-2 inline-flex items-center justify-center rounded-[8px] bg-foreground px-4 py-2.5 text-sm font-semibold text-background"
            >
              Download
            </a>
          </div>
        </div>
      )}
    </header>
  );
}
