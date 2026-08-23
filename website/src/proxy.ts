import { NextRequest, NextResponse } from "next/server";
import {
  isKnownPage,
  markdownForPath,
  negotiateAccept,
  normalizePath,
  notFoundMarkdown,
} from "./lib/agent-content";

const MARKDOWN_HEADERS = {
  "Content-Type": "text/markdown; charset=utf-8",
  Vary: "Accept, Accept-Encoding",
};

const TEXT_HEADERS = {
  "Content-Type": "text/plain; charset=utf-8",
  Vary: "Accept, Accept-Encoding",
};

function isNextInternalRequest(request: NextRequest) {
  return (
    request.headers.has("rsc") ||
    request.headers.has("next-router-state-tree") ||
    request.nextUrl.pathname.startsWith("/_next/")
  );
}

function isStaticAsset(pathname: string) {
  return /\.(?:appcast\.xml|xml|txt|ico|png|jpg|jpeg|svg|webp|gif|dmg|map|js|css|woff2?)$/i.test(
    pathname
  );
}

export function proxy(request: NextRequest) {
  if (request.method !== "GET" && request.method !== "HEAD") {
    return NextResponse.next();
  }

  const pathname = request.nextUrl.pathname;
  if (isNextInternalRequest(request) || isStaticAsset(pathname)) {
    return NextResponse.next();
  }

  const normalizedPath = normalizePath(pathname);
  const negotiated = negotiateAccept(request.headers.get("accept"));

  if (negotiated === "markdown") {
    const body = markdownForPath(normalizedPath);
    if (body) {
      return new NextResponse(body, {
        status: 200,
        headers: MARKDOWN_HEADERS,
      });
    }

    return new NextResponse(notFoundMarkdown(normalizedPath), {
      status: 404,
      headers: MARKDOWN_HEADERS,
    });
  }

  if (negotiated === null && isKnownPage(normalizedPath)) {
    return new NextResponse(
      "Not acceptable. Rayclip can serve this page as text/html or text/markdown.",
      {
        status: 406,
        headers: TEXT_HEADERS,
      }
    );
  }

  const response = NextResponse.next();
  if (isKnownPage(normalizedPath)) {
    response.headers.set("Vary", "Accept, Accept-Encoding");
    response.headers.set(
      "Link",
      `<${normalizedPath === "/" ? "/" : normalizedPath}>; rel="canonical", <${normalizedPath === "/" ? "/" : normalizedPath}.md>; rel="alternate"; type="text/markdown"`
    );
  }

  return response;
}

export const config = {
  matcher: ["/((?!_next/static|_next/image|favicon.ico).*)"],
};
